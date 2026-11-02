# Policy V2.1 Validation Report (DRAFT)

**Document version:** 2.1-draft
**Date:** 2026-10-31
**Scope:** methodology + annotation schema correction package (`evaluation/policy_v2_1/`).
Every check referenced below was **actually executed** by
`scripts/build_policy_v2_1_schema.py` against the generated artifacts; raw results are preserved
in `POLICY_V2_1_VALIDATION_RESULTS.json` (19/19 PASS).

---

## 1. Source Files Inspected

| # | Source (robust discovery used for Reviewer A) | sha256 (16) | Status |
|---|---|---|---|
| S1 | `evaluation/policy_v2/GEARIX_SIMILAR_PRODUCTS_POLICY_V2_DRAFT.md` | `44df34b8129da678` | Read; unchanged |
| S2 | `evaluation/policy_v2/ADJUDICATION_REVIEW_MATRIX_V2.csv` | `fa9b9c5d5b157e72` | Read; unchanged |
| S3 | `evaluation/policy_v2/POLICY_V2_VALIDATION_REPORT.md` | `137e3fa327e774b0` | Read; unchanged |
| S4 | Reviewer A completed form: `evaluation/annotation/reviewer_A/annotation_form_completed_reviewer_<U+0650>  A.json` (glob `annotation_form_completed*.json`) | `0fecbdf1f54da31a` | Read-only; unchanged |
| S5 | Reviewer B completed form (`...reviewer_B/annotation_form_completed_reviewer_B.json`) | `129711d77d3b3f21` | Read-only; unchanged |
| S6 | `evaluation/datasets/annotation_pairs_v1.json` (canonical 139 pairs) | `dbe0f8e50dee182e` | Read-only; unchanged |
| S7 | `evaluation/datasets/catalog_snapshot_v1.json` (frozen 50 products) | `8bbb9ebc728cb36f` | Read-only; unchanged |
| S8 | `docs/LEVEL_1_1_EVALUATION_DESIGN.md` (Rev 1.1.3 protocol) | `0bde5b7e92626b0d` | Read; unchanged |
| S9 | `evaluation/reports/ANNOTATION_AUDIT_AND_IRR_REPORT.md` | `1b18cde7e6f8327a` | Read; unchanged |
| S10 | `evaluation/reports/annotation_audit_results.json` | `e104df39821babc7` | Read; unchanged |
| S11 | `evaluation/reports/SECOND_PASS_METHODOLOGY_REVIEW.md` | `31b16364443f80c6` | Read; unchanged |
| S12 | Existing scripts: `generate_unordered_pairs.py`, `prepare_annotation_packages.py`, `validate_human_annotations.py`, `verify_dataset_invariants.py`, `build_policy_v2_matrix.py` | - | Read for schema/convention context |

### Missing sources

- **Gemini Hardware Substitutability Research report - ABSENT** (unchanged from the V2 audit;
  full content search of the workspace returns zero matches). Never used as evidence; the V2.1
  policy re-freezes this as a hard rule and the annotation schema's evidence_class enum marks any
  such material `external_advisory_non_ground_truth` (advisory, never ground truth, and there is
  currently none to mark).
- **Gemini Critical Review report - ABSENT** (same finding and handling).
- All twelve listed source families were found; none fabricated.

## 2. Historical Immutability Verification (executed)

Re-hashing after all generation produced byte-identical digests for every protected artifact
(S1-S11 table above; S6 snapshot pin `8bbb9ebc728cb36f` matches the project's known frozen value).
Nothing was written outside `evaluation/policy_v2_1/` plus the new script; `requirements-dev.txt`
gained one line (`jsonschema==4.26.0`, the dev-only validator dependency). No commit/push.

## 3. Schema Design Decisions

1. **One reviewer per form; judgments per (pair, track, direction).** The V2 correction: Policy
   V2.1 stores 4 independent directional judgments per reviewer per pair
   (`annotations.direct_replacement.{a_to_b,b_to_a}` / `annotations.purchase_alternative.{a_to_b,
   b_to_a}`). Reviewer identity is declared once per form (`reviewer_identity`, with
   schema-enforced reviewer_id/role pairing) - no duplicated generic field names, no cross-reviewer
   keys.
2. **Status values instead of numeric placeholders.** `grade: null` + `status: NOT_REVIEWED`
   until judged; `GRADED` ⇔ grade ∈ {3,2,0} + rationale; `QUARANTINED_MINUS_1` ⇔ grade = −1;
   `RESOLVED_AFTER_CLARIFICATION` ⇔ grade stays −1 with a `resolved_pre_kappa` record. Encoded as
   JSON Schema `if/then` constraints.
3. **Asymmetry flags derived, not free.** Canonical flags are computed from each reviewer's own
   two directional judgments per track (rule documented identically in the policy Section 3.2, the
   schema's `flag_derivation_rule`, and each form's `generation_metadata`); reviewer-entered
   `asymmetry_flags` are consistency cross-checks (mismatch = validation error). Flag enum:
   `SYMMETRIC / ASYMMETRIC / PENDING / QUARANTINED_MINUS_1_UNRESOLVED`; −1 never collapses into 0
   or into a symmetric/positive state.
4. **Separate adjudication model.** `ADJUDICATION_SCHEMA_V2_1.json` defines the adjudication
   registry with const-asserted isolation rules (reviewer annotations immutable; no adjudication
   fields in reviewer forms; no write-back; kappa never uses adjudicated values). −1 is not a
   valid adjudication output (quarantine ⇒ PENDING/DEFERRED). The working registry ships as an
   EMPTY registry; adjudication is NOT performed in this task (constraint honored).
5. **Clarification records are scoped triples.** Each record binds (reviewer, track, direction),
   carries full OEM provenance (`source_name`, `source_url`, `checked_specification`,
   `clarification_outcome`), preserves the original −1/rationale, and holds the per-reviewer
   `resolved_pre_kappa` {grade: 3|2|0|null, status, basis}. No cross-reviewer or cross-track
   auto-resolution.
6. **JSON Schema draft 2020-12**, meta-schema-validated with the `jsonschema` library (v4.26.0);
   pair-ID pattern enforced in-schema; cross-record uniqueness, pair-set equality and product
   reference checks are script-level (stricter than JSON Schema can express).

## 4. Validation Results (all executed - summary)

Machine record: `POLICY_V2_1_VALIDATION_RESULTS.json` - **19/19 checks PASS**.

| Check | Result | Evidence / key figures |
|---|---|---|
| C1 Exactly 139 unique Pair IDs | PASS | canonical count = 139, unique = 139 |
| C2 Pair IDs match canonical dataset | PASS | form pair set == canonical set |
| C3 Product IDs/names match frozen snapshot | PASS | 0 mismatches across 139×2 products × 3 forms |
| C4 Reviewer A and B share the same 139 Pair IDs | PASS | 139/139 both |
| C5 No Reviewer A content in Reviewer B's fields | PASS | 0 contamination pairs; B identity = reviewer_B |
| C6 No Reviewer B content in Reviewer A's fields | PASS | 0 contamination pairs; A identity = reviewer_A |
| C7 DR fields separate from PA fields | PASS | exactly 2 track keys per pair, disjoint |
| C8 Both directions exist per track per reviewer | PASS | 4 directional slots per pair per form (556 per form) |
| C9 No pre-filled grades | PASS | all 556 × 3 judgment slots `grade=null`, `status=NOT_REVIEWED` |
| C10 No historical grade/field names in V2.1 artifacts | PASS | zero hits of 13 historical field names |
| C11 Grade −1 distinct from 0 and pending | PASS | status/grade pairing constraints verified |
| C12 Flags follow the derivation rule | PASS | 5-case synthetic matrix (SYM/ASYM/PENDING/QUARANTINED/IN_PROGRESS) exact |
| C13 Kappa inputs extractable per track | PASS | exercised on blank forms: 0 units, 139 unresolved-flag exclusions per track, tracks never mixed |
| C13b Kappa pipeline + math (SYNTHETIC_TEST) | PASS | sym=1, atb=2, bta=2 units; flag-disagreement excluded from ordinal strata & present in κ_bin; synthetic κ_w(atb)=1.0, κ_w(bta)=1.0, κ_bin=0.5 (n=4, raw 75%, matrix [[1,0],[1,2]]) - known-value validation of the implementations |
| C14 Historical flags not used as new strata | PASS | historical flag field names absent from all artifacts; strata derive only from per-track derived flags |
| C15 Adjudication isolated from reviewer annotations | PASS | zero adjudication field names in annotation schema; zero reviewer field names in adjudication schema |
| C16 All JSON parses | PASS | 6 artifacts parsed and byte-round-tripped |
| C17 JSON Schema validates forms + examples | PASS | 0 validation errors: reviewer form, template, empty registry, EXAMPLE record; meta-schema self-checks passed |
| C17b Filled ADJUDICATED structure validated | PASS | 0 errors (SYNTHETIC_TEST labels only; no project grades) |

**Field counts validated:** 139 pairs × 1 record; per form 556 directional-judgment slots
(each with grade, status, rationale, evidence_references, annotated_at), 278 per track, plus 278
flag slots per form; ×3 forms (template + A + B) = 1,668 judgment slots and 834 flag slots;
adjudication model validated over per-track records (2 tracks × required field sets).

## 5. Reviewer / Track / Direction Separation Checks (explicit)

- **Reviewer separation:** separate files; only own identity; no partner references anywhere
  (checks C5/C6); generator builds forms from the canonical dataset + snapshot only, never from
  any reviewer's grades (provenance noted in every form's `provenance_note`).
- **Track separation:** disjoint `direct_replacement` vs `purchase_alternative` objects
  (check C7); per-track kappa extraction proven independent on blank forms (C13) and on synthetic
  labels (C13b).
- **Direction completeness:** exactly {a_to_b, b_to_a} under every track of every pair of every
  form (check C8).
- **Grade domain:** schemas restrict grades to {3,2,0,-1} with status pairings; adjudicated
  grades to {3,2,0} with `ADJUDICATED` requiring completeness (C11/C17b).
- **Pending-state:** `NOT_REVIEWED`/`PENDING` semantics enforced; no numeric placeholder exists
  anywhere (C9/C11).

## 6. Remaining Methodological Risks (explicit, not hidden)

1. **Kappa runs on the pipeline only with synthetic labels.** The κ_w/κ_bin implementations and
   the extraction pipeline are implemented and verified against known-value synthetic cases, but
   **no real Policy V2.1 kappa figure exists yet** - the annotation cycle has not run. Nothing in
   this package may be quoted as a reliability result.
2. **Reviewer instructions for V2.1 not yet authored.** The forms reference the policy document
   as instruction; a dedicated two-track annotation instructions sheet (successor of the Rev 1.1.3
   instructions) should be produced before the cycle starts.
3. **Reviewer-entered flag mismatches** are validation errors; the operational path (repair
   annotation vs route to adjudication) must be chosen at the first occurrence. Current rule:
   mismatch blocks the pair from automatic strata (PENDING) and is reported.
4. **Annotator timestamps are self-reported**; form schema checks format only. Provenance relies
   on file/system audit, not content authenticity.
5. **Gemini reports remain absent**; any future arrival must pass the provenance rule and can
   never substitute OEM verification or act as ground truth.
6. **7 historical Grade −1 cases stay unresolved** (6 laptop pairs + CAT4_P024_P028 b_to_a);
   resolving them requires the OEM clarification phase, which this task deliberately did not run.
   In the V2.1 cycle these pairs start as fresh pending judgments; the historical −1s remain
   historical context.
7. **`jsonschema` was added to the dev environment** (and pinned in `requirements-dev.txt`) to
   satisfy the real-schema-validation requirement; note this environment change for
   reproducibility.

## 7. Files Created by This Task (nothing else written)

| File | Purpose |
|---|---|
| `evaluation/policy_v2_1/GEARIX_SIMILAR_PRODUCTS_POLICY_V2_1_DRAFT.md` | Deliverable 1 - corrected methodology (V2.1) |
| `evaluation/policy_v2_1/ANNOTATION_SCHEMA_V2_1.json` | Deliverable 2 - JSON Schema (draft 2020-12) for reviewer annotation forms |
| `evaluation/policy_v2_1/ANNOTATION_FORM_V2_1_TEMPLATE.json` | Deliverable 3a - 139-pair blank reviewer-facing template |
| `evaluation/policy_v2_1/ANNOTATION_FORM_V2_1_REVIEWER_A.json` | Deliverable 3b - Reviewer A form (same structure, own identity) |
| `evaluation/policy_v2_1/ANNOTATION_FORM_V2_1_REVIEWER_B.json` | Deliverable 3c - Reviewer B form (same structure, own identity) |
| `evaluation/policy_v2_1/ADJUDICATION_SCHEMA_V2_1.json` | Deliverable 4 - separate adjudication data model + validation rules |
| `evaluation/policy_v2_1/ADJUDICATION_RECORD_V2_1_EMPTY.json` | Working registration file (EMPTY registry; isolation consts asserted) |
| `evaluation/policy_v2_1/POLICY_V2_1_VALIDATION_RESULTS.json` | Machine-readable validation run record |
| `evaluation/policy_v2_1/POLICY_V2_1_VALIDATION_REPORT.md` | This report |
| `scripts/build_policy_v2_1_schema.py` | Generator + check harness (read-only sources; wrote only the files above) |
| `requirements-dev.txt` | +1 line (`jsonschema==4.26.0`) - dev dependency pin only |

Historical artifacts S1-S11: byte-identical before and after (Section 2). Nothing committed or
pushed.

## 8. Status Summary

- **Implemented and verified:** the schema/form package, the derivation rule, the per-track kappa
  extraction pipeline + metric implementations (synthetic known-value tests), JSON schema
  validation, isolation and no-pre-fill guarantees, historical immutability.
- **Designed but not yet exercised on real data:** per-track IRR analyses; adjudication workflow;
  clarification records (models exist and validate; no real records).
- **Pending future reviewer work:** the independent V2.1 annotation cycle (both reviewers, both
  tracks, all 139 pairs, all 278 directed relationships per track), Grade −1 clarifications, then
  the per-track agreement analyses and adjudication.
