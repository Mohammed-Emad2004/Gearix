# Gearix Similar Products - Annotation Policy V2.1 (DRAFT)

**Policy line:** Policy C - *Both Direct Replacement and Purchase Alternative* (two independent recommendation intents)
**Document version:** 2.1-draft
**Supersedes:** `evaluation/policy_v2/GEARIX_SIMILAR_PRODUCTS_POLICY_V2_DRAFT.md` (V2 draft) for all FUTURE methodology. The V2 dossier remains untouched for comparison and audit.
**Status:** DRAFT methodology + schema correction. No new grades exist, none are pre-filled, and adjudication has NOT been performed. The package prepares a valid, independent, two-track annotation cycle.

---

## 0. Why V2.1 Exists (The Correction In One Paragraph)

The V2 draft correctly separated the two Policy C intents and defined two future agreement
analyses, **but its data model could not support them**: the adjudication matrix carried only one
set of judgments per pair (originals imported verbatim) plus unassigned `PENDING` track slots - no
per-reviewer, per-track annotation structure. Computing per-track kappa from that artifact would
have forced agreement analysis to run on data the reviewers never produced independently, and the
only asymmetry flags available were the historical blended-policy flags - the Rev 1.1.3
illustration of exactly what produced the κ_bin = 0.2911 failure. Policy V2.1 therefore (a)
defines a **new independent reviewer annotation schema** with per-reviewer, per-track, per-direction
judgments and derived per-track asymmetry flags, (b) defines **track-specific kappa strata and
per-track κ_bin**, and (c) tightens the Direct Replacement compatibility doctrine
(*"interface compatibility is necessary but not sufficient"*). Historical Rev 1.1.3 records,
annotations, and statistics remain immutable.

---

## 1. Policy C and the Two Tracks (unchanged from V2, restated as binding)

| Track | Question | Definition |
|---|---|---|
| **A - Direct Replacement (DR)** | Can product B replace product A **within A's existing system context** without requiring a major platform change? | In-place substitution inside the host context the products target; bounded adjustments only. |
| **B - Purchase Alternative (PA)** | Could a customer considering buying product A reasonably purchase B **for the same general hardware role**, even if a different platform or build is required? | Purchase-level substitutability; platform/build change acceptable. |

Both tracks are graded **independently** and **directionally** (A→B and B→A). A pair must not
receive one global grade for both tracks (see the standing CAT1_P003_P008 audit rule).
Full grade semantics: Section 8. Category guidance: Section 12. Grade scales are {3, 2, 0} plus
quarantine {−1}.

---

## 2. Corrected Methodology: Independent Reviewer Annotations (the V2 gap fixed)

### 2.1 The independent annotation cycle

Each reviewer completes a **fresh Policy V2.1 annotation form**
(`ANNOTATION_FORM_V2_1_REVIEWER_A.json` / `..._REVIEWER_B.json`) covering all 139 pairs, recording
for every pair and every track **both directions**:

- Direct Replacement A→B, Direct Replacement B→A
- Purchase Alternative A→B, Purchase Alternative B→A

That is **4 directional judgments per pair per reviewer** (556 per reviewer; 1,112 across both
reviewers). The two reviewers work independently and never see each other's V2.1 forms.

### 2.2 Prohibited inputs for a new track judgment

A reviewer's grade for any (pair, track, direction) may NOT be derived from:

1. The other reviewer's grades (any phase, any policy).
2. Consensus or adjudicated grades.
3. AI-generated research recommendations (e.g., any "Gemini" report; such documents are not even
   present in the workspace and are never ground truth).
4. **The existing historical single-track grades** (Rev 1.1.x originals, the Policy V2 matrix
   columns). Historical annotations are retained **only as audit context** in their original
   artifacts; they are structurally absent from V2.1 forms.

Constraints (2)-(4) are enforced structurally: reviewer forms carry no historical field names, no
adjudication fields, and no values at fill-time (validator checks C10, C15, C17 in
`POLICY_V2_1_VALIDATION_RESULTS.json`); adjudication never writes back into reviewer forms (its
schema is separate and its only reviewer reference is a read-only clarification-ID pointer).

### 2.3 Statuses, not placeholders

Missing judgments are **never** encoded as a number. Each directional judgment carries:

| Field | Meaning |
|---|---|
| `grade` | `null` until decided; then 3 / 2 / 0 (concrete) or -1 (quarantine). |
| `status` | `NOT_REVIEWED` → `IN_PROGRESS` → `GRADED` / `QUARANTINED_MINUS_1` / `RESOLVED_AFTER_CLARIFICATION`. |
| `rationale` | Buyer- and evidence-oriented justification (required for `GRADED`/`QUARANTINED_MINUS_1`). |
| `evidence_references` | Catalog/OEM references with `source_name`, `source_url`, `checked_specification`, `evidence_class`. |
| `annotated_at` | Reviewer-local timestamp (self-reported; validation is schema-checked). |
| (form-level) `reviewer_identity` | Reviewer identity declared once per form (schema ties reviewer_id ↔ role). |

Schema assertion examples (enforced): `NOT_REVIEWED ⇒ grade null ∧ no rationale ∧ no evidence`;
`GRADED ⇒ grade ∈ {3,2,0} ∧ non-empty rationale`; `QUARANTINED_MINUS_1 ⇒ grade = −1`;
`RESOLVED_AFTER_CLARIFICATION ⇒ grade = −1 (original preserved) ∧ resolved value lives only in
the clarification record's `resolved_pre_kappa``.

---

## 3. Independent, Track-Specific Asymmetry Flags

### 3.1 Conceptual fields

Per reviewer and per track (conceptual names; storage is per-form, per-pair, per-track):

- `reviewer_a_direct_asymmetry_flag` / `reviewer_b_direct_asymmetry_flag`
- `reviewer_a_purchase_asymmetry_flag` / `reviewer_b_purchase_asymmetry_flag`

The Rev 1.1.3 original flags (`reviewer_1_is_asymmetric` / `reviewer_2_is_asymmetric`) are **not**
these fields; they stay in historical artifacts as historical metadata only and are never V2.1
strata inputs (validator check C14).

### 3.2 The derivation rule (canonical; identical in script, schema, and form metadata)

The **canonical flag is DERIVED** from the same reviewer's own two directional judgments of that
track. Resolution value of a direction = its concrete grade {3, 2, 0}; or the clarification
record's `resolved_pre_kappa` grade when the direction's original grade is −1 and the
clarification resolved it.

1. Any direction an **unresolved −1** → `QUARANTINED_MINUS_1_UNRESOLVED` (Grade −1 is never
   converted to 0 and never treated as an ordinal score).
2. Else any direction `NOT_REVIEWED` / `IN_PROGRESS` / pending → `PENDING`.
3. Else the two resolved grades are **equal** → `SYMMETRIC`.
4. Else → `ASYMMETRIC`.

Reviewers may also record a flag in the form's `asymmetry_flags`. That self-report is a
**consistency cross-check**: when the derived flag is SYMMETRIC/ASYMMETRIC, the self-report must
match, and a SYMMETRIC/ASYMMETRIC self-report is forbidden before both directions are resolved.
Strata and κ_bin use the **derived** flags only.

### 3.3 Three notions that must never be conflated

| Notion | Definition | Where it lives |
|---|---|---|
| **Symmetry of grades** | One reviewer's two directional grades of one track are equal/not equal. | The derived flag (per reviewer, per track). |
| **Agreement between reviewers** | The two reviewers' grades (or flags) match in the same unit. | Kappa statistics (Sections 4-5), never a flag. |
| **Asymmetry classification** | The track-level final classification after adjudication. | Adjudication record's `adjudicated_asymmetry_classification`. |

A pair can be symmetric for one reviewer and asymmetric for the other; that is a *flag
disagreement* (Section 4.4), not special asymmetry.

---

## 4. Track-Specific Cohen's Quadratic Weighted Kappa

The following is defined **identically for each track**, with all inputs taken from that track's
own independent reviewer annotations:

1. **Independent reviewer input values:** Reviewer A's vs Reviewer B's grades for the unit, each
   being an original concrete grade {3, 2, 0} or a post-clarification
   `resolved_pre_kappa` grade (per reviewer, independently obtained). Consensus/adjudicated
   values are never inputs (structurally absent from reviewer forms).
2. **Ordinal grade scale:** {0, 2, 3}. **−1 is never an ordinal score** - quarantined directions
   are excluded until clarification completes.
3. **Weighting method:** quadratic weights on the ordinal mapping 0→1, 2→2, 3→3
   (rank convention identical to the historical Rev 1.1.3 implementation; the second-pass review's
   numeric-vs-rank sensitivity note applies to historical values only and does not redefine the
   convention): w[i,j] = ((rank_i − rank_j)/2)².
4. **Stratum assignment (per track, from that track's DERIVED flags):**
   - **S_sym[T]:** both reviewers' track-T flags = SYMMETRIC → one unit per pair (per the
     derivation rule both directions carry the same grade; the a→B value is taken).
   - **S_atb[T]:** both = ASYMMETRIC → one unit per pair in direction A→B.
   - **S_bta[T]:** both = ASYMMETRIC → one unit per pair in direction B→A.
   - A new DR annotation is **never** classified by the historical blended flag, and likewise for
     PA (check C14).
5. **Treatment of Grade −1:** unresolved −1 in either reviewer's unit direction → the pair is
   excluded from that track's ordinal strata until clarification completes; after resolution the
   per-reviewer `resolved_pre_kappa` grades substitute for the originals.
6. **Treatment of missing annotations:** a unit is computed only when both reviewers have
   concrete final values for it; missing/pending units are excluded and their count reported.
7. **Minimum sample size:** n ≥ 15 per stratum. Strata with n < 15 are labeled
   **exploratory / insufficient evidence** and are never silently pooled.
8. **Acceptance threshold:** κ_w ≥ **0.80** per stratum, per track. (Historical threshold
   preserved.)
9. **Editorial rule:** κ values computed under V2.1 are labeled with their track and phase; they
   are never presented as recalculated versions of any historical figure.

### 4.4 Flag disagreement handling (explicit)

If the two reviewers' **derived track-T flags differ** (including one being PENDING or
QUARANTINED):

- The pair is **excluded from that track's ordinal kappa strata** (S_sym/S_atb/S_bta), exactly as
  the Rev 1.1.3 policy excluded mixed-flow pairs from ordinal strata - but now decided by the
  **track-specific derived flags**, not the historical ones.
- The pair **is counted in that track's κ_bin** (Section 5).
- The pair is **routed to adjudication**.

This rule is exercised in the synthetic validation (C13b): the flag-disagreement pair appeared in
κ_bin and in the exclusion list, not in the ordinal units.
The original Rev 1.1.3 mixed-flow rule remains in force **only for historical calculations**.

---

## 5. Track-Specific Binary Asymmetry Agreement (κ_bin)

For **each track independently**:

- **Metric:** Cohen's unweighted κ (binary) on that track's per-reviewer derived flags
  (SYMMETRIC=0, ASYMMETRIC=1), over all pairs where both reviewers' derived flags are resolved.
- **Also reported:** raw percentage agreement; the 2×2 confusion matrix (rows = Reviewer A,
  columns = Reviewer B); excluded/unresolved counts (PENDING or QUARANTINED flags on either side).
- DR flags and PA flags are **never mixed** in one statistic; two separate κ_bin values are
  reported with full exclusion accounting.

---

## 6. Historical Reliability Protection (binding)

The three reliability analyses are **strictly separate artifacts**:

| # | Analysis | Data | Status |
|---|---|---|---|
| 1 | **Historical Rev 1.1.3 IRR** | Original single-track grades + original flags (annotation_pairs_v1.json + completed forms) | **Frozen.** κ_bin = 0.2911; S_sym κ_w = 0.8395 (n = 64); S_atb κ_w = 0.5500 (FAIL); S_bta κ_w = 0.7273 (FAIL); pooled descriptive κ_w = 0.7885. Never recalculated, never relabeled. |
| 2 | **Policy V2.1 Direct Replacement IRR** | New independent DR grades (Sections 2-5) | Does not exist yet (annotation cycle pending). |
| 3 | **Policy V2.1 Purchase Alternative IRR** | New independent PA grades | Does not exist yet. |

Prohibitions (all structurally reinforced):

- Historical κ is never recalculated using V2.1 annotations; V2.1 κ is never presented as a
  revision of historical κ.
- Consensus/adjudicated grades are never reviewer inputs.
- Old asymmetry flags are never used as new track flags (`reviewer_1_is_asymmetric` etc. do not
  exist in any V2.1 artifact - check C10/C14).
- Original reviewer annotations are never modified; V2.1 forms contain no historical grades
  (check C9) and are generated blind of every historical value (the generator never reads any
  historical grade).

---

## 7. Direct Replacement - Corrected Technical Compatibility Doctrine

**Binding statement:** *Interface compatibility is necessary where applicable, but interface
compatibility alone is not sufficient to establish a successful Direct Replacement.* A DR grade
must be argued through the full requirement chain below; every requirement is evaluated only on
evidence (catalog fields or, in the clarification phase, recorded OEM references). Specifications
are **never invented**.

**Per-category requirement sets (Track A):**

| Category | Necessary interface(s) | Additional requirements to consider (not auto-satisfied) |
|---|---|---|
| CPUs | Socket family | Motherboard CPU support list; BIOS version; memory compatibility (DDR generation of the platform); platform limitations; power delivery (VRM/TDP class) where relevant |
| GPUs | PCIe interface | Power-connector requirements; PSU adequacy; physical card dimensions; case clearance |
| RAM | DDR generation; DIMM/SO-DIMM type | Capacity; module configuration (kit layout); motherboard support; speed/XMP limitations where relevant |
| Motherboards | CPU socket; memory generation; form factor | Actual CPU support; BIOS support; chipset feature sufficiency; case compatibility; platform requirements |
| Storage | SATA/NVMe protocol; physical form factor; M.2 keying where relevant | Host interface support; capacity; intended storage role |
| Power Supplies | Physical standard (ATX class); connectors | Wattage adequacy for the described system; required power connectors; efficiency class is a product feature, not a compatibility guarantee |
| CPU Coolers | Socket mounting support | CPU thermal requirements; radiator size; case clearance; RAM clearance; mounting hardware |
| Laptops | (Whole-device replacement context) | Exact SKU; CPU; GPU; RAM; storage; display; ports; intended use |

**Missing host-system information (binding rules):**

1. Do not invent a motherboard, case, PSU, GPU, or any other system configuration.
2. Distinguish **product-to-product compatibility** (interface-level) from **compatibility with a
   particular host** (build-level); they are different evidence questions.
3. If missing information is **decision-critical** → **Grade −1** (quarantine), with a
   rationale naming exactly what is missing.
4. Do **not** automatically assign Grade 0 merely because compatibility cannot be proven from
   evidence: the three states are distinct:
   - **Confirmed incompatibility** (evidence-backed) → potentially **Grade 0**;
   - **Unknown compatibility** (decision-critical gap) → potentially **Grade −1**;
   - **Confirmed compatibility with bounded adjustments** → **Grade 2** (or 3 per Section 8).

Examples of the doctrine applied (catalog-only evidence): socket-compatible CPUs still need the
support list/BIOS/memory chain evidenced before Grade 3; a PCIe-compatible GPU is not
automatically a DR of another GPU (power connectors and PSU adequacy are unstated in the
catalog); ATX-class PSUs share the standard but wattage adequacy for the described system decides.

---

## 8. Grade Definitions (per track; V2 semantics completed by Section 7)

| Grade | Track A - Direct Replacement | Track B - Purchase Alternative |
|---|---|---|
| **3** | Drop-in replacement: full requirement chain evidenced, no platform change, no additional purchases that change the system. | Essential alternative: same general hardware role, comparable tier/price-class/use; platform change immaterial. |
| **2** | Conditional replacement: confirmed compatibility with bounded adjustments inside the same system (driver/profile steps, bounded capacity/tier delta). | Reasonable alternative: same role with a named, acceptable trade (tier/capacity/price-class/platform). |
| **0** | Not replaceable in-place: confirmed incompatibility or a required platform-component replacement / extreme role mismatch. Ignorance of compatibility is NOT Grade 0 (→ −1). | Not a purchase alternative for that buyer's role and stated use (evidence-anchored, never price-ratio-automatic). |
| **−1** | Insufficient information for the direction; quarantine + clarification lifecycle. | Same. |

Never auto-rules: same category ⇒ note Grade 0 (Track A 0 possible while Track B positive;
cross-socket CPUs are the standing example); compatibility of an interface (socket/PCIe/SATA)
alone ⇒ no automatic positive grade (Section 7).

---

## 9. Grade -1 Clarification Lifecycle (extended, Rev 1.1.3 process preserved)

Process per Rev 1.1.3: quarantine → single controlled exception allowing external
manufacturer/OEM sources → recorded provenance → per-reviewer independent reassessment →
`resolved_pre_kappa` stored separately → originals (including −1 and rationale) preserved
unchanged.

V2.1 extensions (schema-enforced):

1. Every clarification record identifies **which track**, **which direction**, and **which
   reviewer** is affected (`track` ∈ {direct_replacement, purchase_alternative}, `direction` ∈
   {a_to_b, b_to_a}, `reviewer_id` ∈ {reviewer_A, reviewer_B}).
2. One record covers exactly one (reviewer, track, direction) triple. A single missing
   specification may generate several records; resolution is never shared between reviewers and
   never derived from the other reviewer's judgment.
3. A track is resolved **only** when its own decision-critical specification is resolved: no
   automatic cross-track resolution (e.g., verifying a motherboard's form factor for Track A does
   not conjure a Purchase Alternative grade for Track B).
4. `resolved_pre_kappa`: `{grade: 3|2|0|null, status: UNRESOLVED|RESOLVED, basis}`; a RESOLVED
   record must carry the concrete grade and basis; an UNRESOLVED record leaves `grade` null (the
   original −1 stays preserved; −1 is never silently converted, least of all to 0).
5. External evidence provenance is mandatory: `source_name`, `source_url`, `checked_specification`,
   `clarification_outcome` (+ `evidence_class: external_oem_clarification`).

---

## 10. Adjudication Workflow and Data Model

- **Separate data model** (`ADJUDICATION_SCHEMA_V2_1.json`, working registry
  `ADJUDICATION_RECORD_V2_1_EMPTY.json` - currently an EMPTY_REGISTRY): per pair, per track:
  `adjudicated_a_to_b`, `adjudicated_b_to_a`, `adjudicated_asymmetry_classification`,
  `adjudicator`, `adjudication_timestamp`, `evidence_references`, `decision_rationale`, `status`.
- **Isolation rules (const-asserted in the schema):** reviewer annotations immutable; no
  adjudication fields in reviewer forms; no write-back to reviewer annotations; kappa never uses
  adjudicated values. −1 is **not** a valid adjudication output: quarantined directions stay
  `PENDING_ADJUDICATION`/`DEFERRED_QUARANTINE`; ADJUDICATED status requires both concrete grades,
  an adjudicator, a timestamp, and a rationale.
- Workflow order: annotation cycle → flag/grade agreement per track → Grade −1 clarifications →
  per-track κ_w per stratum + κ_bin → adjudication in the separate model → per-track ground
  truths. Consensus values are for ground-truth compilation only.

---

## 11. Migration Explanation: V2 → V2.1

| Aspect | Policy V2 (draft) | Policy V2.1 (this correction) |
|---|---|---|
| Per-track grades | Conceptual track columns (`PENDING` placeholders) in the adjudication matrix; no per-reviewer track data model | Reviewer-owned annotation forms with per-track, per-direction judgments (4 × 139 per reviewer) |
| Asymmetry flags | Only the historical blended flags existed; track flags undefined | Per-reviewer, per-track flags DERIVED from that reviewer's own track judgments (documented rule); historical flags demoted to historical metadata |
| Kappa strata | Described per-track analyses but no implementable strata logic | Track-specific strata (S_sym/S_atb/S_bta) assigned from derived per-track flags; flag disagreement excluded from ordinal strata and counted in the track's κ_bin; explicit κ_w/κ_bin conventions |
| DR compatibility | Interface gates highlighted; "sufficient" risk implicit | Explicit necessary-but-not-sufficient doctrine with per-category requirement sets and the confirmed/unknown/bounded three-state rule |
| Adjudication | Matrix fields described; blended with originals in one CSV | Separate adjudication data model with strict isolation from reviewer annotations |
| Grade −1 | Rev 1.1.3 lifecycle (pair-level) | Extended with track/direction/reviewer scoping and independent per-reviewer resolution |
| Historical handling | Protected | Same protection, now structurally enforced by absence of historical fields in all V2.1 artifacts |

The V2 matrix (`ADJUDICATION_REVIEW_MATRIX_V2.csv`), the V2 policy, and the V2 validation report
keep their exact bytes and remain the official audit bridge between the historical cycle and the
new cycle. V2.1 adds artifacts; it modifies nothing.

## 12. Category-Specific Guidance (condensed; V2 draft Section 5 remains the extended reference)

The full per-category criteria, grade examples, and evidence lists of the V2 draft (Sections
5.1-5.8) remain in force and authoritative. V2.1 adds the requirement sets in Section 7 above as
the Track A **necessary-but-not-sufficient** overlays. Standing audit rules unchanged:
CAT1_P003_P008 (no one global grade for both tracks), CAT4_P024_P028 (no socket ⇒ value-tier
inference; −1 pending OEM form-factor evidence), HDD-vs-SSD not auto-irrelevant,
CAT6_P038_P041 (no auto-0 on wattage/price alone), CAT7_P045_P046 (cooler fit/clearance needs OEM
evidence before Track A concreteness), the six laptop pairs (pending CPU/GPU/RAM/storage/display
evidence; **no spec invention**; CAT8 pairs remain ungradable from the catalog).

## 13. Future Per-Track Evaluation Metrics

Separate directed grade matrices `TrackA[a][b]` and `TrackB[a][b]` over the 278 directed
relationships; per-track IRR (Section 4-5); per-track ground truths; per-track precision@K /
recall@K with threshold τ = 2; blended "similar" reporting only as an explicitly labeled
aggregate (e.g., max of tracks); n < 15 strata exploratory; cluster-aware variance (CIs) remains
deferred future work.

## 14. Implementation Locks

- Schemas: `ANNOTATION_SCHEMA_V2_1.json`, `ADJUDICATION_SCHEMA_V2_1.json` (JSON Schema
  draft 2020-12; meta-schema-validated).
- Forms: `ANNOTATION_FORM_V2_1_TEMPLATE.json` (139 pairs, blank),
  `ANNOTATION_FORM_V2_1_REVIEWER_A.json`, `ANNOTATION_FORM_V2_1_REVIEWER_B.json`.
- Generator/validator: `scripts/build_policy_v2_1_schema.py` (all checks executed;
  results in `POLICY_V2_1_VALIDATION_RESULTS.json`).
- κ_w implementation convention: rank mapping 0→1, 2→2, 3→3, quadratic weights w =
  ((rank_i − rank_j)/2)²; κ_bin: unweighted binary on derived flags; both implemented and
  exercised on SYNTHETIC_TEST labels only.
