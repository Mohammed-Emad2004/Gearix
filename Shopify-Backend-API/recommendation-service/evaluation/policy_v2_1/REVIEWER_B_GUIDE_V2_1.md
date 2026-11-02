# Reviewer B Guide - Policy V2.1 Annotation Round

**Your role:** Reviewer B (form identity: `reviewer_B`, historical role `reviewer_2`)
**Your form (blank master):** `evaluation/policy_v2_1/ANNOTATION_FORM_V2_1_REVIEWER_B.json`
**Shared instructions:** `evaluation/policy_v2_1/REVIEWER_INSTRUCTIONS_V2_1.md`
**Binding policy:** `evaluation/policy_v2_1/GEARIX_SIMILAR_PRODUCTS_POLICY_V2_1_DRAFT.md`

This guide gives Reviewer B everything needed to complete all 139 pairs independently, without ongoing clarification. The evaluation rules in Section 5 are identical to the other reviewer's; only filenames and operational paths differ. You must never see the other reviewer's form or judgments (Section 8 of the shared instructions and rule R10 in Section 5 here).

---

## 0. Environment prerequisite (one-time)

Validation uses the repo's pinned dev environment. From `Shopify-Backend-API/recommendation-service/`:

```powershell
.venv\Scripts\python.exe -m pip install -r requirements-dev.txt
```

(`jsonschema==4.26.0` is the only package the validator needs beyond the repo itself.)

## 1. Setup: create your working copy (do not annotate the master)

Work on a copy so the blank master in `evaluation/policy_v2_1/` stays pristine:

```powershell
Copy-Item evaluation\policy_v2_1\ANNOTATION_FORM_V2_1_REVIEWER_B.json `
  evaluation\annotation\policy_v2_1\round1\working\reviewer_B\ANNOTATION_FORM_V2_1_REVIEWER_B_WORKING.json
```

Annotate ONLY `working\reviewer_B\ANNOTATION_FORM_V2_1_REVIEWER_B_WORKING.json`. Never annotate the blank master, and never touch anything outside your own working and submission directories.

## 2. Form structure (what you are filling)

Top level:

| Field | Meaning |
|---|---|
| `form_kind` = `REVIEWER_B`, `reviewer_identity` | Pre-set. Do not modify. |
| `sources.canonical_pairs_sha256_16` / `catalog_snapshot_sha256_16` | Provenance pins. Do not modify. |
| `generation_metadata.flag_derivation_rule` | The asymmetry-flag rule, embedded for reference. |
| `pairs[]` | The 139 pairs - this is where you work. |

Each `pairs[]` entry:

| Field | Meaning |
|---|---|
| `pair_id`, `category_id`, `category_name` | Fixed pair metadata (e.g. `CAT4_P024_P028`). |
| `product_a`, `product_b` | Frozen product references (`id`, `name`, `categoryId`). Read-only reference for your judgment. |
| `annotations.direct_replacement.a_to_b` / `.b_to_a` | Track A (DR), the two directions. |
| `annotations.purchase_alternative.a_to_b` / `.b_to_a` | Track B (PA), the two directions. |
| `asymmetry_flags.direct_replacement` / `.purchase_alternative` | Optional self-report cross-check (Section 3). |
| `clarification_records` | Empty during the main phase; used only in the Grade -1 clarification workflow. |

Each directional judgment object (4 per pair) starts as:

```json
{ "grade": null, "status": "NOT_REVIEWED", "rationale": null,
  "evidence_references": [], "annotated_at": null }
```

A completed GRADED judgment looks like:

```json
{ "grade": 2, "status": "GRADED",
  "rationale": "Same socket and DDR generation confirmed in the snapshot; capacity delta requires a bounded platform check that the support list documents; therefore conditional in-place replacement.",
  "evidence_references": [
    { "source_name": "catalog_snapshot_v1", "source_url": null,
      "checked_specification": "Both CPUs: socket AM4, DDR4; motherboards: same ATX class",
      "evidence_class": "catalog_snapshot_v1", "accessed_at": null, "notes": null }
  ],
  "annotated_at": "2026-11-02T14:30:00Z" }
```

A QUARANTINED judgment:

```json
{ "grade": -1, "status": "QUARANTINED_MINUS_1",
  "rationale": "Decision-critical: whether EITHER laptop's soldered memory and storage can be reconfigured is absent from both catalog entries; per instructions, do not invent specs; unresolved.",
  "evidence_references": [
    { "source_name": "catalog_snapshot_v1", "source_url": null,
      "checked_specification": "Both CPUs: socket AM4, DDR4; motherboards: same ATX class",
      "evidence_class": "catalog_snapshot_v1", "accessed_at": null, "notes": null }
  ],
  "annotated_at": "2026-11-02T14:45:00Z" }
```

Field rules per judgment:

- `grade`: `3 / 2 / 0` only when `status=GRADED`; `-1` only when `status=QUARANTINED_MINUS_1` (and stays -1 under `RESOLVED_AFTER_CLARIFICATION`); `null` while `NOT_REVIEWED`/`IN_PROGRESS`.
- `rationale`: required (non-empty) for `GRADED` and `QUARANTINED_MINUS_1`; keep the original text when a direction later resolves via clarification.
- `evidence_references[]`: 1+ entry for graded/quarantined directions; each entry needs `source_name`, `checked_specification`, and `evidence_class` (`catalog_snapshot_v1` in this phase; `source_url` may be `null`).
- `annotated_at`: UTC timestamp string like `2026-11-02T14:30:00Z` (set when you finalize the direction).

## 3. The four judgments you owe for every pair

For every one of the 139 pairs, record all four:

1. `direct_replacement.a_to_b` - B replaces A inside A's system context
2. `direct_replacement.b_to_a` - A replaces B inside B's system context
3. `purchase_alternative.a_to_b` - buyer of A considers B for the same hardware role
4. `purchase_alternative.b_to_a` - buyer of B considers A for the same hardware role

Treat 1 and 2 as fully independent questions, and 3 and 4 as fully independent questions (Section 5, rules R1-R3). Finish all four for a pair before moving to the next pair.

`asymmetry_flags` (optional): after both directions of a track are resolved, you may self-report `SYMMETRIC` / `ASYMMETRIC` (or `QUARANTINED_MINUS_1_UNRESOLVED`). It must equal the value derived from your own two directional grades, otherwise the validator fails with a mismatch. Simplest safe practice: leave both `null` and let the derivation do its job; the derived value is canonical regardless.

## 4. Worked examples (hypothetical training examples - NOT dataset pairs, NOT suggested grades)

These use invented products to illustrate reasoning patterns. Never copy a grade from an example into a real pair; every dataset pair is judged on its own snapshot evidence.

Example 1 - DR, symmetric-ish: Product A and Product B are both 16 GB DDR4 UDIMM 3200 MHz kits.
- DR a_to_b and DR b_to_a: both directions are the same physical swap; if motherboard support / generation / form factor are evidenced chain-complete, both can be 3. Equal grades -> derived flag `SYMMETRIC`.
- PA a_to_b and PA b_to_a: same role, same capacity class -> also naturally symmetric (3/2). Symmetry is a RESULT, not a goal: never fudge one direction to make flags match.

Example 2 - DR, directional asymmetry: Product A is a CPU cooler supporting socket X only; Product B supports sockets X and Y.
- DR a_to_b (replace A with B inside A's socket-X system): B covers X; if thermal/size/clearance chain is evidenced -> 3.
- DR b_to_a (replace B with A inside B's socket-Y system): A does not mount on Y -> confirmed incompatibility -> 0.
- Result ASYMMETRIC in DR. This is normal and correct; the flags then sit in a disagreement-analysis bucket only if the other reviewer derived something different.

Example 3 - PA mostly role-driven: Product A = 650 W PSU, Product B = 850 W PSU.
- PA both directions: same hardware role (PSU); the extra headroom is a named trade -> typically 2 or 3 both ways (platform change irrelevant for PA).
- DR depends on the described system: without any stated system wattage requirement, wattage adequacy is decision-critical -> if the host context is unknown and decision-critical, use -1, NOT 0 (Section 5).
- Symmetric PA + quarantined DR on the same pair is a legitimate, expected combination.

Example 4 - The -1 vs 0 boundary (most important single skill):
- Wrong: "I cannot prove the RAM works on this board, so grade 0." -> This converts unknown into confirmed-incompatible. Correct: support-list evidence missing -> grade -1 with the missing specification named.
- Wrong: "Different display panel type (TN vs IPS), so 0." -> Panel type alone is not a confirmed incompatibility for the role; if laptop SKUs differ enough that intended-use evidence is missing, -1; if price-class and storage-role evidence confirm a different role altogether, grade on the evidence you DO have.
- Wrong: cross-socket CPUs wrestled into 2 "because same category". -> Cross-socket is a platform change; DR 0 while PA may still be 2/3.

Example 5 - PA directional asymmetry: Product A = entry gaming laptop; Product B = thin office ultrabook.
- PA a_to_b (buyer of the gaming laptop considers the ultrabook): role shifts from sustained-performance gaming to office portability; judge honestly and name the trade; this can plausibly be 2 (reasonable) or 0 (role mismatch), based on evidence.
- PA b_to_a (buyer of the ultrabook considers the gaming laptop): same role question with the direction reversed; frequently the two directions land differently (e.g., 2 and 0). Grade each direction independently.

## 5. Evaluation rules (identical core - same wording as Reviewer A's guide)

**R1 - Four independent judgments.** Every pair gets four separate judgments: DR a_to_b, DR b_to_a, PA a_to_b, PA b_to_a. No grade is ever copied between directions, between tracks, or between pairs.

**R2 - Track definitions.** DR: can B replace A within A's existing system context without a major platform change (bounded adjustments only)? PA: could a buyer of A reasonably purchase B for the same general hardware role, even if a different platform/build is required? The tracks are independent intents; a pair may be DR 0 and PA 3 (cross-socket CPUs), and vice versa. Never produce one blended grade for a pair.

**R3 - Direction semantics.** a_to_b = replace A with B in A's context (DR) / buyer of A considers B (PA). b_to_a = the mirror image inside B's context. Contexts differ; grade each direction on its own evidence.

**R4 - Grades.**
- 3: full requirement chain evidenced; no platform change (DR) / essential same-role alternative (PA).
- 2: confirmed compatibility with bounded, named adjustments (DR) / same-role alternative with a named, acceptable trade (PA).
- 0: confirmed, evidence-backed incompatibility or platform-component replacement required or extreme role mismatch (DR) / not a sensible same-role alternative, evidence-anchored (PA). Ignorance of compatibility is NEVER 0.
- -1: decision-critical information missing -> quarantine, with rationale naming exactly what is missing and why it is decision-critical. -1 is never converted to 0 and never treated as an ordinal score.

**R5 - Interface compatibility is necessary but not sufficient (DR).** Full chain per category:

| Category | Necessary interface(s) | Also required to consider (never auto-assumed) |
|---|---|---|
| CPUs | Socket family | Board support list; BIOS version; memory compatibility; platform limits; power delivery where relevant |
| GPUs | PCIe interface | Power-connector needs; PSU adequacy; card dimensions; case clearance |
| RAM | DDR generation; DIMM/SO-DIMM | Capacity; module configuration; board support; speed limits where relevant |
| Motherboards | CPU socket; memory generation; form factor | Actual CPU support; BIOS support; case compatibility |
| Storage | SATA/NVMe protocol; form factor; M.2 keying where relevant | Host interface support; capacity; storage role |
| Power supplies | Standard (ATX class); connectors | Wattage adequacy for the described system; required connectors; efficiency class is a feature, not a guarantee |
| CPU coolers | Socket mounting support | Thermal requirements; radiator size; case and RAM clearance; mounting hardware |
| Laptops | Whole-device context | Exact SKU; CPU; GPU; RAM; storage; display; ports; intended use |

**R6 - Product-level vs system-level.** Interface facts are product-level; DR asks a system-level question. Never invent a host system (motherboard, case, PSU) that the snapshot does not state; when the host context is unknown AND decision-critical, grade -1.

**R7 - Evidence discipline.** Evidence in this phase = the frozen catalog snapshot only (`evidence_class: catalog_snapshot_v1`). Record the exact specification checked in every reference. No AI reports, no other reviewer, no historical grades, no invented specifications may inform your grades. Rationale must name facts, the decision path, and (for 2/0/-1) the named adjustments / confirmed conflict / missing specification.

**R8 - Standing prohibitions (historical audit lessons, binding).** Same category is never an automatic positive; cross-category is never an automatic 0 (HDD vs SSD is not auto-irrelevant); an interface match never proves DR by itself; wattage/panel-type differences alone are not auto-0 (CAT6_P038_P041 precedent) nor auto--1; on laptops do not invent missing specifications and evaluate spec-by-spec on what is present (CAT8 precedent: the six laptop pairs must be judged from stated evidence only, likely with -1 where configured peripherals are decision-critical); cross-socket CPU pairs are DR 0 candidates while PA may remain positive (CAT1_P003_P008 precedent: never one blended grade for both tracks).

**R9 - Symmetry flags.** Your per-track flags are (only) derived from your own two directional grades: unresolved -1 -> `QUARANTINED_MINUS_1_UNRESOLVED`; any pending -> `PENDING`; equal -> `SYMMETRIC`; else `ASYMMETRIC`. Optional self-reports are cross-checks that must match the derived value. Never report SYMMETRIC/ASYMMETRIC while a direction is pending or quarantined-unresolved.

**R10 - Independence.** Do not see, seek, or discuss the other reviewer's form or judgments before the annotation round is complete for both reviewers. Do not derive your judgments from consensus/adjudicated values, AI-generated recommendations, or historical grades. Historical material is audit context only.

**R11 - Statuses & lifecycle.** `NOT_REVIEWED` -> (optionally `IN_PROGRESS`) -> `GRADED` / `QUARANTINED_MINUS_1`. Only after ALL 139 pairs are done does the -1 clarification phase begin (per reviewer, per track, per direction; originals preserved; resolved value lives only in `resolved_pre_kappa`); a direction then becomes `RESOLVED_AFTER_CLARIFICATION` (grade stays -1). One clarification record binds exactly one (reviewer, track, direction); no cross-track or cross-reviewer resolution. Clarification evidence uses `evidence_class: "external_oem_clarification"`; the enum also reserves `external_advisory_non_ground_truth` for advisory material, which is never ground truth.

## 6. Common mistakes and how to avoid them

| Mistake | Why it is wrong | Do instead |
|---|---|---|
| Grade 0 because compatibility "cannot be proven" | Converts unknown into confirmed-incompatible | -1 with the missing spec named (only if decision-critical); otherwise grade on the evidence you have |
| Using 0 as a cop-out ("unknown => 0") | 0 is a confirmed-conflict verdict, not a knowledge state | 0 requires a confirmed conflict in the snapshot; -1 for decision-critical unknowns; 2/3 for bounded/full evidence |
| Copying a grade across directions or tracks | Violates R1/R3 | After grading a_to_b, re-evaluate the context evidence before writing b_to_a (and the mirror logic for PA) |
| One blended grade for DR+PA | Violates track independence (R2) | Grades live in separate track objects - never reconcile them |
| Same category -> automatic positive | Never assumed | Run the full category chain in R5 before any grade |
| Rationalizing grades generically ("it is compatible"), or going 0 on price/panel-type differences alone | Not auditable; auto-disqualifier confusion (CAT6 precedent) | Name the facts and the decision path; 0 only for a conflict confirmed in the snapshot |
| Writing a grade while `status` is still `NOT_REVIEWED` | Invalid state; validator fails | Set `status=GRADED` (or `QUARANTINED_MINUS_1`) the moment you finalize |
| Leaving `annotated_at` empty on a finalized direction | Validator format check fails | Set your own UTC timestamp (`...Z`) when finalizing |
| Auto-resolving a -1 from other grades or from the other reviewer | The clarification lifecycle is per-direction and per-reviewer (R11) | Keep -1 quarantined until the clarification phase; resolution only via your own clarification record |
| Self-reporting asymmetry flags eagerly | Cross-check failure (validator C-V7) | Leave `asymmetry_flags` null; report only after both directions resolve, matching R9 |
| Editing product_a / product_b / pair metadata | Corrupts provenance (validator C-V5) | These fields are fixed reference data - do not modify them |
| Working in the wrong file or annotating the blank master | Breaks the frozen master and provenance | Always annotate only your working copy (Section 1) |
| Peeking at or discussing the other reviewer's form or judgments | Breaks independence (R10) | Finish your own form first; comparison comes only after both reviewers are done |

## 7. Validating your form (exact commands)

Run from `Shopify-Backend-API/recommendation-service/` (PowerShell). Working check any time (prints failures plus your progress summary):

```powershell
.venv\Scripts\python.exe scripts\validate_v2_1_reviewer_form.py `
  evaluation\annotation\policy_v2_1\round1\working\reviewer_B\ANNOTATION_FORM_V2_1_REVIEWER_B_WORKING.json `
  --expect-reviewer reviewer_B
```

Submission gate (only when you believe you are done):

```powershell
.venv\Scripts\python.exe scripts\validate_v2_1_reviewer_form.py `
  evaluation\annotation\policy_v2_1\round1\working\reviewer_B\ANNOTATION_FORM_V2_1_REVIEWER_B_WORKING.json `
  --expect-reviewer reviewer_B --require-complete
```

Interpretation:

- Exit 0 + `RESULT: VALID` = good (with `--require-complete`: ready to submit).
- Exit 1 = invalid; the `FAIL` lines tell you exactly which pair/track/direction violated which rule. Fix and re-run.
- The progress summary (counts per status / per track and the "% at final status" figure) is your own progress tracker - run it after every category.

The validator is read-only: it never modifies your form.

## 8. Submitting and preserving the original submitted form

1. When your form passes the `--require-complete` check, copy it into the submission directory with the timestamped naming convention (see `round1\README_SUBMISSIONS.txt`):

```powershell
Copy-Item evaluation\annotation\policy_v2_1\round1\working\reviewer_B\ANNOTATION_FORM_V2_1_REVIEWER_B_WORKING.json `
  evaluation\annotation\policy_v2_1\round1\submissions\reviewer_B\ANNOTATION_FORM_V2_1_REVIEWER_B_SUBMITTED_<UTC timestamp>.json
```

Example filename: `ANNOTATION_FORM_V2_1_REVIEWER_B_SUBMITTED_20261105T090000Z.json` (format `YYYYMMDDTHHMMSSZ`).

2. Re-run the validator on the SUBMITTED file (fresh path, same flags plus `--require-complete`) and expect exit 0 - this proves the immutable record itself validates.
3. The submitted file is an immutable record: never edit, rename, or delete it afterwards. Your working copy stays as your own scratch version; keep it if you like. If a correction is ever unavoidable after submission, create a NEW timestamped file and document the reason in the round directory - never amend a submitted file.
4. Do not copy anything into the other reviewer's directories, and do not touch the historical folders `evaluation/annotation/reviewer_A/` or `.../reviewer_B/` - those contain the Rev 1.1.3-era records and must remain untouched.

## 9. After you finish

- Both reviewers submit; then the Grade -1 clarification phase runs (if any -1s exist) per shared instructions Section 9.
- Only after both reviewers complete everything may inter-rater reliability (kappa) and adjudication be computed. You play no role there, and you must not compute or request kappa values yourself.
- Your deliverable is one validated, submitted form: 139 pairs x 4 directional judgments, all statuses final, every graded/quarantined direction carrying rationale + evidence.
