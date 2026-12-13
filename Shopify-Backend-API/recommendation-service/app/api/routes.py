"""HTTP API routes for the recommendation service."""

import logging

from fastapi import APIRouter, HTTPException, Request, status

from app.models.schemas import (
    HealthResponse,
    RecommendationRequest,
    RecommendationResponse,
    RefreshResponse,
)
from app.services.content_recommender import (
    ProductNotFoundError,
    RecommenderError,
)
from app.services.model_manager import ModelManager
from app.services.product_loader import (
    BackendResponseError,
    BackendUnavailableError,
)

logger = logging.getLogger(__name__)
router = APIRouter()

APP_NAME = "Gearix Recommendation Service"


def _model_manager(request: Request) -> ModelManager:
    """Retrieve the app-scoped ModelManager (set during app creation)."""
    manager: ModelManager | None = getattr(request.app.state, "model_manager", None)
    if manager is None:  # pragma: no cover - defensive, cannot happen via create_app
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Model manager is not initialized.",
        )
    return manager


@router.get("/health", response_model=HealthResponse, tags=["System"])
def health(request: Request) -> HealthResponse:
    """Liveness + readiness probe.

    ``status`` reflects process liveness; ``model_loaded`` reflects readiness
    (a successfully refreshed, queryable model).
    """
    manager = _model_manager(request)
    return HealthResponse(
        status="healthy",
        service=APP_NAME,
        model_loaded=manager.is_ready,
        products_count=manager.recommender.products_count,
    )


@router.get("/health/sync", tags=["System"])
def sync_status(request: Request) -> dict[str, object]:
    manager = _model_manager(request)
    return {
        "refresh_in_progress": manager.refresh_in_progress,
        "last_checked_at": manager.status.last_checked_at,
        "last_published_at": manager.status.last_refreshed_at,
        "last_check_failed": manager.status.last_error is not None,
    }


@router.get("/health/live", tags=["System"])
def health_live() -> dict[str, str]:
    """Process liveness probe."""
    return {"status": "alive", "service": APP_NAME}


@router.get("/health/ready", tags=["System"])
def health_ready(request: Request) -> dict[str, object]:
    """Readiness probe: 200 OK when model is loaded and queryable, 503 otherwise."""
    manager = _model_manager(request)
    if not manager.is_ready:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="Recommendation model is not loaded.",
        )
    return {
        "status": "ready",
        "service": APP_NAME,
        "products_count": manager.recommender.products_count,
    }


@router.post(
    "/recommendations/similar",
    response_model=RecommendationResponse,
    response_model_exclude_none=True,
    tags=["Recommendations"],
)
async def similar_recommendations(
    payload: RecommendationRequest, request: Request
) -> RecommendationResponse:
    """Content-based similar-product recommendations (Direct Replacement or Purchase Alternative)."""
    manager = _model_manager(request)

    if not manager.is_ready:
        detail = (
            "Recommendation model is not ready. The product catalog could not be "
            "loaded, or no products were available. Trigger POST "
            "/recommendations/refresh once the backend API is reachable."
        )
        if manager.status.last_error:
            detail += f" Last error: {manager.status.last_error}"
        raise HTTPException(status_code=status.HTTP_503_SERVICE_UNAVAILABLE, detail=detail)

    recommender = manager.recommender
    top_k = payload.top_k if payload.top_k is not None else manager.default_top_k
    exclude_out_of_stock = (
        payload.exclude_out_of_stock
        if payload.exclude_out_of_stock is not None
        else manager.default_exclude_out_of_stock
    )

    try:
        result = recommender.recommend(
            product_id=payload.product_id,
            top_k=top_k,
            track=payload.track,
            exclude_out_of_stock=exclude_out_of_stock,
        )
    except ProductNotFoundError as exc:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=str(exc.args[0] if exc.args else exc),
        ) from exc
    except ValueError as exc:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY, detail=str(exc)
        ) from exc

    logger.info(
        "Recommendations served: base_product=%d track=%s count=%d",
        payload.product_id,
        result.track,
        len(result.items),
    )
    return RecommendationResponse(
        product_id=result.product_id,
        track=result.track,
        recommendations=result.items,
    )


@router.post(
    "/recommendations/refresh",
    response_model=RefreshResponse,
    tags=["Recommendations"],
    summary=(
        "Internal/admin endpoint: reload products from the backend and rebuild the model. "
        "Do NOT expose publicly without authentication and authorization."
    ),
)
async def refresh_recommendations(request: Request) -> RefreshResponse:
    """Reload the catalog and rebuild the model atomically.

    Protected against concurrent refreshes: a second simultaneous call returns
    HTTP 409. A failed refresh keeps the previously working model untouched.
    """
    # Model rebuilds consume CPU and contact the backend. Fail closed outside
    # local development/tests; deployment must provision a separate admin key.
    import secrets

    settings = request.app.state.settings
    key = settings.refresh_api_key
    if key is not None and key.get_secret_value():
        if not secrets.compare_digest(
            request.headers.get("X-Admin-Key", ""), key.get_secret_value()
        ):
            raise HTTPException(status_code=401, detail="Refresh authorization required.")
    elif settings.app_env not in {"development", "test"}:
        raise HTTPException(status_code=503, detail="Model refresh is not configured.")

    manager = _model_manager(request)

    if manager.refresh_in_progress:
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="A refresh operation is already in progress.",
        )

    try:
        count = await manager.refresh()
    except (BackendUnavailableError, BackendResponseError) as exc:
        raise HTTPException(
            status_code=status.HTTP_502_BAD_GATEWAY,
            detail=f"Could not load products from the backend: {exc}",
        ) from exc
    except RecommenderError as exc:
        raise HTTPException(
            status_code=status.HTTP_502_BAD_GATEWAY,
            detail=f"Received data could not be turned into a model: {exc}",
        ) from exc

    return RefreshResponse(
        status="refreshed",
        products_count=count,
        model_loaded=manager.is_ready,
        message=f"Successfully loaded {count} products and rebuilt the model.",
    )
