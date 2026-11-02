# API ENDPOINT CATALOG AND REQUEST/RESPONSE CONTRACTS — Shopify Backend API

**Basis:** Full inspection of both controllers (`Shopify.Api/Controllers/AuthController.cs`, `ProductController.cs`), the action filter, `Program.cs` middleware, DTO classes, and Swagger configuration. There are **no minimal APIs, no endpoint groups, and no additional route registrations** (verified: `Program.cs:136` maps only controllers; repository contains exactly 2 controllers).

**Conventions in this document:**
- "Framework-generated" = behavior produced by `[ApiController]`/routing/auth middleware, not explicitly written in the action — labeled, not claimed as observed.
- Status codes below distinguish **explicitly returned** (in code) from **framework-generated**.
- Line numbers are repository-relative.

---

## 8. Complete API Endpoint Catalog (Deliverable D)

### 8.1 Coverage summary

| Module | Endpoints | Status |
|---|---|---|
| Authentication (Auth) | 2 (`Register`, `Login`) | Implemented |
| Products (Product) | 5 (list, get, create, update, delete) | Implemented (see authorization gaps) |
| Categories | **0** | **Not implemented** (entity exists, no endpoint) |
| Brands | **0** | Not implemented (entity does not exist) |
| Inventory (standalone) | **0** — stock is only mutated inside product create upsert | Partially covered |
| Carts | **0** | **Not implemented** (tables exist, no endpoint) |
| Orders | **0** | **Not implemented** (tables exist, no endpoint) |
| Payments | **0** | Not implemented |
| Reviews | **0** | Not implemented |
| Users (profile/admin) | **0** beyond register/login | Not implemented |
| Administration | **0** | Not implemented |
| **Total** | **7 endpoints** | |

### 8.2 Complete endpoint inventory

#### Module: Authentication

| Field | Endpoint A-1 | Endpoint A-2 |
|---|---|---|
| HTTP Method | POST | POST |
| Full Route | `api/Auth/Register` | `api/Auth/Login` |
| Controller / Handler | `AuthController.Register` — `AuthController.cs:28-55` | `AuthController.Login` — `AuthController.cs:58-148` |
| Purpose | Create user account (Identity `UserManager.CreateAsync` with password) | Verify credentials and issue JWT |
| Authentication | Anonymous (no `[Authorize]`; no global auth filter) | Anonymous |
| Authorization | None | None |
| Route Parameters | none | none |
| Query Parameters | none | none |
| Request DTO | `RegisterDTO` (`RegisterDTO.cs:10-36`): `FirstName`*, `LastName`*, `Email`*, `Password`*, `ConfirmPassword`*, `PhoneNumber` (optional) | `LoginDTO` (`LoginDTO.cs:10-21`): `Email`*, `Password`* |
| Validation | `[Required]` on all except `PhoneNumber`; `[EmailAddress]` + regex `^[A-Za-z0-9._%+-]+@(gmail\.com\|yahoo\.com)$` on Email (`RegisterDTO.cs:17-20`); `[Compare(nameof(Password))]` on ConfirmPassword (`:26`); phone regex `^(010\|011\|012\|015)\d{8}$` (`:29-30`); plus Identity password policy (framework defaults — not configured in code) | `[Required]`, `[EmailAddress]`, same gmail/yahoo regex (`LoginDTO.cs:12-16`); manual `ModelState.IsValid` check (`AuthController.cs:31`) |
| Response DTO (success) | **Empty body**, `201 Created` (`AuthController.cs:45`) — no `Location` header, no response object | Anonymous object `{ "token": string, "expiration": datetime }` — properties `Token`, `Expiration` (`AuthController.cs:143-147`) |
| Status Codes (explicit) | `201` success; `400 BadRequest(ModelState)` on validation/Identity errors (`:54`) | `200` success (`:143`); `400` invalid model (`:64`); `401` unknown email or bad password with body `{ "message": "Invalid email or password." }` (`:72-75, 86-89`); `500` if JWT secret missing (`:111-114`) |
| Status Codes (framework-generated) | 400 ValidationProblemDetails if `[ApiController]` auto-validation trips first | same |
| Database Effects | INSERT into `AspNetUsers` (+ Identity tables on failure paths) | READ `AspNetUsers` (by email); failed logins do **not** update `AccessFailedCount` (uses `CheckPasswordAsync`, `AuthController.cs:79`) |
| Pagination | n/a | n/a |
| Error Handling | Identity errors merged into `ModelState` and returned as `ValidationProblemDetails` (`:48-51`) | Explicit branches only |
| Evidence | `AuthController.cs:28-55` | `AuthController.cs:58-148` |

#### Module: Products

| Field | P-1 | P-2 | P-3 | P-4 | P-5 |
|---|---|---|---|---|---|
| HTTP Method | GET | GET | POST | PUT | DELETE |
| Full Route | `api/Product` | `api/Product/{id:int:min(1)}` | `api/Product` | `api/Product/{id:int}` | `api/Product/{id:int}` |
| Controller / Handler | `ProductController.GetProducts` `:22-30` | `ProductController.GetProduct` `:31-41` | `ProductController.AddProduct` `:43-57` | `ProductController.Edit` `:59-70` | `ProductController.Delete` `:72-87` |
| Purpose | List all products | Get one product | Create **or merge** product (upsert by `Name+CategoryId`, merges stock, overwrites price — `productService.cs:20-34` → `ProductReposatory.cs:37-56`) | Update product fields | Hard-delete product |
| Authentication | Anonymous | Anonymous | **Required** (`[Authorize]` `:44`) — any valid JWT; no role required | **Anonymous — no `[Authorize]`** ⚠ | **Anonymous — no `[Authorize]`** ⚠ |
| Authorization | None | None | Authenticated only (no roles/policies exist anywhere) | None | None |
| Route Parameters | none | `id` : int, constraint `min(1)` | none | `id` : int (`:59`) | `id` : int (`:72`) |
| Query Parameters | **none** (no paging/filter/sort/search) | none | none | none | none |
| Request DTO | none | none | `CreateProductDTO`: `Name`*, `Price`*, `Description`?, `StockQuantity`*, `CategoryId`* | `UpdateProductDTO`: `Name`, `Price`, `Description`, `StockQuantity`, `CategoryId` — **no validation attributes at all** (`UpdateProductDTO.cs:9-21`) | none |
| Validation | n/a | Route constraint `int:min(1)` (framework) + `ProductIdValidation` filter `:32` (`ProductIdValidation.cs:9-23`): rejects missing/non-int/≤0 → 400 `"Product ID must be a positive integer."`. *Note: filter key `"Id"` matches action param `id` because `ActionArguments` is case-insensitive (ASP.NET Core behavior — verified against framework docs).* Redundant with route constraint | DataAnnotations on DTO (`CreateProductDTO.cs:12-26`): Name 2–100 chars, Price 0.01–999999999, Description ≤2000, Stock ≥0, CategoryId ≥1. **Category existence NOT validated** → FK violation → unhandled 500 | **None** (no annotations; `[ApiController]` only enforces non-missing body) | none |
| Response DTO (success) | `200 OK` with `List<ProductDTO>` (`Id, Name, Price, Description, StockQuantity, CategoryId`) | `200 OK` with `ProductDTO` (`:39`) | `200 OK` with **bare string** `"Product added or updated successfully."` (`:51`) — not 201 | `200 OK` with bare string `"Product updated successfully."` (`:67`) | `200 OK` with anonymous object `{ "message": "...", "deletedProduct": ProductDTO }` (`:81-85`) |
| Status Codes (explicit) | 200 (`:27`) | 200 (`:39`); 404 bare string `"Product not found."` (`:37`); 400 from filter | 200 (`:51`); 400 bare string `"The product operation could not be completed."` (`:54`) | 200 (`:67`); 404 interpolated string `$"Product with ID {id} was not found."` (`:69`) | 200 (`:81`); 404 `"The product was not found."` (`:79`) |
| Status Codes (framework-generated) | 405/404 via routing; 400 on malformed body (P-3/P-4) | 404 if `id<1` fails route constraint; 401/403 on P-3 with/without token | 401 unauthenticated (no token), 403 never (no policies) | 401/403 never (no `[Authorize]`) | same |
| Database Effects | READ `Products` (full table, tracked) | READ `Products` | INSERT `Products` **or** UPDATE existing row (`StockQuantity +=`, `Price =`) | UPDATE `Products` (all 5 columns via `SetValues`) | DELETE `Products` row; **CASCADE** deletes referencing `CartItems`/`OrderItems` |
| Pagination | **None** — entire table returned | n/a | n/a | n/a | n/a |
| Error Handling | none needed | explicit 404 | returns 400 string when upsert reports no change (e.g., `SaveChanges` affected 0 rows) | returns 404 only if id missing; **DB errors (invalid `CategoryId` FK) are unhandled → 500** | unhandled DB errors (FK/cascade issues) → 500 |
| Evidence | `ProductController.cs:22-30` | `:31-41`; `ProductIdValidation.cs` | `:43-57` | `:59-70` | `:72-87` |

### 8.3 Route patterns, conflicts, and naming

- **No duplicate routes or ambiguous patterns:** `GET api/Product` vs `GET api/Product/{id}` resolve distinctly; `POST api/Product` collides with nothing (PUT/DELETE use distinct verbs). No route conflicts detected.
- **Naming inconsistencies (Low):** controller routes use singular `api/Product`/`api/Auth` (default `[controller]` convention); action names differ from HTTP semantics (`AddProduct` on POST returns 200 not 201; `Edit` for PUT). Verb/return-code mismatch on P-3 (create → 200) and A-1 (created → 201 with no body/Location).
- **Auth route casing:** `api/Auth/Register` / `api/Auth/Login` — ASP.NET Core routing is case-insensitive (framework behavior), so `api/auth/register` also matches.

### 8.4 Endpoints with missing validation or authorization

| Issue | Endpoint | Severity | Evidence |
|---|---|---|---|
| **No authentication on product update** | PUT `api/Product/{id}` | **Critical** | `ProductController.cs:59` (no `[Authorize]`) |
| **No authentication on product delete** | DELETE `api/Product/{id}` | **Critical** | `ProductController.cs:72` |
| Create requires authentication but **no role** — every customer can add products | POST `api/Product` | High | `ProductController.cs:44` |
| No request validation on update DTO (negative price, empty name, `CategoryId=0`) | PUT | Medium | `UpdateProductDTO.cs` (no attributes) |
| No FK existence check for `CategoryId` on create (→ unhandled 500) | POST | Medium | `productService.cs:20-34`; no category lookup exists |
| No business-rule validation that `StockQuantity ≥ 1` on delete (deleting in-cart products cascade-deletes cart lines) | DELETE | Medium | `InitialCreate.cs:259-264` |

### 8.5 Declared-but-unimplemented / placeholder endpoints

- **None declared.** No `TODO`, `NotImplementedException`, or stub actions exist (verified across both controllers).
- **Adjacent placeholder:** `Shopify.Api/Shopify.Api.http:3` calls `GET /weatherforecast/` — that endpoint **does not exist** (template leftover; would 404).
- **Domain objects with tables but zero endpoints:** Categories, Carts, CartItems, Orders, OrderItems (see §8.1).

### 8.6 Global exception handling and error response format (as implemented)

**There is no global exception handling.** `Program.cs:122-138` registers no `UseExceptionHandler`, no `UseDeveloperExceptionPage` explicitly (DeveloperExceptionPage is auto-added by the host **only in Development** — framework behavior), no ProblemDetails middleware, no error-handling filter. Verified facts:

1. **Unhandled exceptions** (FK violations, SQL errors) → framework 500; body format: Development = developer exception HTML page (framework default), Production = empty/`500` without a JSON contract (**framework behavior, not observed — Not verified at runtime**).
2. **Validation failures** (`[ApiController]` + DataAnnotations on a bound DTO) → framework-generated **RFC 7807 `ValidationProblemDetails`** with `400` (framework behavior; explicitly relies on `ModelState` merges at `AuthController.cs:48-51`).
3. **Explicit error payloads** are inconsistent by design:
   - Bare JSON strings: `"Product not found."` (`ProductController.cs:37,54,69,79`), `"Product ID must be a positive integer."` (`ProductIdValidation.cs:16`)
   - Anonymous objects: `{ "message": "..." }` (`AuthController.cs:72-75,86-89,111-114`), `{ "message": ..., "deletedProduct": ... }` (`ProductController.cs:81-85`)
   - Token response object: `{ "token": ..., "expiration": ... }` (`AuthController.cs:143-147`)
   - Empty 201 body (`AuthController.cs:45`)

**Conclusion:** no single error contract exists; clients must handle at least three distinct error shapes. This is a verified inconsistency, not an inference.

### 8.7 Pagination / filtering semantics

**None implemented.** `GET api/Product` accepts no query parameters and returns the complete `Products` table (`ProductReposatory.cs:77-82`). There is no `page`/`pageSize`/`sort`/`search`/`filter` handling anywhere in the API (verified: no `FromQuery` parameters exist in any action). Any client-side pagination is therefore impossible without a full download.

### 8.8 Swagger/OpenAPI configuration vs actual code

- Configured at `Program.cs:82-109`: `AddEndpointsApiExplorer()` + `AddSwaggerGen` with a `Bearer` HTTP security scheme (JWT) and a global security requirement.
- Enabled **only when environment is Development** (`Program.cs:125-129`) → `/swagger` and `/swagger/v1/swagger.json`.
- **Comparison with code:**
  - Routes, methods, and parameter constraints in Swagger are generated from the same attributes → **match actual code**.
  - **No `[ProducesResponseType]` / response-type annotations** on any action (verified) → Swagger shows generic `200` for everything and does **not** reveal the `404`/`400` bare-string payloads, the `401` on POST only, or the fact that PUT/DELETE are unauthenticated. Under-documentation, not contradiction.
  - The Bearer security definition is global in Swagger, but actual authorization applies to **1 of 7 endpoints** — Swagger's "Authorize" button therefore suggests stricter security than exists (documentation-vs-code discrepancy, Medium).
  - The `.http` file's `/weatherforecast/` request contradicts the code (no such endpoint).
  - No `OpenIdConnect`/OAuth2 flows, no API versioning (`v1` is the default single version).

---

## 9. Request and Response Contracts (Deliverable E)

> All examples are **derived from actual DTOs, anonymous response objects, and action code**. JSON property casing is shown as ASP.NET Core default **camelCase** for `System.Text.Json` output — *this is framework default behavior; because responses are strongly typed DTOs/anonymous objects, casing is deterministic — but actual wire responses were **not observed** (no server was run) → label: derived, not runtime-verified.* Bare-string responses serialize as a JSON string literal (e.g. `"Product not found."`) because MVC's `StringOutputFormatter`/JSON behavior applies — **illustrative**.

### 9.1 A-1 — POST `/api/Auth/Register`

**Request:**
```json
{
  "firstName": "Ahmed",
  "lastName": "Hassan",
  "email": "ahmed@gmail.com",
  "password": "Str0ng!Pass",
  "confirmPassword": "Str0ng!Pass",
  "phoneNumber": "01012345678"
}
```
- Required: `firstName`, `lastName`, `email`, `password`, `confirmPassword`. Optional: `phoneNumber` (no `[Required]`; if present must match `^(010|011|012|015)\d{8}$`).
- Constraints: email must be gmail/yahoo (`RegisterDTO.cs:18-20`); `confirmPassword` must equal `password`; password policy = ASP.NET Identity defaults (min length 6, requires digit/upper/lower/non-alphanumeric — **Identity framework defaults, not configured in repo**).

**Success:** `201 Created`, empty body (explicit: `AuthController.cs:45`).

**Error (validation):** `400` RFC 7807:
```json
{
  "type": "https://tools.ietf.org/html/rfc9110#section-15.5.1",
  "title": "One or more validation errors occurred.",
  "status": 400,
  "errors": {
    "Email": ["Email must use a Gmail or Yahoo address."],
    "ConfirmPassword": ["The password and confirmation password do not match."]
  }
}
```
*(derived from `RegisterDTO` annotations + `[ApiController]` behavior — illustrative)*

**Error (Identity rejection, e.g., weak password):** `400` with `errors[""]` = array of Identity descriptions (explicit merge at `AuthController.cs:48-51`).

### 9.2 A-2 — POST `/api/Auth/Login`

**Request:**
```json
{
  "email": "ahmed@gmail.com",
  "password": "Str0ng!Pass"
}
```

**Success (`200`):**
```json
{
  "token": "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.<payload>.<signature>",
  "expiration": "2026-10-30T18:42:11Z"
}
```
- Property names `Token`, `Expiration` (`AuthController.cs:145-146`); token lifetime **3 hours** (`:128`); algorithm HS256 (`:124`); claims: `nameid` (user Id), `name` (username), `email`, `jti` (`:93-102`). Token value illustrative.

**Error (`401`)** — explicit, identical for unknown email and wrong password (`:72-75,86-89`):
```json
{ "message": "Invalid email or password." }
```
*(property `Message`; camelCased on the wire — derived)*

**Error (`400`):** ValidationProblemDetails (bad email format/regex).
**Error (`500`):** `{ "message": "JWT secret key is not configured." }` (`:111-114`).

### 9.3 P-1 — GET `/api/Product`

**Success (`200`)** — `List<ProductDTO>`; fields: `Id`, `Name`, `Price`, `Description`, `StockQuantity`, `CategoryId` (`ProductDTO.cs:10-31`):
```json
[
  {
    "id": 1,
    "name": "Ryzen 7 7800X3D",
    "price": 14999.00,
    "description": "8-core AM5 gaming CPU",
    "stockQuantity": 12,
    "categoryId": 1
  },
  {
    "id": 2,
    "name": "RTX 5070 Ti 16GB",
    "price": 32999.00,
    "description": null,
    "stockQuantity": 5,
    "categoryId": 2
  }
]
```
*(product data values are **illustrative** — schema/field names derived from `ProductDTO`; live data Not verified.)* Note: `description` is nullable; `categoryId` references `Categories.Id`. **No pagination metadata exists — do not expect any.**

### 9.4 P-2 — GET `/api/Product/{id}`

- Success `200`: single `ProductDTO` object as above.
- `404` (explicit): `"Product not found."` (bare string) (`ProductController.cs:37`).
- `400` (explicit, filter): `"Product ID must be a positive integer."` — reachable only via non-integer/≤0 id failing earlier route/binding stages; with the `int:min(1)` constraint a `0` or negative id typically yields framework `404` (route not matched) before the filter runs — **framework behavior; Not verified at runtime**.

### 9.5 P-3 — POST `/api/Product` (authenticated)

**Request** (`CreateProductDTO`, `CreateProductDTO.cs:10-27`):
```json
{
  "name": "Kingston Fury 32GB DDR5 6000",
  "price": 4299.00,
  "description": "2x16GB kit, CL36",
  "stockQuantity": 25,
  "categoryId": 3
}
```
- Required: all fields (strings also length-bound: `name` 2–100, `description` ≤ 2000; `price` 0.01–999999999; `stockQuantity` ≥ 0; `categoryId` ≥ 1). Nullable: `description` only.

**Success (`200`, not 201):**
```json
"Product added or updated successfully."
```
*(explicit bare string, `ProductController.cs:51`; semantics: if a product with same `name`+`categoryId` exists, stock is **added** and price **overwritten** — `ProductReposatory.cs:42-46`)*

**Errors:** `401` (framework, no token) with empty body by default; `400` bare string `"The product operation could not be completed."` (`:54`); `400` ValidationProblemDetails from DataAnnotations; **`500`** (unhandled) if `categoryId` doesn't exist — **no controlled JSON contract** (verified absence of exception middleware).

### 9.6 P-4 — PUT `/api/Product/{id}` (**anonymous as implemented**)

**Request** (`UpdateProductDTO`, `UpdateProductDTO.cs:9-21` — **no validation constraints exist**):
```json
{
  "name": "RTX 5070 Ti 16GB V2",
  "price": 31999.00,
  "description": "Updated listing",
  "stockQuantity": 8,
  "categoryId": 2
}
```
- All five properties bind if present; nothing is marked required by annotation (C# non-nullable `string Name` defaults to `""` when omitted — derived from DTO shape).

**Success (`200`):** `"Product updated successfully."` (bare string, `:67`).
**Error:** `404` with `$"Product with ID {id} was not found."` (`:69`). Unhandled `500` on FK violation when `categoryId` is invalid.

### 9.7 P-5 — DELETE `/api/Product/{id}` (**anonymous as implemented**)

**Success (`200`):**
```json
{
  "message": "The product deleted successfully.",
  "deletedProduct": {
    "id": 4,
    "name": "Old PSU 650W",
    "price": 1999.00,
    "description": null,
    "stockQuantity": 3,
    "categoryId": 5
  }
}
```
*(explicit anonymous shape `message` + `deletedProduct`, `ProductController.cs:81-85`; property names verified from code; sample values illustrative)*

**Error:** `404` `"The product was not found."` (`:79`).

### 9.8 Identifier conventions (for integration)

- **Product identifiers:** `Products.Id` — `int`, identity-generated, exposed as `id` in all DTOs (`ProductDTO.cs:13`).
- **Category identifiers:** `Products.CategoryId` — `int`, exposed as `categoryId`; referenced `Categories.Id` (same table as `Category.Id`). **Note:** the API never returns category names — clients must resolve `categoryId` themselves, and no endpoint exists to list categories (verified gap).
- **User identifiers:** `AspNetUsers.Id` — `string` (Identity), exposed only inside the JWT `nameid` claim (`AuthController.cs:95`); never returned in any response body.

---
*End of `API_ENDPOINT_CATALOG.md`. See `DATABASE_ERD.md` (schema), `RECOMMENDATION_INTEGRATION_PLAN.md` (product audit + integration), `BACKEND_TECHNICAL_AUDIT.md` (executive/security/quality).*
