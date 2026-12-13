"""Model lifecycle manager: loading, building and atomically refreshing the model.

Responsibilities:
- fetch products via ProductLoader
- (re)build the ContentRecommender only after a successful full load
- guard concurrent refreshes with an asyncio.Lock
- expose readiness (model loaded + catalog non-empty) distinct from liveness
"""

import asyncio
import logging
from dataclasses import dataclass, field
from datetime import UTC, datetime

from app.models.schemas import ProductRecord
from app.services.content_recommender import ContentRecommender, RecommenderError
from app.services.product_loader import ProductLoader, ProductLoaderError

logger = logging.getLogger(__name__)


@dataclass
class ModelStatus:
    loaded: bool = False
    products_count: int = 0
    last_error: str | None = None
    last_refreshed_at: datetime | None = None
    last_checked_at: datetime | None = None
    lock_held: bool = field(default=False)

    def as_dict(self) -> dict[str, object]:
        return {
            "loaded": self.loaded,
            "products_count": self.products_count,
            "last_error": self.last_error,
            "last_refreshed_at": self.last_refreshed_at.isoformat()
            if self.last_refreshed_at
            else None,
        }


class ModelManager:
    """Owns the content recommender and coordinates catalog refreshes."""

    def __init__(
        self,
        product_loader: ProductLoader,
        min_similarity_threshold: float = 0.0,
        default_top_k: int = 5,
        default_exclude_out_of_stock: bool = False,
    ) -> None:
        self._product_loader = product_loader
        self._recommender = ContentRecommender(min_similarity_threshold)
        self._refresh_lock = asyncio.Lock()
        self._catalog: dict[int, ProductRecord] | None = None
        self.default_top_k = default_top_k
        self.default_exclude_out_of_stock = default_exclude_out_of_stock
        self.status = ModelStatus()

    @property
    def recommender(self) -> ContentRecommender:
        return self._recommender

    @property
    def is_ready(self) -> bool:
        return self.status.loaded and self._recommender.is_ready

    @property
    def refresh_in_progress(self) -> bool:
        """True while a refresh holds the refresh lock."""
        return self.status.lock_held or self._refresh_lock.locked()

    def _build_recommender(self, products: list[ProductRecord]) -> ContentRecommender:
        fresh = ContentRecommender(self._recommender.min_similarity_threshold)
        if products:
            fresh.fit(products)
        else:
            logger.warning(
                "Backend returned an empty product catalog; the model is unloaded "
                "and recommendations will report not-ready until a later refresh."
            )
        return fresh

    async def refresh(self, *, only_if_changed: bool = False) -> int:
        """Fetch products, validate and rebuild the model.

        Returns the number of loaded products.
        Raises ProductLoaderError / RecommenderError on failure; the previous
        model is left untouched in that case.
        """
        async with self._refresh_lock:
            self.status.lock_held = True
            self.status.last_checked_at = datetime.now(UTC)
            try:
                products = await self._product_loader.load_products()
                catalog = {product.id: product for product in products}
                if only_if_changed and catalog == self._catalog:
                    self.status.last_error = None
                    return self.status.products_count
                fresh = await asyncio.to_thread(self._build_recommender, products)
                # Publish on the event loop. No await separates the swap from readiness.
                self._recommender = fresh
                self._catalog = catalog
                count = fresh.products_count
            except (ProductLoaderError, RecommenderError) as exc:
                logger.error("Model refresh failed (%s).", type(exc).__name__)
                self.status.last_error = type(exc).__name__
                raise
            finally:
                self.status.lock_held = False

            self.status.loaded = True
            self.status.products_count = count
            self.status.last_error = None
            self.status.last_refreshed_at = datetime.now(UTC)
            logger.info("Model refreshed successfully with %d products.", count)
            return count

    async def synchronize(self, interval: float, stop: asyncio.Event) -> None:
        """Reconcile the committed catalog once per interval, including after failures."""
        while not stop.is_set():
            try:
                await asyncio.wait_for(stop.wait(), timeout=interval)
                return
            except TimeoutError:
                pass
            try:
                await self.refresh(only_if_changed=True)
            except Exception as exc:
                # Keep the worker alive even for unexpected validation/build failures.
                self.status.last_error = type(exc).__name__
                logger.warning("Catalog sync failed (%s); retrying next interval.", type(exc).__name__)

    async def startup_load(self) -> None:
        """Best-effort initial load at startup; never crashes the process."""
        try:
            await self.refresh()
        except ProductLoaderError as exc:
            logger.warning(
                "Backend unavailable during startup; the service will report "
                "readiness=false until a successful catalog refresh. (%s)",
                type(exc).__name__,
            )
        except RecommenderError as exc:
            logger.warning("Startup model build failed: %s", exc)
