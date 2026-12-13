"""Exercise the running ASGI lifespan and the real index against a mutable HTTP fixture."""

import asyncio
from threading import Event

import httpx
import pytest
from app.main import create_app
from app.services.content_recommender import RecommenderError
from app.services.model_manager import ModelManager
from app.services.product_loader import ProductLoader
from fastapi.testclient import TestClient

from tests.conftest import SAMPLE_CATALOG, FakeLoader


def test_catalog_changes_are_reconciled_after_startup(settings, monkeypatch):
    catalog = []
    unavailable = False
    reads = 0

    def backend(request):
        nonlocal reads
        assert request.method == "GET" and request.url.path == "/api/Product"
        reads += 1
        return httpx.Response(503) if unavailable else httpx.Response(200, json=catalog)

    loader = ProductLoader(
        "http://backend.test", "/api/Product", 1, transport=httpx.MockTransport(backend)
    )
    manager = ModelManager(loader)
    settings.catalog_sync_interval_seconds = 0.02
    app = create_app(settings)
    app.state.model_manager = manager
    builds = 0
    build_started, release_build = Event(), Event()
    original_build = manager._build_recommender

    def build(products):
        nonlocal builds
        builds += 1
        if any(p.name == "Updated processor" for p in products):
            build_started.set()
            assert release_build.wait(5)
        return original_build(products)

    monkeypatch.setattr(manager, "_build_recommender", build)
    with TestClient(app) as client:

        def recommendations(product_id=1):
            return client.post("/recommendations/similar", json={"product_id": product_id})

        def wait_until(predicate):
            async def wait():
                async with asyncio.timeout(5):
                    while not predicate():
                        await asyncio.sleep(0.005)

            client.portal.call(wait)

        assert client.get("/health/ready").status_code == 503
        catalog = SAMPLE_CATALOG[:2]
        wait_until(lambda: manager.is_ready)
        item = recommendations().json()["recommendations"][0]
        assert item["product_id"] == 2
        assert recommendations(2).status_code == 200

        initial_builds, start_reads = builds, reads
        catalog = list(reversed(catalog))
        wait_until(lambda: reads >= start_reads + 3)
        assert builds == initial_builds

        unavailable = True
        wait_until(lambda: manager.status.last_error is not None)
        assert recommendations().json()["recommendations"][0] == item
        assert client.get("/health/ready").status_code == 200
        # Multiple writes during an outage collapse into one final snapshot.
        catalog = [catalog[1], dict(catalog[0], name="Updated processor", price=123)]
        catalog = [catalog[0], dict(catalog[1], price=456)]
        unavailable = False
        assert build_started.wait(5)
        try:
            assert client.get("/health/sync").json()["refresh_in_progress"]
            assert client.post("/recommendations/refresh").status_code == 409
            assert recommendations().json()["recommendations"][0] == item
        finally:
            release_build.set()
        wait_until(lambda: manager.status.last_error is None)
        updated = recommendations().json()["recommendations"][0]
        assert (updated["name"], updated["price"]) == ("Updated processor", 456)
        assert builds == initial_builds + 1

        catalog = catalog[:1]
        wait_until(lambda: manager.status.products_count == 1)
        assert recommendations(2).status_code == 404
        assert recommendations().json()["recommendations"] == []
        catalog = []
        wait_until(lambda: not manager.is_ready)
        assert recommendations().status_code == 503


@pytest.mark.asyncio
async def test_failed_build_does_not_mark_the_changed_snapshot_as_published(
    sample_products, monkeypatch
):
    loader = FakeLoader(sample_products[:1])
    manager = ModelManager(loader)
    await manager.refresh()
    original = manager.recommender
    published_at = manager.status.last_refreshed_at
    loader._result = sample_products[:2]

    def fail_build(products):
        raise RecommenderError("fixture build failed")

    with monkeypatch.context() as patch:
        patch.setattr(manager, "_build_recommender", fail_build)
        with pytest.raises(RecommenderError):
            await manager.refresh(only_if_changed=True)
    assert manager.recommender is original
    assert manager.is_ready
    assert manager.status.last_refreshed_at == published_at
    assert await manager.refresh(only_if_changed=True) == 2
    assert manager.recommender is not original
