# Reviewer Instructions - Policy V2.1 Annotation Round (Shared)

**Applies to:** `ANNOTATION_FORM_V2_1_REVIEWER_A.json` / `ANNOTATION_FORM_V2_1_REVIEWER_B.json`
**Methodology:** `evaluation/policy_v2_1/GEARIX_SIMILAR_PRODUCTS_POLICY_V2_1_DRAFT.md` (frozen for this round)
**Data:** 139 unique unordered product pairs (278 directed relationships per track), 50 hardware products, 8 categories
**Reviewer copies of this document:** `REVIEWER_A_GUIDE_V2_1.md`, `REVIEWER_B_GUIDE_V2_1.md` (identical evaluation rules; operational sections differ only in filenames)

This document explains how to annotate. It adds no new rules; everything below restates Policy V2.1 in operational terms. If anything is ambiguous, the policy document and the annotation schema (`ANNOTATION_SCHEMA_V2_1.json`) are the binding references.

---

## 1. Purpose of the annotation

The Similar Products recommender must be evaluated against human judgments. There is no real user-interaction data, so your independent annotations ARE the evaluation data. Policy C (adopted in Policy V2, carried into V2.1) keeps two recommendation intents independent:

- **Track A - Direct Replacement (DR)**
- **Track B - Purchase Alternative (PA)**

For every pair you grade **both tracks, both directions** (4 judgments). These grades later feed per-track inter-rater reliability (quadratic weighted kappa / binary asymmetry kappa), clarification handling, and adjudication. Your job is to record YOUR OWN judgment with evidence - not to predict anyone else's or to be "right by consensus".

## 2. The two tracks (never merge them)

| Track | Question | Key discriminating feature |
|---|---|---|
| **DR** | Can product **B replace product A within A's existing system context** without requiring a major platform change? | In-place substitution; bounded adjustments only; a platform change (e.g., new CPU socket implying new board) caps DR, usually at 0 |
| **PA** | Could a customer considering buying product **A** reasonably purchase product **B for the same general hardware role**, even if a different platform or build is required? | Purchase-level role substitutability; platform/build change is acceptable and does NOT automatically lower PA |

The two intents are separate. The same pair can be 0 on DR and 2/3 on PA - that is a normal, expected outcome (cross-socket CPUs are the canonical example). Never negotiate a single blended grade between the tracks.

## 3. The two directions (both, for every pair, in every track)

- **a_to_b**: replace **A with B** in A's system context (DR) / buyer of A considers B (PA).
- **b_to_a**: replace **B with A** in B's system context (DR) / buyer of B considers A (PA).

The two directions are **independent judgments**. Contexts and needs differ between the two directions. Evaluate each direction on its own evidence; do not copy a grade across directions (see Section 4 of the reviewer guides for a worked asymmetry example).

JSON field names you will see in the form: `annotations.direct_replacement.a_to_b` / `.b_to_a` = Track A (DR); `annotations.purchase_alternative.a_to_b` / `.b_to_a` = Track B (PA).

Your per-track asymmetry flags are **derived** from your two directional grades by a fixed rule (Policy V2.1 Section 3.2): unresolved -1 -> `QUARANTINED_MINUS_1_UNRESOLVED`; any pending direction -> `PENDING`; equal final grades -> `SYMMETRIC`; otherwise -> `ASYMMETRIC`. You may optionally self-report the flag in `asymmetry_flags`, but it is only a cross-check: it must match the derived value or the validator fails. Do not enter a SYMMETRIC/ASYMMETRIC self-report before both directions of the track are resolved.

## 4. Grades - exact meaning (per track, per direction)

| Grade | DR (Track A) | PA (Track B) |
|---|---|---|
| **3** | Drop-in replacement: the full compatibility requirement chain is evidenced; no platform change; no additional purchases that change the system. | Essential alternative: same general hardware role, comparable tier / price class / intended use; a required platform change does not count against it. |
| **2** | Conditional replacement: confirmed compatibility WITH bounded adjustments inside the same system (driver/profile steps, bounded capacity/tier delta). | Reasonable alternative: same role with a named, acceptable trade (tier / capacity / price class / platform). |
| **0** | Not replaceable in place: **confirmed, evidence-backed** incompatibility, or a required platform-component replacement, or an extreme role mismatch. | Not a purchase alternative for that buyer's role and stated use - must be evidence-anchored, never automatic from price ratio alone. |
| **-1** | Insufficient information for THIS direction; quarantine + clarification lifecycle (Section 5). | Same. |

Two standing prohibitions (from historical audit precedent, still binding):

- Same category is NEVER automatically a positive grade; cross-category is never automatically 0 (an HDD vs SSD pair is not auto-irrelevant).
- Interface compatibility (socket, PCIe, SATA) alone NEVER proves a positive DR grade (Section 6).

## 5. When information is insufficient (-1), and what -1 is NOT

- Confirm you have actually checked the catalog fields (the frozen snapshot) for anything decision-relevant before quarantining. If the catalog answers the question and the answer is "incompatible", the grade is 0 (Route A below), not -1.
- Do not pre-justify 0 from secondary factors (wattage differs, TN vs IPS) when the pair is otherwise role-comparable. Those are legitimate rationale content, not automatic disqualifiers. This is the standing CAT6_P038_P041 lesson.
- On laptops, do NOT invent missing specifications and do not auto-0 this pair; evaluate spec-by-spec on what is present, then grade each direction on the state of the evidence. This is the standing CAT8 lesson.
- A capacity/feature gap turns into a -1 only when the gap depends on information that is genuinely absent (e.g., configured modules for RAM, fps measurements for displays) AND an investigator must decide both directions independently.
- Use -1 when missing information is **decision-critical**: you cannot responsibly pick 3/2/0 for that direction because a required fact is unknown.
- -1 requires a rationale that names **exactly what is missing and why it is decision-critical**. "Not sure" is not sufficient.
- **Do not automatically assign 0 merely because compatibility cannot be proven.** The three states are distinct:

| State | Meaning | Grade |
|---|---|---|
| Confirmed incompatibility (evidence shows a conflict) | In-place replacement impossible / not a sensible same-role PA in the concrete sense at issue | **0** |
| Unknown compatibility (decision-critical fact missing; checked, not found) | Cannot decide for this direction | **-1** |
| Confirmed compatibility with bounded adjustments | Replaceable with named, bounded steps | **2** (or 3) |

- Never convert -1 into 0 "to be safe", and never treat -1 as an ordinal score. The original -1 is preserved; only the separate Grade -1 clarification workflow (Section 9) can produce a resolved value.
- Price or tier differences alone are never Grade 0 in PA (and never automatically -1); they are rationale content for 2 vs 3.

## 6. Technical compatibility requirements per category (DR; necessary but NOT sufficient)

**Binding doctrine: interface compatibility is necessary where applicable, but interface compatibility alone is not sufficient to establish a successful Direct Replacement.** Evaluate the full requirement chain; treat each listed requirement as a question to check, not something to assume. Nothing beyond the catalog snapshot counts as evidence in the main phase (see Section 7).

| Category | Necessary interface(s) | Additional requirements to consider (never auto-assume) |
|---|---|---|
| CPUs | Socket family | Motherboard CPU support list; BIOS version; memory compatibility; platform limitations; power delivery (TDP/VRM class) where relevant |
| GPUs | PCIe interface | Power-connector requirements; PSU adequacy; card physical dimensions; case clearance |
| RAM | DDR generation; DIMM vs SO-DIMM | Capacity; module/kit configuration; motherboard support; speed/XMP limits where relevant |
| Motherboards | CPU socket; memory generation; form factor | Actual CPU support; BIOS support; chipset feature sufficiency; case compatibility |
| Storage | SATA/NVMe protocol; physical form factor; M.2 keying where relevant | Host interface support; capacity; intended storage role |
| Power supplies | Physical standard (ATX class); connectors | Wattage adequacy for the described system; required power connectors; efficiency class is a product feature, NOT a compatibility guarantee |
| CPU coolers | Socket mounting support | CPU thermal requirements; radiator size; case clearance; RAM clearance; mounting hardware |
| Laptops | Whole-device context | Exact SKU; CPU; GPU; RAM; storage; display; ports; intended use |

**Product-level vs system-level compatibility (critical distinction for DR):** interface answers are product-level facts ("can B physically connect where A was"). DR grades concern a system-level question ("can B replace A inside a given machine"). The catalog snapshot does not describe any particular buyer's motherboard, case, or PSU - so never assume a host system that is not stated (never invent a motherboard, case, PSU, or GPU for the buyer), and grade -1 when that host information is decision-critical.

## 7. Evidence requirements and how to write rationales

Every GRADED / QUARANTINED_MINUS_1 judgment must carry a rationale. Every record must be justified by catalog facts; nothing else (advisories, AI-generated research, other reviewers) counts as evidence in this phase.

Evidence best practices:

1. **Check first**: before using 0 for a DR failure, confirm the required interfaces genuinely conflict in the snapshot; interfaces for both products are all in the catalog.
2. **Cite the catalog snapshot** (`evidence_class: "catalog_snapshot_v1"`) as your primary reference. Record the exact specification used, e.g.:
   `checked_specification: "CPU A socket FM2 vs CPU B socket AM4 vs CPU A socket FM2"`.
3. Optional URL: for catalog evidence you may leave `source_url: null` (the hash-pinned snapshot is the source of truth). If you reference an already-known public page, give the URL and date; it is recorded context for auditors.
4. **Per-direction examples**:
   - DR a_to_b 3 with full chain evidenced: `rationale: "B is confirmed in the support list, supported RAM generation, same interface; full chain evidenced in the snapshot"`, evidence entry with source_name "catalog_snapshot_v1", checked_specification "category pair record CAT4_P024_P028 b_to_a".
5. Rationales for the clarification phase: use `source_name`, `source_url`, `checked_specification`, `clarification_outcome` to describe exactly what you checked on the OEM page and what it said.

Write rationale text that a stranger could audit:

- Name the **specific facts** you relied on (what the snapshot says about each product).
- State the **decision path**: what made it 3 vs 2 vs 0 (or why information was insufficient).
- For 2 grades: **name the bounded adjustments** the buyer/replacement would need.
- For 0 grades: name the **confirmed conflict** (which interfaces clash, which role requirement fails).
- For -1: name the **missing specification** and why it is decision-critical for that direction.
- Keep it one short paragraph (2-6 sentences). Bullet-style is fine inside the JSON string.
- Rationale must be in English, written in the JSON string with escaped quotes where needed. Write as if all pairs and statuses were exactly as constrained.

## 7a. Statuses you will use day to day

| Status | grade | rationale | evidence_references | annotated_at |
|---|---|---|---|---|
| `NOT_REVIEWED` | null | null | [] | null |
| `IN_PROGRESS` (optional) | null | optional | optional | optional |
| `GRADED` | 3 / 2 / 0 | **required, non-empty** | 1+ | set |
| `QUARANTINED_MINUS_1` | -1 | **required (names the missing spec)** | 1+ | set |
| `RESOLVED_AFTER_CLARIFICATION` | **must stay -1** (original preserved) | keep original | keep | keep (updated_at allowed) |

Rules:

- Whenever you touch a direction during the day and pause, use `IN_PROGRESS` only if you want to flag yourself mid-thought - `NOT_REVIEWED` is the natural starting state.
- `RESOLVED_AFTER_CLARIFICATION` may only appear in the clarification phase (Section 9), and the clarification record must already contain a `resolved_pre_kappa` with concrete grade 3/2/0 and a basis.
- Never place a grade into a direction while `NOT_REVIEWED`/`IN_PROGRESS` - grade and status must always be consistent.

## 8. Reviewer independence (hard rules)

1. Work ONLY on your own form (`..._A` or `..._B`). Never open, copy, parse, grep, or read the other reviewer's V2.1 form or historical form.
2. Do not discuss judgments, grades, examples, or difficulty of specific pairs with the other reviewer (or anyone) until **both** reviewers have submitted and the round is closed.
3. Your grades must not be derived from: the other reviewer's grades (any phase), consensus or adjudicated grades, AI-generated research "advice", Gemini-style reports (none exist in the workspace and they would be non-ground-truth anyway), or the historical Rev 1.1.3 single-track grades in the dataset/forms. Historical material exists for audit only.
4. Work from the evidence (frozen snapshot; OEM clarification only for -1 cases); your own judgment; this document and the policy.

## 9. Grade -1 clarification workflow (per reviewer, per track, per direction)

The main annotation phase starts with NO external information beyond the frozen catalog. If -1s exist after you finish, a controlled clarification phase follows - but only for the -1 directions, only per Policy V2.1 Section 9.

Operational outline (for orientation; a separate phase):

1. Finish ALL 139 pairs first. Quarantined directions have status `QUARANTINED_MINUS_1` and a rationale naming the missing specification.
2. Clarification is then allowed for that -1 direction: you may consult OEM/manufacturer sources. One clarification record covers **one (reviewer, track, direction)** - create one record even if the same missing spec affects several records; never share records between reviewers.
3. In `clarification_records[]` (top-level `pairs[].clarification_records`, not inside the direction) record: `source_name`, `source_url`, `checked_specification` (exactly the spec checked, e.g. "Which mounting sockets does the cooler support?"), `clarification_outcome` (what you found), plus `clarification_note`. The evidence entry for the clarification carries `evidence_class: "external_oem_clarification"` (the enum also reserves `external_advisory_non_ground_truth` for any advisory material, which is never ground truth).
4. Then set the direction's status to `RESOLVED_AFTER_CLARIFICATION`, leave grade = -1 in the direction, and fill `resolved_pre_kappa` inside your clarification record: `status: "RESOLVED"`, `grade: 3 | 2 | 0`, `basis`. If you found nothing decisive, leave `status: "UNRESOLVED"`, `grade: null` - the original -1 stays preserved and the direction remains quarantined.
5. One track is resolved only when ITS decision-critical spec is resolved. Never carry a resolution across tracks, and never resolve using the other reviewer's work.

## 10. Saving, validating, submitting

Operational directories (round 1):

- Working copy: `evaluation/annotation/policy_v2_1/round1/working/<reviewer>/`
- Submission: `evaluation/annotation/policy_v2_1/round1/submissions/<reviewer>/`

Reviewer A working copy step (PowerShell, from `Shopify-Backend-API/recommendation-service/`):

```powershell
Copy-Item evaluation\policy_v2_1\ANNOTATION_FORM_V2_1_REVIEWER_A.json `
  evaluation\annotation\policy_v2_1\round1\working\reviewer_A\ANNOTATION_FORM_V2_1_REVIEWER_A_WORKING.json
```

(Reviewer B: replace `REVIEWER_A` with `REVIEWER_B` and the `reviewer_B` folder; the exact commands are in each reviewer guide.)

Validation (the exact commands, including the submission gate `--require-complete`, are spelled out in each reviewer guide; both reviewers run the same validator):

```powershell
.venv\Scripts\python.exe scripts\validate_v2_1_reviewer_form.py `
  <path-to-your-working-form.json> `
  --expect-reviewer reviewer_A   # or reviewer_B
```

- Exit 0 + `RESULT: VALID` = the form is structurally sound at its current progress.
- Exit 1 = read the FAIL lines; the validator prints the exact pair/track/direction to fix.
- Run it any time for a progress summary (counts per status/track and the percentage of slots at a final status).

Submission gate for the final check (with `--require-complete`): every one of your 556 slots must be GRADED, QUARANTINED_MINUS_1, or RESOLVED_AFTER_CLARIFICATION - no `NOT_REVIEWED` / `IN_PROGRESS` may remain anywhere.

Submit by copying your validated working form into your `submissions/<reviewer>/` directory with the timestamped filename convention in `round1/README_SUBMISSIONS.txt`. The submitted file becomes an immutable record: never edit it after submission. Corrections (if ever needed) go into a NEW timestamped file plus a note.

## 11. Progress procedure

1. Annotate category by category (CAT1 ... CAT8) to reduce context switching; both tracks and both directions per pair before moving on.
2. Run the validator after each category. It prints per-status counts and completion percentage.
3. Before submission: run with `--require-complete` and confirm exit 0.
4. Submit (copy with timestamp), confirm the file opens and re-validates from its new location.

---

**Reminder:** Do not claim, communicate, or record anything about the other reviewer's progress or judgments. Kappa, adjudication, and ground truth are computed only after both independents have finished and any clarification phase is complete. Your submitted form is the deliverable.
