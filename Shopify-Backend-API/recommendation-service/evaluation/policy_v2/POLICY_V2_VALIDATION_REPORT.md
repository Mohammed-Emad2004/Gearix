# Policy V2 Validation Report (DRAFT)

**Document version:** 2.0-draft
**Date:** 2026-10-31
**Applies to:** `GEARIX_SIMILAR_PRODUCTS_POLICY_V2_DRAFT.md` (Policy V2 draft, Policy C),
`ADJUDICATION_REVIEW_MATRIX_V2.csv` (adjudication review matrix, 139 rows)
**Role of this report:** source inventory, preservation proof, import verification, validation
checks, and the register of pending decisions and missing source data.

---

## 1. Source Files Used

| # | Source | Path (relative to `recommendation-service/`) | Role in this task | sha256 (16) |
|---|---|---|---|---|
| S1 | Reviewer A completed form | `evaluation/annotation/reviewer_A/annotation_form_completed_reviewer_ِ A.json` | All Reviewer A original grades/flags/rationales (verbatim copy source) | `0fecbdf1f54da31a` |
| S2 | Reviewer B completed form | `evaluation/annotation/reviewer_B/annotation_form_completed_reviewer_B.json` | All Reviewer B original grades/flags/rationales (verbatim copy source) | `129711d77d3b3f21` |
| S3 | Canonical pair dataset | `evaluation/datasets/annotation_pairs_v1.json` | Canonical 139 pair IDs; product references; category distribution | `dbe0f8e50dee182e` |
| S4 | Frozen catalog snapshot | `evaluation/datasets/catalog_snapshot_v1.json` | Product names/IDs/prices; evidence base | `8bbb9ebc728cb36f` |
| S5 | Historical IRR audit | `evaluation/reports/ANNOTATION_AUDIT_AND_IRR_REPORT.md` | Historical figures preserved under policy protection (not recalculated) | — |
| S6 | Machine audit data | `evaluation/reports/annotation_audit_results.json` | Cross-check target for all audit counts & historical κ values | `e104df39821babc7` |
| S7 | Methodology 2nd review | `evaluation/reports/SECOND_PASS_METHODOLOGY_REVIEW.md` | Verified historical kappa figures (exact concordance PASS) | — |
| S8 | Evaluation design doc | `docs/LEVEL_1_1_EVALUATION_DESIGN.md` | Rev 1.1.3 protocol: Grade -1 lifecycle, kappa-input policy, order of operations | — |
| S9 | Annotation instructions | `evaluation/annotation/reviewer_A|B/annotation_instructions.md` | Original reviewer protocol (historical semantics quoted, not altered) | — |

### 1.1 Missing source data — Gemini reports

The task list names two additional sources: the **Gemini Hardware Substitutability Research**
report and the **Gemini Critical Review** report. **Neither file exists in the workspace** under
any name: a full filename search (names containing *gemini/research/critical/review*) and a full
content search of every `.md/.json/.csv/.txt/.html` file in the repo (all files scanned for the
strings "Gemini", "Hardware Substitutability", "Critical Review") returned **zero standalone
documents**; the only "Substitutability" matches are historical phrases inside S8/S9 (e.g.,
"Strict Hardware Substitutability Semantics", "Substitutability Symmetry vs. Directed
Asymmetry"), which are project-authored design language, not the cited reports.

**Consequence applied in the deliverables (per task rules):**

- The two reports were **not treated as ground truth and not used as evidence** for any
  judgment, because they cannot even be read here.
- `POLICY_V2_DRAFT.md` §6.2 records immutably that Gemini-derived material is advisory-only,
  never ground truth, and subject to the same provenance requirements as any external source.
- This absence is registered as **missing source data** (Section 4).

### 1.2 Note on the dataset's dataset_version

`annotation_pairs_v1.json` currently carries `dataset_version: "1.1.3"` (hash `dbe0f8e50dee182e`).
Earlier historical checkouts recorded version 1.1.2 / hash `134498d46bf57977`. The file was
**deliberately regenerated to the Rev 1.1.3 schema** (adding the reviewer flag fields) during the
package-preparation phase outside this task; this task made **zero modifications** to it. Its
pair set, product references, and category distribution were re-verified in this task as
100% consistent with the frozen snapshot S4 (which is byte-identical to the historical
`8bbb9ebc728cb36f`). The regeneration is reported here for the audit trail; it does not affect
any original annotation (all annotation fields in S3 remain null — the human judgment values
live in S1/S2).

## 2. Preservation of Original Annotations

- S1 and S2 were opened **read-only**; no field of either form was modified. Form content was
  copied **verbatim** into the matrix's `reviewer_a_original_*` / `reviewer_b_original_*`
  columns.
- The generator (`scripts/build_policy_v2_matrix.py`, new file) loads sources strictly read-only
  and writes only `evaluation/policy_v2/ADJUDICATION_REVIEW_MATRIX_V2.csv`.
- The frozen catalog snapshot and the design/config/test artifacts of Rev 1.1.3 were not touched.
- Historical κ values are quoted, never recomputed: `S_sym κ_w = 0.8395 (n=64, PASS)`;
  `S_atb κ_w = 0.5500 (FAIL)`; `S_bta κ_w = 0.7273 (FAIL)`; `κ_bin = 0.2911`; pooled descriptive
  `κ_w = 0.7885` (S5–S7 remain the authoritative record, including the second-pass rank-vs-numeric
  sensitivity note that numeric-scale S_bta scores 0.8047 and flips PASS/FAIL — historic context
  only, never a replacement value).
- **No consensus, adjudicated, or Track A/B value was used as a κ input anywhere; no historical
  κ was recalculated with any new value.**

## 3. Imports and Derived Counts

### 3.1 Imported pairs

- **139 / 139** unique Pair IDs imported (100%).
- Pair ID sets of both reviewer forms and the canonical dataset are **identical**.
- **All 278 directed relationships are represented** for each reviewer through the directional
  fields. Convention (documented in the draft §3.4.1 context and matrix header): for a reviewer
  with an original **scalar (symmetric)** flow, the original scalar grade is written into BOTH
  `*_original_a_to_b` and `*_original_b_to_a` — this is representation of the project schema
  (a scalar annotation applies to the pair in both directions), not a re-grading; for an original
  **directed (asymmetric)** flow the two original directed grades are copied one per column.
  Validation logic in the generator asserts flow exclusivity per the original flags.

### 3.2 Audit-figure cross-check (expected vs. computed from sources)

| Figure | Expected | Computed from S1/S2/S6 | Result |
|---|---|---|---|
| Reviewer A symmetric / asymmetric flags | 103 / 36 | **103 / 36** | MATCH |
| Reviewer B symmetric / asymmetric flags | 82 / 57 | **82 / 57** | MATCH |
| Flag disagreements | 45 | **45** (A sym↔B asym 33; A asym↔B sym 12) | MATCH |
| Both reviewers symmetric | 70 | **70** | MATCH |
| Both reviewers asymmetric | 24 | **24** | MATCH |
| Reviewer A Grade -1 count | 1 (CAT4_P024_P028, B→A) | **1** — CAT4_P024_P028 `b_to_a = -1` (a_to_b = 2) | MATCH |
| Reviewer B Grade -1 count | 6 laptop pairs | **6** — CAT8_P047_P048/P049/P050, P048_P049/P050, P049_P050 (all scalar −1) | MATCH |
| Total Grade -1 occurrences | 7 | **7** (1 + 6) | MATCH |

**No discrepancy existed, so nothing was force-fitted.** These counts were also independently
reconfirmed by S6 (`annotation_audit_results.json`, audit_version 1.1.3), whose stored
distributions equal the computed ones line by line.

### 3.3 Reviewer-level grade distributions (imported verbatim)

- Reviewer A: scalar 3/2/0/−1 = 19/31/53/0; directed a_to_b 7/22/7; directed b_to_a 7/13/15/−1.
- Reviewer B: scalar 3/2/0/−1 = 14/34/28/**6**; directed a_to_b 0/43/14; directed b_to_a 0/14/43.
- These match S6 exactly.

### 3.4 Reviewer disagreements (new counts derived for Policy V2)

Directional grade agreement was computed per pair **after the scalar-expansion convention of
§3.1** (so every flag-agreed pair is comparable on both directions):

| Status | Rows | Note |
|---|---|---|
| `AGREE_ASYMMETRIC` (flags) | 24 | both asymmetric |
| `AGREE_SYMMETRIC` (flags) | 70 | both symmetric |
| `DISAGREE_A_SYM_B_ASYM` (flags) | 33 | mixed flows |
| `DISAGREE_A_ASYM_B_SYM` (flags) | 12 | mixed flows |
| `AGREE_BOTH_DIRECTIONS` (grades) | 70 | flags OR grades |
| `DISAGREE_A_TO_B` (grades) | 21 | a_to_b differs |
| `DISAGREE_B_TO_A` (grades) | 19 | b_to_a differs |
| `DISAGREE_BOTH_DIRECTIONS` (grades) | 29 | both differ |
| **Pairs with ≥1 directional grade disagreement** | **69** | of which 45 pairs are the flag disagreements (every mixed-flow pair also disagree on grades under expansion) and 24 are flag-agreed pairs with grade divergence |

Interpretation maintained (historically registered in S5/S6): grade divergences concentrate
in Category 2 (GPU tier asymmetry wording) and Category 6 (PSU wattage/price asymmetry), and the
Category 8 laptop rows are an **evidence dispute, not a pure judgment dispute** (A graded 2 on
role/price tier, B quarantined −1 for missing specs). Per mixed conditions the matrix records the
`original_grade_minus_one_status` and, for CAT4_P024_P028, an explicit note that the disagreement
is partly evidence-rooted (form factor of P024 absent from the catalog, while Reviewer B asserted
ATX — a specification not present in catalog evidence). Missing information and genuine judgment
disagreement are therefore distinguished **per row** (`missing_specifications`,
`evidence_status`, `adjudication_rationale`).

## 4. Missing or Inconsistent Source Data (register)

1. **Gemini Hardware Substitutability Research report — ABSENT** (§1.1). Treated as unusable;
   recorded in the draft §6.2 and excluded from all evidence.
2. **Gemini Critical Review report — ABSENT** (§1.1). Same handling.
3. **Reviewer A form filename contains an anomalous character** — the file name is
   `annotation_form_completed_reviewer_ِ A.json` (contains U+0650 ARABIC KASRA + space before
   "A"). The file parses as valid JSON; the anomaly is documented so tooling uses glob-safe
   loading (`annotation_form_completed*.json`). **Not renamed** (renaming originals is out of
   scope; the path appears inside S6 too).
4. **Companion `annotation_progress.json` files are desynchronized** — both remain
   `not_started` while the completed forms hold 139 pairs (already registered in S6 as
   "PASS WITH WARNINGS"). Not modified (progress files are original artifacts).
5. **Reviewer B's CAT4_P024_P028 rationale asserts ATX for P024**, a spec not stated in the
   catalog (P024 lists only "premium connectivity"). Recorded as an evidence-gap dispute, and
   flagged OEM verification (Section 5).
6. **Prices are numeric only** (no currency). Reviewer rationales quote them as unitless ("550W
   Bronze (2,500) vs 850W Gold modular (7,800, 3.1x)"); the policy treats prices descriptively
   with **no ratio thresholds** (draft §2.2.4, §5).

## 5. Grade -1 Cases and Evidence Requirements

**All 7 −1 cases preserved verbatim, none resolved in the matrix:**

| Pair | Direction/flow | Reviewer | Missing information | Matrix `required_verification` |
|---|---|---|---|---|
| CAT4_P024_P028 | b_to_a (directed) | A | P024 form factor not in catalog (case-fit question) | `OEM_SPEC_VERIFICATION_REQUIRED(b_to_a minus-1 resolution)` |
| CAT8_P047_P048 | scalar | B | CPU/GPU/RAM/storage/display omitted (4 laptops) | OEM verification; do not invent specs |
| CAT8_P047_P049 | scalar | B | same | same |
| CAT8_P047_P050 | scalar | B | same | same |
| CAT8_P048_P049 | scalar | B | same | same |
| CAT8_P048_P050 | scalar | B | same | same |
| CAT8_P049_P050 | scalar | B | same | same |

Additionally:

- **1 recommended-evidence row without −1:** CAT7_P045_P046 (coolers) — Reviewer A's rationale
  notes "fit/clearance not stated in catalog"; the matrix marks
  `CATALOG_ONLY_PARTIAL_FIT_INFO_GAP` and
  `RECOMMENDED_OEM_VERIFICATION_AT_TRACK_A_ADJUDICATION` without revising any historical grade.
- **Cases requiring manufacturer/OEM verification: 7** (the −1 rows) **+ 1 recommended** (the
  cooler row). External evidence rules: URL + exact verified spec recorded
  (matrix `technical_evidence_sources` / draft §6.4); Gemini-type research material never
  substitutes for OEM confirmation (draft §6.2).

## 6. Validation Checks Performed

| # | Check | Result |
|---|---|---|
| V1 | Exactly 139 unique Pair IDs in the canonical dataset | PASS (139 unique) |
| V2 | Every Pair ID exists in Reviewer A's completed form | PASS (139/139) |
| V3 | Every Pair ID exists in Reviewer B's completed form | PASS (139/139) |
| V4 | Pair ID sets identical across S1/S2/S3 | PASS (3-way exact) |
| V5 | No duplicated or omitted pair anywhere | PASS |
| V6 | Product IDs and names of every pair match the frozen snapshot (both forms, both sides) | PASS (0 mismatches) |
| V7 | Original annotations unchanged: verbatim copy; generator read-only | PASS |
| V8 | All 278 directed relationships represented for both reviewers (scalar expansion for symmetric flows) | PASS (278/278 × 2) |
| V9 | Grade values restricted to {3, 2, 0, −1} in originals; {3, 2, 0, −1, PENDING} allowed in new fields | PASS (originals: 0 invalid; new fields: all PENDING) |
| V10 | Flow exclusivity per original flag, per reviewer | PASS (0 violations) |
| V11 | CSV strict UTF-8, no BOM, pure-ASCII content; column order = the 27 required columns; 139 data rows | PASS (read-back verified) |
| V12 | Expected-vs-computed audit figures (§3.2) | PASS (all match; none force-fitted) |
| V13 | Historical κ never recalculated; consensus never a κ input | PASS (by construction in this task and locked protocol) |
| V14 | Grade −1 cases: 7 identified, preserved, quarantined — none resolved | PASS |
| V15 | Track judgment fields: no fabricated grades — all four track columns `PENDING` on every row | PASS |
| V16 | Special-case audit notes present for CAT1_P003_P008, CAT4_P024_P028, CAT6_P038_P041, CAT7_P045_P046, six CAT8 rows | PASS |
| V17 | Post-write hash re-check of originals (S1–S4) after generation | PASS (identical to §1 hashes; S4 hash `8bbb9ebc728cb36f` unchanged) |

## 7. Decisions Intentionally Left Pending

1. **All 139 × 4 Track judgment cells are `PENDING`.** No Grade 3/2/0 was pre-filled for Track A
   or Track B: deriving them is the adjudication pass under the draft policy (Sections 3–5) with
   recorded evidence; unsupported pre-filled grades would violate the task's conservative rule
   ("a clearly marked pending decision is better than an unsupported grade").
2. **`adjudication_status` = `PENDING_TWO_TRACK_ADJUDICATION` on all rows**; `adjudicated_by`
   empty until the adjudicator identity is fixed.
3. **Plan V2 → final:** approve draft → execute Grade −1 clarifications (7 rows; OEM + provenance
   + per-reviewer resolved_pre_kappa) → run the two-track grading pass → per-track agreement
   analyses (independent κ_w per stratum + κ_bin; 0.80 gate; n ≥ 15 gate) → adjudication of
   remaining disagreements → per-track ground truths.
4. **Closed questions carried forward:** CAT1_P003_P008 (must not get one global grade for both
   tracks), CAT4_P024_P028 (no socket ⇒ value-tier inference; pending OEM form-factor evidence),
   CAT6_P038_P041 (no auto-0 on wattage/price; buyer-role argument required), HDD↔SSD (no
   auto-relevance or auto-irrelevance), six laptop pairs (no spec invention; PENDING unless OEM
   evidence arrives).

## 8. Consistency Audit Across the Three Deliverables

- **Pair IDs:** matrix rows = 139 unique IDs = the IDs cited in the report's tables; the draft's
  examples reference the same product IDs (P001–P050) as the snapshot.
- **Grade vocabulary:** {3, 2, 0, −1, PENDING} only; matrix uses tokens whose semantics are
  locked in draft §10.
- **Figure consistency:** counts in §3 of this report equal the summary counts emitted by the
  generator's run log (flag 70/24/33/12; grade 70/21/19/29; −1 statuses 1×A-directed + 6×B-scalar).
- **Special-case notes** in the matrix (`adjudication_rationale`) match the special-case
  constraints in draft §5.1/§5.4/§5.6/§5.7/§5.8 exactly.
- **policy_version** = `2.0-draft` in all 139 rows and in both documents' headers.
- No section of any deliverable contradicts the Rev 1.1.3 protected rules (original grades only /
  resolved_pre_kappa for clarified pairs; original flags for strata; 0.80 gate; no retroactive
  recomputation).

## 9. Files Produced by This Task (new only; nothing else modified)

| File | Purpose |
|---|---|
| `evaluation/policy_v2/GEARIX_SIMILAR_PRODUCTS_POLICY_V2_DRAFT.md` | Deliverable 1 — Policy V2 draft (Policy C, two tracks) |
| `evaluation/policy_v2/ADJUDICATION_REVIEW_MATRIX_V2.csv` | Deliverable 2 — adjudication matrix, 139 rows × 27 columns |
| `evaluation/policy_v2/POLICY_V2_VALIDATION_REPORT.md` | This report |
| `scripts/build_policy_v2_matrix.py` | Reproducible, read-only generator that produced Deliverable 2 (new file; kept for audit) |

Nothing committed or pushed. No original file modified. The three deliverables are standalone
new files.
