The response mapping defect was in the .NET HTTP client. Python already emits the
real product identifiers, stock quantities, scores, and DR/PA compatibility
metadata. The client previously enabled only `PropertyNameCaseInsensitive`, which
matches `name` to `Name` but cannot match `product_id` to `ProductId`. Unmatched
properties retained CLR defaults, producing successful responses containing zero
identifiers/scores and null metadata.

This audit and fix were validated on 2026-11-02. The captured examples below use an
isolated synthetic catalog with source ID 43 and candidate IDs 44/45. They are actual
FastAPI responses and actual .NET deserialization results, not a claim about those
IDs in the live 50-product inventory.

The response follows this source path:

1. [Python response schemas](recommendation-service/app/models/schemas.py), lines
   63-89, define snake_case fields without a serialization alias generator. IDs,
   name, price, stock, score, reason, and the recommendation list are required.
   Compatibility metadata and track are nullable.
2. [Recommendation generation](recommendation-service/app/services/content_recommender.py)
   constructs DR items at lines 230-239 and PA items at lines 368-377. IDs and stock
   come directly from validated catalog records; the existing rounded scores,
   compatibility decisions, reasons, warnings, and evidence are supplied here.
   Legacy items at lines 451-460 intentionally have no compatibility metadata.
3. [The FastAPI endpoint](recommendation-service/app/api/routes.py), lines 79-81 and
   131-134, serializes `RecommendationResponse` with
   `response_model_exclude_none=True`. It preserves the snake_case field names and
   omits nullable model fields whose values are None. Null values inside evidence
   dictionaries remain null; this is covered by the captured fixture.
4. [The .NET HTTP client](Shopify.Infrastructure/Services/RecommendationService.cs)
   posts the existing snake_case request to `/recommendations/similar` and reads
   that JSON directly into `RecommendationResponseDTO`. Its serializer now uses
   `PropertyNamingPolicy = JsonNamingPolicy.SnakeCaseLower` locally. No global
   ASP.NET JSON policy or request contract changed.
5. [The response DTO](Shopify.Application/DTO/Recommendation/RecommendationResponseDTO.cs)
   and [item DTO](Shopify.Application/DTO/Recommendation/RecommendationItemDTO.cs)
   use `[JsonRequired]` for required fields. The client validates positive IDs,
   the outer ID against the request, DR/PA track agreement, required non-null
   values, nonnegative price/stock, and finite scores in [0, 1]. Missing numeric
   fields cannot silently become zero. Explicit valid stock/score/price zeros are
   preserved.
6. [The controller](Shopify.Api/Controllers/RecommendationsController.cs) returns
   these DTOs without another product mapping. Its normal ASP.NET serialization
   still emits camelCase. All three existing endpoints translate a
   `RecommendationResponseException` into HTTP 502 ProblemDetails with title
   `Invalid recommendation engine response` and details identifying the bad field.
   JSON contract errors bypass the previous generic empty-list fallback.

Every requested field was checked against raw Python JSON:

| Python JSON | .NET property / public JSON | Verified handling |
| --- | --- | --- |
| outer `product_id` | `ProductId` / `productId` | Required positive Int32; must equal requested ID. |
| `track` | `Track` / `track` | DR and PA retain canonical names. Aliases/case/whitespace use Python's existing normalization. Missing, null, or wrong track is rejected for an explicit DR/PA request. |
| item `product_id` | `ProductId` / `productId` | Required positive Int32; missing/null/zero/negative/overflow IDs fail. |
| `name` | `Name` / `name` | Required string, preserved; null fails. |
| `price` | `Price` / `price` | Required JSON number to decimal; fractional amounts and explicit zero preserved. |
| `stock_quantity` | `StockQuantity` / `stockQuantity` | Required nonnegative Int32; real stock 9 and 0 preserved; fractional/null stock fails. |
| `similarity_score` | `SimilarityScore` / `similarityScore` | Required finite double in [0, 1]; values such as 0.5998 and explicit zero preserved. |
| `reason` | `Reason` / `reason` | Required string, preserved; null fails. |
| `compatibility_status` | `CompatibilityStatus` / `compatibilityStatus` | Optional nullable string; DR conditional status and PA ALTERNATIVE preserved. |
| `warnings` | `Warnings` / `warnings` | Nonempty and empty arrays preserved. Explicit null remains null; omission retains the existing empty-list default. |
| `evidence_features` | `EvidenceFeatures` / `evidenceFeatures` | Optional nullable dictionary; numeric/string/null values and original dictionary keys preserved. |

The scoped property policy does not rename evidence dictionary keys: for example,
`evidenceFeatures.category_id` remains `category_id`. Unknown JSON properties retain
the serializer's existing ignore behavior. Required numeric fields use strict JSON
numeric conversion; missing fields, nulls, fractional integers, and overflows are
errors rather than default values or truncation.

No Python response fields needed to be added. DR and PA already populate all of
them. For legacy/no recognized track, Python intentionally omits nullable track,
status, warnings, and evidence. The public DTO keeps its existing omitted-track
default of an empty string and omitted-warnings default of an empty array;
compatibility status and evidence stay null. Explicit null metadata is accepted.
Nullable annotations for Track and Warnings now reflect this upstream contract.

The raw DR JSON below is the first-item projection of the actual FastAPI response.
The complete two-item responses are checked in as
[DR](Shopify.Recommendation.Tests/Fixtures/python-direct-replacement.json) and
[PA](Shopify.Recommendation.Tests/Fixtures/python-purchase-alternative.json)
fixtures. They were generated by calling the existing endpoint through TestClient
using `make_response_catalog()` in the new Python contract tests.

```json
{
  "product_id": 43,
  "track": "direct_replacement",
  "recommendations": [{
    "product_id": 44,
    "name": "AMD Ryzen 7 5800X processor",
    "price": 7500.25,
    "stock_quantity": 9,
    "similarity_score": 0.5998,
    "reason": "Conditional replacement: same socket, check BIOS and thermal headroom.",
    "compatibility_status": "CONDITIONAL_COMPATIBLE",
    "warnings": ["Core/TDP delta (6C -> 8C); verify BIOS and cooling."],
    "evidence_features": {
      "category_id": 1, "product_id": 44,
      "name": "AMD Ryzen 7 5800X processor", "price": 7500.25,
      "socket": "AM4", "arch": "Zen 3", "cores": 8
    }
  }]
}
```

Replaying that response with the original unannotated DTOs and original
case-insensitive serializer reproduced the reported defect. Before, first item:

```json
{
  "productId": 0,
  "track": "direct_replacement",
  "recommendations": [{
    "productId": 0,
    "name": "AMD Ryzen 7 5800X processor",
    "price": 7500.25,
    "stockQuantity": 0,
    "similarityScore": 0,
    "reason": "Conditional replacement: same socket, check BIOS and thermal headroom.",
    "compatibilityStatus": null,
    "warnings": ["Core/TDP delta (6C -> 8C); verify BIOS and cooling."],
    "evidenceFeatures": null
  }]
}
```

After, using the production `RecommendationService` and public Web serializer:

```json
{
  "productId": 43,
  "track": "direct_replacement",
  "recommendations": [{
    "productId": 44,
    "name": "AMD Ryzen 7 5800X processor",
    "price": 7500.25,
    "stockQuantity": 9,
    "similarityScore": 0.5998,
    "reason": "Conditional replacement: same socket, check BIOS and thermal headroom.",
    "compatibilityStatus": "CONDITIONAL_COMPATIBLE",
    "warnings": ["Core/TDP delta (6C -> 8C); verify BIOS and cooling."],
    "evidenceFeatures": {
      "category_id": 1, "product_id": 44,
      "name": "AMD Ryzen 7 5800X processor", "price": 7500.25,
      "socket": "AM4", "arch": "Zen 3", "cores": 8
    }
  }]
}
```

The PA replay similarly changes outer/item IDs 0/0 to 43/44, stock 0 to 9, score 0
to 0.7884, and null status to ALTERNATIVE, with evidence preserved. The second item
retains real ID 45, real stock 0, and `cores: null` in both tracks. Reasons and
warnings were already mapped correctly because their names have no underscores.

Files changed or added, relative to `Shopify-Backend-API`:

- `Shopify.Infrastructure/Services/RecommendationService.cs`: scoped snake_case
  mapping and upstream response validation.
- `Shopify.Application/DTO/Recommendation/RecommendationResponseDTO.cs`: required
  ID/list fields and nullable track annotation.
- `Shopify.Application/DTO/Recommendation/RecommendationItemDTO.cs`: required core
  fields and nullable warnings annotation.
- `Shopify.Application/Services/RecommendationResponseException.cs`: explicit
  upstream contract exception.
- `Shopify.Api/Controllers/RecommendationsController.cs`: shared 502 handling and
  Swagger response declarations for all three endpoints.
- `Shopify.Recommendation.Tests/Shopify.Recommendation.Tests.csproj`: xUnit and
  ASP.NET TestServer test project.
- `Shopify.Recommendation.Tests/RecommendationMappingTests.cs`: 41 cases covering
  mapping, controller output/request contracts, metadata/nulls, zeros and errors.
- `Shopify.Recommendation.Tests/Fixtures/python-direct-replacement.json` and
  `python-purchase-alternative.json`: captured FastAPI response fixtures.
- `Shopify.sln`: register the test project.
- `recommendation-service/tests/test_response_contract.py`: 9 HTTP/schema cases.
- `RECOMMENDATION_RESPONSE_MAPPING_AUDIT.md`: this report.

Validation results:

| Command | Actual result |
| --- | --- |
| `dotnet build Shopify.Api/Shopify.Api.csproj --nologo` | Succeeded; 0 errors, 6 existing nullability warnings in unrelated entities/repository. |
| `dotnet test Shopify.Recommendation.Tests/Shopify.Recommendation.Tests.csproj --no-restore --verbosity minimal` | 41 passed, 0 failed, 0 skipped. |
| `python -m pytest tests/test_response_contract.py tests/test_health.py tests/test_dual_intent_recommender.py tests/test_recommender.py tests/test_product_loader.py` | 66 passed, including the 9 new tests. |
| `python -m ruff check tests/test_response_contract.py` | All checks passed. |
| `python -m pytest` | 220 passed, 2 failed in existing historical dataset hash assertions. |

.NET commands run from `Shopify-Backend-API`; Python commands run from
`recommendation-service`. Missing Python test tools were installed into a temporary
directory, without changing project requirements or global packages. This run used
`$env:PYTHONPATH='C:/Users/moham/AppData/Local/Temp/gearix-python-audit-deps'`
for pytest-asyncio/Ruff.

The two full-suite failures also reproduce when running only
`tests/test_annotation_packages.py::TestMasterDataImmutability::test_catalog_snapshot_hash_unchanged`
and
`tests/test_annotation_packages.py::TestMasterDataImmutability::test_master_pairs_hash_unchanged`,
without collecting the new tests. Their current bytes do not match the existing
asserted hashes:

| Historical file | Actual SHA-256 | Expected SHA-256 |
| --- | --- | --- |
| `evaluation/datasets/catalog_snapshot_v1.json` | `47ceca54cd1f51f0748bfd28aa2417e4890c0f0af6597c254bde1bbf1ced2adb` | `8bbb9ebc728cb36fa212f91cf5886ccf3d3f4d257d135e27c81403e533b9ac2c` |
| `evaluation/datasets/annotation_pairs_v1.json` | `7f2925c9c5ff939d2da8176f848a9184f246519808198d49c167bf415d8c4c47` | `dbe0f8e50dee182e6ac374a5b91efc899359fde746b474cfd81294c4afea5a31` |

Those datasets, reviewer annotations, and hash expectations were left untouched.
No recommendation algorithm, ranking, or compatibility rule was changed.

Validation used real FastAPI serialization, the real .NET HTTP consumer, and real
controllers in ASP.NET TestServer. It did not exercise the live 50-product SQL
backend during this run. Python non-success/network failures retain the existing
empty-list fallback; malformed successful JSON now returns 502. Deploy or restart
the ASP.NET API with the rebuilt code to apply the mapping fix to a running service.
