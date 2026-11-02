# RECOMMENDATION SYSTEM INTEGRATION PLAN — Shopify Backend API + Python Engine

**Purpose:** (F) Product-catalog & hardware-specification audit, (G) recommendation-readiness audit for five use cases, and the ASP.NET Core ↔ Python integration contract + prioritized roadmap.

**Ground rules honored:** every statement about existing entities/endpoints cites source; classifications are **Implemented / Partially represented / Missing / Not applicable / Requires verification** only; no source changes were made.

---

## Part F — Product Catalog and Hardware Specification Audit

### F.1 Current product representation (verified)

```text
Product { Id:int, Name:string, Price:decimal(18,2), Description:string?,
          StockQuantity:int, CategoryId:int → Categories.Id }
        + nav: Category, CartItems   (Product.cs:11-24)
Category { Id:int, Name:string, Description:string?, Products }  (Category.cs:11-19)
```

- **Brands/manufacturers:** Missing — no entity, table, column, or enum (repo-wide verified).
- **Prices/discounts:** Partially represented — single `Price` only; no sale price, no price history, no currency, no effective-dated price. (`Product.cs:13`)
- **Stock:** Implemented as `StockQuantity` (`Product.cs:16`); incremented on upsert (`ProductReposatory.cs:44`); **never decremented** anywhere (no checkout exists) → stock accuracy for availability filtering will degrade (Requires verification against live data).
- **Images:** Missing.
- **Variants (color/capacity/model):** Missing.
- **Reviews/ratings:** Missing — no entity/table.
- **Search/filtering:** Missing — `GET /api/Product` returns the whole table with no query parameters (`ProductController.cs:22-30`; `ProductReposatory.cs:77-82`).
- **Attributes / category-specific properties:** Missing.
- **Category management:** Missing at API level — tables exist, but **no endpoint, no seed data** (only products reference them). Live contents Not verified.

### F.2 Where are hardware specifications stored?

**Answer option (5): Not implemented.** Confirmed by inspection:

1. Dedicated typed columns — ✗ (only the 6 fields above),
2. Specification/attribute tables — ✗ (no such table in `InitialCreate.cs`),
3. JSON columns — ✗ (no `nvarchar` JSON mapping or `Owned` types),
4. Embedded in descriptions — **partially**: free-text `Description` (`nvarchar(max)`, DTO-capped at 2000 chars) *may* contain spec prose if a data-entry person types it — structure unknown → **Requires verification against live data**,
5. Not implemented — ✓ primary answer.

### F.3 Attribute-by-attribute classification

| Attribute group | Specific attributes | Classification | Notes |
|---|---|---|---|
| **CPU** | socket, cores/threads, base/boost clock, TDP | **Missing** | no columns/tables |
| **GPU** | chipset, VRAM capacity/type, TDP, length, power connectors | **Missing** | |
| **RAM** | generation (DDR4/5), capacity, speed, form factor (DIMM/SO-DIMM), timings | **Missing** | |
| **SSD** | interface (SATA/NVMe), capacity, form factor (2.5"/M.2), read/write speed | **Missing** | |
| **Motherboard** | socket, chipset, supported RAM gen/max, form factor, slots | **Missing** | |
| **PSU** | wattage, efficiency rating, modular, form factor | **Missing** | |
| **Cooling** | radiator size, socket compatibility, fan size | **Missing** | |
| **Laptop** | CPU/GPU/RAM/storage (as above), screen size/refresh, battery, weight | **Missing** | |
| **Category membership** | product ↔ category | **Implemented** | `Products.CategoryId` FK (`Product.cs:19`) — the **only** usable classification signal today |
| **Category taxonomy** (CPU/GPU/…) | category rows | **Partially represented** | table exists, no API/seed; live rows Not verified |
| **Price & stock** | price, availability | **Implemented** | `Price`, `StockQuantity` |
| **Free-text description** | any specs typed as prose | **Partially represented** | unstructured; content quality Requires verification |
| **Brand** | manufacturer | **Missing** | needed for most similarity models |
| **Product variants** | color/capacity/model | **Missing** / Not applicable until variants are sold |
| **Ratings** | user rating | **Missing** | |
| **Compatibility keys** (socket, DDR-gen, chipset) | cross-component fit | **Missing** | compatibility engine infeasible without them |

### F.4 Minimum changes for useful hardware recommendations (without redesigning)

Ordered by ROI; each is additive — no existing table is dropped or renamed:

1. **Category seed + category list endpoint** (prerequisite for *any* content-based signal): seed the 8 hardware families (CPU, GPU, RAM, SSD, Motherboard, PSU, Cooling, Laptop) via `HasData` or a migration; `GET api/Category`. — *Complexity: Low.*
2. **`Brands` table + `Products.BrandId` FK (nullable)** — most similarity engines weight brand heavily. — *Low–Medium.*
3. **`ProductSpecifications` table**: `(Id, ProductId FK, SpecKey nvarchar(50), SpecValue nvarchar(200), Unit nvarchar(20))` key-value rows, or better: a **small set of columns on a `HardwareSpecs` table shared by all categories with nullable fields** plus `SpecKey/SpecValue` overflow for category-specific extras. Recommended hybrid: `ProductAttributes(ProductId, Name, Value)` — simplest additive schema that supports filtering (socket = AM5, DDR = DDR5). — *Medium.*
4. **`ProductImages` table** (`ProductId FK, Url, SortOrder`) for visual similarity and UI. — *Low.*
5. **Interaction capture** (required only for Phase 4 personalization): `UserEvents(Id, UserId?, ProductId, EventType[View|AddToCart|Purchase|Search], OccurredAt)` — additive; **or** wire up the already-existing but dead `Orders/OrderItems` tables (see §G.C/D). — *Medium.*
6. **Declarative compatibility fields** (only if compatibility use case is real): store canonical tokens (`Socket`, `MemoryType`, `FormFactor`, `FormFactorPSU`, …) as `ProductAttributes` rows with a controlled vocabulary. — *Medium.*

**Not required for a first engine:** reviews, price history, variant tables, soft delete — defer.

---

## Part G — Recommendation System Readiness Audit

### Use case A — Similar Products (content-based)

| Question | Answer | Evidence |
|---|---|---|
| Reusable entities/fields | `Product.Id, Name, Price, Description, StockQuantity, CategoryId`; `Category.Id, Name, Description` | `Product.cs:11-19`, `Category.cs:11-15` |
| Usable endpoints | `GET /api/Product` (bulk export for offline training/indexing), `GET /api/Product/{id}` (detail/validation) | `ProductController.cs:22-41` |
| Additional endpoints needed | **Yes:** category list (to resolve names), paged product export (whole-table GET is fragile at scale) | no category endpoint exists |
| Additional DB tables/columns | Recommended: Brand, ProductAttributes (see F.4 items 2–3) — *possible without them, but quality limited to category+price+text* | §F.1 |
| Interaction data needed | No | — |
| Data-quality limitations | No brand; specs absent; description content unknown (Not verified); `categoryId` may be unusable if categories aren't populated | §F.1 |
| **Minimum viable implementation** | **Yes, feasible now:** TF-IDF/ BM25 over `Name + Description`, filtered/bucketed by `CategoryId`, price-neighbourhood bonus, `StockQuantity > 0` filter. Train/serve offline from a nightly `GET /api/Product` export until better endpoints exist. | — |

### Use case B — Complementary products (e.g., CPU ↔ Motherboard)

| Question | Answer |
|---|---|
| Reusable entities | Only `CategoryId` (co-occurrence of categories) and price bands |
| Endpoints needed | Same as A (bulk product export) |
| Extra DB/columns | **Compatibility vocabulary strongly recommended** (F.4 item 6) — otherwise complementary results are guesswork from category pairing only |
| Interaction data | Helpful (co-view) but **cannot be collected today** — no view/cart/order endpoints exist (verified) |
| Data-quality limitations | Without specs, "CPU + motherboard" pairing cannot respect socket; must be presented as *association* suggestions, never as *compatible* suggestions |
| **MVP** | Static hand-curated category-pair rules (CPU↔Motherboard, CPU↔Cooling, GPU↔PSU by wattage *once PSU wattage exists*) + price-ratio heuristics. Feasible with seed categories only. |

### Use case C — Frequently Bought Together

| Question | Answer |
|---|---|
| Reusable entities | `Orders`, `OrderItems` schema **exists and is suitable** (`OrderItems(OrderId, ProductId, Quantity, Unitprice)` → `OrderItem.cs:11-23`) |
| Endpoints needed | **Checkout/order API does not exist** — nothing in the API ever inserts orders (verified: no controller/service/repository references `Orders`/`OrderItems`) |
| Extra DB needed | None for the data model; **missing is the write path** + a read/export endpoint for the Python side |
| Interaction data | **Insufficient today — zero order flow.** Live DB may contain rows from manual testing → **Requires verification** |
| Data-quality limitations | `OrderItem.Unitprice` exists (good price snapshot); no unique `(OrderId, ProductId)`; product deletion cascade-deletes order lines (finding Q-13) → history corruption risk |
| **MVP** | **Blocked until checkout exists.** Interim: approximate with cart co-occurrence — also blocked (no cart endpoints). True MVP starts with implementing order capture first. |

### Use case D — Personalized recommendations

| Question | Answer |
|---|---|
| Reusable entities | `AspNetUsers.Id` (string, in JWT `nameid` claim — `AuthController.cs:95`); `Carts/CartItems` and `Orders/OrderItems` **tables**; ratings — none |
| Endpoints needed | Missing: product-view events, cart add/remove, order history per user, "recommendations for me" endpoint |
| Extra DB needed | `UserEvents` table (F.4 item 5) **or** full wiring of existing cart/order tables; anonymous→authenticated user stitching strategy |
| Interaction data | **None can be captured today** (no interaction endpoints; no logging — verified). Only purchase events could exist if orders were populated manually → Requires verification |
| Data-quality limitations | One JWT valid 3 h, no refresh token → session identity coarse-grained; no role/segment data; phone/email restrictions shrink user base |
| **MVP** | Blocked in real-time; **Phase 4** material. Interim: "cold-start" personalization via user-selected category preference stored as a profile field (would need a new column/table + endpoint). |

### Use case E — Hardware Compatibility

| Question | Answer |
|---|---|
| Distinction | **Similarity ≠ compatibility.** Similar products (same category/specs) can be computed from content; **compatibility validation (socket fit, RAM generation, PSU wattage, case clearance) requires structured, correct, canonical attributes — which do not exist** in this schema (§F.3) |
| Reusable entities | None sufficient — only free-text `Description` (Requires verification whether it even contains specs) |
| Endpoints needed | Compatibility check endpoint (new); attributes must be curated first |
| Extra DB needed | **Yes:** compatibility fields with controlled vocabulary (F.4 item 6) + validation rules |
| Data-quality limitations | Wrong compatibility advice is a **business-critical error** (returns, angry customers) — do not ship before data curation |
| **MVP** | **Not feasible now.** Sequence: curate attributes → deterministic rule engine (can be Python, table-driven) → only then expose. Keep rule-based compatibility **separate** from ML similarity from day one. |

### G.0 Readiness summary

| Use case | Data exists? | API can feed it? | Verdict |
|---|---|---|---|
| A Similar products | Partially (category+price+text) | Yes (bulk GET) | **MVP-ready** (degraded quality) |
| B Complementary | Weakly (category pairing only) | Yes | MVP with curated rules; quality-limited |
| C FBT | Schema only; **no order data flow** | No | Blocked on checkout |
| D Personalization | **No interaction data** | No | Blocked on event/order capture |
| E Compatibility | **No** structured specs | No | Blocked on attribute curation |

**Sufficient today for the first recommendation engine:** product IDs/names/prices/descriptions/stock via `GET /api/Product`, category IDs (and category names **only if** the table has data — Requires verification), JWT-based user identity for logging future events.
**Must be implemented before integration:** (1) category seed + category endpoint; (2) product export that includes everything Python needs (or add paged/attributes endpoints); (3) the ASP.NET↔Python HTTP contract below; (4) exception handling + auth fixes from the audit (Critical findings S-1) so integration doesn't inherit an insecure write path.

---

## Deliverable G.1 — Recommended Integration Contract (ASP.NET Core ↔ Python)

*Contract proposal — no source code was created, per instructions.*

### Ownership

| Concern | Owner | Rationale |
|---|---|---|
| Product, category, user, order data (source of truth) | **ASP.NET Core + SQL Server** | existing system of record (`AppDbContext`) |
| Candidate generation (DB queries, availability filtering) | **ASP.NET Core** | only service with DB access |
| Recommendation scoring/ranking (similarity, co-occurrence, ML models) | **Python (FastAPI + pandas/NumPy/scikit-learn)** | stated objective |
| Final product details (price, name, images, stock) | **ASP.NET Core (re-hydration)** | prices/stock change faster than models; Python must never serve authoritative product data |
| Model training/offline evaluation | **Python** (reads a scheduled export or a read-only replica/export endpoint) | |

### Flow (batch-first)

```mermaid
sequenceDiagram
    participant C as Client
    participant API as ASP.NET Core API
    participant DB as SQL Server
    participant PY as Python FastAPI (internal)

    C->>API: GET /api/recommendations?productId=42 (or userId) [JWT]
    API->>DB: candidate pool query (category, price band, stock>0)
    API->>PY: POST /internal/score {seedProductId, candidateIds[], userId?, strategy, requestId}
    Note over PY: scoring only, no DB access,<br/>uses pre-built index/model
    PY-->>API: [{productId, score, reason?}] ordered
    API->>DB: hydrate by IDs (WHERE Id IN (...)) + availability check
    API->>API: drop StockQuantity<=0, validate IDs exist
    API-->>C: product DTOs + scores (+ fallback if PY timed out)
```

### Contract decisions

1. **Batch over one-request-per-product:** **Batch, always.** A page of 20 recommendations must be one scoring call with a candidate ID list (cap e.g. 500 IDs/request). Per-product calls multiply latency and create N+1 network chatter (justified by the existing N+1-free DB design — don't reintroduce it over HTTP).
2. **ID exchange:** opaque **integer product IDs** (`Products.Id`, `int`) in both directions, JSON arrays; Python treats them as strings/ints only — it never joins across services. Optional opaque `userId` string (`AspNetUsers.Id`) passed **only as an opaque correlation value**, never with password/hash data.
3. **Availability filtering:** Python may *pre-sort* by score, but **ASP.NET re-hydrates and filters** — any id failing DB lookup or having `StockQuantity <= 0` is removed, and the list back-filled from the next-best candidates or truncated. Python's score list is advisory.
4. **Final validation:** every returned ID is validated by a single `WHERE Id IN (@ids)` query (parameterized via EF); DTOs are built with the **existing `ProductDTO` shape** so recommendation responses match catalog responses.
5. **Authentication/authorization:**
   - Client → ASP.NET: existing **JWT Bearer** (user context; the JWT `nameid` claim identifies the user).
   - ASP.NET → Python: **service-to-service** — either (a) a static internal API key header (`X-Internal-Api-Key`) from configuration/user-secrets, or (b) a short-lived HMAC-signed request (JWT with a separate symmetric key). Recommended start: (a) with TLS.
   - Python's routes are prefixed `/internal/` and **bound to localhost/cluster network only** (not exposed through the public ingress); disable public Swagger for it.
   - Python must **not** receive the user's JWT (avoid token leakage); it gets only the opaque user id or nothing (anonymous mode).
6. **Timeouts/errors/outages:** ASP.NET calls Python with a **hard timeout (recommended: 500–1000 ms)** and a bounded retry (1 retry, idempotent POST). On timeout/error: **graceful fallback** — return a deterministic baseline (same-category, in-stock, price-ordered) so the client never sees a failure; log the event with `requestId`. Circuit breaker after N consecutive failures (policy detail: implementation choice).
7. **Caching:** yes, appropriate — (a) cache the scored result per `productId/strategy` in ASP.NET (memory cache, TTL ~5–15 min) since scores change slowly; (b) cache the product export feeding Python's index (Python side: refresh index on schedule, e.g. nightly/`on-change`); (c) never cache availability-filtered results longer than a few minutes.
8. **Request/response schemas (proposed):**
   - `POST /internal/score` request: `{ "requestId": "...", "strategy": "similar|related|personalized", "seedProductId": 42, "candidateProductIds": [7, 9, 15, ...], "userId": "optional-opaque", "limit": 10 }`
   - response: `{ "requestId": "...", "items": [ { "productId": 9, "score": 0.87, "reason": "same-category-spec-similarity" } ] }`
   - internal error: HTTP 5xx/4xx with `{ "requestId", "error" }` — ASP.NET treats any non-200/parse failure as fallback trigger.
   - All schemas to be frozen as **OpenAPI shared contract** consumed by both sides (contract tests, see Testing).

---

## Prioritized Roadmap (Deliverable K)

> **All estimates are estimates**, based on static reading of this codebase only; complexity is relative (S < M < L < XL). "Files/modules" refer to existing files unless marked *new*.

### Phase 1 — Understand and prepare existing data

| # | Task | Priority | Depends on | Complexity* | Files/modules | Acceptance criteria |
|---|---|---|---|---|---|---|
| 1.1 | **Confirm category table state** in the real DB (how many categories, do they map to hardware families?) | P0 | — | S | DB inspection (read-only), `Category.cs` | Documented list of live `Categories` rows; gap list vs 8 hardware families |
| 1.2 | Inspect real API responses (run locally, hit all 7 endpoints via Swagger/`.http`) | P0 | — | S | `Program.cs`, controllers | Captured real JSON for GET/POST/PUT/DELETE + auth; confirms casing/shape assumptions marked "derived" in this audit |
| 1.3 | Inventory missing hardware specs in `Description` prose (if any) | P1 | 1.1, 1.2 | M | data sampling | % of products with parseable spec text; decision on attribute table |
| 1.4 | Create a **sanitized sample dataset** (categories + 100–1000 products with synthetic attributes; no real user data) | P1 | 1.1 | M | *new* seed script / SQL (not part of this audit) | Reproducible seed; all rows have `CategoryId`, price, stock |
| 1.5 | Data-quality checks: duplicates by `Name+CategoryId` (no unique index), price ≤ 0, stock < 0, orphan FKs | P1 | 1.4 | M | read-only SQL / Python | Quality report with row counts per issue |
| 1.6 | Fix Critical security gaps before exposing anything (authorize PUT/DELETE, category endpoint, exception handler) | **P0** | — | M | `ProductController.cs`, `Program.cs`, `AuthController.cs` | Anonymous PUT/DELETE → 401; no unhandled 500s on FK errors |

### Phase 2 — Build the first recommendation engine (Python, standalone)

| # | Task | Priority | Depends on | Complexity* | Modules | Acceptance criteria |
|---|---|---|---|---|---|---|
| 2.1 | Export pipeline: scheduled `GET /api/Product` dump (or read-only SQL export) → JSON/CSV for Python | P1 | 1.2, 1.4 | M | *new* exporter | Fresh export ≤ 24 h old; schema documented |
| 2.2 | **Content-based baseline:** TF-IDF on `Name+Description`, category filter, price proximity, stock filter | P1 | 2.1 | M | *new* Python module | Returns top-N for every product; deterministic |
| 2.3 | Keep **compatibility rules separate** (rule tables, not ML) — even if rules are stubs initially | P1 | 2.1 | S | *new* rules module | Rule engine has no dependency on the similarity model |
| 2.4 | Offline ranking evaluation (hold-out, precision@k / coverage / diversity; simple manual relevance judgments) | P2 | 2.2 | M | *new* eval notebook | Baseline metrics recorded; regression threshold defined |
| 2.5 | Simple FastAPI `/internal/score` wrapping the baseline | P1 | 2.2 | S | *new* service | P95 latency measured < 500 ms on sample data |

### Phase 3 — Integrate with ASP.NET Core

| # | Task | Priority | Depends on | Complexity* | Files/modules | Acceptance criteria |
|---|---|---|---|---|---|---|
| 3.1 | Freeze endpoint contracts (request/response schemas above) + shared OpenAPI file | P1 | 2.5, 3.2 ordering parallel | S | *new* contract doc | Both sides validate against same schema |
| 3.2 | **Category seed + `GET /api/Category`** (prerequisite for useful responses) | P0 | 1.1 | S–M | `Category.cs` context, *new* controller/service | Categories queryable; products resolvable to names |
| 3.3 | ASP.NET `IHttpClientFactory` client for Python (named client, base URL from config, API key header) | P1 | 3.1 | M | *new* service in `Shopify.Api` or `Shopify.Application`, `Program.cs` registration | Client injectable; config-driven URL/key (user-secrets) |
| 3.4 | New endpoint `GET /api/recommendations/...` with timeout, single retry, **fallback baseline**, structured logging | P1 | 3.3, 2.2 | M | *new* controller + service | Python down → 200 with fallback items; timeout ≤ 1 s; events logged |
| 3.5 | Availability re-hydration & ID validation (`WHERE Id IN`, `StockQuantity > 0`) + back-fill | P1 | 3.4 | M | repository method in `ProductReposatory.cs` / *new* | Unknown/out-of-stock IDs never appear; back-fill documented |
| 3.6 | Cache scored results (TTL 5–15 min) + product export cache | P2 | 3.4 | M | `Program.cs` + service | Repeat requests served from cache; TTL verified |
| 3.7 | Contract + integration tests (WebApplicationFactory with a stubbed Python handler: success/timeout/500/garbage JSON) | P1 | 3.4 | M | *new* test project | All four scenarios asserted; no live Python needed in CI |
| 3.8 | Secure the internal surface (bind Python to internal network, API key, no public Swagger) | P0 | 3.3 | S | deployment config *new* | Unauthenticated internal call rejected; not reachable from ingress |

### Phase 4 — Personalization

| # | Task | Priority | Depends on | Complexity* | Modules | Acceptance criteria |
|---|---|---|---|---|---|---|
| 4.1 | Implement order capture (wire existing `Orders`/`OrderItems` tables: create-order endpoint, status flow, total computation) | P2 | 1.6 | L | *new* controller/service; `Order.cs`, `OrderItem.cs` | A logged-in user can place an order; rows appear in `OrderItems` |
| 4.2 | Interaction events: `UserEvents` table + fire-and-forget `POST /api/events` (view, add-to-cart) | P2 | 1.6 | M | *new* table + endpoint | Events stored with user (or anonymous id) + timestamp |
| 4.3 | Switch FKs `OrderItems/CartItems→Products` from Cascade to Restrict to protect training data | P2 | 1.6 | M | `AppDbContext.cs`, *new* migration | Product delete no longer removes order lines |
| 4.4 | Offline evaluation datasets from real events; periodic model retraining pipeline | P3 | 4.1, 4.2, 2.4 | L | Python pipeline | Reproducible dataset build; metrics tracked over time |
| 4.5 | Advanced approaches (item-item CF, matrix factorization, two-tower) **only when event volume justifies** | P3 | 4.4 | L | Python | Documented decision gate (e.g., ≥10k events/month) before investment |

---

### Single best next step for the developer

**Run the API locally, populate/verify the `Categories` table, and add a `GET /api/Category` endpoint** — because every recommendation use case (including the Phase-2 baseline) depends on resolving `categoryId` to hardware families, and today the API cannot list or create categories at all. Immediately before exposing any write route externally, add `[Authorize]` to product `PUT`/`DELETE` (5-minute fix, Critical finding S-1).

---
*End of `RECOMMENDATION_INTEGRATION_PLAN.md`.*
