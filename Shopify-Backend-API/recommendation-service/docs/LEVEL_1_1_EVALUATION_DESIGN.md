# Level 1.1 — Recommendation Evaluation Framework Technical Design Document
## Offline Evaluation Dataset, Ground-Truth Strategy & Evaluation Methodology for Similar Products

- **Document Version:** 1.1.3
- **Target System:** Gearix Recommendation Service (`feature/recommendation-level-1`)
- **Author:** Senior Machine Learning Engineer (RecSys / IR / Evaluation)
- **Status:** Pending Human Decisions & Annotation (Ready for Review & Implementation Planning)
- **Scope:** Offline evaluation of **Similar Products recommendations** (Content-Based Filtering: TF-IDF + Cosine Similarity)

---

## Revision 1.1 — Methodological Corrections & Final Review

This section consolidates corrections and refinements identified during the Level 1.1 technical and methodological reviews:

1. **Corrected $K=5$ Query Eligibility ($N=36$, not $46$):**
   - For a query product $q$ in category $c$, the maximum number of intra-category alternative candidates is $N_c - 1$ (excluding $q$ itself).
   - Valid Top-$K$ evaluation without forced cross-category leakage requires $N_c - 1 \ge K \iff N_c \ge K + 1$.
   - For $K=5$, a category must have at least $5 + 1 = 6$ products.
   - Categories 1–5 have $N_c \ge 6$ (CPUs: 8, GPUs: 8, RAM: 6, Motherboards: 7, Storage: 7), yielding **exactly 36 eligible queries**.
   - Categories 6 (PSUs: 5), 7 (Coolers: 5), and 8 (Laptops: 4) have $N_c - 1 < 5$ and are strictly excluded from $K=5$ evaluations.
   - For $K=3$, all 8 categories satisfy $N_c \ge 4$, yielding **all 50 eligible queries**.

2. **Accurate Pair Counting & Decoupled Storage:**
   - **Intra-category:** 139 unique unordered pairs for human annotation; 278 directed query-candidate relationships.
   - **Cross-category:** **1,086 unique unordered pairs**, corresponding to **2,172 directed relationships** ($2,450 - 278 = 2,172$), all axiomatically Grade 0 (Not Relevant).
   - Total catalog pair space ($N=50$): 1,225 unique unordered pairs; 2,450 directed pairs.

3. **Strict Hardware Substitutability Semantics:**
   - Products belonging to the same category but incompatible physical platforms (e.g., DDR4 vs. DDR5 RAM, AM4 vs. AM5 vs. LGA1700 sockets, 550W vs. 1000W PSUs, NVMe SSD vs. mechanical HDD) are **Grade 0 (Incompatible / Not a Substitute)**.
   - Differentiated **Grade 3 (Direct Substitute / Drop-in Peer)** from **Grade 2 (Acceptable Category Alternative)** and **Grade 0 (Incompatible / Not Relevant)**.

4. **Resolution of Cohen's Weighted Kappa & Grade -1 Handling:**
   - Clarified that Grade -1 (Insufficient Information) is a non-ordinal quarantine flag, not a continuous rank.
   - Mandated a **pre-Kappa specification resolution step** so that all items are mapped to $\{0, 2, 3\}$ before computing quadratic weighted Kappa.
   - Explicitly defined the ordinal distance mapping ($k=3$ levels: Grade $0 \to 1$, Grade $2 \to 2$, Grade $3 \to 3$).

5. **Substitutability Symmetry vs. Directed Asymmetry:**
   - Clarified conditions under which substitutability is symmetric (direct peers in identical tiers) vs. asymmetric (upsell/downsell, budget-to-flagship jumps, interface mismatches).
   - Provided support for directed adjudication ($r(A \to B) \ne r(B \to A)$) where asymmetry exists, prohibiting automatic label duplication without validation.

6. **Mitigation (Not Elimination) of Lexical Bias:**
   - Accurately characterized lexical bias as mitigated by physical compatibility rules and cross-vendor pairs, while acknowledging remaining catalog limitations (sparse descriptions, unobserved hardware specs).

7. **Updated Document Status:**
   - Marked as ready for human annotation and implementation planning, subject to team sign-off on the remaining policy decisions.

---

## Revision 1.1.3 — Protocol, Schema, and Statistical-Procedure Clarifications

**Not documentation-only:** Revision 1.1.3 introduced substantive **protocol,
schema, generator, and statistical-procedure changes** — the per-reviewer
asymmetry flags (`reviewer_1_is_asymmetric` / `reviewer_2_is_asymmetric`), the
per-reviewer flow-exclusivity rule (superseding Rev 1.1.2's per-pair rule),
original-flag-based κ stratum assignment, the binding two-tier Kappa-input rule
(original independent reviewer grades for pairs without Grade -1, and
independently obtained per-reviewer resolved_pre_kappa grades for pairs that
underwent Grade -1 clarification; consensus and adjudicated grades are strictly
prohibited as Kappa inputs), the controlled Grade -1 external-evidence
exception and directed affected-direction policy (reassessing only the affected
directed judgment by default, with per-direction resolved_pre_kappa schema),
the deferred bootstrap/CI policy, and a generator default
generation version of `"1.1.3"`. **Historical explanation:** despite these
changes, the existing `annotation_pairs_v1.json` was deliberately **not
regenerated at the time of this revision** — it keeps
`dataset_version: "1.1.2"` and may lack the new flag keys until a
deliberate regeneration with explicit `--overwrite` (never automatic; §5.3).
The catalog snapshot is untouched, and all annotation fields remain null.

1. **Pair-Level Dependence Acknowledged (Statistical, §4.3 item 4):**
   - Earlier wording described units within a Kappa stratum as independent of
     each other. That over-claimed: different unordered pairs can share the
     same product (A–B, A–C, A–D share A), so pair-level observations are
     **positively correlated through shared products** (product clusters).
   - Kappa point estimation on the paired reviewer ratings remains valid, but
     the nominal $n$ overstates effective information. **No claim of complete
     statistical independence is made anywhere.**
   - Confidence intervals, if reported, must use a **product-cluster-aware
     bootstrap** (resampling products, regenerating their pair units) or
     another justified clustered method; naive iid bootstrap on pair units is
     not permitted. **No invented statistical guarantees** — bootstrap
     intervals are approximate and always reported with their method.

2. **n ≥ 15 Stratum Gate Interpretation (§4.3 item 4):**
   - Strata with $n < 15$: actual sample size is reported; Kappa is reported
     only if meaningful and **explicitly labeled "exploratory"**; the
     acceptance decision is recorded as **"insufficient evidence"** and such a
     stratum is recorded as **not passed** — never treated as passing the
     0.80 threshold. The **0.80 threshold itself is unchanged**.

3. **Hardware Compatibility Evidence Standard (§3.2):**
   - New standard clarifying that sharing a socket/interface/form factor is
     **necessary but never sufficient** for a drop-in (Grade 3) judgment:
     AM4 socket fitting does not prove BIOS support; M.2 is a connector, not a
     protocol (SATA vs. NVMe); DDR generation must match the motherboard; PSU
     wattage and power connectors matter across power tiers.
   - Reviewers use **Grade -1** when missing information materially prevents a
     reliable judgment, never invent technical specifications, and document
     the missing evidence in the rationale.

4. **Asymmetry-Flag Agreement Reported Separately (§4.3):**
   - Agreement on the binary `is_asymmetric` decision is a nominal (binary)
     classification problem and is reported as its own statistic:
     **Cohen's unweighted kappa $\kappa_{bin}$** plus raw percentage
     agreement — always separate from the ordinal
     $\kappa_w$ (quadratic weighted). The two statistics cover overlapping but
     non-identical unit sets.

### Protocol Consistency Audit (final pass within Rev 1.1.3)

5. **Reviewer-Specific Asymmetry Flags (Critical fix, §4.2, §5.2):**
   - The original §4.3 required $\kappa_{bin}$ on the binary asymmetry
     decision, but the schema had only one **shared** `is_asymmetric` field —
     an inconsistency (two raters cannot be compared on a field they share).
   - Added two independent reviewer fields: `reviewer_1_is_asymmetric` and
     `reviewer_2_is_asymmetric` (both null at generation). Each reviewer
     records their own classification **before** choosing their grading flow,
     without seeing or copying the other reviewer's decision. The shared
     `is_asymmetric` is now defined as the **final resolved pair
     classification**, populated only after reviewer agreement or
     adjudication, and it determines the compiled ground-truth structure.
   - **Schema migration note:** the existing `annotation_pairs_v1.json` was
     generated before these fields existed and was **not rebuilt**; its pairs
     may lack the flag keys until a deliberate pre-annotation regeneration
     (§5.3). Generator, config, invariant checks, and tests are updated
     accordingly.

6. **Kappa Inputs Restricted to Independent Reviewer Values (§4.3):**
   - Binding clarification with an explicit five-step order of operations:
     independent annotation → Grade -1 resolution → agreement analysis →
     adjudication → ground-truth compilation. Consensus (`adjudicated_grade`)
     and adjudicated `directed_grades` are now explicitly prohibited as
     Kappa inputs.
   - **Two-tier κ_w input policy:** pairs without Grade -1 are compared on
     their **original independent grades/flags**; pairs that completed the
     Grade -1 clarification are compared on each reviewer's independently
     obtained **`resolved_pre_kappa`** grade (originals preserve exactly as
     submitted and never serve as κ_w inputs for those pairs). Stratum
     assignment always uses the **original reviewer asymmetry flags**.

7. **SATA ↔ NVMe Directionality Is Buyer-Intent, Not a Universal Rule
   (§3.2, §4.2, §5.2):**
   - Directional outcomes must never be assigned automatically per protocol;
     they depend on compatibility evidence (including whether the buyer's
     platform supports the candidate interface) and buyer context, with
     Grade -1 when missing evidence materially prevents judgment.

8. **Bootstrap Deferred (§4.3):**
   - The first evaluation implementation reports only: per-stratum point
     estimates, sample sizes, raw confusion matrices, and the
     shared-product dependence acknowledgment. **No confidence intervals are
     implemented**; the product-cluster-aware bootstrap remains documented
     future work and must not be implemented until fully specified.

### Final Protocol Consistency Fix (Rev 1.1.3 completion pass)

9. **Flow exclusivity is per reviewer, not globally per pair (§4.2, §5.2):**
   the mixed disagreement case (`reviewer_1_is_asymmetric = false` with a
   filled `reviewer_1_grade` alongside `reviewer_2_is_asymmetric = true` with
   filled `reviewer_2_directed_grades`) is explicitly valid; each reviewer's
   scalar/directed exclusivity follows their own flag. Added a dedicated
   schema example (CAT5_P030_P031). The final resolved `is_asymmetric`
   determines the authoritative ground-truth compilation structure only.

10. **Kappa strata assigned from ORIGINAL reviewer flags (§4.3, item 4):**
    both `false` → scalar stratum; both `true` → directional strata (matching
    directions); disagreement → excluded from all ordinal strata and counted
    only in κ_bin. The final resolved `is_asymmetric` is never used for
    κ_w stratum assignment (it does not exist at agreement-analysis time).

11. **Grade -1 controlled external-evidence exception (§3.2, §4.3, item 2):**
    external manufacturer/OEM sources may be consulted **only** during the
    specification-clarification quarantine step, with a recorded
    `source_name` / `source_url` / `checked_specification` /
    `clarification_outcome`; specifications are never invented or silently
    added, and original catalog evidence stays distinguishable from external
    clarification evidence in rationales. The earlier "checking OEM
    datasheets" phrasing is superseded by this controlled definition.

12. **Generator default version = `"1.1.3"` (§5.3):** a new generation under
    the current design carries `dataset_version: "1.1.3"`. The existing
    on-disk dataset remains at `"1.1.2"` and is never overwritten
    automatically — replacement requires the explicit `--overwrite` safeguard.

---

## Revision 1.1.2 — Final Pre-Annotation Corrections

Consolidated corrections applied immediately before human annotation begins
(this revision bumps the document to version 1.1.2; per the versioning scheme
in Section 5.3, datasets generated under it carry `dataset_version: "1.1.2"`).

1. **Kappa Acceptance Gate Confirmed at $\kappa_w \ge 0.80$ (unchanged):**
   - A process note stated the acceptance threshold as 0.70 -- incorrectly; the agreed threshold remains
     **Cohen's Quadratic Weighted Kappa $\ge 0.80$**. This document, the machine-readable configuration
     (`evaluation/config/evaluation_config.json` →
     `agreement.kappa_accept_threshold`), and the annotation legend all state
     0.80. The threshold was never silently changed: 0.80 is the original and
     only accepted value.
2. **Directional Reviewer Annotation Schema (asymmetric pairs):**
   - Scalar `reviewer_1_grade` / `reviewer_2_grade` fields are insufficient
     for asymmetric pairs (two different directional grades). Added
     per-reviewer directed annotation blocks:
     `reviewer_1_directed_grades` and `reviewer_2_directed_grades`, each
     holding independent `{a_to_b, b_to_a}` `{grade, rationale}` entries.
   - **[SUPERSEDED by Revision 1.1.3]** The scalar flow (symmetric) and the
     directed flow (asymmetric) were, under this revision (1.1.2), mutually
     exclusive **per pair**. The current binding rule is **flow exclusivity
     per reviewer**: each reviewer's own scalar and directed fields are
     exclusive according to **their own original asymmetry flag**
     (`reviewer_N_is_asymmetric`), and mixed reviewer flows are valid when
     the two flags disagree. The pair-level resolution (`is_asymmetric`)
     determines the authoritative ground-truth compilation structure only.
     Section 5.2 defines the current rule.

3. **Grade 3 Terminology Clarified — Drop-In Replacement vs. Purchase Alternative:**
   - **Drop-In Replacement:** physically interchangeable on the customer's
     existing platform (same socket/interface/form-factor ecosystem); no
     additional purchases required.
   - **Purchase Alternative:** serves the same hardware role but may require
     moving to a different platform/family (e.g., AM4 → LGA1700 implies a new
     motherboard and possibly new RAM).
   - **Documented policy change:** the previously listed cross-platform CPU
     example (AMD Ryzen 5 5600 ↔ Intel Core i5-12400F) as Grade 3 was
     inconsistent with Grade 3's own "same socket" criterion. It is
     reclassified as **Grade 2 (Purchase Alternative)**. Cross-platform,
     non-interchangeable hardware is never described as a drop-in replacement.
     Cross-vendor examples remain valid for Grade 3 only where the physical
     interface is standardized and interchangeable (GPUs, PSUs, same-DDR RAM,
     same-interface storage).

---

## Terminology: Drop-In Replacement (Grade 3) vs. Purchase Alternative (Grade 2)

| Term | Physical interchangeability | Platform move required? | Typical grade |
|---|---|---|---|
| **Drop-In Replacement** | Yes — same socket/interface/family standard (AM4↔AM4, LGA1700↔LGA1700, DDR4↔DDR4, NVMe↔NVMe, PCIe GPU↔PCIe GPU, ATX PSU↔ATX PSU, same cooler mounting) | No | **3** |
| **Purchase Alternative** | No — same role, different platform/family (AM4 CPU ↔ LGA1700 CPU, DDR4 RAM ↔ DDR5 RAM) | Yes (new motherboard / platform parts) | **2** |

Rule: a Grade 3 label asserts the buyer could swap the products with **no
additional compatible-parts purchases**. Any alternative that implicitly
requires a platform move is at most **Grade 2**, regardless of role equivalence.

---

## 1. Executive Summary & Problem Context

The Gearix platform is an e-commerce hardware marketplace composed of:
1. An **ASP.NET Core 9** backend API (`Shopify.Api`, `Shopify.Application`, `Shopify.Domain`, `Shopify.Infrastructure`).
2. A **SQL Server** database with an initial migration (`20261015140239_InitialCreate`).
3. A **Python FastAPI** recommendation service (`recommendation-service`) running on Python 3.12 with `scikit-learn`, `pydantic`, and `httpx`.

In **Level 1**, the Python recommendation service implemented Content-Based Filtering using TF-IDF tokenization and Cosine Similarity over product features (`name`, `description`, `categoryId`). The ASP.NET API serves as the single source of truth for product data via `GET /api/Product`.

In **Level 1.1**, our goal is to build an **offline evaluation framework** to measure the accuracy, retrieval quality, coverage, and diversity of Similar Products recommendations without real user interaction data (clicks, purchases, cart additions, or explicit ratings).

This document establishes:
- A complete **audit of the 50 hardware products** in the live catalog.
- Category breakdown and query eligibility constraints for $K=3$ and $K=5$.
- A **strict 4-tier relevance grading scheme** reflecting hardware substitutability.
- A **human-in-the-loop review protocol** over 139 unique unordered pairs with directed branch support.
- An **offline evaluation dataset schema** with actual product examples.
- Mathematical definitions and boundary-case handling for **Precision@K**, **Recall@K**, **Catalog Coverage**, and **Intra-List Diversity (ILD)**.
- A **baseline experiment protocol** for evaluating the current TF-IDF model and benchmarking future iterations.

---

## 2. Product Catalog & Data Quality Audit

An inspection was conducted against the product catalog fetched directly from the ASP.NET Core API (`GET /api/Product`).

### 2.1 Catalog Overview & Taxonomy

| Metric | Verified Value | Observation |
|---|---|---|
| **Total Products** | `50` | Full catalog loaded into memory. |
| **Total Categories** | `8` | Categories are numbered `1` through `8`. |
| **Average Category Size** | `6.25` products | Min: 4 (Laptops), Max: 8 (CPUs, GPUs). |
| **Available Product Fields** | `6` | `id`, `name`, `price`, `description`, `stockQuantity`, `categoryId`. |
| **Missing / Null Descriptions** | `0` (0.0%) | All 50 items have valid descriptions. |
| **Invalid / Zero Prices** | `0` (0.0%) | Prices range from $900.00 to $52,000.00. |
| **Out-of-Stock Items** | `0` (0.0%) | Current database stock ranges from 2 to 20 units. |
| **Exact Name Duplicates** | `0` (0.0%) | All 50 product names are unique. |

### 2.2 Category Breakdown & Query Eligibility Analysis

For a query product $q$ in category $c$, the pool of alternative candidate products within that same category is $N_c - 1$. 

To evaluate Top-$K$ recommendations without forcing the recommender to return cross-category items, the category must satisfy:
$$N_c - 1 \ge K \iff N_c \ge K + 1$$

| Cat ID | Domain Name | Count ($N_c$) | Alternative Pool ($N_c - 1$) | Eligible for $K=3$? ($N_c \ge 4$) | Eligible for $K=5$? ($N_c \ge 6$) | Hardware Generations & Subtypes Present |
|:---:|:---|:---:|:---:|:---:|:---:|:---|
| **1** | **CPUs** | 8 | 7 | **Yes (8 queries)** | **Yes (8 queries)** | AMD AM4 (Zen 3), AMD AM5 (Zen 4, 3D V-Cache), Intel LGA1700 (12th/13th Gen) |
| **2** | **GPUs** | 8 | 7 | **Yes (8 queries)** | **Yes (8 queries)** | AMD RDNA 3 (RX 7600/7700XT/7800XT), NVIDIA Ada (RTX 4060/4060Ti/4070/4070S/4080S) |
| **3** | **RAM** | 6 | 5 | **Yes (6 queries)** | **Yes (6 queries)** | DDR4 (8GB, 16GB), DDR5 (32GB) |
| **4** | **Motherboards** | 7 | 6 | **Yes (7 queries)** | **Yes (7 queries)** | AMD AM4 (B550), AMD AM5 (B650, X670E), Intel LGA1700 (B760) |
| **5** | **Storage** | 7 | 6 | **Yes (7 queries)** | **Yes (7 queries)** | 2.5" SATA SSD, M.2 PCIe 3.0 NVMe, M.2 PCIe 4.0 NVMe, 3.5" SATA HDD |
| **6** | **PSUs** | 5 | 4 | **Yes (5 queries)** | **No** ($4 < 5$) | 550W – 1000W; 80 PLUS Bronze & Gold; Non/Semi/Fully modular |
| **7** | **Coolers** | 5 | 4 | **Yes (5 queries)** | **No** ($4 < 5$) | Single/Dual Tower Air Coolers, 240mm/360mm AIO Liquid Coolers |
| **8** | **Laptops** | 4 | 3 | **Yes (4 queries)** | **No** ($3 < 5$) | Mid-range to premium 15" gaming laptops |
| **Total** | | **50** | | **50 Eligible Queries** | **36 Eligible Queries** (Cats 1–5 only) | |

### 2.3 Detailed Data Quality Findings

1. **Description Informativeness & Token Length:**
   - Descriptions range from **99 to 136 characters** ($\mu = 117.8$ chars, $\sigma \approx 10.4$ chars).
   - Descriptions contain high-signal technical keywords:
     - CPU: core/thread count, architecture, socket (AM4, AM5, LGA1700).
     - GPU: VRAM capacity and type (8GB GDDR6, 12GB/16GB GDDR6X), architecture, resolution target (1080p, 1440p).
     - RAM: generation (DDR4, DDR5), form factor, capacity.
     - Motherboard: chipset (B550, B650, X670E, B760), socket, memory generation, form factor (ATX, Micro ATX).
     - Storage: form factor (2.5", M.2), interface (SATA, PCIe 3.0, PCIe 4.0), capacity (500GB, 1TB, 2TB).
     - PSU: wattage (550W, 650W, 750W, 850W, 1000W), rating (80 PLUS Bronze, Gold), modularity.
     - Cooler: type (air tower, liquid AIO), radiator size (240mm, 360mm).
2. **Near-Duplicate Products & SKU Variants:**
   - While no exact duplicates exist, legitimate SKU variants exist:
     - *ID 1* (`AMD Ryzen 5 5600`) vs. *ID 2* (`AMD Ryzen 5 5600X`).
     - *ID 18* (`Corsair Vengeance LPX 16GB DDR4`) vs. *ID 19* (`Corsair Vengeance LPX 8GB DDR4`).
     - *ID 32* (`Samsung 980 1TB NVMe SSD`) vs. *ID 33* (`Samsung 980 500GB NVMe SSD`).
     - *ID 14* (`NVIDIA GeForce RTX 4070 12GB`) vs. *ID 15* (`NVIDIA GeForce RTX 4070 SUPER 12GB`).
   - These are direct SKU variants and must be labeled as **Grade 3 (Highly Relevant)** direct substitutes.
3. **Missing Structured Fields & Schema Gaps:**
   - **No Brand Column:** Brand names are embedded only as text tokens in `name` and `description`.
   - **No Structured Specifications:** There are no typed columns for hardware specs (e.g. `Socket`, `MemoryType`, `Wattage`, `FormFactor`).
   - **No Category Name:** The backend API exposes `categoryId` (int) without a category name string.
   - **No Image URLs or User Interaction Tables:** Evaluators cannot rely on visual or behavioral data.

---

## 3. Ground Truth Strategy for Similar Products

### 3.1 Defining "Similar Products" in Gearix: Strict Substitutability

In hardware e-commerce, **Similar Products means functional substitutes** that a buyer could realistically purchase instead of the item being viewed.
- **Similar Product:** A substitute that satisfies the same physical, electrical, and functional requirements in a PC build.
- **Complementary Product:** An accessory or compatible part from another category (e.g., CPU ↔ Motherboard, or GPU ↔ PSU). Cross-category recommendations in a Similar Products task are strictly non-relevant ($\text{grade} = 0$).
- **Same-Category Incompatible Products:** Items sharing a `categoryId` but differing in physical socket, memory standard, form factor, or wattage tier cannot substitute for one another. They must **NOT** be labeled as relevant merely because they share a category ID.

### 3.2 4-Tier Relevance Grading System

We establish a graded relevance scale $r \in \{3, 2, 0, -1\}$:

```
Relevance Scale:
┌──────────┬──────────────────────────┬────────────────────────────────────────────────────────┐
│ Grade    │ Label                    │ Semantic Definition                                    │
├──────────┼──────────────────────────┼────────────────────────────────────────────────────────┤
│ 3        │ Highly Relevant          │ Direct substitute: same hardware role, compatible      │
│          │                          │ socket/platform/generation, close price/tier bracket.  │
├──────────┼──────────────────────────┼────────────────────────────────────────────────────────┤
│ 2        │ Relevant                 │ Category alternative: same hardware role and compatible│
│          │                          │ platform, but differs in tier, capacity, or speed.     │
├──────────┼──────────────────────────┼────────────────────────────────────────────────────────┤
│ 0        │ Not Relevant             │ Incompatible platform, physically non-substitutable,    │
│          │                          │ extreme tier mismatch, or cross-category.              │
├──────────┼──────────────────────────┼────────────────────────────────────────────────────────┤
│ -1       │ Insufficient Information │ Attributes/description lack sufficient specs to decide │
│          │                          │ (MUST be resolved during review; banned from eval).    │
└──────────┴──────────────────────────┴────────────────────────────────────────────────────────┘
```

#### Detailed Hardware Substitution Rules per Category:

1. **Category 1 (CPUs):**
   - **Socket Compatibility is a Hard Gate:** An AM4 CPU (Ryzen 5 5600) cannot fit an AM5 or LGA1700 motherboard.
   - *Grade 3 (Drop-In Replacement, same socket):* Same socket **AND** close performance/price tier (e.g., Ryzen 5 5600 ↔ Ryzen 5 5600X; i5-12400F ↔ i5-13400F).
   - *Grade 2 (Purchase Alternative, cross-platform):* Cross-brand direct budget peer for an undecided builder (e.g., Ryzen 5 5600 [AM4] ↔ i5-12400F [LGA1700]) — same hardware role, but substituting requires a motherboard (and often RAM) change; **not a drop-in replacement**.
   - *Grade 2 (Same-Socket Upgrade/Downgrade):* Same socket, but substantial tier jump (e.g., Ryzen 5 5600 [6-core, $4,500] ↔ Ryzen 7 5800X [8-core, $7,500]).
   - *Grade 0 (Incompatible):* Socket mismatch with extreme price/tier divergence (e.g., Ryzen 5 5600 [AM4, $4,500] ↔ Ryzen 9 7950X [AM5, $24,000]; or Intel Core i7-13700K ↔ Ryzen 5 5600).

2. **Category 2 (GPUs):**
   - *Grade 3 (Direct Substitute):* Same target resolution class (1080p, 1440p, 4K) and price ratio $R = \frac{\max(P_Q, P_C)}{\min(P_Q, P_C)} \le 1.6$.
     - Examples: RTX 4060 8GB ($18k) ↔ RX 7600 8GB ($15k); RTX 4070 12GB ($29k) ↔ RX 7800 XT 16GB ($31k); RTX 4060 ↔ RTX 4060 Ti.
   - *Grade 2 (Adjacent Tier):* Adjacent performance tier with $1.6 < R \le 2.2$ (e.g., RTX 4060 [$18k] ↔ RX 7700 XT [$26k] or RTX 4070 [$29k]).
   - *Grade 0 (Extreme Tier Mismatch):* Distant tier with $R > 2.2$ (e.g., RTX 4060 8GB [$18k] ↔ RTX 4080 SUPER 16GB [$52k]). A customer shopping for an entry-level 1080p card cannot substitute a flagship $52,000 GPU.

3. **Category 3 (RAM):**
   - **DDR Generation is a Hard Physical Gate:** DDR4 and DDR5 memory modules have different physical notch positions, pin counts, and operating voltages. A DDR4 motherboard physically rejects DDR5 RAM.
   - *Grade 3 (Direct Substitute):* Same DDR generation and identical capacity (e.g., Corsair Vengeance LPX 16GB DDR4 ↔ Kingston Fury Beast 16GB DDR4; Corsair Vengeance 32GB DDR5 ↔ Kingston Fury Beast 32GB DDR5).
   - *Grade 2 (Capacity Alternative within Same Generation):* Same DDR generation, but different capacity (e.g., Corsair LPX 8GB DDR4 ↔ Corsair LPX 16GB DDR4; Corsair 32GB DDR5 ↔ G.Skill Trident 32GB DDR5 with premium RGB).
   - *Grade 0 (Physical Incompatibility):* **DDR4 ↔ DDR5 is Grade 0.** Recommending DDR5 RAM to a user looking at DDR4 RAM is a defective recommendation because it cannot physically plug into their system.

4. **Category 4 (Motherboards):**
   - **Socket is a Hard Gate:** A buyer shopping for a B550 (AM4) motherboard has or intends to buy an AM4 CPU. Recommending an Intel LGA1700 or AMD AM5 motherboard is useless as a replacement.
   - *Grade 3 (Direct Substitute):* Same CPU socket and same chipset tier (e.g., ASUS PRIME B550M-A ↔ Gigabyte B550 AORUS ELITE V2 ↔ MSI B550M PRO-VDH).
   - *Grade 2 (Form Factor / Feature Step within Same Socket):* Same socket, but ATX vs. Micro-ATX or budget vs. enthusiast chipset.
   - *Grade 0 (Incompatible Socket):* AM4 (B550) ↔ AM5 (B650/X670E) is **Grade 0**; AM4 (B550) ↔ Intel LGA1700 (B760) is **Grade 0**.

5. **Category 5 (Storage):**
   - *Grade 3 (Direct Substitute):* Same interface and form factor with capacity ratio $\le 2\times$.
     - Examples: Samsung 980 1TB NVMe M.2 ↔ WD Blue SN580 1TB NVMe M.2 ↔ Kingston NV2 1TB NVMe M.2.
   - *Grade 2 (Interface / Generation Alternative):* M.2 NVMe PCIe 3.0 vs. PCIe 4.0, or 2.5" SATA SSD ↔ M.2 NVMe SSD (both are high-speed solid state storage).
   - *Grade 0 (Not a Substitute):* **3.5" Mechanical HDD ↔ High-Speed NVMe M.2 SSD.** A Seagate Barracuda 2TB 3.5" mechanical spinning drive serves bulk archival storage and is not a functional substitute for an ultra-fast M.2 NVMe OS/gaming drive.

6. **Category 6 (Power Supplies):**
   - *Grade 3 (Direct Substitute):* Wattage delta $|W_Q - W_C| \le 150\text{W}$ and matching form factor (e.g., Corsair CV550 550W ↔ Cooler Master MWE 650W; Corsair RM750e 750W ↔ XPG Core Reactor 850W).
   - *Grade 2 (Tier Step):* Wattage delta $151\text{W} \le |W_Q - W_C| \le 250\text{W}$ or Gold vs. Bronze efficiency step.
   - *Grade 0 (Extreme Wattage Mismatch):* Wattage delta $> 250\text{W}$ (e.g., Corsair CV550 550W ↔ Corsair RM1000x 1000W). A 550W PSU cannot support a 1000W workstation build, and a $10,500 1000W supply is not a valid substitute for a $2,500 budget supply.

7. **Category 7 (Coolers):**
   - *Grade 3 (Direct Substitute):* Same cooling architecture and close thermal capacity (e.g., Noctua NH-D15 Dual Tower Air ↔ Thermalright Peerless Assassin 120 SE Dual Tower Air; Cooler Master ML240L 240mm AIO ↔ Corsair H150i 360mm AIO).
   - *Grade 2 (Air vs. Liquid Cross-Step):* High-end Air Cooler ↔ Mid-range 240mm AIO Cooler.
   - *Grade 0 (Severe Mismatch):* Budget single-tower air cooler (DeepCool AG400, $1,200) ↔ Premium 360mm RGB liquid cooler (Corsair iCUE H150i, $11,500). $10\times$ price delta and incompatible case mounting requirements.

8. **Category 8 (Laptops):**
   - *Grade 3 (Direct Substitute):* Gaming laptops with price ratio $R \le 1.35$ (e.g., ASUS TUF Gaming F15 [$42k] ↔ Dell G15 [$45k] ↔ HP Victus 15 [$35k]).
   - *Grade 2 (Budget Step):* Gaming laptops with $R > 1.35$ (e.g., Dell G15 [$45k] ↔ Lenovo IdeaPad Gaming 3 [$28k]).

#### Hardware Compatibility Evidence Standard (applies to all categories):

Shared platform identifiers alone are **necessary but never sufficient evidence** for
a drop-in (Grade 3) judgment. Socket numbers, slot names, and form factors name an
*interface family*; actual drop-in compatibility additionally depends on support
infrastructure that may differ between two products sharing the same identifier:

1. **Same socket ≠ guaranteed drop-in (CPUs):** two AM4 (or LGA1700) CPUs can both fit
   the socket while the motherboard requires a **BIOS/UEFI update** (or does not support
   the CPU at all, depending on chipset and board revision). A Grade 3 CPU judgment may
   therefore rest only on same-socket + same-generation/family evidence visible in the
   catalog; if the catalog gives no family/generation support evidence, the safer call is
   Grade 2 or the rules below apply.
2. **M.2 form factor ≠ protocol match (SSDs):** M.2 is a *connector*, not a protocol.
   An M.2 SSD may drive **SATA** or **NVMe (PCIe)**; slot and drive protocol must both
   match. "Same interface" claims must mean same protocol (SATA↔SATA, NVMe↔NVMe),
   and reviewers must not infer protocol from form factor or physical width alone.
   Whether the **buyer's platform slot supports the candidate protocol** is part of the
   same decision: if the catalog does not establish it and it materially affects the
   judgment, **Grade -1** applies (see §4.2's Interface / Bus Asymmetry note —
   directional outcomes must never be assumed per protocol automatically).
3. **RAM standard match ≠ motherboard support:** DDR generation must match (DDR4 vs.
   DDR5 is physically and electrically keyed differently), and the board/memory family
   must support the generation and module type; a Grade 3 RAM judgment requires
   same DDR generation + same form factor, never capacity tiering alone.
4. **PSU wattage and connectors:** where the pair spans power-tier differences, adequate
   **wattage headroom** and the required **power connectors** (EPS, PCIe power, modern
   12V-2×6/12VHPWR) must be considered; a supply that cannot power the candidate is not
   a substitute.

Evidence-handling rules for reviewers:

- **Grade -1 usage:** when the available catalog information **materially prevents a
  reliable compatibility judgment** on a decision point (e.g., BIOS support, protocol,
  DDR generation, connector availability), the reviewer tags Grade -1
  ("Insufficient Information") rather than guessing. Grade -1 entries are later resolved
  by the specification-clarification step into $\{0, 2, 3\}$ before Kappa (Section 4.3).
- **Never invent specifications.** Reviewers must not assume a BIOS revision, a protocol,
  a DDR generation, a connector, or any unsupported spec value. Judgments are grounded
  only in information actually present in the frozen catalog snapshot — **except for the
  single controlled exception**: the Grade -1 specification-clarification step (§4.3,
  item 2) may consult external manufacturer/OEM sources, with a recorded
  `source_name` / `source_url` / `checked_specification` / `clarification_outcome`, and
  the evidence class (original catalog vs. external clarification) must stay
  distinguishable in the reviewer rationale. Specifications are never silently added
  to the catalog snapshot itself.
- **Document missing evidence in the rationale.** Every Grade -1 (and any grade resting
  on partial compatibility evidence) must state, in the reviewer rationale, *which*
  decision point lacked evidence and why the information materially matters.
- The catalogue-level version of this limitation is already recorded in §3.4
  ("Unobserved Hardware Attributes"); this standard defines how reviewers behave when
  that limitation binds.

---

### 3.3 Impact of Strict Substitutability on Binary Precision@K and Recall@K

Distinguishing direct substitutes from incompatible items fundamentally shapes evaluation metrics:
- **Binary Relevance Threshold ($\tau$):**
  - **Permissive Mode ($\tau = 2$):** $\text{rel}(q, c) = 1 \iff \text{grade}(q, c) \ge 2$. Accepts both Grade 3 (direct substitutes) and Grade 2 (compatible category alternatives). Incompatible products (DDR4 ↔ DDR5, AM4 ↔ AM5) receive $\text{grade}=0$ and directly penalize the metric.
  - **Strict Mode ($\tau = 3$):** $\text{rel}(q, c) = 1 \iff \text{grade}(q, c) == 3$. Measures whether recommendations are true drop-in replacements.
- **Impact on Recall@K Denominator ($|\text{Rel}(q)|$):**
  - When incompatible items are correctly assigned Grade 0, the total relevant pool $|\text{Rel}(q)|$ shrinks to only true substitutes (e.g., an AM4 CPU has exactly 2 other AM4 CPUs in the catalog).
  - This prevents Recall@K from penalizing an algorithm for failing to recommend physically incompatible items.

---

### 3.4 Mitigation of Lexical Bias & Remaining Limitations

A known methodological challenge in rule-based evaluation of TF-IDF models is **lexical bias**: if ground-truth rules extract text tokens (`"AM4"`, `"DDR4"`, `"NVMe"`, `"650W"`), they may inadvertently reward TF-IDF for purely lexical co-occurrences rather than true semantic matching.

#### Active Mitigations:
1. **Engineering Compatibility Constraints:** Rules enforce physical pinouts, electrical voltage, bus standards, and thermal envelopes rather than relying on term frequencies.
2. **Cross-Vendor Functional Equivalence:** Rules explicitly pair direct competitors using completely disjoint branding vocabularies (e.g., AMD Ryzen 5 5600 ↔ Intel Core i5-12400F; NVIDIA RTX 4060 ↔ AMD Radeon RX 7600).
3. **Independent Human Validation:** Independent human annotation breaks automated rule tautology.

#### Remaining Limitations:
- **Catalog Description Sparsity:** Because catalog descriptions are concise marketing text ($\mu = 117.8$ characters), both the heuristics and the human reviewers depend on the same visible vocabulary. Lexical bias is **mitigated**, but cannot be fully eliminated.
- **Unobserved Hardware Attributes:** Critical engineering specifications (e.g., motherboard VRM power phases, memory CAS latencies, cooler noise levels [dBA], PSU ripple suppression) are absent from descriptions. Both human ground truth and TF-IDF models operate on an incomplete specification subspace.

---

## 4. Human Annotation Protocol & Pair Counting

### 4.1 Exact Pair Counting: Unordered vs. Directed Pairs

We distinguish clearly between **unique unordered pairs** for human annotation and **directed query-candidate relationships** for evaluation:

$$\text{Unique Unordered Intra-Category Pairs (Human Workload)} = \sum_{i=1}^{8} \frac{N_i(N_i - 1)}{2} = \mathbf{139}$$

$$\text{Directed Intra-Category Relationships (Evaluation Index)} = \sum_{i=1}^{8} N_i(N_i - 1) = \mathbf{278}$$

$$\text{Unique Unordered Cross-Category Pairs (Axiomatically Grade 0)} = \frac{50 \times 49}{2} - 139 = 1,225 - 139 = \mathbf{1,086}$$

$$\text{Directed Cross-Category Relationships (Axiomatically Grade 0)} = (50 \times 49) - 278 = 2,450 - 278 = \mathbf{2,172}$$

#### Detailed Breakdown by Category:

| Category ID | Category Name | Items ($N_i$) | Unordered Pairs $\{p_i, p_j\}$ (Human Review) | Directed Pairs $(q, c)$ (Evaluation Matrix) |
|:---:|:---|:---:|:---:|:---:|
| 1 | CPUs | 8 | $8 \times 7 / 2 = \mathbf{28}$ | $8 \times 7 = \mathbf{56}$ |
| 2 | GPUs | 8 | $8 \times 7 / 2 = \mathbf{28}$ | $8 \times 7 = \mathbf{56}$ |
| 3 | RAM | 6 | $6 \times 5 / 2 = \mathbf{15}$ | $6 \times 5 = \mathbf{30}$ |
| 4 | Motherboards | 7 | $7 \times 6 / 2 = \mathbf{21}$ | $7 \times 6 = \mathbf{42}$ |
| 5 | Storage | 7 | $7 \times 6 / 2 = \mathbf{21}$ | $7 \times 6 = \mathbf{42}$ |
| 6 | PSUs | 5 | $5 \times 4 / 2 = \mathbf{10}$ | $5 \times 4 = \mathbf{20}$ |
| 7 | Coolers | 5 | $5 \times 4 / 2 = \mathbf{10}$ | $5 \times 4 = \mathbf{20}$ |
| 8 | Laptops | 4 | $4 \times 3 / 2 = \mathbf{6}$ | $4 \times 3 = \mathbf{12}$ |
| **Intra-Category Total** | | **50** | **139 Unordered Pairs** | **278 Directed Pairs** |
| **Cross-Category Total** | | — | **1,086 Unordered Pairs** | **2,172 Directed Relationships** |
| **Complete Catalog Total** | | **50** | **1,225 Unordered Pairs** | **2,450 Directed Pairs** |

---

### 4.2 Handling Asymmetry in Hardware Substitutability

While hardware substitutability is frequently symmetric, buyer intent introduces notable **directional asymmetries**:

1. **Symmetric Cases (Direct Peers & Twins):**
   - Products occupying identical platform, form factor, and price/performance tiers are symmetric:
     $$\text{rel}(A \to B) = \text{rel}(B \to A)$$
   - Examples: RTX 4060 ↔ RX 7600; Ryzen 5 5600 ↔ Ryzen 5 5600X; Corsair 16GB DDR4 ↔ Kingston 16GB DDR4.
2. **Asymmetric Cases (Upgrade/Downgrade Intent & Form Factor Constraints):**
   - **Tier / Price Asymmetry (Upsell vs. Downsell):**
     - A customer viewing a budget entry product ($4,500 Ryzen 5 5600) may welcome a mid-tier upgrade option ($7,500 Ryzen 7 5800X) as a relevant alternative ($\text{rel} = 2$).
     - Conversely, an enthusiast viewing a flagship workstation processor ($24,000 Ryzen 9 7950X) would consider a budget 6-core processor an irrelevant downgrade ($\text{rel} = 0$).
   - **Interface / Bus Asymmetry:**
     - A customer viewing a 2.5" SATA SSD might happily accept a faster M.2 NVMe SSD as an upgrade alternative ($\text{rel} = 2$).
     - A user viewing a flagship 7000 MB/s NVMe SSD (Samsung 990 PRO) is unlikely to accept a 500 MB/s SATA SSD as an acceptable substitute ($\text{rel} = 0$).
     - **These are illustrative buyer-intent scenarios, not universal hardware rules.** A SATA-to-NVMe direction must **not** be automatically labeled Grade 2, nor the reverse direction Grade 0. Directionality depends on (a) the **available compatibility evidence** — e.g., whether the catalog establishes that the buyer's platform/slot actually supports the candidate protocol (SATA vs. NVMe over M.2) — and (b) the **buyer context** in the catalog's visible information. If the catalog does not establish platform/interface support and that missing information materially prevents a reliable judgment, reviewers use **Grade -1** (quarantined for specification clarification), per the Hardware Compatibility Evidence Standard (§3.2).
   - **Form Factor Clearance:**
     - A user viewing a 360mm AIO cooler can almost certainly mount a 240mm AIO in their case. A user viewing a 240mm AIO may have a compact chassis that physically cannot accommodate a 360mm radiator.

#### Protocol Rule:
- Reviewers annotate the canonical unordered pair $\{p_i, p_j\}$ **independently**:
  each reviewer must not see, discuss, or copy the other reviewer's
  classifications or grades.
- **Step 1 — per-reviewer asymmetry flag (before choosing any grading flow):**
  each reviewer independently records their own binary classification in their
  own field:
  - `reviewer_1_is_asymmetric` — Reviewer 1's decision (null at generation).
  - `reviewer_2_is_asymmetric` — Reviewer 2's decision (null at generation).
  `false` = the reviewer classifies the pair as symmetric; `true` = the reviewer
  identifies directional asymmetry. These two fields are the **only inputs** to
  the binary agreement statistic ($\kappa_{bin}$) and can never be derived from
  or copied into each other.
- **Step 2 — grading flow (per reviewer, based on their own flag):**
  - A reviewer whose own flag is `false` grades the pair once, filling only
    their own scalar `reviewer_N_grade` (+ `reviewer_N_rationale`).
  - A reviewer whose own flag is `true` grades both directions independently in
    their own `reviewer_N_directed_grades` block: $\text{rel}(p_i \to p_j)$
    (`a_to_b`) and $\text{rel}(p_j \to p_i)$ (`b_to_a`). That reviewer's own
    scalar `reviewer_N_grade` fields remain `null`.
  - **Exclusivity is per reviewer, not per pair:** each reviewer's scalar and
    directed fields are exclusive according to *their own* flag only, so two
    reviewers may legitimately use different flows on the same pair while
    their flags disagree. A valid disagreement case:
    `reviewer_1_is_asymmetric = false` with a filled `reviewer_1_grade`, alongside
    `reviewer_2_is_asymmetric = true` with filled `reviewer_2_directed_grades`
    (R2's scalar fields stay null). Neither reviewer's flow constrains the
    other's; the disagreement is resolved by the agreement statistics and
    adjudication, never by copying.
- **Final resolution — `is_asymmetric`:** the shared pair-level field is the
  **final resolved classification**, populated **only after** reviewer
  agreement (both per-reviewer flags equal) or adjudication of a flagged
  disagreement. It stays `null` while any flag is unresolved, and afterwards it
  determines which compiled ground-truth structure the pair feeds (Section 5.4):
  scalar grades for `false`, per-direction `directed_grades` for `true`.
  Dissenting per-reviewer flags are preserved in `reviewer_N_is_asymmetric`.
- **Labels must not be duplicated automatically** across directions or
  reviewers unless symmetry has been explicitly affirmed during review.

---

### 4.3 Annotation Workflow & Cohen's Weighted Kappa Protocol

```mermaid
flowchart TD
    Catalog[Frozen Catalog Snapshot N=50] --> PairGen[Generate 139 Unordered Intra-Category Pairs]
    PairGen --> Rev1[Reviewer 1: Independent Annotation — own asymmetry flag + own grades]
    PairGen --> Rev2[Reviewer 2: Independent Annotation — own asymmetry flag + own grades]
    Rev1 --> PreCheck{Any -1 Insufficient Info Flags?}
    Rev2 --> PreCheck
    PreCheck -->|Yes| Clarify[Specification Audit & Independent Reassessment -> resolved_pre_kappa]
    Clarify --> Kappa[Inter-Rater Agreement Analysis — Kappa inputs: resolved_pre_kappa for clarified pairs, original independent grades for non-flagged pairs; strata from ORIGINAL reviewer flags: both false -> scalar stratum; both true -> directional strata (matching directions); flags disagree -> EXCLUDED from ordinal kappa, counted in kappa_bin only]
    PreCheck -->|No| Kappa
    Kappa --> Threshold{Per-Stratum Gate: Kappa >= 0.80 — n >= 15 required}
    Threshold -->|No| Realign[Realign Guidelines & Re-annotate]
    Realign --> Rev1
    Threshold -->|Yes| Adj[Adjudicate Disagreements ONLY AFTER Agreement Analysis — incl. unresolved asymmetry flags]
    Adj --> FreezeUnordered[Save unordered_annotations_v1.json]
    FreezeUnordered --> Project[Compile Directed Relationships — final resolved is_asymmetric determines structure]
    Project --> FreezeGT[Save ground_truth_v1.json]
```

**Binding order of operations** (each step completes before the next begins; the
agreement analysis must never see consensus or adjudicated values):

1. **Independent annotation** — each reviewer records their own
   `reviewer_N_is_asymmetric` flag and their own grades + rationales, with no
   access to the other reviewer's entries.
2. **Resolve Grade -1** through the documented specification-clarification
   process (item 2 below) into $\{0, 2, 3\}$.
3. **Inter-rater agreement analysis** — $\kappa_w$ per stratum and
   $\kappa_{bin}$ on the reviewer-specific flags, computed from the reviewers'
   **original independent grades/flags only — for pairs without Grade -1**.
   Pairs that completed Grade -1 clarification enter the analysis through
   their per-reviewer **`resolved_pre_kappa`** grades (independently
   re-derived against the recorded clarification evidence; § item 2).
   **Strata are assigned by the
   pairwise comparison of the two ORIGINAL flags — never by the final resolved
   `is_asymmetric`** (which does not exist yet at this step): both flags
   `false` → the symmetric (scalar) stratum; both flags `true` → the
   directional strata (matching directions compared); flags disagree → the
   pair is **excluded from all ordinal strata** until adjudication and is
   counted only in $\kappa_{bin}$, the separately reported flag-agreement
   statistic.
4. **Adjudication of disagreements** — only **after** the agreement analysis is
   complete and recorded (diagram: gate passes first).
5. **Compile the final ground truth** from the adjudicated outputs; the final
   resolved `is_asymmetric` determines the compiled structure per pair (§5.4).

1. **Annotation Scale:** Reviewers assign $r \in \{3, 2, 0, -1\}$.
2. **Pre-Kappa Specification Clarification (Handling Grade -1):**
   - Grade -1 is a **quarantine flag** indicating missing catalog information, not an ordinal score.
   - If either reviewer marks $-1$, the pair is quarantined for a specification
     clarification step. This step is the **single, controlled exception** to
     the catalog-only evidence rule: **external manufacturer / OEM sources may
     be consulted only here**, never during ordinary annotation and never to
     supplement any other grade. The clarification record must capture:
     `source_name`, `source_url` (or document reference), the
     `checked_specification` that was missing, and the `clarification_outcome`
     (including the resolved grade). Specifications are **never invented or
     silently added** to the catalog snapshot, and the reviewer's rationale
     must **distinguish original catalog evidence from post-clarification
     external evidence** (e.g., "catalog: M.2 2280 module; clarification:
     vendor support list confirms NVMe protocol support").
   - **Unresolved -1 tags are strictly prohibited** from entering the Kappa calculation and final ground truth.
   - **Mixed Grade -1 outcome (one reviewer flags -1, the other assigns a
     concrete grade) — data lifecycle:**
     1. **Originals are preserved.** Both reviewers' original annotation
        values — including the quarantined -1 — remain in the pair record
        exactly as submitted and are **never overwritten or deleted**.
     2. **Evidence is recorded with provenance.** The external-clarification
        record (below) captures `source_name`, `source_url`,
        `checked_specification`, and `clarification_outcome`.
     3. **Reassessment is independent and applies to both reviewers.** The
        recorded evidence is presented to **each reviewer separately**:
        the flagged reviewer replaces their -1 with a concrete resolved grade
        derived from the evidence, and the non-flagged reviewer — who already
        holds a concrete grade — **independently re-derives their judgment**
        from the same evidence and may either retain or revise their original
        value, recording their basis either way. No cross-copying, no joint
        discussion.
     4. **Resolved pre-Kappa grades are stored separately.** Each reviewer's
        resolved concrete grade is recorded in the clarification record's
        per-reviewer `resolved_pre_kappa` entries — **never merged into the
        original annotation fields**, which keep their initial values
        (including -1). The κ_w comparison for the quarantined pair consumes
        these `resolved_pre_kappa` values, which are clearly defined,
        independently obtained, and explicitly tied to the recorded evidence.
     5. **No silent overwrites anywhere.** If a reviewer's resolved grade
        equals their original, the record states "retained"; if it differs,
        the record states "revised" with the reviewer's own basis.

   Example clarification record for the **mixed outcome** (illustrative,
   structure only):

   ```json
   {
     "pair_id": "CAT5_P030_P031",
     "grade_-1_clarification": {
       "flagged_by": "reviewer_1",
       "original_annotations_retained": true,
       "checked_specification": "whether the buyer's platform slot supports the candidate M.2 protocol (SATA vs NVMe)",
       "source_name": "Motherboard vendor official storage support list (example)",
       "source_url": "https://support.vendor.example.com/storage-compatibility",
       "clarification_outcome": "Slot documented as M.2 with SATA protocol support only; NVMe candidate requires a slot-change step-up.",
       "reassessment": "independent per reviewer",
       "resolved_pre_kappa": {
         "reviewer_1": {
           "from_grade": -1,
           "resolved_grade": 2,
           "status": "resolved",
           "basis": "Catalog evidence plus recorded vendor support list: NVMe is a relevant step-up alternative for a SATA buyer."
         },
         "reviewer_2": {
           "from_grade": 2,
           "resolved_grade": 2,
           "status": "retained",
           "basis": "Independently re-reviewed the recorded evidence; original catalog-based judgment unchanged."
         }
       },
       "evidence_class": "external_clarification"
     }
   }
   ```

   The `source_url` above is a **placeholder pattern** for documentation, not
   a real verified source; every real clarification record must contain a
   genuine, checkable reference.

   - **Directed (asymmetric) Grade -1 clarification and affected-direction policy:**
     When an asymmetric pair (where reviewers use directed annotation with separate `a_to_b` and `b_to_a` judgments) contains a Grade -1 in one or both directions, the clarification procedure operates with directional independence:
     1. **Affected-direction policy (default):** If Grade -1 occurs in **only one direction** (e.g., `a_to_b` is quarantined with -1 because platform slot capability is unknown, while `b_to_a` was assigned a concrete grade such as 0 because a downgrade is rejected regardless of slot), **only the affected directed judgment is reassessed by default**.
     2. **Opposite direction condition:** The opposite direction (`b_to_a`) is reassessed **only if the clarification evidence materially changes the evaluation context, compatibility assumptions, or hardware constraints of that opposite direction as well**. If the opposite direction is unaffected, its original grade is retained (`"status": "retained"`) without re-evaluation. If the evidence does materially affect the opposite direction, both reviewers independently reassess it and document the basis for any revision (`"status": "revised"`).
     3. **Both directions flagged:** If Grade -1 occurs in both directions, both directions must be independently reassessed against the recorded clarification evidence.
     4. **Structure of `resolved_pre_kappa` for directed pairs:** When the pair uses directed annotation, `resolved_pre_kappa` partitions entries **per reviewer and per direction** (`a_to_b` and `b_to_a`):

   ```json
   {
     "pair_id": "CAT5_P030_P032",
     "grade_-1_clarification": {
       "flagged_by": "reviewer_1",
       "flagged_direction": "a_to_b",
       "affected_direction_policy": "reassess only affected direction unless evidence materially changes opposite direction",
       "original_annotations_retained": true,
       "checked_specification": "whether the host motherboard slot supports PCIe 4.0 NVMe protocol in addition to SATA",
       "source_name": "OEM Motherboard Technical Reference Manual (example)",
       "source_url": "https://support.vendor.example.com/manuals/storage-spec",
       "clarification_outcome": "Motherboard confirms M.2 Key-M slot supports both PCIe 4.0 x4 NVMe and SATA modes.",
       "reassessment": "independent per reviewer; affected direction only (opposite direction unaffected)",
       "resolved_pre_kappa": {
         "reviewer_1": {
           "a_to_b": {
             "from_grade": -1,
             "resolved_grade": 2,
             "status": "resolved",
             "basis": "Vendor manual confirms NVMe protocol support: viable upgrade alternative for SATA buyer."
           },
           "b_to_a": {
             "from_grade": 0,
             "resolved_grade": 0,
             "status": "retained",
             "basis": "Opposite direction unaffected: NVMe buyer seeking high throughput will not accept slower 2.5\" SATA drive."
           }
         },
         "reviewer_2": {
           "a_to_b": {
             "from_grade": 2,
             "resolved_grade": 2,
             "status": "retained",
             "basis": "Independent review of recorded evidence confirms original grade 2."
           },
           "b_to_a": {
             "from_grade": 0,
             "resolved_grade": 0,
             "status": "retained",
             "basis": "Original grade 0 unaffected by slot clarification."
           }
         }
       },
       "evidence_class": "external_clarification"
     }
   }
   ```

     5. **Preservation of original annotations:** All original directed annotations in `reviewer_1_directed_grades` and `reviewer_2_directed_grades` (including the quarantined -1 value) remain strictly preserved in the pair record and are **never overwritten or deleted**.
     6. **Feed into directional Kappa strata:**
        - When both original reviewer flags are `true`, the pair contributes to strata $S_{atb\rightarrow}$ and $S_{bta\leftarrow}$.
        - For stratum $S_{atb\rightarrow}$: the Kappa comparison consumes `resolved_pre_kappa.reviewer_1.a_to_b.resolved_grade` vs. `resolved_pre_kappa.reviewer_2.a_to_b.resolved_grade`.
        - For stratum $S_{bta\leftarrow}$: if `b_to_a` was unaffected, it consumes the original (retained) grades. If `b_to_a` was also clarified/revised, it consumes `resolved_pre_kappa.*.b_to_a.resolved_grade`.
        - Consensus or adjudicated grades (`directed_grades`) are **strictly prohibited** as Kappa inputs.
     7. **Flag disagreement pairs:** If one reviewer marked the pair as symmetric (`false`) and the other as asymmetric (`true`), the pair remains **strictly excluded from all ordinal strata** ($S_{sym}$, $S_{atb}$, $S_{bta}$) and counted only in $\kappa_{bin}$ until adjudication, regardless of whether a Grade -1 was clarified. Specification clarification ensures factual completeness before adjudication, but rater flow disagreement precludes pre-adjudication ordinal comparison.
3. **Cohen's Quadratic Weighted Kappa Formulation:**
   - Once all 139 pairs are assigned $r \in \{0, 2, 3\}$, Cohen's Quadratic Weighted Kappa ($\kappa_w$) is computed over the $k=3$ ordinal levels:
     - Level 1: Grade 0 (Not Relevant / Incompatible)
     - Level 2: Grade 2 (Relevant / Compatible Alternative)
     - Level 3: Grade 3 (Highly Relevant / Direct Substitute)
   - Quadratic distance weight matrix:
     $$w_{ij} = \frac{(i - j)^2}{(k - 1)^2} = \frac{(i - j)^2}{(3 - 1)^2} = \frac{(i - j)^2}{4}$$
     yielding:
     $$W = \begin{pmatrix} 0.00 & 0.25 & 1.00 \\ 0.25 & 0.00 & 0.25 \\ 1.00 & 0.25 & 0.00 \end{pmatrix}$$
   - Formula:
     $$\kappa_w = 1 - \frac{\sum_{i=1}^3 \sum_{j=1}^3 w_{ij} O_{ij}}{\sum_{i=1}^3 \sum_{j=1}^3 w_{ij} E_{ij}}$$
   - **Kappa input grades (binding, two-tier policy):**
  - **Tier 1 — pairs without Grade -1:** $\kappa_w$ compares **Reviewer 1's original grade vs. Reviewer 2's original grade** — the independent `reviewer_1_grade` vs. `reviewer_2_grade` entries for scalar-flow units, and the corresponding same-direction entries (`reviewer_1_directed_grades.X` vs. `reviewer_2_directed_grades.X`) for directed-flow units.
  - **Tier 2 — pairs that completed Grade -1 clarification:** $\kappa_w$ uses each reviewer's **independently obtained `resolved_pre_kappa` grade** from the clarification record (Tier-1 original values cannot enter κ, because a quarantined -1 carries no position on the κ ordinal scale; the resolved grades are independently re-derived per reviewer against the recorded evidence, so rater independence is preserved). Original annotations — including the -1 — stay preserved exactly as submitted and are **never** the κ_w inputs for such pairs.
  - **Prohibited in both tiers:** consensus grades (`adjudicated_grade`) and adjudicated `directed_grades` must never be used as Kappa inputs. Consensus/adjudicated values do not exist until step 4 (adjudication), which happens only *after* the agreement analysis; feeding them back into $\kappa$ would measure the adjudication procedure against itself and inflate agreement spuriously.
  - **Stratum assignment is unaffected by clarification:** even for clarified pairs, strata come from the **original reviewer asymmetry flags** (§ item 4 below); clarification changes only which grades are compared, never which stratum a unit belongs to.
   - Acceptance gate: $\kappa_w \ge 0.80$.

4. **Statistical Unit for Kappa with Directional (Asymmetric) Pairs:**
   - **The statistical unit is one annotation judgment of one directed query‑candidate relationship.** Unordered pairs are *review workload* units; Kappa is computed over graded units, never over raw pairs.
   - **Strata are assigned before adjudication, strictly from the two ORIGINAL reviewer flags** (`reviewer_1_is_asymmetric` vs. `reviewer_2_is_asymmetric`) — **never from the final resolved `is_asymmetric`**, which is not yet populated at agreement-analysis time:
     - **$S_{sym}$** — both original flags `false`: one unit per pair, pairing **Reviewer 1's original scalar grade against Reviewer 2's original scalar grade** (`reviewer_1_grade` vs. `reviewer_2_grade`; never consensus values).
     - **$S_{atb\rightarrow}$** — both original flags `true`: the `a_to_b` direction, one unit per pair, comparing R1 `a_to_b` vs. R2 `a_to_b`.
     - **$S_{bta\leftarrow}$** — both original flags `true`: the `b_to_a` direction, comparing R1 vs. R2 `b_to_a`.
     - **Flags disagree** (per-reviewer flows differ, e.g. R1 scalar + R2 directed): the pair is **excluded from all three ordinal strata** while unresolved; it is counted only in $\kappa_{bin}$, the separately reported flag-agreement statistic. After adjudication, the pair re-enters analysis only as adjudicated data (never re-used as fresh κ_w units).
   - **Dependence acknowledgment (limitation, not a defect that blocks Kappa):**
     - Units within a stratum are **not fully statistically independent**. Different unordered pairs can share the same product (e.g., the pairs A–B, A–C, A–D all contain product A), so pair-level observations are **positively correlated through shared products** (product-cluster dependence).
     - Cohen's Weighted Kappa **remains a valid consistency coefficient** for the paired reviewer ratings — its formula does not assume unit independence for point estimation — but its nominal sample size $n$ **overstates the effective information** present, because of shared-product clusters.
     - **No claim of complete statistical independence between all pair-level observations is made anywhere** in this framework or in derived reports.
   - **Confidence-interval policy (first evaluation implementation):** **no confidence intervals are implemented or reported yet.** The first evaluation run reports, per stratum: (a) the $\kappa$ **point estimate**, (b) the **actual sample size $n$**, (c) the **raw confusion matrix** of R1-vs-R2 grade counts, and (d) this **shared-product dependence acknowledgment**. The **product-cluster-aware bootstrap** (resampling *products* and regenerating all pair units that contain a sampled product, preserving strata membership) remains **documented future work** and must not be implemented until a justified, fully specified procedure exists; a naive iid bootstrap on pair units is never permitted, and no distributional or Bayesian "statistical guarantees" are invented.
   - **Two directions of the same unordered pair are NOT independent observations** — they share the same two products and descriptions. Therefore:
     - $\kappa_w$ is computed **separately within each stratum** ($\kappa_{sym}$, $\kappa_{atb}$, $\kappa_{bta}$).
     - **Minimum stratum size for the acceptance gate: $n \ge 15$.** Interpretation:
       - Strata with $n \ge 15$: the **0.80 gate applies** (the agreed acceptance threshold $\kappa_w \ge 0.80$; never silently changed).
       - Strata with $n < 15$: the report must **state the actual sample size explicitly**. Kappa is computed **only if it is meaningful** (e.g., not degenerate: both raters must actually use at least two distinct grade categories; otherwise $\kappa_w$ is undefined) and must be **explicitly labeled "exploratory."** The acceptance decision for such a stratum is recorded as **"insufficient evidence"** — an $n < 15$ stratum is recorded as **not passed** and must **never be treated as passing the 0.80 threshold**. Symmetric context note: the $S_{sym}$ stratum is expected to be large (most of the 139 pairs); the $n<15$ provision is designed mainly for the directional strata if few pairs are flagged asymmetric.
     - A **pooled** $\kappa_w$ across $S_{sym} \cup S_{atb} \cup S_{bta}$ may be reported as a descriptive headline but is **correlated** (each asymmetric pair appears twice) and must never replace the per-stratum gate.
   - **Reviewers are never treated as units.** Reviewer 1 and Reviewer 2 are the two *raters* being compared, not two annotation units. For asymmetric pairs, Reviewer 1 grades both directions (a_to_b and b_to_a) and Reviewer 2 independently grades both directions; Kappa then compares*:
     - R1 a_to_b vs. R2 a_to_b, and
     - R1 b_to_a vs. R2 b_to_a,
     within their respective strata. Directions are never mixed across raters, and the two directions from one reviewer are never paired with each other.
   - **Flag disagreement (symmetry classification is reported separately from the ordinal Kappa):** each reviewer's binary asymmetry decision is a **nominal (binary) classification problem, not an ordinal one**, and its agreement is therefore **reported as its own statistic, never merged into $\kappa_w$**:
     - **Inputs:** the reviewer-specific flags — `reviewer_1_is_asymmetric` vs. `reviewer_2_is_asymmetric` — never the final resolved `is_asymmetric` field (it would measure the pair's resolved state against itself, not the two raters against each other).
     - Primary metric: **Cohen's unweighted kappa $\kappa_{bin}$** on the two reviewer flags (categories: symmetric vs. asymmetric), computed over the 139 pairs whose flags both reviewers completed.
     - The **raw percentage agreement** on the flags is also reported alongside $\kappa_{bin}$ (with low-prevalence asymmetry, raw agreement can look high while $\kappa_{bin}$ is low — both are always shown).
     - Two-directional consequence: while the two flags disagree, the pair contributes **no** units to the ordinal strata; $\kappa_{bin}$ and $\kappa_w$ therefore cover overlapping but non-identical unit sets, which is stated in any report that quotes both.
     - If the two reviewer flags disagree, the item enters adjudication rather than ordinal Kappa; **only after agreement or adjudication** is the final `is_asymmetric` populated — and that final resolved field determines **the authoritative ground-truth-compilation structure only** (§5.4), *not* the κ_w stratum membership, which was fixed by the original flags at agreement-analysis time.
   - **Flow exclusivity (and stratum inputs):** ordinal-Kappa inputs are read from mutually exclusive fields *per reviewer*: the original scalar `reviewer_N_grade` entries consumed by `S_sym` (both flags `false`), the original `reviewer_N_directed_grades.a_to_b` / `.b_to_a` entries consumed by the directional strata (both flags `true`); the binary-flag inputs are the original `reviewer_N_is_asymmetric` entries. **Grade -1 exception:** for pairs that completed the clarification step, the consumed κ_w inputs are the per-reviewer `resolved_pre_kappa` grades instead of the (preserved) originals — field exclusivity and stratum membership are unchanged. Final (`is_asymmetric`, adjudicated) values are used only for adjudication, ground-truth compilation, and the compiled structure — never for agreement statistics or stratum assignment. A pair contributes exactly one unit per (flag-agreed flow, direction).

---

## 5. Evaluation Dataset Schemas & File Formats

### 5.1 Storage Hierarchy

```
recommendation-service/
├── evaluation/
│   ├── README.md
│   ├── config/
│   │   └── evaluation_config.json        # Evaluation parameters, thresholds, K values
│   ├── datasets/
│   │   ├── catalog_snapshot_v1.json      # Frozen 50-product catalog snapshot
│   │   ├── unordered_annotations_v1.json # 139 canonical human-reviewed pairs with asymmetry tags
│   │   └── ground_truth_v1.json          # 278 compiled directed query-candidate pairs
│   └── reports/
│       └── baseline_tfidf_v1.json        # Output benchmark report
```

---

### 5.2 Canonical Annotation Schema (`unordered_annotations_v1.json`)

Supports both symmetric consensus and directed asymmetric branching. Symmetry
classification exists at **two levels**, and confusing them is a schema error:

- **Per-reviewer flags (inputs):** `reviewer_1_is_asymmetric` and
  `reviewer_2_is_asymmetric` — each reviewer's **independent** binary decision
  (`null` at generation, `false` = symmetric, `true` = asymmetric), recorded
  **before** choosing that reviewer's grading flow. Reviewers must not see or
  copy each other's decisions.
- **Pair-level resolution (output):** `is_asymmetric` — the **final resolved
  classification**. `null` while unresolved (pre-review, or reviewer flags
  disagree and adjudication has not completed). Once both reviewer flags agree,
  it takes that value; after adjudication of a disagreement, it takes the
  adjudicated value. It is the **only** field that determines which grading
  flow's data is authoritative and the compiled ground-truth structure.

The ordinal relevance grades and `reviewer_N_is_asymmetric` flags are the
**only** inter-rater-agreement inputs (§4.3), **under the two-tier κ_w input
policy**: original grades for pairs without Grade -1, and independently
obtained per-reviewer `resolved_pre_kappa` grades for pairs that completed the
Grade -1 clarification (§4.3, item 2 — the originals are preserved and never
serve as κ_w inputs for those pairs). Consensus/adjudicated fields are never
used for agreement statistics. **Grades are never auto-duplicated.**

#### Annotation fields per pair (all null at generation time)

**Flow exclusivity is per reviewer, not globally per pair.** A reviewer's own
scalar fields and own directed fields are mutually exclusive **according to
that reviewer's own flag** (`reviewer_N_is_asymmetric`). Because annotation
runs independently, Reviewer 1 and Reviewer 2 may therefore annotate the same
pair through different flows: a **mixed disagreement case** (e.g. R1 flag
`false` with a scalar grade, R2 flag `true` with directed grades) is valid and
expected whenever the two flags disagree. After the agreement analysis and
any adjudication, the final resolved `is_asymmetric` determines which
structure is **authoritative for ground-truth compilation** (§5.4).

| Field | Owner's flag = `false` (their scalar flow) | Owner's flag = `true` (their directed flow) |
|---|---|---|
| `reviewer_1_is_asymmetric`, `reviewer_2_is_asymmetric` | R1 / R2 independent flags — recorded before any grading; the κ_bin inputs | (same semantics for either value) |
| `reviewer_1_grade`, `reviewer_2_grade` | that reviewer's **original** scalar grade (the κ_w input when both flags are `false`, unless the pair completed Grade -1 clarification → `resolved_pre_kappa`) | must remain `null` for that reviewer |
| `reviewer_1_rationale`, `reviewer_2_rationale` | rationale for the scalar grade | must remain `null` for that reviewer |
| `reviewer_N_directed_grades` | must remain `null` for that reviewer | `{a_to_b: {grade, rationale}, b_to_a: {grade, rationale}}` — that reviewer's two **original** independent directions (the κ_w inputs when both flags are `true`, unless the pair completed Grade -1 clarification → `resolved_pre_kappa`) |
| `directed_grades` | `null` unless the final resolution is `true` | **adjudicated output** (after the agreement analysis and adjudication), per-direction `query_id`/`candidate_id`/`grade`/`label`/`rationale` — never a κ_w input; authoritative when final `is_asymmetric` = `true` |
| `adjudicated_grade` | final consensus grade — never a κ_w input; authoritative when final `is_asymmetric` = `false` | single scalar not applicable; adjudication resolves per direction |

(The data-column flows are keyed by *each reviewer's own flag*; the ordinal
κ_w strata that consume them are assigned by the *pairwise comparison* of the
two original flags — see §4.3, item 4.)

#### Example (post-review state, JSON)

```json
{
  "dataset_version": "1.1.3",
  "generated_at": "2026-10-30T14:30:00Z",
  "total_pairs": 139,
  "pairs": [
    {
      "pair_id": "CAT1_P001_P002",
      "category_id": 1,
      "product_a": { "id": 1, "name": "AMD Ryzen 5 5600" },
      "product_b": { "id": 2, "name": "AMD Ryzen 5 5600X" },
      "reviewer_1_is_asymmetric": false,
      "reviewer_2_is_asymmetric": false,
      "is_asymmetric": false,
      "reviewer_1_grade": 3,
      "reviewer_2_grade": 3,
      "reviewer_1_rationale": "Direct architectural twin (Zen 3, AM4, 6c/12t), minor frequency delta ($4500 vs $5200). Drop-In Replacement.",
      "reviewer_2_rationale": "Same socket AM4 and tier; physically interchangeable. Confirm symmetry.",
      "reviewer_1_directed_grades": null,
      "reviewer_2_directed_grades": null,
      "directed_grades": null,
      "adjudicated_grade": 3,
      "adjudication_rationale": "Independent reviewers agreed at Grade 3; no conflict."
    },
    {
      "pair_id": "CAT1_P001_P005",
      "category_id": 1,
      "product_a": { "id": 1, "name": "AMD Ryzen 5 5600" },
      "product_b": { "id": 5, "name": "AMD Ryzen 9 7950X" },
      "reviewer_1_is_asymmetric": true,
      "reviewer_2_is_asymmetric": true,
      "is_asymmetric": true,
      "reviewer_1_grade": null,
      "reviewer_2_grade": null,
      "reviewer_1_rationale": null,
      "reviewer_2_rationale": null,
      "reviewer_1_directed_grades": {
        "a_to_b": {
          "grade": 0,
          "rationale": "Extreme price gap ($4.5k to $24k) and requires full AM5/DDR5 platform change."
        },
        "b_to_a": {
          "grade": 0,
          "rationale": "Severe workstation performance downgrade for a flagship 7950X user."
        }
      },
      "reviewer_2_directed_grades": {
        "a_to_b": {
          "grade": 0,
          "rationale": "Budget AM4 buyer cannot absorb an AM5 platform move for a 16-core flagship."
        },
        "b_to_a": {
          "grade": 0,
          "rationale": "Flagship user downgrade irrelevant."
        }
      },
      "directed_grades": {
        "a_to_b": {
          "query_id": 1,
          "candidate_id": 5,
          "grade": 0,
          "label": "Not Relevant",
          "rationale": "Extreme price gap ($4.5k to $24k) and requires full AM5/DDR5 platform change."
        },
        "b_to_a": {
          "query_id": 5,
          "candidate_id": 1,
          "grade": 0,
          "label": "Not Relevant",
          "rationale": "Severe workstation performance downgrade for a flagship 7950X user."
        }
      },
      "adjudicated_grade": null,
      "adjudication_rationale": "Asymmetric pair: grades resolved per direction in directed_grades (no single scalar)."
    },
    {
      "pair_id": "CAT5_P030_P032",
      "category_id": 5,
      "product_a": { "id": 30, "name": "Crucial MX500 1TB SATA SSD" },
      "product_b": { "id": 32, "name": "Samsung 980 1TB NVMe SSD" },
      "reviewer_1_is_asymmetric": true,
      "reviewer_2_is_asymmetric": true,
      "is_asymmetric": true,
      "reviewer_1_grade": null,
      "reviewer_2_grade": null,
      "reviewer_1_rationale": null,
      "reviewer_2_rationale": null,
      "reviewer_1_directed_grades": {
        "a_to_b": { "grade": 2, "rationale": "SATA buyer may consider M.2 NVMe as a superior modern upgrade alternative." },
        "b_to_a": { "grade": 0, "rationale": "NVMe buyer seeking fast PCIe storage will not accept slower SATA bus." }
      },
      "reviewer_2_directed_grades": {
        "a_to_b": { "grade": 2, "rationale": "Same storage role; NVMe is a strictly superior alternative for a SATA buyer." },
        "b_to_a": { "grade": 0, "rationale": "Downgrade to SATA bus useless for a PCIe SSD buyer." }
      },
      "directed_grades": {
        "a_to_b": {
          "query_id": 30,
          "candidate_id": 32,
          "grade": 2,
          "label": "Relevant",
          "rationale": "SATA buyer may consider M.2 NVMe as a superior modern upgrade alternative."
        },
        "b_to_a": {
          "query_id": 32,
          "candidate_id": 30,
          "grade": 0,
          "label": "Not Relevant",
          "rationale": "NVMe buyer seeking fast PCIe storage will not accept slower 2.5\" SATA bus."
        }
      },
      "adjudicated_grade": null,
      "adjudication_rationale": "Asymmetric pair: grades resolved per direction in directed_grades (no single scalar)."
    },
    {
      "pair_id": "CAT5_P030_P031",
      "category_id": 5,
      "product_a": { "id": 30, "name": "Crucial MX500 1TB SATA SSD" },
      "product_b": { "id": 31, "name": "Kingston NV2 1TB NVMe SSD" },
      "reviewer_1_is_asymmetric": false,
      "reviewer_2_is_asymmetric": true,
      "is_asymmetric": null,
      "reviewer_1_grade": 2,
      "reviewer_2_grade": null,
      "reviewer_1_rationale": "Catalog shows two 1TB solid-state storage products in the same role; treated as symmetric relevance for my flow. (Mixed-flow disagreement: flags differ, so no pair-level resolution yet.)",
      "reviewer_2_rationale": null,
      "reviewer_1_directed_grades": null,
      "reviewer_2_directed_grades": {
        "a_to_b": { "grade": 2, "rationale": "SATA buyer may consider the NVMe drive a relevant upgrade alternative (buyer-intent scenario)." },
        "b_to_a": { "grade": 0, "rationale": "NVMe buyer will not accept the slower SATA-bus drive." }
      },
      "directed_grades": null,
      "adjudicated_grade": null,
      "adjudication_rationale": "Reviewer flags disagree on the asymmetry classification: the pair is excluded from ordinal Kappa until adjudication and is counted only in kappa_bin; resolution pending."
    }
  ]
}
```

**Reading the examples above:** the block illustrates the **canonical current
schema** (`dataset_version` "1.1.3", the generator's default for a new
generation); it is a possible post-review outcome for exposition only —
reviewer rationales must reflect the actual buyer context and compatibility
evidence in the frozen catalog. The **existing on-disk
`annotation_pairs_v1.json` remains at `dataset_version: "1.1.2"`** (without
the per-reviewer flag keys) until a deliberate regeneration with explicit
`--overwrite` (§5.3). The third example is a **buyer-intent scenario, not an
automatic per-protocol rule**: no SATA↔NVMe direction is automatically Grade 2
or Grade 0; if the catalog cannot establish whether the buyer's platform
supports the candidate interface and that materially prevents judgment,
reviewers use Grade -1 (§4.2, §3.2). The **fourth example** is the valid
mixed-flow disagreement case: R1 (`false` + scalar grade), R2 (`true` +
directed grades) — per-reviewer flow exclusivity, with the pair-level
`is_asymmetric` left `null` because the flags disagree (the pair is excluded
from ordinal Kappa and counted only in κ_bin until adjudication).

### 5.3 Dataset Versioning Scheme

The datasets use two independent, purpose-specific version identifiers:

| Field | Applies to | Current value | Semantics |
|---|---|---|---|
| `snapshot_version` | `catalog_snapshot_v1.json` | `1.0.0` | Version of the **frozen raw catalog data contents**; bumped only if the freezing method or snapshot schema changes. |
| `dataset_version` | `unordered_annotations_v1.json` | `1.1.2` | Versioning rule: **`dataset_version` always equals the design document's `Document Version` at dataset generation time.** Snapshot: generated under Rev 1.1.2 → `"1.1.2"`. Rev 1.1.3 then extended the **schema definition and the generator** (reviewer-specific asymmetry flags `reviewer_1_is_asymmetric` / `reviewer_2_is_asymmetric`, default generation version `"1.1.3"`); it did **not** change pair content or catalog values. The **existing dataset file was not rebuilt and is never overwritten automatically**: it keeps `dataset_version: "1.1.2"`, and its pairs may lack the two flag keys until a **deliberate regeneration** (explicit `--overwrite`, which must happen **before** human annotation starts). Missing flag keys in the on-disk file are a recognized generation-time artifact of this deferred migration, not a schema violation. |

`ground_truth_v1.json` (Step 4) additionally carries `ground_truth_version`,
which will be set to the design version under which it is compiled.

---

### 5.4 Compiled Directed Ground Truth Schema (`ground_truth_v1.json`)

Compiled directly from `unordered_annotations_v1.json` with resolved directions for all 50 query products. This file is produced **only after the full protocol order of operations completes** (agreement analysis → adjudication), and the **final resolved pair-level `is_asymmetric` determines each pair's compiled structure**: resolved-symmetric pairs contribute their consensus scalar grade; resolved-asymmetric pairs contribute their per-direction `directed_grades`.

```json
{
  "ground_truth_version": "1.1.2",
  "compiled_at": "2026-10-30T14:35:00Z",
  "total_queries": 50,
  "queries": [
    {
      "query_product_id": 1,
      "query_product_name": "AMD Ryzen 5 5600",
      "query_category_id": 1,
      "candidates": [
        {
          "candidate_id": 2,
          "name": "AMD Ryzen 5 5600X",
          "grade": 3,
          "label": "Highly Relevant"
        },
        {
          "candidate_id": 3,
          "name": "AMD Ryzen 7 5800X",
          "grade": 2,
          "label": "Relevant"
        },
        {
          "candidate_id": 4,
          "name": "AMD Ryzen 7 7800X3D",
          "grade": 0,
          "label": "Not Relevant"
        },
        {
          "candidate_id": 5,
          "name": "AMD Ryzen 9 7950X",
          "grade": 0,
          "label": "Not Relevant"
        },
        {
          "candidate_id": 6,
          "name": "Intel Core i5-12400F",
          "grade": 2,
          "label": "Relevant"
        },
        {
          "candidate_id": 7,
          "name": "Intel Core i5-13400F",
          "grade": 2,
          "label": "Relevant"
        },
        {
          "candidate_id": 8,
          "name": "Intel Core i7-13700K",
          "grade": 0,
          "label": "Not Relevant"
        }
      ]
    }
  ]
}
```

**Version semantics of this example:** `ground_truth_version` follows the
same generation-time rule as `dataset_version` — the actual compiled file
carries the design document version under which compilation occurs (a value
known only at Step 4). The illustrative value `1.1.2` above matches the
ground truth's source dataset (`annotation_pairs_v1.json`,
`dataset_version: "1.1.2"`) so the example never shows a version older than
its provenance without explanation.

**Grades in this example** pre-date no policy: the cross-platform CPU pair
(Ryzen 5 5600 ↔ Intel Core i5-12400F) is shown as **Grade 2 (Relevant /
Purchase Alternative)** per the Rev 1.1.2 terminology decision — it is not a
drop-in replacement.

---

## 6. Evaluation Methodology & Mathematical Formulations

### 6.1 Precision@K and Truncation Handling

Let $R_K(q) = [r_1, r_2, \dots, r_m]$ be the list of recommendations returned for query $q$, where $m = |R_K(q)| \le K$.

#### Binary Precision@K:
$$\text{Precision@K}(q) = \frac{1}{K} \sum_{i=1}^{\min(K, m)} \mathbb{I}(\text{grade}(q, r_i) \ge \tau)$$
where $\tau \in \{2, 3\}$ is the binary relevance threshold.

**Handling Fewer than $K$ Items ($m < K$):**
The denominator remains fixed at $K$. Any unreturned slot ($i > m$) contributes $0$ to the numerator, penalizing list under-filling.

---

### 6.2 Graded Precision@K

To reward models for ranking Grade 3 direct substitutes above Grade 2 alternatives:

$$\text{GradedPrecision@K}(q) = \frac{1}{K} \sum_{i=1}^{\min(K, m)} w(\text{grade}(q, r_i))$$

where the explicit weight function $w(g)$ is:
$$w(g) = \begin{cases} 
1.0 & \text{if } g = 3 \text{ (Highly Relevant / Direct Substitute)} \\
0.5 & \text{if } g = 2 \text{ (Relevant / Compatible Alternative)} \\
0.0 & \text{if } g = 0 \text{ (Not Relevant / Incompatible)}
\end{cases}$$

- **Treatment of Grade -1:** Grade -1 is strictly prohibited. If an evaluator encounters grade -1, the evaluation suite aborts with an error.

---

### 6.3 Recall@K & Zero-Relevance Handling

$$\text{Recall@K}(q) = \frac{\sum_{i=1}^{\min(K, m)} \mathbb{I}(\text{grade}(q, r_i) \ge \tau)}{|\text{Rel}_\tau(q)|}$$

where $\text{Rel}_\tau(q) = \{c \in C \mid c \ne q \land \text{grade}(q, c) \ge \tau\}$.

**Zero-Relevance Handling ($|\text{Rel}_\tau(q)| = 0$):**
If a query product has no relevant substitutes in the catalog under strict threshold $\tau=3$, the denominator is 0.
- **Rule:** Such queries are **excluded from the Recall average** to avoid $\frac{0}{0}$ division. The number of evaluated queries for Recall $|Q_{\text{recall}}|$ must be explicitly reported alongside the metric.

---

### 6.4 Catalog Coverage (Dual Formulations)

We mandate reporting two distinct coverage metrics:

1. **Global Catalog Coverage@K:** Proportion of the entire 50-product catalog surfaced across all evaluation queries:
   $$\text{Coverage}_{\text{global}}@K = \frac{\left| \bigcup_{q \in Q} R_K(q) \right|}{|C_{\text{total}}|} = \frac{\left| \bigcup_{q \in Q} R_K(q) \right|}{50}$$

2. **Eligible Pool Coverage@K:** Proportion of items within the eligible query categories surfaced:
   $$\text{Coverage}_{\text{pool}}@K = \frac{\left| \left( \bigcup_{q \in Q} R_K(q) \right) \cap C_{\text{eligible}} \right|}{|C_{\text{eligible}}|}$$
   - For $K=3$: $|C_{\text{eligible}}| = 50$.
   - For $K=5$: $|C_{\text{eligible}}| = 36$ (Categories 1–5).

---

### 6.5 Intra-List Diversity (ILD) on Small Lists

$$\text{ILD@K}(q) = \begin{cases} 
\frac{2}{m(m - 1)} \sum_{i=1}^{m-1} \sum_{j=i+1}^m \left(1 - \text{sim}(\mathbf{v}_i, \mathbf{v}_j)\right) & \text{if } m \ge 2 \\ 
0.0 & \text{if } m \le 1 
\end{cases}$$

where $m = |R_K(q)|$, and $\text{sim}(\mathbf{v}_i, \mathbf{v}_j)$ is the cosine similarity between feature vectors.
- If $m \le 1$, pairwise diversity cannot exist, and the metric is strictly defined as $0.0$.

---

### 6.6 Macro-Averaging Strategies

To prevent categories with 8 items from overpowering categories with 6 items, we specify two aggregation levels:

1. **Query-Level Macro Average:**
   $$\text{Macro-Metric}_{\text{query}} = \frac{1}{|Q|} \sum_{q \in Q} \text{Metric}(q)$$

2. **Category-Level Balanced Macro Average:**
   $$\text{Macro-Metric}_{\text{balanced}} = \frac{1}{|C_{\text{eval}}|} \sum_{c \in C_{\text{eval}}} \left( \frac{1}{|Q_c|} \sum_{q \in Q_c} \text{Metric}(q) \right)$$

Both metrics must be reported alongside per-category breakdowns.

---

## 7. Baseline Evaluation Experiment Plan

### 7.1 Experiment Specifications

| Parameter | $K=3$ Specification | $K=5$ Specification |
|---|---|---|
| **System Under Test** | `ContentRecommender` (TF-IDF + Cosine Similarity) | `ContentRecommender` (TF-IDF + Cosine Similarity) |
| **Model Config** | `sublinear_tf=True`, unigrams, category tokens | `sublinear_tf=True`, unigrams, category tokens |
| **Eligible Categories** | Categories 1–8 (All categories) | Categories 1–5 (CPUs, GPUs, RAM, Mobos, Storage) |
| **Query Pool Size ($|Q|$)** | **50 queries** | **36 queries** (strictly excludes Cats 6, 7, 8) |
| **Relevance Thresholds** | Permissive ($\tau=2$) and Strict ($\tau=3$) | Permissive ($\tau=2$) and Strict ($\tau=3$) |
| **Tie-Breaking Rule** | Deterministic: `score DESC`, then `product_id ASC` | Deterministic: `score DESC`, then `product_id ASC` |

### 7.2 Standard Benchmark Reporting Template

```
Evaluation Report: Level 1 Baseline (TF-IDF + Cosine Similarity)
══════════════════════════════════════════════════════════════════════════════
Experiment Run ID: EVAL-LEVEL1-BASELINE-001
Timestamp: 2026-10-30T14:15:00Z

1. Universal Regime (K = 3, All 8 Categories, N = 50 Queries):
   - Query-Level Macro Precision@3 (tau >= 2)
   - Category-Balanced Macro Precision@3 (tau >= 2)
   - Strict Precision@3 (tau == 3)
   - Graded Precision@3
   - Query-Level Macro Recall@3 (tau >= 2)
   - Global Catalog Coverage@3 (%)
   - Intra-List Diversity@3 (ILD)

2. Standard Regime (K = 5, Categories 1–5 Only, N = 36 Queries):
   - Query-Level Macro Precision@5 (tau >= 2)
   - Category-Balanced Macro Precision@5 (tau >= 2)
   - Strict Precision@5 (tau == 3)
   - Graded Precision@5
   - Query-Level Macro Recall@5 (tau >= 2)
   - Eligible Pool Coverage@5 (%)
   - Intra-List Diversity@5 (ILD)

3. Per-Category Granular Performance Breakdown:
   Category 1 (CPUs, N=8)         : P@3, P@5, R@3, R@5, GradedP@3, ILD@3
   Category 2 (GPUs, N=8)         : P@3, P@5, R@3, R@5, GradedP@3, ILD@3
   Category 3 (RAM, N=6)          : P@3, P@5, R@3, R@5, GradedP@3, ILD@3
   Category 4 (Motherboards, N=7) : P@3, P@5, R@3, R@5, GradedP@3, ILD@3
   Category 5 (Storage, N=7)      : P@3, P@5, R@3, R@5, GradedP@3, ILD@3
   Category 6 (PSUs, N=5)         : P@3, N/A, R@3, N/A, GradedP@3, ILD@3
   Category 7 (Coolers, N=5)      : P@3, N/A, R@3, N/A, GradedP@3, ILD@3
   Category 8 (Laptops, N=4)      : P@3, N/A, R@3, N/A, GradedP@3, ILD@3
══════════════════════════════════════════════════════════════════════════════
```

---

## 8. Recommended Implementation Sequence (Level 1.1 Roadmap)

```mermaid
flowchart LR
    Step1[Step 1: Dataset Setup & Snapshot] --> Step2[Step 2: Generate 139 Unordered Pairs]
    Step2 --> Step3[Step 3: Human Annotation & Kappa Check]
    Step3 --> Step4[Step 4: Adjudicate & Compile GT]
    Step4 --> Step5[Step 5: Implement Offline Evaluator Module]
    Step5 --> Step6[Step 6: Execute Baseline Benchmark]
```

1. **Step 1: Evaluation Directory & Dataset Creation:**
   - Create `recommendation-service/evaluation/` directory.
   - Freeze `catalog_snapshot_v1.json` (50 products) and `evaluation_config.json`.
2. **Step 2: Rule-Based Pairing Generator (`scripts/generate_unordered_pairs.py`):**
   - Extract the 139 unique unordered intra-category pairs and attach preliminary rule grades.
3. **Step 3: Dual Independent Human Review & Kappa Verification:**
   - Annotators score the 139 pairs independently.
   - Any pairs flagged with Grade -1 undergo specification clarification and independent per-reviewer reassessment, storing results in `resolved_pre_kappa` (original annotations preserved).
   - Compute inter-rater agreement: $\kappa_w \ge 0.80$ using the consistent two-tier input policy (original independent reviewer grades for pairs without Grade -1; independently obtained `resolved_pre_kappa` grades for clarified pairs; consensus/adjudicated grades are strictly prohibited as Kappa inputs; original reviewer asymmetry flags determine stratum assignment). Verify $\kappa_{bin}$ on reviewer asymmetry flags.
4. **Step 4: Adjudication & Ground Truth Compilation:**
   - Resolve disagreements, adjudicate asymmetric pairs, and compile `ground_truth_v1.json` (278 directed pairs).
5. **Step 5: Offline Evaluator Engine (`evaluation/evaluator.py`):**
   - Implement Precision@K, GradedPrecision@K, Recall@K, Dual Coverage, and ILD metrics with exact boundary handling.
6. **Step 6: Baseline Benchmark Execution & CI Gate:**
   - Run the baseline TF-IDF model and publish `baseline_tfidf_v1.json`.
   - Add offline regression tests to prevent metric degradation in future sprints.

---

## 9. Sign-Off & Verification Checklist

### Completed Design & Audit Items:
- [x] Product catalog fully audited against live database (50 products, 8 categories).
- [x] Data quality verified: 0 null descriptions, 0 invalid prices, 0 out-of-stock items, 0 duplicate names.
- [x] $K=5$ eligibility corrected to **36 queries** (Categories 1–5 only; $N_c \ge 6$).
- [x] $K=3$ eligibility confirmed for **50 queries** (all 8 categories; $N_c \ge 4$).
- [x] Pair counting fully verified:
  - Intra-category: **139 unique unordered pairs**, **278 directed relationships**.
  - Cross-category: **1,086 unique unordered pairs**, **2,172 directed relationships**.
- [x] Hardware substitutability strictly defined with physical compatibility gates (DDR4 vs DDR5, AM4 vs AM5).
- [x] GradedPrecision@K formulated with explicit weights ($w=1.0, 0.5, 0.0$).
- [x] Cohen's Quadratic Weighted Kappa mathematically defined with a pre-calculation resolution for Grade -1 and an explicit 3-level distance matrix.
- [x] Directional asymmetry identified (upsell/downsell, interface mismatches) with branched directed annotation support.
- [x] Lexical bias accurately framed as mitigated rather than eliminated.
- [x] Fixed-rank denominator $K$ penalizes recommenders returning fewer than $K$ recommendations.
- [x] ILD edge case defined ($m \le 1 \implies \text{ILD} = 0.0$).
- [x] Dual coverage metrics specified (Global Catalog Coverage vs. Eligible Pool Coverage).
- [x] Zero-relevance queries handled for Recall@K without division-by-zero.

### Pending Human Approvals & Implementation Tasks:
- [ ] Team sign-off on policy decision for Graded Precision Grade 2 weight ($w=0.5$ vs. $w=0.667$).
- [ ] Team sign-off on headline reporting metric (Permissive $\tau=2$ vs. Strict $\tau=3$).
- [ ] Execution of dual human review over the 139 pairs and Cohen's $\kappa_w$ agreement audit.
- [ ] Adjudication of disagreements and compilation into `ground_truth_v1.json`.
