"""FastAPI application entry point for the Gearix Recommendation Service.

Run with:
    uvicorn app.main:app --host 127.0.0.1 --port 8000
"""

import asyncio
import logging
from collections.abc import AsyncIterator
from contextlib import asynccontextmanager

from fastapi import FastAPI

from app.api.routes import router
from app.core.config import Settings, get_settings
from app.services.model_manager import ModelManager
from app.services.product_loader import ProductLoader
from app.utils.logging_config import configure_logging

logger = logging.getLogger(__name__)


def create_app(settings: Settings | None = None) -> FastAPI:
    """Application factory (allows dependency injection in tests)."""
    settings = settings or get_settings()
    configure_logging(settings.log_level)

    loader = ProductLoader(
        base_url=settings.backend_api_base_url,
        products_endpoint=settings.products_endpoint,
        timeout=settings.backend_api_timeout,
        verify=settings.backend_tls_ca_file or True,
    )
    manager = ModelManager(
        product_loader=loader,
        min_similarity_threshold=settings.min_similarity_threshold,
        default_top_k=settings.recommendation_top_k,
        default_exclude_out_of_stock=settings.exclude_out_of_stock,
    )

    @asynccontextmanager
    async def lifespan(app: FastAPI) -> AsyncIterator[None]:
        """Startup: attempt initial model load; never crash on backend failure."""
        manager = app.state.model_manager
        logger.info(
            "Starting %s v%s (env=%s) - products source: %s%s",
            settings.app_name,
            settings.app_version,
            settings.app_env,
            settings.backend_api_base_url,
            settings.products_endpoint,
        )
        await manager.startup_load()
        if manager.is_ready:
            logger.info(
                "Startup complete: model ready with %d products.",
                manager.recommender.products_count,
            )
        else:
            logger.warning("Startup complete: model NOT ready (see /health).")
        stop = asyncio.Event()
        worker = asyncio.create_task(manager.synchronize(settings.catalog_sync_interval_seconds, stop))
        try:
            yield
        finally:
            stop.set()
            await worker
            logger.info("Shutting down %s.", settings.app_name)

    app = FastAPI(
        title=settings.app_name,
        version=settings.app_version,
        lifespan=lifespan,
    )
    app.state.model_manager = manager
    app.state.settings = settings
    app.include_router(router)
    return app


app = create_app()


def run() -> None:
    """Console entry point: python -m app.main"""
    import uvicorn

    settings = get_settings()
    uvicorn.run(
        "app.main:app",
        host=settings.api_host,
        port=settings.api_port,
        reload=settings.app_env == "development",
    )


if __name__ == "__main__":
    run()
