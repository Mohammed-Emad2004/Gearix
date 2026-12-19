# Gearix Recommendation Service (Policy V2.1 — Dual-Intent Architecture)

An independently runnable Python microservice integrated with the ASP.NET Core backend
(`Shopify-Backend-API`) that recommends hardware products across two distinct intents:
1. **Track A — Direct Replacement (DR):** In-place component substitution within the user's
   existing system context with hard hardware compatibility filters (socket, memory generation,
   protocol, wattage adequacy) and explicit compatibility warnings.
2. **Track B — Purchase Alternative (PA):** Role-based alternatives for prospective buyers
   considering products in the same functional hardware role (platform changes permitted).

The service consumes products from the existing ASP.NET Core backend over HTTP and never touches
SQL Server directly. **The ASP.NET Core API remains the single source of truth** for products,
prices, and stock.

---

## 1. What it does

Given a product id, the service returns the most textually similar products in
the catalog. It builds one TF-IDF vector per product from its **name**,
**description** and **category**, then ranks all other products by cosine
similarity to the requested product.

What is deliberately **not** included in the similarity score: product id,
price, stock quantity. Business filters (e.g. excluding out-of-stock items) are
applied explicitly, never silently mixed into the score.

## 2. Architecture and responsibilities

```
recommendation-service/
├── app/
│   ├── main.py                 # FastAPI app factory, lifespan, entrypoint
│   ├── api/routes.py           # /health*, /recommendations/similar, /recommendations/refresh
│   ├── core/config.py          # Pydantic Settings (env-driven configuration)
│   ├── models/schemas.py       # Pydantic request/response models + ProductRecord
│   ├── services/
│   │   ├── product_loader.py   # Async fetch + validation of backend products
│   │   ├── feature_builder.py  # Text feature construction (name/description/category)
│   │   ├── content_recommender.py  # TF-IDF model + cosine ranking
│   │   └── model_manager.py    # Model lifecycle, atomic refresh, concurrency guard
│   └── utils/logging_config.py # Logging setup
└── tests/                      # Pytest suite (backend fully mocked)
```

| Component | Responsibility |
|---|---|
| `ProductLoader` | `GET {BACKEND_API_BASE_URL}{PRODUCTS_ENDPOINT}` via HTTPX, timeouts, connection/HTTP error handling, per-record validation, rejects bad records with warnings |
| `FeatureBuilder` | Normalized text per product; category encoded as `category_<id>_<token>`; id/price/stock excluded |
| `ContentRecommender` | Fits `TfidfVectorizer` once per refresh, cosine similarity (linear kernel on L2-normalized vectors), excludes the source product, deterministic ties (id ascending) |
| `ModelManager` | Owns the recommender, guards refreshes with `asyncio.Lock`, replaces the model only after a successful rebuild |

## 3. Prerequisites

- **Python 3.12** (3.11+ should also work)
- The ASP.NET Core backend (`Shopify-Backend-API/sln`) reachable at
  `https://localhost:7079` (HTTPS profile) or `http://localhost:5221` (HTTP profile)
- Windows PowerShell (commands below) — the service also runs on Linux/macOS with the same steps

## 4. Python environment setup (Windows PowerShell)

```powershell
cd .\Shopify-Backend-API\recommendation-service # from repository root

py -3.12 -m venv .venv
.\.venv\Scripts\Activate.ps1

# If activation is blocked by execution policy:
#   Set-ExecutionPolicy -Scope CurrentUser RemoteSigned
```

## 5. Dependency installation

```powershell
python -m pip install --upgrade pip
pip install -r requirements.txt
pip install -r requirements-dev.txt   # test/lint tooling (pytest, ruff, ...)
```

## 6. Environment variable configuration

Copy the example and adjust if needed:

```powershell
if (-not (Test-Path .env)) { Copy-Item .env.example .env }
```

Key variables:

| Variable | Default | Notes |
|---|---|---|
| `APP_NAME` / `APP_VERSION` / `APP_ENV` | `Gearix Recommendation Service` / `0.1.0` / `development` | identity + environment |
| `API_HOST` / `API_PORT` | `127.0.0.1` / `8000` | where the Python service listens |
| `BACKEND_API_BASE_URL` | `https://localhost:7079` | ASP.NET backend; the HTTP profile `http://localhost:5221` exists, but Development serves HTTP directly; non-Development redirects HTTP to HTTPS |
| `BACKEND_TLS_CA_FILE` | *(unset)* | Local-only: PEM used to verify the backend TLS certificate. TLS verification stays **on**; useful when httpx (Python) does not trust the ASP.NET dev certificate (see section 6) |
| `PRODUCTS_ENDPOINT` | `/api/Product` | products path on the backend |
| `BACKEND_API_TIMEOUT` | `10` | seconds |
| `RECOMMENDATION_TOP_K` | `5` | default number of recommendations |
| `MIN_SIMILARITY_THRESHOLD` | `0.0` | score floor in `[0, 1]` |
| `EXCLUDE_OUT_OF_STOCK` | `false` | explicit business filter |
| `LOG_LEVEL` | `INFO` | e.g. `DEBUG` while developing |

No TLS verification is ever disabled. For an untrusted local development
certificate, pin the certificate the backend actually presents (verified
working on this machine):

```powershell
# From recommendation-service, with the ASP.NET backend running:
.\.venv\Scripts\python.exe .\scripts\export_backend_cert.py --host localhost --port 7079
# then add to .env:
BACKEND_TLS_CA_FILE=certs/aspnet-dev-cert.pem
```

This pins trust to exactly one local development certificate; it is never
committed (`.gitignore` excludes `*.pem`) and must not be used in production.
Re-run it after `dotnet dev-certs https --clean` or certificate rotation.

> Note: `dotnet dev-certs https -ep cert.pem --no-password --format pem` may
> export a certificate instance different from the one Kestrel actually serves,
> which fails verification. The helper above avoids that by capturing the
> server's live certificate.

In Development, the HTTP profile (`http://localhost:5221`) serves directly.
Use `BACKEND_API_BASE_URL=http://127.0.0.1:5221` with the Windows launcher;
HTTPS still requires trusted certificates. See the repository Windows setup guide.

## 7. Start the ASP.NET backend

```powershell
cd .\Shopify-Backend-API\Shopify.Api # from repository root
dotnet run
```

Verify: `https://localhost:7079/api/Product` (or `http://localhost:5221/api/Product`)
should return the JSON product list.

## 8. Start the Python service

```powershell
cd .\Shopify-Backend-API\recommendation-service # from repository root
.\.venv\Scripts\Activate.ps1
python -m uvicorn app.main:app --host 127.0.0.1 --port 8000
# or: python -m app.main
```

At startup the service tries to load products and build the initial model.
If the backend is temporarily unavailable it keeps running and reports
`model_loaded: false` — it will never crash or return fake recommendations.

## 9. Swagger UI

Open: <http://127.0.0.1:8000/docs>

## 10. Refresh the product catalog

```powershell
Invoke-RestMethod -Method Post -Uri http://127.0.0.1:8000/recommendations/refresh
```

- Fetches fresh products, validates, rebuilds and swaps the model atomically.
- Concurrent refreshes are blocked (`409 Conflict`).
- A failed refresh leaves the previously working model untouched (`502`).
- **This is an internal development/admin endpoint. Do not expose it publicly
  without authentication and authorization** (e.g. put it behind your API
  gateway or add an `[Authorize]`-equivalent guard).

## 11. Example API requests and responses

### Health

```powershell
Invoke-RestMethod http://127.0.0.1:8000/health
```

```json
{
  "status": "healthy",
  "service": "Gearix Recommendation Service",
  "model_loaded": true,
  "products_count": 50
}
```

### Similar recommendations

```powershell
Invoke-RestMethod -Method Post -Uri http://127.0.0.1:8000/recommendations/similar `
  -ContentType "application/json" -Body '{ "product_id": 1, "top_k": 5 }'
```

```json
{
  "product_id": 1,
  "recommendations": [
    {
      "product_id": 3,
      "name": "AMD Ryzen 7 5800X",
      "price": 7500.0,
      "stock_quantity": 5,
      "similarity_score": 0.87,
      "reason": "Similar product description and same category"
    }
  ]
}
```

Scores are real cosine similarities from the algorithm (illustrative example
above). Optional request fields: `top_k` (1–50) and
`exclude_out_of_stock` (boolean, explicit business filter).

### Errors

| Case | Status |
|---|---|
| Unknown `product_id` | `404` |
| Invalid payload | `422` |
| Model not loaded / backend down | `503` |
| Backend failure during refresh | `502` |
| Refresh already running | `409` |

## 12. How to run tests

```powershell
.\.venv\Scripts\Activate.ps1
pytest                                      # full suite (backend mocked)
pytest --cov=app --cov-report=term-missing  # with coverage
ruff check app tests                        # lint
ruff format app tests                       # format
```

Tests do not require SQL Server or a running ASP.NET backend.

## 13. Known limitations of TF-IDF (Level 1)

- **Lexical, not semantic.** "NVIDIA RTX 4060" and "GeForce RTX 4060" may rank
  low because tokens differ, even though they are the same product.
- **Text-parsed compatibility rules.** The SQL Server product schema has no
  structured hardware spec columns; Policy V2.1 Direct Replacement rules parse
  attributes from product names and descriptions and fall back to
  `UNKNOWN_COMPATIBILITY` with explicit warnings when critical host-level or
  component specifications are missing.
- **Cold products.** A product with a short/empty description has weak signal;
  category tokens carry its main weight.
- **No user signal.** Popularity, purchase history and behavior are ignored —
  by design for this phase.
- **In-memory model.** Each process checks the backend catalog at startup and
  again `CATALOG_SYNC_INTERVAL_SECONDS` after each completed check (default 30).
  It rebuilds only when product IDs or model input fields change. During a rebuild
  or backend outage, requests use the last successfully published index. A
  successful empty snapshot removes the previous index and readiness returns 503.
  `GET /health/sync` shows check and publication timestamps and refresh status.
  Operators can also request an immediate rebuild with the existing
  `POST /recommendations/refresh` endpoint.

## 14. Roadmap: from Level 1 to Level 2+

1. **Enriched features (Level 1.5):** add structured hardware attributes
   (socket, form factor, TDP, brand) to the backend `Product` schema and feed
   them into `FeatureBuilder` — the biggest quality win with the least risk.
   Explicit compatibility rules (e.g. CPU socket ↔ motherboard socket) can then
   be layered on top of the similarity score.
2. **Popularity blending:** blend cosine similarity with sales/stock/popularity
   signals **explicitly and transparently** (never silently).
3. **Collaborative filtering (Level 2):** once purchase/cart/rating interaction
   data exists, add item-item collaborative filtering from order history. The
   `ModelManager` abstraction accepts it as another `RecommendationEngine`.
4. **Hybrid (Level 3):** weighted blending of content-based and collaborative
   scores; per-user personalization; cold-start fallback to Level 1.
5. **Operational maturity:** persistent model artifacts, caching, metrics (Prometheus), and
   A/B testing hooks.

## 15. API summary

| Method | Path | Purpose |
|---|---|---|
| GET | `/health` | Liveness + readiness (`model_loaded`, `products_count`) |
| GET | `/health/live` | Process liveness probe |
| GET | `/health/ready` | Readiness probe (`200` ready, `503` unloaded) |
| GET | `/health/sync` | Background catalog sync status and timestamps |
| POST | `/recommendations/similar` | Similar products (`product_id` required; `track`, `top_k`, `exclude_out_of_stock` optional) |
| POST | `/recommendations/refresh` | Admin: reload catalog + rebuild model |


### Model refresh authorization

Outside `development` and `test`, `POST /recommendations/refresh` fails closed with 503 until `REFRESH_API_KEY` is configured. Supply that secret in the `X-Admin-Key` request header; missing or incorrect keys return 401 before loading products or rebuilding the model. Keep the service on a private interface behind the API. Local development/test retains the existing unauthenticated loopback workflow. Never expose a development instance publicly. Environment names are normalized to lowercase, so `APP_ENV=PRODUCTION` enables production behavior correctly.
