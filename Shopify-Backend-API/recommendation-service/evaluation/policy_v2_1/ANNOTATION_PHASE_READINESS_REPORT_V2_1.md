# Annotation Phase Readiness Report - Policy V2.1 (Round 1)

**Date:** 2026-11-01
**Version of this report:** 1.0
**Methodology in force:** `GEARIX_SIMILAR_PRODUCTS_POLICY_V2_1_DRAFT.md` (FROZEN for this annotation round - no methodology changes are permitted without a new policy version)
**Status: READY TO LAUNCH.** Every check below was actually executed on 2026-11-01. Annotation itself has NOT started; no grades exist anywhere.

---

## 1. What was done (scope)

1. Inspected the existing Policy V2.1 package (Section 2) - nothing recreated, nothing redesigned.
2. Freezed the methodology for the round (no changes to any schema, form, or policy file).
3. Created reviewer documentation (Section 3): one shared instruction document + two reviewer-specific guides.
4. Added the missing **operational validator** `scripts/validate_v2_1_reviewer_form.py` (read-only) so reviewers have an exact, enforceable validation command (Section 5).
5. Created the round's working/submission directory skeleton under `evaluation/annotation/policy_v2_1/round1/`.
6. Verified both reviewer forms structurally and against the schema (Section 4).
7. Re-ran repo checks and re-verified historical immutability (Section 6).

## 2. Inspection results (existing V2.1 artifacts - all found intact)

| Artifact | Path | State |
|---|---|---|
| Policy document | `evaluation/policy_v2_1/GEARIX_SIMILAR_PRODUCTS_POLICY_V2_1_DRAFT.md` | Present; frozen methodology of record |
| Annotation schema | `evaluation/policy_v2_1/ANNOTATION_SCHEMA_V2_1.json` | Present (draft 2020-12) |
| Reviewer A form | `evaluation/policy_v2_1/ANNOTATION_FORM_V2_1_REVIEWER_A.json` | Present; blank; verified (Section 4) |
| Reviewer B form | `evaluation/policy_v2_1/ANNOTATION_FORM_V2_1_REVIEWER_B.json` | Present; blank; verified (Section 4) |
| Blank template | `evaluation/policy_v2_1/ANNOTATION_FORM_V2_1_TEMPLATE.json` | Present; untouched |
| Adjudication schema | `evaluation/policy_v2_1/ADJUDICATION_SCHEMA_V2_1.json` | Present; isolation rules intact |
| Adjudication record | `evaluation/policy_v2_1/ADJUDICATION_RECORD_V2_1_EMPTY.json` | Present; EMPTY registry (correct - adjudication not performed) |
| Validation results | `evaluation/policy_v2_1/POLICY_V2_1_VALIDATION_RESULTS.json` | Present (19/19 from the build) |
| Validation report | `evaluation/policy_v2_1/POLICY_V2_1_VALIDATION_REPORT.md` | Present |

Historical artifacts (Rev 1.1.3 dataset `dbe0f8e50dee182e`, snapshot `8bbb9ebc728cb36f`, both completed reviewer forms, V2 dossier, reports, design doc) - re-hashed after ALL work: **byte-identical, nothing modified** (Section 6).

## 3. Reviewer documentation (created this task)

| File | Language/Rules | Purpose |
|---|---|---|
| `evaluation/policy_v2_1/REVIEWER_INSTRUCTIONS_V2_1.md` | Shared | Operational shared instructions: purpose, DR vs PA, directions, grades, -1 rules, category requirement chains, product-vs-system compatibility, evidence/rationale writing, statuses, clarification workflow, imports, independence, save/validate/submit |
| `evaluation/policy_v2_1/REVIEWER_A_GUIDE_V2_1.md` | Reviewer A | Correct form filename; working-copy setup; form structure; the 4 judgments per pair; JSON fill examples; hypothetical worked examples incl. directional asymmetry; common mistakes; exact validation commands; submission & immutable-preservation procedure |
| `evaluation/policy_v2_1/REVIEWER_B_GUIDE_V2_1.md` | Reviewer B | Same structure for Reviewer B |

Guide-agreement verification (executed):

- **Line-level diff of both guides:** the ONLY differing lines are reviewer-identity tokens (form filenames, reviewer IDs, paths, form-kind values) - **0 unexpected divergences**. The evaluation-rules core (R1-R11), worked examples, and the common-mistakes table are word-identical between the guides.
- **Enum agreement with `ANNOTATION_SCHEMA_V2_1.json`** (executed): all 5 statuses, both track field names, all 4 flag values, all 3 `evidence_class` values, and grade values {3, 2, 0, -1} appear consistently in all three documents. Exit 0.
- Pair-ID mentions in the docs are limited to the standing policy-precedent pair IDs (CAT1_P003_P008, CAT4_P024_P028, CAT6_P038_P041, CAT7_P045_P046) - no real grades or judgments are suggested anywhere.
- No other reviewer's form, annotations, or grades are included in either guide; each guide names only its own reviewer.

## 4. Form verification (executed this task)

Run on both blank masters via the new validator plus a direct slot census:

| Check | Reviewer A | Reviewer B |
|---|---|---|
| Unique Pair IDs | 139 / 139 | 139 / 139 |
| Pair-ID set equal to canonical dataset | yes | yes |
| Product refs match frozen snapshot | yes | yes |
| Directional judgment slots per form | 556 (4 x 139) | 556 (4 x 139) |
| DR slots (a_to_b + b_to_a) | 278 | 278 |
| PA slots (a_to_b + b_to_a) | 278 | 278 |
| Pre-filled grades / non-NOT_REVIEWED statuses | 0 | 0 |
| JSON Schema validation (draft 2020-12 + format checks) | VALID | VALID |
| Reviewer identity | reviewer_A only | reviewer_B only |
| Historical field names / adjudication fields inside forms | none | none |

## 5. The validator (`scripts/validate_v2_1_reviewer_form.py`)

Read-only (never writes); reuses the canonical methodology implementation from `build_policy_v2_1_schema.py` so reviewer-side validation cannot diverge from the policy. Checks: JSON parse; full JSON Schema validation (with date-time/URI format checks); reviewer identity vs `--expect-reviewer`; 139 unique canonical pair IDs; snapshot product references; 556 slot existence with valid status/grade/rationale pairings; derived-vs-reported asymmetry flag cross-check; absence of historical and adjudication fields; optional `--require-complete` submission gate; prints a per-status/per-track progress summary.

Verification executed this task:

| Test | Expected | Result |
|---|---|---|
| Blank form A + `--expect-reviewer reviewer_A` | VALID, exit 0 | PASS |
| Blank form B + `--expect-reviewer reviewer_B` | VALID, exit 0 | PASS |
| Negative: grade in a NOT_REVIEWED slot + GRADED without rationale | INVALID, exit 1 | PASS (caught) |
| Negative: premature SYMMETRIC flag on pending track | INVALID, exit 1 | PASS (caught) |
| Negative: `--require-complete` on blank form | INVALID, exit 1 | PASS (caught) |
| Negative: form B submitted with `--expect-reviewer reviewer_A` | INVALID, exit 1 | PASS (caught) |

Ruff on the new script: clean. Full test-suite unaffected.

## 6. Repo state + historical immutability (executed)

- `ruff check scripts tests app`: all checks passed, exit 0.
- `pytest`: **164 passed, exit 0**.
- Historical SHA-256 digests re-checked after all writes - all unchanged: reviewer A original `0fecbdf1f54da31a`; reviewer B original `129711d77d3b3f21`; dataset `dbe0f8e50dee182e`; snapshot `8bbb9ebc728cb36f`; policy V2 files `44df34b8129da678` / `fa9b9c5d5b157e72` / `137e3fa327e774b0`; reports and design doc unchanged.
- Not touched: production recommendation code, .NET backend, dataset, snapshot, historical annotations/reports/policies. Nothing committed or pushed.

## 7. Exact reviewer validation commands

From `Shopify-Backend-API/recommendation-service/` (PowerShell), **Reviewer A**:

```powershell
# periodic progress check
.venv\Scripts\python.exe scripts\validate_v2_1_reviewer_form.py `
  evaluation\annotation\policy_v2_1\round1\working\reviewer_A\ANNOTATION_FORM_V2_1_REVIEWER_A_WORKING.json `
  --expect-reviewer reviewer_A

# submission gate (after the last pair)
.venv\Scripts\python.exe scripts\validate_v2_1_reviewer_form.py `
  evaluation\annotation\policy_v2_1\round1\working\reviewer_A\ANNOTATION_FORM_V2_1_REVIEWER_A_WORKING.json `
  --expect-reviewer reviewer_A --require-complete
```

**Reviewer B:** the same commands with `reviewer_B` / `REVIEWER_B` paths. Exit 0 = valid (with the gate: ready to submit); exit 1 = read the FAIL lines; exit 2 = usage error. Then submit per `round1\README_SUBMISSIONS.txt` (timestamped copy into `submissions\reviewer_X\`, never edited afterwards), and re-validate the SUBMITTED file.

## 8. Annotation workflow + progress procedure (operational)

1. Each reviewer receives ONLY their own guide + their own form. Ensure the handoff keeps the other reviewer's file inaccessible.
2. Setup: `Copy-Item` the master into `round1\working\<reviewer>\..._WORKING.json` (commands in each guide Section 1 / `round1\README_SUBMISSIONS.txt`).
3. Annotate category by category (CAT1 ... CAT8), all four judgments per pair, per judge invariants: grades from snapshot evidence only; -1 with a named missing specification when decision-critical; rationale + `annotated_at` for every finalized direction; leave `asymmetry_flags` null (derived values are canonical).
4. Progress tracking: run the working check after each category; it prints per-status counts, per-track per-direction counts, and the "% of slots at a final status". Suggested milestones: after each category, after DR fully done, after PA fully done.
5. Completion gate: `--require-complete` must exit 0 (no `NOT_REVIEWED`/`IN_PROGRESS` left anywhere; quarantined -1s are a valid final annotation-phase state).
6. Submission: timestamped copy into `submissions\<reviewer>\`; re-validate the submitted file; submitted forms are immutable records.
7. Only after both submissions: Grade -1 clarification phase (per reviewer, per track, per direction, per Policy V2.1 Section 9), then kappa/IRR, then adjudication in the separate data model. **No real kappa is computed or reported before both reviewers finish; adjudication uses no consensus grades as kappa inputs.**

## 9. Blocking issues

None. The phase can start immediately.

Operational notes (non-blocking):
- The validator needs `jsonschema==4.26.0` (already pinned in `requirements-dev.txt` and installed in `.venv`; reviewers run `pip install -r requirements-dev.txt` once - guides Section 0).
- If a reviewer insists on Windows-only tooling, any JSON-capable editor works; the validator is the source of truth, not editor linting.
- The seven historical Grade -1 cases remain historical; in this round the corresponding pairs start as fresh pending judgments like every other pair.

## 10. What has NOT happened (anti-claim statement)

- Annotation has NOT started; zero grades exist in any V2.1 form.
- No kappa / IRR number has been computed for the new round.
- No clarification, no adjudication, no ground truth.
- The only "completed" validations are structural/schema checks of BLANK forms plus negative-control tests of the validator.
