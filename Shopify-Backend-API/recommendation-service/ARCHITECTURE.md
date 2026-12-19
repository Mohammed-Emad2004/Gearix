# Gearix Similar Products — System Architecture (Policy V2.1)

## 1. System Overview

The Gearix Recommendation System is designed around **Policy V2.1 (Policy C: Dual Intent)**, providing two distinct recommendation tracks:
1. **Track A — Direct Replacement (DR):** In-place component substitution within the user's existing system context without requiring platform migration. Applies strict hardware compatibility hard gates (socket, memory generation, protocol, wattage adequacy).
2. **Track B — Purchase Alternative (PA):** Role-based product alternative for buyers considering products in the same functional hardware role. Platform changes are permitted.

```mermaid
graph TD
    Client["Client / Frontend / Swagger UI"] --> NetApi["ASP.NET Core API (:5221 / :7079)"]
    NetApi --> ProductRepo["Product Repository & SQL Server DB"]
    NetApi --> RecClient["IRecommendationService / Typed HttpClient"]
    RecClient --> FastApi["Python FastAPI Recommendation Microservice (:8000)"]
    
    subgraph "Python Recommendation Engine"
        FastApi --> RouteHandler["POST /recommendations/similar"]
        RouteHandler --> ModelMgr["ModelManager & Lock Guard"]
        ModelMgr --> DualRec["ContentRecommender (Dual-Intent)"]
        DualRec --> DR["Track A: Direct Replacement Engine\n(Hardware Rules & Hard Filters)"]
        DualRec --> PA["Track B: Purchase Alternative Engine\n(Role & Tier Matching)"]
        DualRec --> FeatBuilder["FeatureBuilder (Structured Specs + TF-IDF)"]
    end
```

---

## 2. Component Architecture

### 2.1 ASP.NET Core Backend (`Shopify.Api`)
- **Controllers:**
  - `ProductController`: Standard product CRUD APIs (source of truth).
  - `RecommendationsController`: Exposes `/api/recommendations/replacements/{id}`, `/api/recommendations/alternatives/{id}`, and `/api/recommendations/similar`.
- **Application Layer (`Shopify.Application`):**
  - Defines `IRecommendationService` and DTOs (`RecommendationRequestDTO`, `RecommendationResponseDTO`, `RecommendationItemDTO`).
- **Infrastructure Layer (`Shopify.Infrastructure`):**
  - Implements `RecommendationService` using typed `HttpClient` with configured timeout, snake_case response-contract validation, and explicit typed error mapping (`404`/`502`/`503`/`504` ProblemDetails) when the Python engine is unreachable or returns invalid data.

### 2.2 Python Recommendation Microservice (`recommendation-service`)
- **FastAPI Core (`app.main` / `app.api.routes`):**
  - `/health`: Liveness and readiness probe reporting product count and model status.
  - `/recommendations/similar`: Serves both DR and PA tracks with deterministic ordering, compatibility status, warnings, and evidence features.
  - `/recommendations/refresh`: Atomically reloads the catalog from the ASP.NET Core API.
- **Dual-Intent Engine (`app.services.content_recommender`):**
  - Evaluates hard compatibility gates per category.
  - Enforces necessary-but-not-sufficient compatibility doctrine.
  - Detects uncertainty (e.g. unstated form factors, cooler mounting clearance) and tags items with `UNKNOWN_COMPATIBILITY`.

---

## 3. Data & Evaluation Isolation Contract

```
Layer 1: Original Annotations (Reviewer A & Reviewer B AI Draft) [IMMUTABLE]
   ↓
Layer 2: AI-Assisted Adjudication Proposals [SEPARATE ARTIFACT]
   ↓
Layer 3: Human Adjudication Panel Sign-Off [AWAITING APPROVAL]
   ↓
Layer 4: Approved Ground Truth Test Set [FUTURE BENCHMARK]
```
- Original reviewer forms are **never mutated**.
- Unresolved Grade -1 cases are quarantined in `DEFERRED_QUARANTINE.csv`.
- Official Kappa reliability metrics are withheld until Phase 2 OEM clarification completes.

