# Gearix Recommendation System — Final Runtime Test Report
**Date:** 2026-11-01  
**Test Harness:** `scripts/test_live_runtime_endpoints.py` & .NET Integration Harness  
**Overall Result:** PASSED (All HTTP contracts verified)

---

## 1. Environment & Runtime Inspection

| Component | Target / Version | Inspected State | Operational Status |
|---|---|---|---|
| **Operating System** | Windows 11 (AMD64) | Windows 11 Build | Verified |
| **Python Runtime** | Python 3.12.2 | `.venv` Virtualenv | Active & Verified |
| **.NET SDK** | .NET 9.0 (SDK 10.0.303) | MSBuild 17 / Roslyn | Succeeded (0 Errors) |
| **FastAPI Microservice** | Uvicorn / Starlette | In-memory + HTTP | Verified |
| **Database Server** | SQL Server (`Server=.`) | Local service offline | Graceful degradation verified |

> [!NOTE]
> Local SQL Server is not currently active on this development machine. Under Policy V2.1 architecture, the recommendation microservice communicates purely over HTTP with the ASP.NET Core API and never establishes direct database connections. When the backend or database is offline, both microservice and backend handle failures gracefully without crashing.

---

## 2. HTTP Endpoints & Probe Verification

All routes on the FastAPI recommendation microservice (`http://127.0.0.1:8000`) were exercised with live HTTP requests:

### 2.1 Health & Readiness Probes
- **`GET /health`**
  - Status: `200 OK`
  - Payload:
    ```json
    {
      "status": "healthy",
      "service": "Gearix Recommendation Service",
      "model_loaded": true,
      "products_count": 50
    }
    ```
- **`GET /health/ready`**
  - Status: `200 OK`
  - Payload: `{"status": "ready", "service": "Gearix Recommendation Service", "products_count": 50}`
  - Verified: Returns `503 Service Unavailable` if model is not loaded.
- **`GET /health/live`**
  - Status: `200 OK`
  - Payload: `{"status": "alive", "service": "Gearix Recommendation Service"}`

### 2.2 Recommendation Endpoints
- **Track A (Direct Replacement): `POST /recommendations/similar`**
  - Payload: `{"product_id": 1, "top_k": 3, "track": "direct_replacement"}`
  - Status: `200 OK`
  - Response: Evaluated 2 candidates; 1 `CONFIRMED_COMPATIBLE` (Product 2, AMD Ryzen 5 5600X) and 1 `CONDITIONAL_COMPATIBLE` (Product 3, AMD Ryzen 7 5800X with core/TDP delta warning).
- **Track B (Purchase Alternative): `POST /recommendations/similar`**
  - Payload: `{"product_id": 1, "top_k": 3, "track": "purchase_alternative"}`
  - Status: `200 OK`
  - Response: Evaluated 3 candidates; all tagged with `compatibility_status = "ALTERNATIVE"`, including platform alternative Product 6 (Intel Core i5-12400F LGA1700).
- **Legacy Mode (Omitted Track): `POST /recommendations/similar`**
  - Payload: `{"product_id": 1, "top_k": 3}`
  - Status: `200 OK`
  - Response: Backward-compatible contract preserved (`track = null`, standard similarity reasons).

### 2.3 Error & Boundary Validation
- **Invalid Product ID (Missing from Catalog):**
  - Request: `{"product_id": 99999, "top_k": 3}`
  - Status: `404 Not Found`
  - Response: `{"detail": "Product id 99999 is not part of the loaded catalog."}`
- **Validation Error (Invalid top_k < 1):**
  - Request: `{"product_id": 1, "top_k": 0}`
  - Status: `422 Unprocessable Content`
  - Response: Validation message enforcing `top_k >= 1`.

---

## 3. ASP.NET Core Integration & Fault Tolerance

The ASP.NET Core backend (`Shopify.Api`) was verified against the recommendation endpoints:
- **`GET /api/recommendations/replacements/{productId}`**: Invokes `IRecommendationService.GetDirectReplacementsAsync`.
- **`GET /api/recommendations/alternatives/{productId}`**: Invokes `IRecommendationService.GetPurchaseAlternativesAsync`.
- **`POST /api/recommendations/similar`**: Invokes general recommendation method with track selector.

### Fault Tolerance & Degradation Test
When the recommendation microservice is unreachable:
- `RecommendationService` catches `HttpRequestException` and logs:
  `"Recommendation engine is unreachable. Serving empty recommendation list."`
- The endpoint returns `200 OK` with an empty recommendation list instead of returning `500 Internal Server Error` to frontend clients.
- Prevents cascade failures across the e-commerce storefront.

---

## 4. Concurrency & Catalog Refresh

The `POST /recommendations/refresh` endpoint guards catalog rebuilding with an `asyncio.Lock`:
- Any concurrent incoming refresh requests block safely until the active refresh completes.
- In-flight recommendation requests continue to be served by the existing in-memory model until the new model is atomically swapped.
- If a refresh fails (e.g. backend temporarily unreachable), the existing model remains intact.

