# Gearix API Contract Reference for Flutter

**Contract source:** Current ASP.NET Core controllers and DTOs. Product and recommendation examples also use successful responses captured in the backend stabilization report. Login and registration contracts are source-inspected only; no account was created and authentication POSTs were not sent.

## Connection

Flutter calls the ASP.NET Core origin only. Current project launch profiles expose HTTPS at port 7079 and HTTP at 5221; HTTP redirects to HTTPS. Set the origin per target/environment. Do not put Python service host/port or any backend credentials in Flutter. Flutter Web also needs an approved ASP.NET CORS configuration, which is absent in current Program.cs.

## Products

### List products

    GET /api/Product

Returns 200 and a JSON array. There is no pagination, search, sort, category filter or include-images query parameter.

    [
      {
        "id": 1,
        "name": "AMD Ryzen 5 5600",
        "price": 4500.0,
        "description": "AMD Ryzen 5 5600 desktop processor, 6 cores, 12 threads, Zen 3 architecture, AM4 socket, suitable for gaming and everyday computing.",
        "stockQuantity": 10,
        "categoryId": 1
      }
    ]

The stabilization run returned 50 product records. The response shape is sourced from ProductDTO; values above are an observed item. DTO fields:

| JSON field | Type | Nullability / meaning |
|---|---|---|
| id | integer | Product identity; backend route/recommendation ID |
| name | string | Required product name |
| price | number | C# decimal serialized as a JSON number |
| description | string or null | Optional description |
| stockQuantity | integer | Nonnegative stock count |
| categoryId | integer | Numeric category foreign key; category name is not included |

No image URL, brand, originalPrice, discount, rating, reviewCount, featured, specifications or search tags are returned.

### Product details

    GET /api/Product/{id}

For a positive integer id, returns 200 with the same ProductDTO shape as the list. No richer details contract exists. A missing database product returns 404 with plain text `Product not found.` Invalid/non-positive IDs may fail route matching or the validation filter; exact response for every malformed route form is NOT VERIFIED.

## Recommendations

### Direct Replacement

    GET /api/Recommendations/replacements/{productId}?topK=5&excludeOutOfStock=false

### Purchase Alternative

    GET /api/Recommendations/alternatives/{productId}?topK=5&excludeOutOfStock=false

Parameters for both:

| Parameter | Type | Default | Constraint |
|---|---|---:|---|
| productId | integer path value | required | Positive integer route constraint |
| topK | integer query | 5 | 1 through 50 |
| excludeOutOfStock | boolean query | false | When true, exclude zero-stock items |

Response fields:

| Field | Type | Notes |
|---|---|---|
| productId | integer | Source product ID |
| track | string | `direct_replacement` or `purchase_alternative` |
| recommendations | array | May be empty |
| recommendations[].productId | integer | Candidate product ID |
| recommendations[].name | string | Candidate name |
| recommendations[].price | number | Candidate price |
| recommendations[].stockQuantity | integer | Candidate stock |
| recommendations[].similarityScore | number | Finite 0–1 model score |
| recommendations[].reason | string | Human-readable result explanation |
| recommendations[].compatibilityStatus | string or null | Direct compatibility/alternative label |
| recommendations[].warnings | array of strings or null | Compatibility cautions |
| recommendations[].evidenceFeatures | object or null | Extracted hardware evidence; nested values are dynamic |

Observed Direct Replacement response example:

    {
      "productId": 1,
      "track": "direct_replacement",
      "recommendations": [
        {
          "productId": 2,
          "name": "AMD Ryzen 5 5600X",
          "price": 5200.0,
          "stockQuantity": 8,
          "similarityScore": 0.6869,
          "reason": "Drop-in replacement: matching socket and architecture.",
          "compatibilityStatus": "CONFIRMED_COMPATIBLE",
          "warnings": [],
          "evidenceFeatures": {
            "category_id": 1,
            "product_id": 2,
            "name": "AMD Ryzen 5 5600X",
            "price": 5200.0,
            "socket": "AM4",
            "arch": "Zen 3",
            "cores": 6
          }
        }
      ]
    }

Observed Purchase Alternative response example:

    {
      "productId": 1,
      "track": "purchase_alternative",
      "recommendations": [
        {
          "productId": 2,
          "name": "AMD Ryzen 5 5600X",
          "price": 5200.0,
          "stockQuantity": 8,
          "similarityScore": 0.808,
          "reason": "Alternative AM4 processor with 6 cores.",
          "compatibilityStatus": "ALTERNATIVE",
          "warnings": [],
          "evidenceFeatures": {
            "category_id": 1,
            "product_id": 2,
            "name": "AMD Ryzen 5 5600X",
            "price": 5200.0,
            "socket": "AM4",
            "arch": "Zen 3",
            "cores": 6
          }
        }
      ]
    }

### Recommendation errors and caveats

- Invalid topK: 400 plain text `topK must be between 1 and 50.` (observed for both GET routes with topK=51).
- Product not present in Python's loaded model: Python returns 404, but current ASP.NET RecommendationService maps any Python non-2xx response to an empty response object; Flutter may see 200 with `recommendations: []`. This masking is present in source and is not a reliable error signal.
- Python unreachable: current ASP.NET code also returns the requested product ID/track with an empty array. Flutter cannot distinguish that from a valid no-results response.
- Invalid/malformed Python JSON or response contract: backend source maps RecommendationResponseException to 502 ProblemDetails with title `Invalid recommendation engine response` and a detail string. This failure path was not runtime-induced.
- Controller documents 400/502; a stable 404 contract for recommendation GET is not guaranteed because upstream status is swallowed.

## Authentication

### Login

    POST /api/Auth/Login
    Content-Type: application/json

    {
      "email": "user@gmail.com",
      "password": "<user password>"
    }

The LoginDTO requires an email matching Gmail or Yahoo domains plus a password. On success source returns 200:

    {
      "token": "<JWT>",
      "expiration": "<UTC date-time>"
    }

JWT is signed HMAC-SHA256 and expires three hours after issuance. Invalid credentials return 401:

    { "message": "Invalid email or password." }

Invalid model returns 400. If the effective JWT secret is absent, Login returns 500 with message `JWT secret key is not configured.` Runtime login status is NOT VERIFIED in the integration analysis.

### Registration

    POST /api/Auth/Register
    Content-Type: application/json

    {
      "firstName": "First",
      "lastName": "Last",
      "email": "user@gmail.com",
      "password": "<user password>",
      "confirmPassword": "<same user password>",
      "phoneNumber": "01012345678"
    }

RegisterDTO requires firstName, lastName, Gmail/Yahoo email, password and confirmPassword equality. Its phone regex allows Egyptian prefixes 010/011/012/015 plus eight digits; the property has a regex but no Required annotation. Successful registration returns 201 Created with an empty body. Invalid model or Identity creation returns 400 ModelState errors. Runtime registration status is NOT VERIFIED; do not probe by creating an account.

### Auth capabilities not present

No refresh-token route, logout/revocation endpoint, profile endpoint, password-reset, email verification or account recovery API exists. `Program.cs` configures JWT Bearer validation, but only Product POST is marked `[Authorize]` among the inspected controller actions; recommendation and product GETs are anonymous.

## Other API Availability

- Search/filter/category/pagination: no endpoints or query contracts implemented; filter the returned product list client-side only after the category mapping is agreed.
- Cart, checkout, payment, order list/detail, address, favorites, review: no corresponding ASP.NET controller endpoints found.
- Category: Product DTO exposes categoryId only; no category name endpoint found.
- Recommendation engine internal API: do not call it from Flutter. ASP.NET owns that integration.

