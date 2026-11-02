# DATABASE ERD AND SCHEMA REVERSE ENGINEERING — Shopify Backend API

**Source basis:** Static analysis of entity classes, `AppDbContext`, the single EF Core migration (`20261015140239_InitialCreate`), the designer file, and `AppDbContextModelSnapshot.cs`. The **live SQL Server database was not accessed** — statements below describe the *migration-defined model*, which statically matches the current entity model (verified property-by-property).

**Evidence convention:** `→ file:line` cites repository-relative paths.

---

## 4. Database Entity Inventory (Deliverable C.1)

### 4.1 Summary of all mapped tables

| # | Entity (C#) | Table | Source | PK strategy | Role |
|---|---|---|---|---|---|
| 1 | `Product` | `Products` | `Shopify.Domain/Entities/Product.cs` | `int Id` — SQL Server identity (`1,1`) | Catalog item |
| 2 | `Category` | `Categories` | `Shopify.Domain/Entities/Category.cs` | `int Id` — identity | Product grouping |
| 3 | `Cart` | `Carts` | `Shopify.Domain/Entities/Cart.cs` | `int Id` — identity | Shopping cart (unreachable via API) |
| 4 | `CartItem` | `CartItems` | `Shopify.Domain/Entities/CartItem.cs` | `int Id` — identity | Cart line (unreachable) |
| 5 | `Order` | `Orders` | `Shopify.Domain/Entities/Order.cs` | `int Id` — identity | Order header (unreachable) |
| 6 | `OrderItem` | `OrderItem` → table `OrderItems` | `Shopify.Domain/Entities/OrderItem.cs` | `int Id` — identity | Order line (unreachable) |
| 7 | `ApplicationUser` | `AspNetUsers` | `Shopify.Infrastructure/Identity/ApplicationUser.cs` | `string Id` (GUID string, Identity default) | User |
| 8-14 | Identity framework entities (`IdentityRole`, `IdentityUserRole<string>`, `IdentityUserClaim<string>`, `IdentityUserLogin<string>`, `IdentityUserToken<string>`, `IdentityRoleClaim<string>`) | `AspNetRoles`, `AspNetUserRoles`, `AspNetUserClaims`, `AspNetUserLogins`, `AspNetUserTokens`, `AspNetRoleClaims` | EF Core Identity defaults via `IdentityDbContext<ApplicationUser>` → `AppDbContext.cs:13,31` | as per Identity | Auth infrastructure |

**No views, no owned types, no table-per-type hierarchies, no computed columns, no check constraints, no triggers, no stored procedures, no sequences, no `HasData` seed records** — verified across all three migration artifacts (only `CreateTable`/`CreateIndex`/`DropTable`/`DropColumn` operations exist in `InitialCreate.cs`, and the snapshot contains no `HasData`, `ToView`, `OwnsMany`, `HasCheckConstraint`).

### 4.2 Detailed entity documentation

Legend for **Schema source**: `M` = migration-defined (explicit SQL types in `InitialCreate.cs`), `F` = Fluent API in `AppDbContext.OnModelCreating`, `C` = EF Core convention, `D` = data annotations on the class, `NV` = cannot be verified from source (live DB not inspected).

---

#### 4.2.1 `Product` → `Products`

- Source: `Shopify.Domain/Entities/Product.cs:9-25`; table creation: `InitialCreate.cs:217-238`.

| Property | C# type | Column (migration) | Nullability | Constraints |
|---|---|---|---|---|
| `Id` | `int` | `int` identity `1,1` (M) | NOT NULL | PK (`InitialCreate.cs:231`) |
| `Name` | `string` (= `string.Empty`) | `nvarchar(max)` (M) | NOT NULL | no unique index |
| `Price` | `decimal` | `decimal(18,2)` (M) | NOT NULL | business range enforced only by DTO annotation `[Range(0.01, 999999999)]` → `CreateProductDTO.cs:16` (**not** at DB level) |
| `Description` | `string?` | `nvarchar(max)` (M) | nullable | DTO `[StringLength(2000)]` → `CreateProductDTO.cs:19` (app-level only) |
| `StockQuantity` | `int` | `int` (M) | NOT NULL | no CHECK ≥ 0 in DB; DTO `[Range(0, int.MaxValue)]` |
| `CategoryId` | `int` | `int` (M) | NOT NULL | **FK → `Categories.Id`**, ON DELETE CASCADE (`InitialCreate.cs:232-238`) |

- Navigation: `Category` (M→1) `Product.cs:20`; `CartItems` (1→N) `Product.cs:23-24`.
- **No navigation collection to `OrderItem`** — `OrderItem.Product` exists (`OrderItem.cs:23`) but `Product` has no inverse `OrderItems` collection; EF maps the relationship one-sided (snapshot: `.WithMany()` → `AppDbContextModelSnapshot.cs:484-488`).
- Indexes: `IX_Products_CategoryId` (non-unique) → `InitialCreate.cs:364-367`.
- Unique constraints: **none** (notable, since the repository upserts on `Name + CategoryId` → `ProductReposatory.cs:39-41`).
- Enum mappings: none (no enums exist in the domain at all).
- Business rules (app-level): create = upsert by `Name + CategoryId` merging stock and overwriting price (`ProductReposatory.cs:42-46`).

#### 4.2.2 `Category` → `Categories`

- Source: `Shopify.Domain/Entities/Category.cs:9-21`; table: `InitialCreate.cs:55-67`.

| Property | C# type | Column | Nullability | Constraints |
|---|---|---|---|---|
| `Id` | `int` | `int` identity `1,1` (M) | NOT NULL | PK |
| `Name` | `string` | `nvarchar(max)` (M) | NOT NULL | no unique index, no max length |
| `Description` | `string?` | `nvarchar(max)` (M) | nullable | — |

- Navigation: `Products` (1→N) `Category.cs:18-19`.
- Indexes/unique: **none** beyond PK.
- Seed data: **none** — despite a hardware store needing categories, no `HasData` exists. No code path creates categories. (Live DB contents: **Not verified**.)

#### 4.2.3 `Cart` → `Carts`

- Source: `Shopify.Domain/Entities/Cart.cs:9-18`; table: `InitialCreate.cs:175-193`.

| Property | C# type | Column | Nullability | Constraints |
|---|---|---|---|---|
| `Id` | `int` | `int` identity (M) | NOT NULL | PK |
| `UserId` | `string` (= `string.Empty`) | `nvarchar(450)` (M) | NOT NULL | **FK → `AspNetUsers.Id`**, **ON DELETE RESTRICT** (F: `AppDbContext.cs:33-37`; M: `InitialCreate.cs:187-192`) |
| `CreatedAt` | `DateTime` | `datetime2` (M) | NOT NULL | **no default value in DB; no code ever assigns it** → would be `0001-01-01` if inserted via EF defaults — inferred from absence of any writer code |

- Navigation: `Items` (1→N) `Cart.cs:16-17`. No inverse navigation to user (`.HasOne<ApplicationUser>().WithMany()` — no collection on `ApplicationUser`).
- Indexes: `IX_Carts_UserId` (non-unique) → `InitialCreate.cs:344-347`.

#### 4.2.4 `CartItem` → `CartItems`

- Source: `Shopify.Domain/Entities/CartItem.cs:9-26`; table: `InitialCreate.cs:240-265`.

| Property | C# type | Column | Nullability | Constraints |
|---|---|---|---|---|
| `Id` | `int` | `int` identity (M) | NOT NULL | PK |
| `Quantity` | `int` | `int` (M) | NOT NULL | no CHECK ≥ 1 |
| `CartId` | `int` | `int` (M) | NOT NULL | **FK → `Carts.Id`, CASCADE** |
| `ProductId` | `int` | `int` (M) | NOT NULL | **FK → `Products.Id`, CASCADE** |

- Navigations: `Cart` `CartItem.cs:19`, `Product` `CartItem.cs:23`.
- Indexes: `IX_CartItems_CartId`, `IX_CartItems_ProductId` (both non-unique) → `InitialCreate.cs:334-342`.
- **No unique `(CartId, ProductId)`** — duplicate lines possible (schema-level observation).

#### 4.2.5 `Order` → `Orders`

- Source: `Shopify.Domain/Entities/Order.cs:9-20`; table: `InitialCreate.cs:195-215`.

| Property | C# type | Column | Nullability | Constraints |
|---|---|---|---|---|
| `Id` | `int` | `int` identity (M) | NOT NULL | PK |
| `UserId` | `string` | `nvarchar(450)` (M) | NOT NULL | **FK → `AspNetUsers.Id`, RESTRICT** (F: `AppDbContext.cs:39-43`) |
| `OrderDate` | `DateTime` | `datetime2` (M) | NOT NULL | no DB default; **never assigned by any code path** (inferred from absence of writers) |
| `Status` | `string` = `"Pending"` (`Order.cs:14`) | `nvarchar(max)` (M) | NOT NULL | **free text, not an enum**, no CHECK — any status string accepted |
| `TotalAmount` | `decimal` | `decimal(18,2)` (M) | NOT NULL | — |

- Navigation: `OrderItems` (1→N) `Order.cs:17-18`.
- Indexes: `IX_Orders_UserId` → `InitialCreate.cs:359-362`.

#### 4.2.6 `OrderItem` → `OrderItems`

- Source: `Shopify.Domain/Entities/OrderItem.cs:9-24`; table: `InitialCreate.cs:267-293`.

| Property | C# type | Column | Nullability | Constraints |
|---|---|---|---|---|
| `Id` | `int` | `int` identity (M) | NOT NULL | PK |
| `Quantity` | `int` | `int` (M) | NOT NULL | no CHECK |
| `Unitprice` | `decimal` (`OrderItem.cs:15`, note lowercase `p` in C# name) | `decimal(18,2)` (M) | NOT NULL | price snapshot at order time |
| `OrderId` | `int` | `int` (M) | NOT NULL | **FK → `Orders.Id`, CASCADE** |
| `ProductId` | `int` | `int` (M) | NOT NULL | **FK → `Products.Id`, CASCADE** ⚠ see §6 risk R-1 |

- Indexes: `IX_OrderItems_OrderId`, `IX_OrderItems_ProductId` → `InitialCreate.cs:344-357`.
- **No unique `(OrderId, ProductId)`**.

#### 4.2.7 `ApplicationUser` → `AspNetUsers`

- Source: `Shopify.Infrastructure/Identity/ApplicationUser.cs:10-15`; columns: `InitialCreate.cs:28-53`.

| Property | C# type | Column | Nullability |
|---|---|---|---|
| `FirstName` | `string` | `nvarchar(max)` (M) | NOT NULL |
| `LastName` | `string` | `nvarchar(max)` (M) | NOT NULL |
| `Id`,`UserName`,`Email`,`PasswordHash`,... | from `IdentityUser` | Identity defaults: `nvarchar(256)` for name/email, `nvarchar(max)` for hash, `bit` flags, `datetimeoffset` for `LockoutEnd` | per Identity |

- Indexes: `UserNameIndex` (unique, filtered), `EmailIndex` → `InitialCreate.cs:322-332`.
- Registered via `AddIdentity<ApplicationUser, IdentityRole>` → `Program.cs:34-36`.

### 4.3 Explicit vs conventional vs unverifiable schema

| Schema aspect | Classification | Evidence |
|---|---|---|
| Column types/lengths/precision | **Migration-defined** | `InitialCreate.cs` (explicit `table.Column<type>(type: ...)` for every column) |
| Identity generation (`1,1`) | **Migration-defined** | `.Annotation("SqlServer:Identity", "1, 1")` e.g. `InitialCreate.cs:60` |
| `Product→Category` CASCADE | **EF Core convention** (no Fluent config; snapshot confirms default cascade) | `AppDbContextModelSnapshot.cs:495-501` |
| `Cart/Order → ApplicationUser` RESTRICT | **Explicit Fluent API** | `AppDbContext.cs:33-43` |
| Cascade on `CartItem`/`OrderItem` FKs | **EF Core convention** (required FKs default to Cascade) | `InitialCreate.cs:253-265, 278-293` |
| Index on every FK | **EF Core convention** | `InitialCreate.cs:295-367` |
| Uniqueness of `NormalizedUserName` etc. | **Identity conventions** | `InitialCreate.cs:300-332` |
| Data actually stored (categories, users, products) | **Not verified** (live DB not inspected) | — |
| Any DB-side defaults/CHECKs beyond the above | **None in migration**; live DB not inspected → any hand-written DB objects **Not verified** | `InitialCreate.cs` contains only Create/Drop/Index operations |

---

## 5. Complete ERD (Deliverable C.2)

### 5.1 High-level ERD (business domain + users)

```mermaid
erDiagram
    AspNetUsers ||--o{ Carts : "owns (UserId, Restrict)"
    AspNetUsers ||--o{ Orders : "owns (UserId, Restrict)"
    Categories ||--o{ Products : "contains (CategoryId, Cascade)"
    Products ||--o{ CartItems : "referenced by (ProductId, Cascade)"
    Carts ||--o{ CartItems : "holds (CartId, Cascade)"
    Orders ||--o{ OrderItems : "composed of (OrderId, Cascade)"
    Products ||--o{ OrderItems : "referenced by (ProductId, Cascade)"

    AspNetUsers {
        string Id PK
        string FirstName
        string LastName
        string UserName
        string Email
        string PasswordHash
        string PhoneNumber
    }
    Categories {
        int Id PK
        string Name
        string Description
    }
    Products {
        int Id PK
        string Name
        decimal Price
        string Description
        int StockQuantity
        int CategoryId FK
    }
    Carts {
        int Id PK
        string UserId FK
        datetime2 CreatedAt
    }
    CartItems {
        int Id PK
        int Quantity
        int CartId FK
        int ProductId FK
    }
    Orders {
        int Id PK
        string UserId FK
        datetime2 OrderDate
        string Status
        decimal TotalAmount
    }
    OrderItems {
        int Id PK
        int Quantity
        decimal Unitprice
        int OrderId FK
        int ProductId FK
    }
```

**Cardinality notes:** all seven relationships are **one-to-many, required (non-optional)** on the dependent side — every FK column is `nullable: false` in the migration. There are **no one-to-one** and **no many-to-many** relationships; there are **no join entities** (no many-to-many exists to require them). Optional relationships: none exist in the current schema (every dependent row *must* reference its principal).

### 5.2 Module detail ERD — Identity (ASP.NET Core Identity tables)

```mermaid
erDiagram
    AspNetUsers ||--o{ AspNetUserClaims : "UserId, Cascade"
    AspNetUsers ||--o{ AspNetUserLogins : "UserId, Cascade"
    AspNetUsers ||--o{ AspNetUserTokens : "UserId, Cascade"
    AspNetUsers ||--o{ AspNetUserRoles : "UserId, Cascade"
    AspNetRoles ||--o{ AspNetUserRoles : "RoleId, Cascade"
    AspNetRoles ||--o{ AspNetRoleClaims : "RoleId, Cascade"
    AspNetUsers ||--o{ Carts : "Restrict"
    AspNetUsers ||--o{ Orders : "Restrict"

    AspNetUsers { string Id PK "nvarchar(450)" }
    AspNetRoles { string Id PK "nvarchar(450)" }
    AspNetUserRoles {
        string UserId PK_FK
        string RoleId PK_FK
    }
    AspNetUserClaims { int Id PK "identity" string UserId FK }
    AspNetUserLogins { string LoginProvider PK string ProviderKey PK string UserId FK }
    AspNetUserTokens { string UserId PK string LoginProvider PK string Name PK }
    AspNetRoleClaims { int Id PK "identity" string RoleId FK }
```

Evidence: `InitialCreate.cs:55-173` (Identity tables) and `AppDbContextModelSnapshot.cs:25-156, 388-437`.

### 5.3 Notes on relationships that could not be established confidently

- **User → Orders/Carts inverse collections:** configured via `HasOne<ApplicationUser>().WithMany()` — there is **no navigation property** on `ApplicationUser` to orders/carts (`AppDbContext.cs:33-43`). The relationship exists at the schema level (verified), but cannot be traversed in LINQ from the user side without projection. Verified from code; not a guess.
- **Product → OrderItems inverse:** same one-sided mapping (§4.2.1).
- **No relationship between `Category` and anything except `Products`** — categories are flat (no parent/child hierarchy column exists). Do not infer a hierarchy.
- **No relationship** exists for brand, image, review, attribute, payment, shipment, or wishlist — these objects do not appear anywhere in code or migrations.

---

## 6. Relationship Inventory (Deliverable C.3)

| Principal Entity | Dependent Entity | FK column | Cardinality | Optional? | Delete behavior | Evidence |
|---|---|---|---|---|---|---|
| `Category` | `Product` | `Products.CategoryId` | 1 → N | No (FK NOT NULL) | **Cascade** (convention) | `InitialCreate.cs:232-238`; snapshot `:495-501` |
| `ApplicationUser` (`AspNetUsers`) | `Cart` | `Carts.UserId` | 1 → N | No | **Restrict** (Fluent) | `AppDbContext.cs:33-37`; `InitialCreate.cs:187-192` |
| `ApplicationUser` (`AspNetUsers`) | `Order` | `Orders.UserId` | 1 → N | No | **Restrict** (Fluent) | `AppDbContext.cs:39-43`; `InitialCreate.cs:210-214` |
| `Cart` | `CartItem` | `CartItems.CartId` | 1 → N | No | **Cascade** | `InitialCreate.cs:253-258`; snapshot `:448-455` |
| `Product` | `CartItem` | `CartItems.ProductId` | 1 → N | No | **Cascade** | `InitialCreate.cs:259-264`; snapshot `:456-460` |
| `Order` | `OrderItem` | `OrderItems.OrderId` | 1 → N | No | **Cascade** | `InitialCreate.cs:282-286`; snapshot `:476-482` |
| `Product` | `OrderItem` | `OrderItems.ProductId` | 1 → N | No | **Cascade** | `InitialCreate.cs:287-292`; snapshot `:484-488` |
| `IdentityRole` | `AspNetUserRoles` | `RoleId` | 1 → N | No | Cascade | `InitialCreate.cs:141-146` |
| `IdentityRole` | `AspNetRoleClaims` | `RoleId` | 1 → N | No | Cascade | `InitialCreate.cs:82-87` |
| `AspNetUsers` | `AspNetUserRoles/Claims/Logins/Tokens` | `UserId` | 1 → N | No | Cascade | `InitialCreate.cs:104-108, 123-127, 147-152, 168-172` |

### Risk notes tied to delete behavior

- **R-1 (High):** `Product → OrderItem` and `Product → CartItem` are **Cascade**: deleting a product physically deletes order-history lines (`InitialCreate.cs:287-292`), silently corrupting sales history needed for recommendation training. Mitigation: change to `Restrict` or implement soft delete (requires a new migration).
- **R-2 (Medium):** `Category → Product` is **Cascade**: deleting a category deletes all its products (and, transitively via R-1, their order items).
- **R-3 (Informational):** `Cart/Order → User` **Restrict** correctly prevents orphaning carts/orders when deleting a user — but that means user deletion will throw a DB error (handled only as an unhandled 500; no user-deletion endpoint exists anyway).

---

## 7. Migration and Schema Analysis (Deliverable C.4)

### 7.1 Migration inventory

| Migration | Date | Contents | File |
|---|---|---|---|
| `InitialCreate` | 2026-10-15 14:02:39 | Creates all 13 tables (6 business + 7 Identity) and 13 indexes | `Shopify.Infrastructure/Migrations/20261015140239_InitialCreate.cs` |
| Designer | — | Generated model snapshot at migration time (13 `ToTable` calls verified) | `...InitialCreate.Designer.cs` |
| Model snapshot | EF ProductVersion `9.0.0` | Current model used for diffing | `AppDbContextModelSnapshot.cs` |

- **No subsequent migrations** — no added/removed columns, no renames, no `Down()`-driven history beyond the single migration's drop list (`InitialCreate.cs:371-411`).
- **No seeded records** (`HasData` absent — verified by search across snapshot and migration).
- **Differences between current entities and migration history:** **none detected statically.** Every property of all 6 entities + `ApplicationUser` appears in the snapshot with matching types/nullability (verified in this audit, e.g. `Product` block `AppDbContextModelSnapshot.cs:284-313`, `OrderItem` `:255-282`, `Cart` `:158-178`).
- **Potential migration conflicts:** none found (single migration, single `DbContext`, no partial classes split across migrations). Whether `dotnet ef migrations has-pending-model-changes` would return clean is **Not verified** (command not executed), but no drift was found statically.
- **Live DB parity:** **Not verified** — no evidence in the repository (no `Database.Migrate()` call in `Program.cs:122-138`, no `.sql` scripts, no deployment config) shows the migration was ever applied anywhere.

### 7.2 Database access and query behavior (Deliverable C.5)

- **DbContext:** `AppDbContext : IdentityDbContext<ApplicationUser>` → `AppDbContext.cs:13`; constructor takes `DbContextOptions<AppDbContext>` (`:16`); registered scoped in `Program.cs:26-31` with `UseSqlServer`.
- **Connection configuration location:** `Shopify.Api/appsettings.json` → key `ConnectionStrings:CS` (value redacted; local trusted connection, no password embedded). Overridable by environment variable `ConnectionStrings__CS` (standard ASP.NET Core config — framework behavior, not repo code).
- **Entity loading:** all queries are single-entity or whole-table loads:
  - `GetAllAsync` → `_context.Products.ToListAsync()` — **no `Include` anywhere in the codebase** (verified), no projection, **tracking ON** → `ProductReposatory.cs:77-82`.
  - `GetByIdAsync` → `FirstOrDefaultAsync(p => p.Id == Id)` (tracked) → `:88-93`.
  - Upsert lookup → `FirstOrDefaultAsync(p => p.Name == product.Name && p.CategoryId == product.CategoryId)` → `:39-41`.
  - **No `AsNoTracking`, no `Select` projections, no `SplitQuery`, no compiled queries** anywhere (verified).
- **Transactions:** none declared in application code (`BeginTransaction`/`TransactionScope` absent — verified). Each `SaveChangesAsync` is implicitly transactional (EF Core framework behavior). The upsert's read-then-write therefore has **no isolation protection** → race condition (audit finding Q-11).
- **Concurrency handling:** none for business entities; only Identity's `ConcurrencyStamp` token on user/role (`AppDbContextModelSnapshot.cs:323-325`). No `RowVersion`, no `IsConcurrencyToken` on products.
- **Query performance risks:**
  1. Full-table `Products` scan for every list request, tracked, unpaginated (Q-1).
  2. `p.Name == ...` predicate on `nvarchar(max)` with no index → scan on every product create (Q-2).
  3. Two-round-trip updates/deletes (service fetch + repository fetch) (Q-3, Q-4).
  4. *Potential* N+1 queries: **none today** — no `Include`-driven lazy loading is possible (lazy loading proxies are not enabled: no `UseLazyLoadingProxies` in `Program.cs:26-31`), and navigation properties are never traversed in services. Future risk appears only if recommendations load `Category.Name` per product without projection.
- **Soft deletion vs physical deletion:** **physical only** — `_context.Products.Remove(product)` → `ProductReposatory.cs:62-71`. No `IsDeleted`/`DeletedAt` column exists.
- **Audit fields / timestamps:** **none** on any business table (no `CreatedAt`/`UpdatedAt`/`CreatedBy`). `Orders.OrderDate` and `Carts.CreatedAt` exist as columns but have **no DB default** and are **never assigned by any code path** (no writer code exists) → inferred to be EF default (`0001-01-01`) if rows were ever inserted through EF; **Not verified** against a live DB.
- **Change tracking behavior:** `ProductReposatory.UpdateAsync` loads the entity and applies `Entry(existProduct).CurrentValues.SetValues(product)` → `:121-133`; `AddOrUpdateAsync` mutates the tracked entity then calls `SaveChangesAsync` → `:42-54`.

---
*End of `DATABASE_ERD.md`. See `API_ENDPOINT_CATALOG.md` for the API surface, `BACKEND_TECHNICAL_AUDIT.md` for the executive/security/quality audit.*
