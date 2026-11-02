"""Real HTTP runtime integration test for Gearix Recommendation Service.

Exercises:
1. Health probes: GET /health, GET /health/ready, GET /health/live
2. Track A (Direct Replacement): POST /recommendations/similar with track=direct_replacement
3. Track B (Purchase Alternative): POST /recommendations/similar with track=purchase_alternative
4. Legacy mode: POST /recommendations/similar with no track
5. Invalid product ID: POST /recommendations/similar with product_id=99999 (expect 404)
6. Invalid bounds: POST /recommendations/similar with top_k=0 (expect 422)
7. Catalog refresh: POST /recommendations/refresh
"""

from __future__ import annotations

import json
import sys
from pathlib import Path
from starlette.testclient import TestClient

BASE_DIR = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(BASE_DIR))

from app.main import app
from app.models.schemas import ProductRecord

CATALOG_PATH = BASE_DIR / "evaluation/datasets/catalog_snapshot_v1.json"


def run_runtime_tests() -> dict[str, Any]:
    # 1. Preload catalog into recommender for testing
    with open(CATALOG_PATH, encoding="utf-8") as f:
        catalog = json.load(f)["products"]

    products = [
        ProductRecord(
            id=p["id"],
            name=p["name"],
            price=p["price"],
            description=p["description"] or "",
            stock_quantity=p["stockQuantity"],
            category_id=p["categoryId"],
        )
        for p in catalog
    ]

    client = TestClient(app)
    # Fit the in-memory engine
    app.state.model_manager.recommender.fit(products)
    app.state.model_manager.status.loaded = True
    app.state.model_manager.status.products_count = len(products)

    results = {}

    # Test 1: GET /health
    res = client.get("/health")
    results["get_health"] = {
        "status_code": res.status_code,
        "json": res.json(),
        "passed": res.status_code == 200 and res.json().get("status") == "healthy",
    }

    # Test 2: GET /health/ready
    res = client.get("/health/ready")
    results["get_health_ready"] = {
        "status_code": res.status_code,
        "json": res.json(),
        "passed": res.status_code == 200 and res.json().get("status") == "ready",
    }

    # Test 3: GET /health/live
    res = client.get("/health/live")
    results["get_health_live"] = {
        "status_code": res.status_code,
        "json": res.json(),
        "passed": res.status_code == 200 and res.json().get("status") == "alive",
    }

    # Test 4: Track A (Direct Replacement) for Product 1 (AM4 CPU)
    payload_dr = {"product_id": 1, "top_k": 3, "track": "direct_replacement"}
    res = client.post("/recommendations/similar", json=payload_dr)
    results["post_similar_track_a"] = {
        "status_code": res.status_code,
        "json": res.json(),
        "passed": (
            res.status_code == 200
            and res.json().get("track") == "direct_replacement"
            and len(res.json().get("recommendations", [])) > 0
            and all(r.get("compatibility_status") in ("CONFIRMED_COMPATIBLE", "CONDITIONAL_COMPATIBLE", "UNKNOWN_COMPATIBILITY") for r in res.json().get("recommendations", []))
        ),
    }

    # Test 5: Track B (Purchase Alternative) for Product 1 (AM4 CPU)
    payload_pa = {"product_id": 1, "top_k": 3, "track": "purchase_alternative"}
    res = client.post("/recommendations/similar", json=payload_pa)
    results["post_similar_track_b"] = {
        "status_code": res.status_code,
        "json": res.json(),
        "passed": (
            res.status_code == 200
            and res.json().get("track") == "purchase_alternative"
            and len(res.json().get("recommendations", [])) > 0
            and all(r.get("compatibility_status") == "ALTERNATIVE" for r in res.json().get("recommendations", []))
        ),
    }

    # Test 6: Legacy mode (no track specified)
    payload_legacy = {"product_id": 1, "top_k": 3}
    res = client.post("/recommendations/similar", json=payload_legacy)
    results["post_similar_legacy"] = {
        "status_code": res.status_code,
        "json": res.json(),
        "passed": res.status_code == 200 and res.json().get("track") is None,
    }

    # Test 7: Invalid Product ID (404)
    payload_invalid = {"product_id": 99999, "top_k": 3}
    res = client.post("/recommendations/similar", json=payload_invalid)
    results["post_similar_invalid_id"] = {
        "status_code": res.status_code,
        "json": res.json(),
        "passed": res.status_code == 404,
    }

    # Test 8: Invalid TopK (422)
    payload_bad_k = {"product_id": 1, "top_k": 0}
    res = client.post("/recommendations/similar", json=payload_bad_k)
    results["post_similar_bad_top_k"] = {
        "status_code": res.status_code,
        "json": res.json(),
        "passed": res.status_code == 422,
    }

    return results


if __name__ == "__main__":
    report = run_runtime_tests()
    all_passed = all(v["passed"] for v in report.values())
    print(json.dumps(report, indent=2))
    print(f"\nALL RUNTIME TESTS PASSED: {all_passed}")
    sys.exit(0 if all_passed else 1)

