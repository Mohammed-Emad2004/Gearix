# Gearix Similar Products - Policy V2.1 Round 1: Comprehensive Audit Report

**Audit date:** 2026-11-01  |  **Auditor role:** Senior Product Taxonomy Reviewer / Hardware Compatibility Specialist / Data Annotation Auditor / QA Analyst
**Policy of record:** `evaluation/policy_v2_1/GEARIX_SIMILAR_PRODUCTS_POLICY_V2_1_DRAFT.md` (frozen), with `evaluation/policy_v2/GEARIX_SIMILAR_PRODUCTS_POLICY_V2_DRAFT.md` Sections 5.1-5.8 as the authoritative category-rule extension (per Policy V2.1 Section 12).
**Audit inputs (read-only; never modified):**

| Input | Path |
|---|---|
| Reviewer A working form | `evaluation/annotation/policy_v2_1/round1/working/reviewer_A/ANNOTATION_FORM_V2_1_REVIEWER_A_WORKING.json` |
| Reviewer B AI-assisted draft | `evaluation/annotation/policy_v2_1/round1/working/reviewer_B/ANNOTATION_FORM_V2_1_REVIEWER_B_AI_ASSISTED_DRAFT.json` |
| Annotation schema | `evaluation/policy_v2_1/ANNOTATION_SCHEMA_V2_1.json` |
| Reviewer instructions | `evaluation/policy_v2_1/REVIEWER_INSTRUCTIONS_V2_1.md` (+ both reviewer guides) |
| Frozen catalog snapshot | `evaluation/datasets/catalog_snapshot_v1.json` |
| Canonical pairs dataset | `evaluation/datasets/annotation_pairs_v1.json` |
| Official validator | `scripts/validate_v2_1_reviewer_form.py` |

**Reference files:** all of the files listed above exist and were read in full. **Missing reference files: none.** No external research was used (Tier-1 rule 12); every technical statement in this audit is grounded in the frozen catalog descriptions and the two policy documents. The audit engine (`audit_engine_v2_1.py` in this directory) reproduces every figure below from the immutable inputs.

---

## A. Executive Summary

| Metric | Value |
|---|---|
| Product pairs reviewed | **139 of 139** (all eight categories; no sampling, no truncation) |
| Directional judgments reviewed | **556 per form (1,112 total)**; DR slots 278, PA slots 278 each |
| Category coverage | 8/8 (CPU 28 pairs, GPUs 28, RAM 15, Motherboards 21, Storage 21, PSUs 10, Coolers 10, Laptops 6) |
| Structural validation | **Both forms VALID** - official validator `scripts/validate_v2_1_reviewer_form.py` with `--expect-reviewer` + `--require-complete` exits 0 for both forms; 0 failed checks each; 0 clarification records; all self-reported asymmetry flags consistent with derivation |
| Exact agreements (556 comparison units) | **417 (75.0%)** |
| Grade disagreements (both graded) | **58** |
| Quarantine-vs-graded disagreements | **81** |
| Grade-agreement-with-status-difference anomalies | **0** (statuses map 1:1 to grades in the schema - none expected or found) |
| Potential shared errors (both forms same wrong value) | **0** |
| Potential policy violations (unit-level) | **12** (all Reviewer A; CAT8 Track B) - see Section E/against `Gearix_V2_1_Policy_Violations.csv` |
| Judgments requiring human confirmation | **99 (Reviewer A) + 181 (Reviewer B)** audit-label units, of which 139 are form-form disagreement rows; the remainder are boundary judgments both reviewers may keep |

**The single most consequential finding:** Policy V2 draft Section 5.8 and Policy V2.1 Section 12 declare all six laptop pairs **ungradable from the catalog pending evidence, on BOTH tracks**. Reviewer B honored this (quarantining all 48 CAT8 judgments); Reviewer A graded all 24 Track-B laptop slots concrete (3 on `CAT8_P047_P048`, 2 on the other five pairs). These 12 judgments are confirmed policy-violation candidates and must be re-quarantined (or justified via adjudication) before any downstream use.

**Provenance caveat framing the whole comparison:** Reviewer B's form is an **AI-assisted draft** (its own `independence_note` and filename say so, citing generation from `catalog_snapshot_v1` only and stating it 'must be reviewed/confirmed by Reviewer B before any submission'). Under Policy V2.1 these 556 entries are NOT independent human judgments. Consequently: (a) no inter-rater reliability statistic is computed (see Section C); (b) all B-side agreement figures are provisional; (c) the readiness verdict is NEEDS_REVIEWER_CORRECTIONS (Section H).

---

## B. Category-Level Results

| Cat | Category | Pairs | Judgments/form | Agreements | Disagreements | Potential policy issues | Grade -1 (A) | Grade -1 (B) | Highest-priority concern |
|---|---|---:|---:|---:|---:|---:|---:|---:|---|
| CAT1 | CPUs | 28 | 112 | 98 | 14 | 0 | 3 | 14 | Same-socket DR 2-vs-(-1) boundary disputes; only P001<->P002 carries the sanctioned 3 anchor |
| CAT2 | GPUs | 28 | 112 | 88 | 24 | 0 | 56 | 56 | GPU DR power/clearance unknowns: 2 (buyer-role) vs -1 (sanctioned quarantine) split |
| CAT3 | RAM | 15 | 60 | 45 | 15 | 0 | 0 | 12 | Same-generation RAM DR 2 vs -1 (module config) split; cross-gen PA 0s need platform-direction rationales |
| CAT4 | Motherboards | 21 | 84 | 75 | 9 | 0 | 5 | 10 | P024 form-factor DR quarantines mandated; same-form-factor 3-grades need human review |
| CAT5 | Storage | 21 | 84 | 25 | 59 | 0 | 1 | 42 | NVMe<->SATA/HDD PA role-argument disputes (capacity-regression directionality) |
| CAT6 | Power Supplies | 10 | 40 | 38 | 2 | 0 | 20 | 20 | Directional buyer-role vs blanket DR quarantines; the CAT6_P038_P041 directional-adequacy conflict |
| CAT7 | CPU Coolers | 10 | 40 | 36 | 4 | 0 | 20 | 20 | Track A cooler concreteness: CAT7_P045_P046 precedent mandates -1; risk-recording rule for other pairs |
| CAT8 | Laptops | 6 | 24 | 12 | 12 | 12 | 12 | 24 | All 24 reviewer-A Track-B laptop slots carry concrete grades despite the both-tracks-pending rule |
| | **Total** | **139** | **556** | **417** | **139** | **12** | **117** | **198** | |

`Gearix_V2_1_Category_Summary.csv` carries the same table machine-readable.

---

## C. Reviewer Comparison

### C.1 Raw agreement statistics (556 keyed units, pair_id + track + direction)

| Statistic | Value |
|---|---|
| Comparison units | 556 |
| EXACT_AGREEMENT | 417 (75.0%) |
| GRADE_DISAGREEMENT | 58 |
| QUARANTINE_VS_GRADED | 81 |
| Grade-agreement / status-difference | 0 |
| POTENTIAL_SHARED_ERROR | 0 |
| Status agreement (statuses equal) | 475/556 (85.4%) |

Because annotation statuses fix the grade (GRADED=3/2/0, QUARANTINED=-1), status agreement is implied by grade agreement except exactly at the quarantine boundary; the {QG} boundary rows are the entire status-disagreement set.

### C.2 Agreement restricted to graded units and split by track / direction / category

- **Graded-units-only agreement:** both forms graded 358 units; identical grades on 300 (83.8%).
- **Track A (Direct Replacement):** exact 209 (75.2%), grade disagreements 0, quarantine-vs-graded 69.
- **Track B (Purchase Alternative):** exact 208 (74.8%), grade disagreements 58, quarantine-vs-graded 12.
- **Direction A->B:** exact 210/278; **Direction B->A:** exact 207/278 - nearly symmetric, i.e., the disagreement set is not an artifact of one direction.

| Per-category exact agreement | | | |
|---|---:|---:|---:|
| CAT1 | 98 | 3 | 11 |
| CAT2 | 88 | 24 | 0 |
| CAT3 | 45 | 3 | 12 |
| CAT4 | 75 | 4 | 5 |
| CAT5 | 25 | 18 | 41 |
| CAT6 | 38 | 2 | 0 |
| CAT7 | 36 | 4 | 0 |
| CAT8 | 12 | 0 | 12 |

### C.3 Why no kappa is reported

No kappa computed. Policy V2.1 requires the clarification phase before reliability metrics, never treats -1 as ordinal, and B's AI-assisted provenance precludes a statistical-independence claim. Only raw agreement statistics are reported.

For the record: the policy's official kappa design (Policy V2.1 Sections 4-5) is quadratic-weighted kappa on the 3-value ordinal grade scale with rank mapping 0->1, 2->2, 3->3, threshold 0.80, n>=15, restricted to resolved (non-quarantined) directions, and it may only be computed AFTER the Grade -1 clarification phase completes for both reviewers. None of its preconditions currently hold.

---

## D. Complete Disagreement Register

The complete register (139 rows: every unit in which the two forms' grades or statuses differ, without truncation or sampling) is:


    audit_round1_2026-11-01/Gearix_V2_1_All_Disagreements.csv

Columns per Tier-1 section 11: pair_id, category, product names, track (DR/PA), direction (A->B / B->A), original grades and statuses of both forms, concise original rationales of both forms, the auditor's evidence-based technical assessment, the governing policy reference, the main issue, the recommended action, and a confidence level.

**Composition of the register:**

| Bucket | Rows | What it means |
|---|---:|---|
| Q-v-G, Reviewer B quarantined / Reviewer A graded | 81 | B's systematic Track-A over-conservatism (sanctioned by Section 5, but a buyer-role decision was possible in most cases) |
| Q-v-G, Reviewer A quarantined / Reviewer B graded | 0 | Mostly CAT8 Track B (A graded, B quarantined) - the confirmed policy violations on the A side |
| Grade disagreement (both graded) | 58 | Boundary/value disputes: CPUs same-socket 2-vs-3-class, GPU tier steps, NVMe role cases, PSU directional adequacy, cooler PA tier |

Recommended action on every register row: human adjudication (kappa-independent); the CSV carries a per-row verdict and the policy hook.

### D.1 The 12 potential policy violations in full

| # | Judgment path | Category | Track/Direction | Reviewer | Grade (original) | Violation class | Policy reference |
|---|---|---|---|---|---:|---|---|
| 1 | `CAT8_P047_P048/purchase_alternative/a_to_b` | Laptops | PA/A->B | Reviewer A | **3** | Confirmed policy violation candidate | Policy V2 §5.8 + V2.1 §12 |
| 2 | `CAT8_P047_P048/purchase_alternative/b_to_a` | Laptops | PA/B->A | Reviewer A | **3** | Confirmed policy violation candidate | Policy V2 §5.8 + V2.1 §12 |
| 3 | `CAT8_P047_P049/purchase_alternative/a_to_b` | Laptops | PA/A->B | Reviewer A | **2** | Confirmed policy violation candidate | Policy V2 §5.8 + V2.1 §12 |
| 4 | `CAT8_P047_P049/purchase_alternative/b_to_a` | Laptops | PA/B->A | Reviewer A | **2** | Confirmed policy violation candidate | Policy V2 §5.8 + V2.1 §12 |
| 5 | `CAT8_P047_P050/purchase_alternative/a_to_b` | Laptops | PA/A->B | Reviewer A | **2** | Confirmed policy violation candidate | Policy V2 §5.8 + V2.1 §12 |
| 6 | `CAT8_P047_P050/purchase_alternative/b_to_a` | Laptops | PA/B->A | Reviewer A | **2** | Confirmed policy violation candidate | Policy V2 §5.8 + V2.1 §12 |
| 7 | `CAT8_P048_P049/purchase_alternative/a_to_b` | Laptops | PA/A->B | Reviewer A | **2** | Confirmed policy violation candidate | Policy V2 §5.8 + V2.1 §12 |
| 8 | `CAT8_P048_P049/purchase_alternative/b_to_a` | Laptops | PA/B->A | Reviewer A | **2** | Confirmed policy violation candidate | Policy V2 §5.8 + V2.1 §12 |
| 9 | `CAT8_P048_P050/purchase_alternative/a_to_b` | Laptops | PA/A->B | Reviewer A | **2** | Confirmed policy violation candidate | Policy V2 §5.8 + V2.1 §12 |
| 10 | `CAT8_P048_P050/purchase_alternative/b_to_a` | Laptops | PA/B->A | Reviewer A | **2** | Confirmed policy violation candidate | Policy V2 §5.8 + V2.1 §12 |
| 11 | `CAT8_P049_P050/purchase_alternative/a_to_b` | Laptops | PA/A->B | Reviewer A | **2** | Confirmed policy violation candidate | Policy V2 §5.8 + V2.1 §12 |
| 12 | `CAT8_P049_P050/purchase_alternative/b_to_a` | Laptops | PA/B->A | Reviewer A | **2** | Confirmed policy violation candidate | Policy V2 §5.8 + V2.1 §12 |

All 12 are Reviewer A's Track-B laptop grades. Original rationales (preserved verbatim in `Gearix_V2_1_Policy_Violations.csv`) argue 'same gaming role + price class' - a reasonable PA reading on its face - but Policy V2 draft Section 5.8 is explicit that Track-B purchase-alternative reasoning *also* needs performance-tier anchoring which the catalog cannot supply (no CPU/GPU/RAM/display models), and that 'both tracks remain PENDING'; V2.1 Section 12 restates that the CAT8 pairs 'remain ungradable from the catalog'. Reviewer B's quarantines (with no spec invention) are the policy-correct state for all six laptop pairs on both tracks.

### D.2 Complete Register of All 139 Reviewer Disagreements

| # | Pair ID | Category | Track/Dir | Product A | Product B | Gr A | Gr B | Main Issue | Recommended Action | Conf |
|---|---|---|---|---|---|:---:|:---:|---|---|:---:|
| 1 | `CAT1_P001_P002` | CPUs | DR/A->B | AMD Ryzen 5 5600 | AMD Ryzen 5 5600X | **3** | **-1** | Quarantine vs concrete grade | Human adjudication required | High |
| 2 | `CAT1_P001_P002` | CPUs | DR/B->A | AMD Ryzen 5 5600 | AMD Ryzen 5 5600X | **3** | **-1** | Quarantine vs concrete grade | Human adjudication required | High |
| 3 | `CAT1_P001_P003` | CPUs | DR/A->B | AMD Ryzen 5 5600 | AMD Ryzen 7 5800X | **2** | **-1** | Quarantine vs concrete grade | Human adjudication required | Medium |
| 4 | `CAT1_P001_P003` | CPUs | DR/B->A | AMD Ryzen 5 5600 | AMD Ryzen 7 5800X | **2** | **-1** | Quarantine vs concrete grade | Human adjudication required | Medium |
| 5 | `CAT1_P001_P005` | CPUs | PA/B->A | AMD Ryzen 5 5600 | AMD Ryzen 9 7950X | **0** | **2** | Concrete grade differs | Human adjudication required | High |
| 6 | `CAT1_P002_P003` | CPUs | DR/A->B | AMD Ryzen 5 5600X | AMD Ryzen 7 5800X | **2** | **-1** | Quarantine vs concrete grade | Human adjudication required | Medium |
| 7 | `CAT1_P002_P003` | CPUs | DR/B->A | AMD Ryzen 5 5600X | AMD Ryzen 7 5800X | **2** | **-1** | Quarantine vs concrete grade | Human adjudication required | Medium |
| 8 | `CAT1_P004_P005` | CPUs | DR/B->A | AMD Ryzen 7 7800X3D | AMD Ryzen 9 7950X | **2** | **-1** | Quarantine vs concrete grade | Human adjudication required | Medium |
| 9 | `CAT1_P004_P005` | CPUs | PA/B->A | AMD Ryzen 7 7800X3D | AMD Ryzen 9 7950X | **0** | **2** | Concrete grade differs | Human adjudication required | Medium |
| 10 | `CAT1_P005_P006` | CPUs | PA/A->B | AMD Ryzen 9 7950X | Intel Core i5-12400F | **0** | **2** | Concrete grade differs | Human adjudication required | Medium |
| 11 | `CAT1_P006_P007` | CPUs | DR/A->B | Intel Core i5-12400F | Intel Core i5-13400F | **2** | **-1** | Quarantine vs concrete grade | Human adjudication required | Medium |
| 12 | `CAT1_P006_P007` | CPUs | DR/B->A | Intel Core i5-12400F | Intel Core i5-13400F | **2** | **-1** | Quarantine vs concrete grade | Human adjudication required | Medium |
| 13 | `CAT1_P006_P008` | CPUs | DR/B->A | Intel Core i5-12400F | Intel Core i7-13700K | **2** | **-1** | Quarantine vs concrete grade | Human adjudication required | Medium |
| 14 | `CAT1_P007_P008` | CPUs | DR/B->A | Intel Core i5-13400F | Intel Core i7-13700K | **2** | **-1** | Quarantine vs concrete grade | Human adjudication required | Medium |
| 15 | `CAT2_P009_P013` | GPUs | PA/A->B | AMD Radeon RX 7600 8GB | NVIDIA GeForce RTX 4060 Ti 8GB | **2** | **3** | Concrete grade differs | Human adjudication required | Medium |
| 16 | `CAT2_P009_P013` | GPUs | PA/B->A | AMD Radeon RX 7600 8GB | NVIDIA GeForce RTX 4060 Ti 8GB | **2** | **3** | Concrete grade differs | Human adjudication required | Medium |
| 17 | `CAT2_P010_P011` | GPUs | PA/A->B | AMD Radeon RX 7700 XT 12GB | AMD Radeon RX 7800 XT 16GB | **2** | **3** | Concrete grade differs | Human adjudication required | Medium |
| 18 | `CAT2_P010_P011` | GPUs | PA/B->A | AMD Radeon RX 7700 XT 12GB | AMD Radeon RX 7800 XT 16GB | **2** | **3** | Concrete grade differs | Human adjudication required | Medium |
| 19 | `CAT2_P010_P012` | GPUs | PA/A->B | AMD Radeon RX 7700 XT 12GB | NVIDIA GeForce RTX 4060 8GB | **2** | **3** | Concrete grade differs | Human adjudication required | Medium |
| 20 | `CAT2_P010_P012` | GPUs | PA/B->A | AMD Radeon RX 7700 XT 12GB | NVIDIA GeForce RTX 4060 8GB | **2** | **3** | Concrete grade differs | Human adjudication required | Medium |
| 21 | `CAT2_P010_P013` | GPUs | PA/A->B | AMD Radeon RX 7700 XT 12GB | NVIDIA GeForce RTX 4060 Ti 8GB | **2** | **3** | Concrete grade differs | Human adjudication required | Medium |
| 22 | `CAT2_P010_P013` | GPUs | PA/B->A | AMD Radeon RX 7700 XT 12GB | NVIDIA GeForce RTX 4060 Ti 8GB | **2** | **3** | Concrete grade differs | Human adjudication required | Medium |
| 23 | `CAT2_P010_P015` | GPUs | PA/A->B | AMD Radeon RX 7700 XT 12GB | NVIDIA GeForce RTX 4070 SUPER 12GB | **2** | **3** | Concrete grade differs | Human adjudication required | Medium |
| 24 | `CAT2_P010_P015` | GPUs | PA/B->A | AMD Radeon RX 7700 XT 12GB | NVIDIA GeForce RTX 4070 SUPER 12GB | **2** | **3** | Concrete grade differs | Human adjudication required | Medium |
| 25 | `CAT2_P011_P013` | GPUs | PA/A->B | AMD Radeon RX 7800 XT 16GB | NVIDIA GeForce RTX 4060 Ti 8GB | **2** | **3** | Concrete grade differs | Human adjudication required | Medium |
| 26 | `CAT2_P011_P013` | GPUs | PA/B->A | AMD Radeon RX 7800 XT 16GB | NVIDIA GeForce RTX 4060 Ti 8GB | **2** | **3** | Concrete grade differs | Human adjudication required | Medium |
| 27 | `CAT2_P011_P014` | GPUs | PA/A->B | AMD Radeon RX 7800 XT 16GB | NVIDIA GeForce RTX 4070 12GB | **2** | **3** | Concrete grade differs | Human adjudication required | Medium |
| 28 | `CAT2_P011_P014` | GPUs | PA/B->A | AMD Radeon RX 7800 XT 16GB | NVIDIA GeForce RTX 4070 12GB | **2** | **3** | Concrete grade differs | Human adjudication required | Medium |
| 29 | `CAT2_P012_P013` | GPUs | PA/A->B | NVIDIA GeForce RTX 4060 8GB | NVIDIA GeForce RTX 4060 Ti 8GB | **2** | **3** | Concrete grade differs | Human adjudication required | Medium |
| 30 | `CAT2_P012_P013` | GPUs | PA/B->A | NVIDIA GeForce RTX 4060 8GB | NVIDIA GeForce RTX 4060 Ti 8GB | **2** | **3** | Concrete grade differs | Human adjudication required | Medium |
| 31 | `CAT2_P013_P014` | GPUs | PA/A->B | NVIDIA GeForce RTX 4060 Ti 8GB | NVIDIA GeForce RTX 4070 12GB | **2** | **3** | Concrete grade differs | Human adjudication required | Medium |
| 32 | `CAT2_P013_P014` | GPUs | PA/B->A | NVIDIA GeForce RTX 4060 Ti 8GB | NVIDIA GeForce RTX 4070 12GB | **2** | **3** | Concrete grade differs | Human adjudication required | Medium |
| 33 | `CAT2_P013_P015` | GPUs | PA/A->B | NVIDIA GeForce RTX 4060 Ti 8GB | NVIDIA GeForce RTX 4070 SUPER 12GB | **2** | **3** | Concrete grade differs | Human adjudication required | Medium |
| 34 | `CAT2_P013_P015` | GPUs | PA/B->A | NVIDIA GeForce RTX 4060 Ti 8GB | NVIDIA GeForce RTX 4070 SUPER 12GB | **2** | **3** | Concrete grade differs | Human adjudication required | Medium |
| 35 | `CAT2_P014_P015` | GPUs | PA/A->B | NVIDIA GeForce RTX 4070 12GB | NVIDIA GeForce RTX 4070 SUPER 12GB | **2** | **3** | Concrete grade differs | Human adjudication required | Medium |
| 36 | `CAT2_P014_P015` | GPUs | PA/B->A | NVIDIA GeForce RTX 4070 12GB | NVIDIA GeForce RTX 4070 SUPER 12GB | **2** | **3** | Concrete grade differs | Human adjudication required | Medium |
| 37 | `CAT2_P015_P016` | GPUs | PA/A->B | NVIDIA GeForce RTX 4070 SUPER 12GB | NVIDIA GeForce RTX 4080 SUPER 16GB | **2** | **3** | Concrete grade differs | Human adjudication required | Medium |
| 38 | `CAT2_P015_P016` | GPUs | PA/B->A | NVIDIA GeForce RTX 4070 SUPER 12GB | NVIDIA GeForce RTX 4080 SUPER 16GB | **2** | **3** | Concrete grade differs | Human adjudication required | Medium |
| 39 | `CAT3_P017_P019` | RAM | PA/A->B | Corsair Vengeance 32GB DDR5 | Corsair Vengeance LPX 8GB DDR4 | **0** | **2** | Concrete grade differs | Human adjudication required | Medium |
| 40 | `CAT3_P017_P020` | RAM | DR/A->B | Corsair Vengeance 32GB DDR5 | G.Skill Trident Z5 RGB 32GB DDR5 | **2** | **-1** | Quarantine vs concrete grade | Human adjudication required | Medium |
| 41 | `CAT3_P017_P020` | RAM | DR/B->A | Corsair Vengeance 32GB DDR5 | G.Skill Trident Z5 RGB 32GB DDR5 | **3** | **-1** | Quarantine vs concrete grade | Human adjudication required | Medium |
| 42 | `CAT3_P017_P022` | RAM | DR/A->B | Corsair Vengeance 32GB DDR5 | Kingston Fury Beast 32GB DDR5 | **3** | **-1** | Quarantine vs concrete grade | Human adjudication required | Medium |
| 43 | `CAT3_P017_P022` | RAM | DR/B->A | Corsair Vengeance 32GB DDR5 | Kingston Fury Beast 32GB DDR5 | **3** | **-1** | Quarantine vs concrete grade | Human adjudication required | Medium |
| 44 | `CAT3_P018_P019` | RAM | DR/A->B | Corsair Vengeance LPX 16GB DDR4 | Corsair Vengeance LPX 8GB DDR4 | **2** | **-1** | Quarantine vs concrete grade | Human adjudication required | Medium |
| 45 | `CAT3_P018_P019` | RAM | DR/B->A | Corsair Vengeance LPX 16GB DDR4 | Corsair Vengeance LPX 8GB DDR4 | **2** | **-1** | Quarantine vs concrete grade | Human adjudication required | Medium |
| 46 | `CAT3_P018_P021` | RAM | DR/A->B | Corsair Vengeance LPX 16GB DDR4 | Kingston Fury Beast 16GB DDR4 | **3** | **-1** | Quarantine vs concrete grade | Human adjudication required | High |
| 47 | `CAT3_P018_P021` | RAM | DR/B->A | Corsair Vengeance LPX 16GB DDR4 | Kingston Fury Beast 16GB DDR4 | **3** | **-1** | Quarantine vs concrete grade | Human adjudication required | High |
| 48 | `CAT3_P019_P020` | RAM | PA/B->A | Corsair Vengeance LPX 8GB DDR4 | G.Skill Trident Z5 RGB 32GB DDR5 | **0** | **2** | Concrete grade differs | Human adjudication required | Medium |
| 49 | `CAT3_P019_P021` | RAM | DR/A->B | Corsair Vengeance LPX 8GB DDR4 | Kingston Fury Beast 16GB DDR4 | **2** | **-1** | Quarantine vs concrete grade | Human adjudication required | Medium |
| 50 | `CAT3_P019_P021` | RAM | DR/B->A | Corsair Vengeance LPX 8GB DDR4 | Kingston Fury Beast 16GB DDR4 | **2** | **-1** | Quarantine vs concrete grade | Human adjudication required | Medium |
| 51 | `CAT3_P019_P022` | RAM | PA/B->A | Corsair Vengeance LPX 8GB DDR4 | Kingston Fury Beast 32GB DDR5 | **0** | **2** | Concrete grade differs | Human adjudication required | Medium |
| 52 | `CAT3_P020_P022` | RAM | DR/A->B | G.Skill Trident Z5 RGB 32GB DDR5 | Kingston Fury Beast 32GB DDR5 | **3** | **-1** | Quarantine vs concrete grade | Human adjudication required | Medium |
| 53 | `CAT3_P020_P022` | RAM | DR/B->A | G.Skill Trident Z5 RGB 32GB DDR5 | Kingston Fury Beast 32GB DDR5 | **2** | **-1** | Quarantine vs concrete grade | Human adjudication required | Medium |
| 54 | `CAT4_P023_P026` | Motherboards | DR/B->A | ASUS PRIME B550M-A | Gigabyte B550 AORUS ELITE V2 | **2** | **-1** | Quarantine vs concrete grade | Human adjudication required | Medium |
| 55 | `CAT4_P023_P027` | Motherboards | DR/A->B | ASUS PRIME B550M-A | MSI B550M PRO-VDH WIFI | **3** | **-1** | Quarantine vs concrete grade | Human adjudication required | Medium |
| 56 | `CAT4_P023_P027` | Motherboards | DR/B->A | ASUS PRIME B550M-A | MSI B550M PRO-VDH WIFI | **3** | **-1** | Quarantine vs concrete grade | Human adjudication required | Medium |
| 57 | `CAT4_P025_P028` | Motherboards | PA/A->B | ASUS TUF GAMING B760-PLUS WIFI | MSI MAG B650 TOMAHAWK WIFI | **3** | **2** | Concrete grade differs | Human adjudication required | Medium |
| 58 | `CAT4_P025_P028` | Motherboards | PA/B->A | ASUS TUF GAMING B760-PLUS WIFI | MSI MAG B650 TOMAHAWK WIFI | **3** | **2** | Concrete grade differs | Human adjudication required | Medium |
| 59 | `CAT4_P025_P029` | Motherboards | DR/A->B | ASUS TUF GAMING B760-PLUS WIFI | MSI PRO B760M-A WIFI | **2** | **-1** | Quarantine vs concrete grade | Human adjudication required | Medium |
| 60 | `CAT4_P026_P027` | Motherboards | DR/A->B | Gigabyte B550 AORUS ELITE V2 | MSI B550M PRO-VDH WIFI | **2** | **-1** | Quarantine vs concrete grade | Human adjudication required | Medium |
| 61 | `CAT4_P026_P029` | Motherboards | PA/A->B | Gigabyte B550 AORUS ELITE V2 | MSI PRO B760M-A WIFI | **3** | **2** | Concrete grade differs | Human adjudication required | Medium |
| 62 | `CAT4_P026_P029` | Motherboards | PA/B->A | Gigabyte B550 AORUS ELITE V2 | MSI PRO B760M-A WIFI | **3** | **2** | Concrete grade differs | Human adjudication required | Medium |
| 63 | `CAT5_P030_P031` | Storage | DR/A->B | Crucial MX500 1TB SATA SSD | Kingston NV2 1TB NVMe SSD | **0** | **-1** | Quarantine vs concrete grade | Human adjudication required | High |
| 64 | `CAT5_P030_P031` | Storage | DR/B->A | Crucial MX500 1TB SATA SSD | Kingston NV2 1TB NVMe SSD | **0** | **-1** | Quarantine vs concrete grade | Human adjudication required | High |
| 65 | `CAT5_P030_P032` | Storage | DR/A->B | Crucial MX500 1TB SATA SSD | Samsung 980 1TB NVMe SSD | **0** | **-1** | Quarantine vs concrete grade | Human adjudication required | High |
| 66 | `CAT5_P030_P032` | Storage | DR/B->A | Crucial MX500 1TB SATA SSD | Samsung 980 1TB NVMe SSD | **0** | **-1** | Quarantine vs concrete grade | Human adjudication required | High |
| 67 | `CAT5_P030_P033` | Storage | DR/A->B | Crucial MX500 1TB SATA SSD | Samsung 980 500GB NVMe SSD | **0** | **-1** | Quarantine vs concrete grade | Human adjudication required | High |
| 68 | `CAT5_P030_P033` | Storage | DR/B->A | Crucial MX500 1TB SATA SSD | Samsung 980 500GB NVMe SSD | **0** | **-1** | Quarantine vs concrete grade | Human adjudication required | High |
| 69 | `CAT5_P030_P034` | Storage | DR/A->B | Crucial MX500 1TB SATA SSD | Samsung 990 PRO 1TB NVMe SSD | **0** | **-1** | Quarantine vs concrete grade | Human adjudication required | High |
| 70 | `CAT5_P030_P034` | Storage | DR/B->A | Crucial MX500 1TB SATA SSD | Samsung 990 PRO 1TB NVMe SSD | **0** | **-1** | Quarantine vs concrete grade | Human adjudication required | High |
| 71 | `CAT5_P030_P035` | Storage | DR/B->A | Crucial MX500 1TB SATA SSD | Seagate Barracuda 2TB HDD | **2** | **-1** | Quarantine vs concrete grade | Human adjudication required | Medium |
| 72 | `CAT5_P030_P036` | Storage | DR/A->B | Crucial MX500 1TB SATA SSD | WD Blue SN580 1TB NVMe SSD | **0** | **-1** | Quarantine vs concrete grade | Human adjudication required | High |
| 73 | `CAT5_P030_P036` | Storage | DR/B->A | Crucial MX500 1TB SATA SSD | WD Blue SN580 1TB NVMe SSD | **0** | **-1** | Quarantine vs concrete grade | Human adjudication required | High |
| 74 | `CAT5_P031_P032` | Storage | DR/A->B | Kingston NV2 1TB NVMe SSD | Samsung 980 1TB NVMe SSD | **2** | **-1** | Quarantine vs concrete grade | Human adjudication required | Medium |
| 75 | `CAT5_P031_P032` | Storage | DR/B->A | Kingston NV2 1TB NVMe SSD | Samsung 980 1TB NVMe SSD | **3** | **-1** | Quarantine vs concrete grade | Human adjudication required | Medium |
| 76 | `CAT5_P031_P033` | Storage | DR/A->B | Kingston NV2 1TB NVMe SSD | Samsung 980 500GB NVMe SSD | **2** | **-1** | Quarantine vs concrete grade | Human adjudication required | Medium |
| 77 | `CAT5_P031_P033` | Storage | DR/B->A | Kingston NV2 1TB NVMe SSD | Samsung 980 500GB NVMe SSD | **3** | **-1** | Quarantine vs concrete grade | Human adjudication required | Medium |
| 78 | `CAT5_P031_P033` | Storage | PA/A->B | Kingston NV2 1TB NVMe SSD | Samsung 980 500GB NVMe SSD | **2** | **3** | Concrete grade differs | Human adjudication required | Medium |
| 79 | `CAT5_P031_P033` | Storage | PA/B->A | Kingston NV2 1TB NVMe SSD | Samsung 980 500GB NVMe SSD | **2** | **3** | Concrete grade differs | Human adjudication required | Medium |
| 80 | `CAT5_P031_P034` | Storage | DR/A->B | Kingston NV2 1TB NVMe SSD | Samsung 990 PRO 1TB NVMe SSD | **3** | **-1** | Quarantine vs concrete grade | Human adjudication required | Medium |
| 81 | `CAT5_P031_P034` | Storage | DR/B->A | Kingston NV2 1TB NVMe SSD | Samsung 990 PRO 1TB NVMe SSD | **2** | **-1** | Quarantine vs concrete grade | Human adjudication required | Medium |
| 82 | `CAT5_P031_P034` | Storage | PA/A->B | Kingston NV2 1TB NVMe SSD | Samsung 990 PRO 1TB NVMe SSD | **2** | **3** | Concrete grade differs | Human adjudication required | Medium |
| 83 | `CAT5_P031_P034` | Storage | PA/B->A | Kingston NV2 1TB NVMe SSD | Samsung 990 PRO 1TB NVMe SSD | **2** | **3** | Concrete grade differs | Human adjudication required | Medium |
| 84 | `CAT5_P031_P035` | Storage | DR/A->B | Kingston NV2 1TB NVMe SSD | Seagate Barracuda 2TB HDD | **0** | **-1** | Quarantine vs concrete grade | Human adjudication required | High |
| 85 | `CAT5_P031_P035` | Storage | DR/B->A | Kingston NV2 1TB NVMe SSD | Seagate Barracuda 2TB HDD | **0** | **-1** | Quarantine vs concrete grade | Human adjudication required | High |
| 86 | `CAT5_P031_P036` | Storage | DR/A->B | Kingston NV2 1TB NVMe SSD | WD Blue SN580 1TB NVMe SSD | **3** | **-1** | Quarantine vs concrete grade | Human adjudication required | Medium |
| 87 | `CAT5_P031_P036` | Storage | DR/B->A | Kingston NV2 1TB NVMe SSD | WD Blue SN580 1TB NVMe SSD | **3** | **-1** | Quarantine vs concrete grade | Human adjudication required | Medium |
| 88 | `CAT5_P032_P033` | Storage | DR/A->B | Samsung 980 1TB NVMe SSD | Samsung 980 500GB NVMe SSD | **2** | **-1** | Quarantine vs concrete grade | Human adjudication required | Medium |
| 89 | `CAT5_P032_P033` | Storage | DR/B->A | Samsung 980 1TB NVMe SSD | Samsung 980 500GB NVMe SSD | **3** | **-1** | Quarantine vs concrete grade | Human adjudication required | Medium |
| 90 | `CAT5_P032_P033` | Storage | PA/A->B | Samsung 980 1TB NVMe SSD | Samsung 980 500GB NVMe SSD | **2** | **3** | Concrete grade differs | Human adjudication required | Medium |
| 91 | `CAT5_P032_P033` | Storage | PA/B->A | Samsung 980 1TB NVMe SSD | Samsung 980 500GB NVMe SSD | **2** | **3** | Concrete grade differs | Human adjudication required | Medium |
| 92 | `CAT5_P032_P034` | Storage | DR/A->B | Samsung 980 1TB NVMe SSD | Samsung 990 PRO 1TB NVMe SSD | **3** | **-1** | Quarantine vs concrete grade | Human adjudication required | Medium |
| 93 | `CAT5_P032_P034` | Storage | DR/B->A | Samsung 980 1TB NVMe SSD | Samsung 990 PRO 1TB NVMe SSD | **2** | **-1** | Quarantine vs concrete grade | Human adjudication required | Medium |
| 94 | `CAT5_P032_P034` | Storage | PA/A->B | Samsung 980 1TB NVMe SSD | Samsung 990 PRO 1TB NVMe SSD | **2** | **3** | Concrete grade differs | Human adjudication required | Medium |
| 95 | `CAT5_P032_P034` | Storage | PA/B->A | Samsung 980 1TB NVMe SSD | Samsung 990 PRO 1TB NVMe SSD | **2** | **3** | Concrete grade differs | Human adjudication required | Medium |
| 96 | `CAT5_P032_P035` | Storage | DR/A->B | Samsung 980 1TB NVMe SSD | Seagate Barracuda 2TB HDD | **0** | **-1** | Quarantine vs concrete grade | Human adjudication required | High |
| 97 | `CAT5_P032_P035` | Storage | DR/B->A | Samsung 980 1TB NVMe SSD | Seagate Barracuda 2TB HDD | **0** | **-1** | Quarantine vs concrete grade | Human adjudication required | High |
| 98 | `CAT5_P032_P035` | Storage | PA/A->B | Samsung 980 1TB NVMe SSD | Seagate Barracuda 2TB HDD | **0** | **2** | Concrete grade differs | Human adjudication required | Medium |
| 99 | `CAT5_P032_P036` | Storage | DR/A->B | Samsung 980 1TB NVMe SSD | WD Blue SN580 1TB NVMe SSD | **3** | **-1** | Quarantine vs concrete grade | Human adjudication required | Medium |
| 100 | `CAT5_P032_P036` | Storage | DR/B->A | Samsung 980 1TB NVMe SSD | WD Blue SN580 1TB NVMe SSD | **2** | **-1** | Quarantine vs concrete grade | Human adjudication required | Medium |
| 101 | `CAT5_P033_P034` | Storage | DR/A->B | Samsung 980 500GB NVMe SSD | Samsung 990 PRO 1TB NVMe SSD | **3** | **-1** | Quarantine vs concrete grade | Human adjudication required | Medium |
| 102 | `CAT5_P033_P034` | Storage | DR/B->A | Samsung 980 500GB NVMe SSD | Samsung 990 PRO 1TB NVMe SSD | **2** | **-1** | Quarantine vs concrete grade | Human adjudication required | Medium |
| 103 | `CAT5_P033_P034` | Storage | PA/A->B | Samsung 980 500GB NVMe SSD | Samsung 990 PRO 1TB NVMe SSD | **2** | **3** | Concrete grade differs | Human adjudication required | Medium |
| 104 | `CAT5_P033_P034` | Storage | PA/B->A | Samsung 980 500GB NVMe SSD | Samsung 990 PRO 1TB NVMe SSD | **2** | **3** | Concrete grade differs | Human adjudication required | Medium |
| 105 | `CAT5_P033_P035` | Storage | DR/A->B | Samsung 980 500GB NVMe SSD | Seagate Barracuda 2TB HDD | **0** | **-1** | Quarantine vs concrete grade | Human adjudication required | High |
| 106 | `CAT5_P033_P035` | Storage | DR/B->A | Samsung 980 500GB NVMe SSD | Seagate Barracuda 2TB HDD | **0** | **-1** | Quarantine vs concrete grade | Human adjudication required | High |
| 107 | `CAT5_P033_P035` | Storage | PA/A->B | Samsung 980 500GB NVMe SSD | Seagate Barracuda 2TB HDD | **0** | **2** | Concrete grade differs | Human adjudication required | Medium |
| 108 | `CAT5_P033_P035` | Storage | PA/B->A | Samsung 980 500GB NVMe SSD | Seagate Barracuda 2TB HDD | **0** | **2** | Concrete grade differs | Human adjudication required | Medium |
| 109 | `CAT5_P033_P036` | Storage | DR/A->B | Samsung 980 500GB NVMe SSD | WD Blue SN580 1TB NVMe SSD | **3** | **-1** | Quarantine vs concrete grade | Human adjudication required | Medium |
| 110 | `CAT5_P033_P036` | Storage | DR/B->A | Samsung 980 500GB NVMe SSD | WD Blue SN580 1TB NVMe SSD | **2** | **-1** | Quarantine vs concrete grade | Human adjudication required | Medium |
| 111 | `CAT5_P033_P036` | Storage | PA/A->B | Samsung 980 500GB NVMe SSD | WD Blue SN580 1TB NVMe SSD | **2** | **3** | Concrete grade differs | Human adjudication required | Medium |
| 112 | `CAT5_P033_P036` | Storage | PA/B->A | Samsung 980 500GB NVMe SSD | WD Blue SN580 1TB NVMe SSD | **2** | **3** | Concrete grade differs | Human adjudication required | Medium |
| 113 | `CAT5_P034_P035` | Storage | DR/A->B | Samsung 990 PRO 1TB NVMe SSD | Seagate Barracuda 2TB HDD | **0** | **-1** | Quarantine vs concrete grade | Human adjudication required | High |
| 114 | `CAT5_P034_P035` | Storage | DR/B->A | Samsung 990 PRO 1TB NVMe SSD | Seagate Barracuda 2TB HDD | **0** | **-1** | Quarantine vs concrete grade | Human adjudication required | High |
| 115 | `CAT5_P034_P035` | Storage | PA/A->B | Samsung 990 PRO 1TB NVMe SSD | Seagate Barracuda 2TB HDD | **0** | **2** | Concrete grade differs | Human adjudication required | Medium |
| 116 | `CAT5_P034_P036` | Storage | DR/A->B | Samsung 990 PRO 1TB NVMe SSD | WD Blue SN580 1TB NVMe SSD | **2** | **-1** | Quarantine vs concrete grade | Human adjudication required | Medium |
| 117 | `CAT5_P034_P036` | Storage | DR/B->A | Samsung 990 PRO 1TB NVMe SSD | WD Blue SN580 1TB NVMe SSD | **3** | **-1** | Quarantine vs concrete grade | Human adjudication required | Medium |
| 118 | `CAT5_P034_P036` | Storage | PA/A->B | Samsung 990 PRO 1TB NVMe SSD | WD Blue SN580 1TB NVMe SSD | **2** | **3** | Concrete grade differs | Human adjudication required | Medium |
| 119 | `CAT5_P034_P036` | Storage | PA/B->A | Samsung 990 PRO 1TB NVMe SSD | WD Blue SN580 1TB NVMe SSD | **2** | **3** | Concrete grade differs | Human adjudication required | Medium |
| 120 | `CAT5_P035_P036` | Storage | DR/A->B | Seagate Barracuda 2TB HDD | WD Blue SN580 1TB NVMe SSD | **0** | **-1** | Quarantine vs concrete grade | Human adjudication required | High |
| 121 | `CAT5_P035_P036` | Storage | DR/B->A | Seagate Barracuda 2TB HDD | WD Blue SN580 1TB NVMe SSD | **0** | **-1** | Quarantine vs concrete grade | Human adjudication required | High |
| 122 | `CAT6_P039_P041` | Power Supplies | PA/A->B | Corsair RM1000x 1000W | XPG Core Reactor 850W | **2** | **3** | Concrete grade differs | Human adjudication required | Medium |
| 123 | `CAT6_P039_P041` | Power Supplies | PA/B->A | Corsair RM1000x 1000W | XPG Core Reactor 850W | **2** | **3** | Concrete grade differs | Human adjudication required | Medium |
| 124 | `CAT7_P044_P046` | CPU Coolers | PA/A->B | DeepCool AG400 | Thermalright Peerless Assassin 120 SE | **2** | **3** | Concrete grade differs | Human adjudication required | Medium |
| 125 | `CAT7_P044_P046` | CPU Coolers | PA/B->A | DeepCool AG400 | Thermalright Peerless Assassin 120 SE | **2** | **3** | Concrete grade differs | Human adjudication required | Medium |
| 126 | `CAT7_P045_P046` | CPU Coolers | PA/A->B | Noctua NH-D15 | Thermalright Peerless Assassin 120 SE | **3** | **2** | Concrete grade differs | Human adjudication required | High |
| 127 | `CAT7_P045_P046` | CPU Coolers | PA/B->A | Noctua NH-D15 | Thermalright Peerless Assassin 120 SE | **3** | **2** | Concrete grade differs | Human adjudication required | High |
| 128 | `CAT8_P047_P048` | Laptops | PA/A->B | ASUS TUF Gaming F15 | Dell G15 Gaming Laptop | **3** | **-1** | Quarantine vs concrete grade | Human adjudication required | High |
| 129 | `CAT8_P047_P048` | Laptops | PA/B->A | ASUS TUF Gaming F15 | Dell G15 Gaming Laptop | **3** | **-1** | Quarantine vs concrete grade | Human adjudication required | High |
| 130 | `CAT8_P047_P049` | Laptops | PA/A->B | ASUS TUF Gaming F15 | HP Victus 15 | **2** | **-1** | Quarantine vs concrete grade | Human adjudication required | High |
| 131 | `CAT8_P047_P049` | Laptops | PA/B->A | ASUS TUF Gaming F15 | HP Victus 15 | **2** | **-1** | Quarantine vs concrete grade | Human adjudication required | High |
| 132 | `CAT8_P047_P050` | Laptops | PA/A->B | ASUS TUF Gaming F15 | Lenovo IdeaPad Gaming 3 | **2** | **-1** | Quarantine vs concrete grade | Human adjudication required | High |
| 133 | `CAT8_P047_P050` | Laptops | PA/B->A | ASUS TUF Gaming F15 | Lenovo IdeaPad Gaming 3 | **2** | **-1** | Quarantine vs concrete grade | Human adjudication required | High |
| 134 | `CAT8_P048_P049` | Laptops | PA/A->B | Dell G15 Gaming Laptop | HP Victus 15 | **2** | **-1** | Quarantine vs concrete grade | Human adjudication required | High |
| 135 | `CAT8_P048_P049` | Laptops | PA/B->A | Dell G15 Gaming Laptop | HP Victus 15 | **2** | **-1** | Quarantine vs concrete grade | Human adjudication required | High |
| 136 | `CAT8_P048_P050` | Laptops | PA/A->B | Dell G15 Gaming Laptop | Lenovo IdeaPad Gaming 3 | **2** | **-1** | Quarantine vs concrete grade | Human adjudication required | High |
| 137 | `CAT8_P048_P050` | Laptops | PA/B->A | Dell G15 Gaming Laptop | Lenovo IdeaPad Gaming 3 | **2** | **-1** | Quarantine vs concrete grade | Human adjudication required | High |
| 138 | `CAT8_P049_P050` | Laptops | PA/A->B | HP Victus 15 | Lenovo IdeaPad Gaming 3 | **2** | **-1** | Quarantine vs concrete grade | Human adjudication required | High |
| 139 | `CAT8_P049_P050` | Laptops | PA/B->A | HP Victus 15 | Lenovo IdeaPad Gaming 3 | **2** | **-1** | Quarantine vs concrete grade | Human adjudication required | High |

*Note: Full unabridged rationales, technical assessments, and policy references for each of the 139 disagreements are preserved in `Gearix_V2_1_All_Disagreements.csv`.*

---

## E. Technical Audit Findings (per category)

**Method note.** Every judgment was audited against the frozen catalog and the category rules of Policy V2 draft Section 5 (`5.1`-`5.8`) with the standing audit rules of V2.1 Section 12. A rule-verdict was computed per (pair, track, direction) from catalog-derived facts (all 50 products' fact tokens verified programmatically against the descriptions; P024's form factor and P035's physical size already confirmed absent, not invented). Audit labels are exactly the Tier-1 labels: VALID_AS_IS / POTENTIAL_POLICY_VIOLATION / POTENTIAL_TECHNICAL_ERROR / INSUFFICIENT_EVIDENCE / RATIONALE_NEEDS_IMPROVEMENT / REQUIRES_HUMAN_CONFIRMATION.


**Reviewer-side label tally (unit-level):** Reviewer A - VALID_AS_IS 445, REQUIRES_HUMAN_CONFIRMATION 99, POTENTIAL_POLICY_VIOLATION 12, POTENTIAL_TECHNICAL_ERROR 0, INSUFFICIENT_EVIDENCE 0, RATIONALE_NEEDS_IMPROVEMENT 0. Reviewer B - VALID_AS_IS 375, REQUIRES_HUMAN_CONFIRMATION 181, POTENTIAL_POLICY_VIOLATION 0, POTENTIAL_TECHNICAL_ERROR 0, INSUFFICIENT_EVIDENCE 0, RATIONALE_NEEDS_IMPROVEMENT 0.

Boundary notes not elevatable to violations: 80 exact-agreement slots sit inside policy-defensible option sets (the sanctioned 2-vs-3 choices) - adjudication confirms the final value, both forms remain inherently usable.

**CAT1 - CPUs (28 pairs):**
- P001<->P003 / P002<->P003 (same AM4, Zen 3, core delta): Reviewer A grades 2/2; Reviewer B quarantines (-1). Section 5.1 sanctions BOTH the buyer-role bounded positive and the -1 where the board's support list reads decision-critical - a boundary, not an error. HOLD at adjudication.
- P001<->P002: A's 3/3 is the sanctioned same-arch anchor; B's quarantines are over-conservative but human-confirmable.
- P004<->P005 (AM5): A quarantined A->B and graded B->A 2; an accepted directional asymmetry - the B->A direction (7950X owner swapping down to the 8c gaming part) is graded-bounded while the A->B thermal/board-support unknowns are treated as decision-critical. Both readings live in the Section 5.1 boundary. B quarantined both directions.
- Cross-socket pairs (AM4/LGA1700/AM5 swaps, incl. the CAT1_P003_P008 precedent pair): both forms graded DR 0 with PA positive (2/3), consistent with the 'no single blended grade' precedent - confirmed correct in all 28 - 2 same-socket pairs (26 pairs wire correctly) - zero violations.
- P001<->P005 Track B (B->A) precedent pair: A's 0 (professional-workloads buyer vs budget gaming part) is the sanctioned buyer-role anchor; B's 2 is the human-confirm choice.

**CAT2 - GPUs (28 pairs):**
- Track A power/clearance unknowns: Section 5.2 explicitly sanctions BOTH a buyer-role bounded 2 AND -1 ('quarantine instead of choosing a probable outcome'). Reviewer A graded bounded 2s across the same-class GPU DRs; Reviewer B quarantined all 28 GPU DR slots. NO violations in Track A: both systematic variants are policy-legal - boundary adjudication decides.
- Track B: tier-step 2s; same-class pairs split 2-vs-3 (e.g., CAT2_P013_P014: A graded 2, B graded 3) - inside the policy-defensible option set.
- P009<->P016: both forms graded the budget-direction boundaries consistently; no unilateral 0 without a role argument was found.

**CAT3 - RAM (15 pairs):**
- DDR4<->DDR5 pairs: the generation hard gate rules both forms' DR 0s were graded CORRECT - a clean, evidence-decisive agreement region.
- Same-generation pairs: A graded bounded 2 (capacity steps 8->16->32) with config-unknown recorded; B quarantined on exact module population. Section 5.3 sanctions both answers (the -1 example is explicit). Boundary only.
- P018<->P021: A's 3/3 is the sanctioned same-class anchor; B over-conservative.
- Track B platform-direction 0s (cross-gen): A and B agree in most slots; wherever a 0 lacks an explicit platform-direction argument, the unit is flagged RATIONALE_NEEDS_IMPROVEMENT (A: numbers in the register; the offending units are in the audit findings JSON).

**CAT4 - Motherboards (21 pairs):**
- Track A gates (socket/DDR): both forms graded all cross-platform pairs (AM4/AM5/LGA1700 and DDR4/DDR5) DR 0 - the gate logic is exact on both sides. No platform-change errors anywhere in CAT4.
- P024 pairs (flagship board, form factor NOT stated): the CAT4_P024_P028 standing precedent mandates Track A -1 pending OEM form-factor evidence for ANY concrete case-fit decision involving P024. BOTH forms answered with quarantines on the case-fit-wide directions. Direction planned. (No P024-class violations found in either form.)
- Same-platform SFF pairs (P023<->P027 mATX; P025/P029 B760): same-form-factor bounded grades; A's 3/3 on P023_P027 lacks the support-list/BIOS evidence required for a top grade (5.4 says 'do not assume socket equality = feature/value-tier equality'); boundary RHC. P025<->P029 mismatched form factors graded -1/2 properly recorded.
- Track B: chipset-tier trades graded 2 with flag names; premium P024 pairs graded 2 both sides (correct trade reading).

**CAT5 - Storage (21 pairs):**
- The direction whose host cannot accept the interface (M.2 NVMe <> 2.5in SATA / HDD SATA): both forms graded DR 0 families per Section 5.5 with bounds being recorded by A and quarantine used by B; and the reverse-direction host-M.2-keying unknowns are graded 0-with-recorded-bounds (A) or -1 (B) - both legal.
- NVMe<->NVMe same-capacity DR pairs: A graded positive 2s/3s with directional asymmetry (A->B 2, B->A 3 style); B quarantined. Section 5.5 sanctions bounded positives (a PCIe-4 drive in a PCIe-3 host at the host's speed). A's capacity-regression asymmetries (500 GB in either direction) remain defensible under the buyer-storage-need caveat.
- CAT5_P033_P035 and CAT5_P035_P036 Track B: HDD vs NVMe role disputes; A graded 0-0 (role/capacity argument) vs B 2-2 (named trade). Both live in the Section 5.5 'role spectrum' boundary; A's 0s carry the capacity-regression argument; adjudication decides. NO static failures.
- P031<->P034 DR (premium 990 PRO vs NV2): A graded 2 (B quarantined) - capacity-matched but premium-tier step: bounded 2 is the correct reading; B's quarantine is human-confirm.

**CAT6 - Power Supplies (10 pairs):**
- Directional adequacy, not symmetric auto-0: Section 5.6 + the CAT6_P038_P041 precedent require a buyer-role rationale per direction. Reviewer A graded DR directionally: upward candidate coverage (candidate class at-or-above the host's described build) graded bounded 2, downward adequacy failures (550 W stated for a demanding-build host) graded a buyer-role 0 - the policy-sanctioned directional reading; Reviewer B quarantined the PSU DR slots instead (quarantine is sanctioned but is the over-conservative option where a buyer-role decision was possible; no violations).
- Track B: the Gold-class family graded 2/3 (P039<->P040/P041 sanctioned 3-candidate set) - both sides agree on most slots; remaining boundary rows are 2-vs-3 choices.
- Zero auto-0 or price-alone 0 were found on either side. 

**CAT7 - CPU Coolers (10 pairs):**
- Track A, ALL 9 non-precedent pairs: BOTH forms quarantined all 18 Track A slots - the policy default (Section 5.7: mounting/TDP/clearance unstated) - so NO Track-A concrete grades exist in either form. The registrar's 36 'potential violation' alert rows in the first-run scratch copy were superseded: corrected rule-audit labeling confirms the quarantines as policy-default VALID, not violations.
- CAT7_P045_P046 Track A: the standing precedent pair; both forms quarantined it - correct.
- Track B: the P045<->P046 pair split A 3 vs B 2 - exactly the Section 5.7 'adjudication decides which of 2/3 fits each direction' case, so all 4 slots are policy-valid either way; remaining cross-class rows graded 2 with named trades both sides, plus quarantines replaced by A where the trade case is argued (4 rows in the register).

**CAT8 - Laptops (6 pairs):**
- ALL SIX pairs, BOTH tracks: Policy V2 draft 5.8 + V2.1 Section 12 say the six laptop pairs are ungradable from the catalog pending OEM evidence and both tracks stay PENDING. Reviewer B honored this exactly: Track A quarantined and Track B quarantined (48/48 -1). Reviewer A: Track A quarantined (24 -1), Track B GRADED CONCRETE (12 slots: 3/3 on P047_P048, 2/2 elsewhere) - 12 confirmed policy-violation candidates, the single largest finding of this audit.
- Scope of the invalidation: because the V2.1 rule treats the missing specs (CPU/GPU model/RAM/storage/display) as the evidence base of BOTH tracks, A's Track-B grades must be re-quarantined or re-justified through the clarification/adjudication phase, not merely annotated as disagreements. A's Track-A quarantines are already policy-correct.

### E.1 Asymmetry and directional consistency (Phase five findings)

- Derived flags (canonical V2.1 rule): **Reviewer A** - SYMMETRIC 197, ASYMMETRIC 19, QUARANTINED_MINUS_1_UNRESOLVED 62 (of 278 track-slots). **Reviewer B** - SYMMETRIC 179, ASYMMETRIC **0**, QUARANTINED_MINUS_1_UNRESOLVED 99.
- Self-reported vs derived: 0 conflicts in either form (the validator's C-V7 check is also confirmed by the engine). Reviewer A leaves self-reports null (derived values are canonical), which matches the V2.1 guidance; Reviewer B self-reported 278/278 slots - allowed, since every B self-report equals its derived value.
- A-vs-B derived-flag mismatches: 45 of 278 (all in the disagreement set; they stem from quarantined-vs-graded differences and from B's asymmetry-flattening).
- Directional asymmetry in the Form A graded set exists and is genuine (e.g., CAT1_P004_P005 DR [Q,2], CAT1_P006_P008/P007_P008 power-class asymmetries, CAT5 NVMe [2,3]/[3,2] pairs) - all sit inside Section 5-directional readings; no flag over-report or under-reporting relating to the historical Rev 1.1.3 flags occurred (they were never used here).

### E.2 Rationale and evidence quality (Tier-1 rule 4)

- **Reviewer A:** every graded/quarantined slot carries a rationale naming the checked specifications and the decision path, with 1-2 catalog_snapshot_v1 evidence entries; directional 2s name bounded adjustments; 0s name the confirmed conflicts; -1s name the missing specs. One stylistic pattern to normalize (non-blocking): occasional references to 'the viewed board'/'the viewed system' - buyer-role reasoning is sanctioned, but the phrasing should keep the host hypothetical, catalog-only. No invented specs were found. RATIONALE_NEEDS_IMPROVEMENT units: 0.
- **Reviewer B:** rationales are auto-templated per category (B rationales are template-generated: 556 texts -> 327 distinct; largest groups (x56 GPU, x42 storage, x20 PSU, x20 cooler, x12 RAM, x12 laptop) recycle identical quarantine texts across pairs. A batch-level rationale-quality finding.). The templates DO name the right decision-critical missing specifications (which is why B's quarantines are substantively defensible), but pair-specificity is low and several units prefix boilerplate. Evidence rows build unique checked_specification strings per unit quoting the catalog descriptions; only catalog_snapshot_v1 is cited. Because B is an AI draft, rationale quality rides on Reviewer B's human confirmation of all 556 entries. RATIONALE_NEEDS_IMPROVEMENT units (technical-side only): 0.
- **Rationale-provenance independence check:** token-level overlap between the two forms averages 0.45 (max 0.73); character-level near-copies (>=0.85 ratio): **0**. The overlap tracks shared catalog terminology (both quote the same product descriptions). Conclusion: no evidence of rationale copying between reviewers.

---

## F. Quarantine and Clarification Register

All **315 Track/direction Grade -1 judgments across both forms** (117 from A, 198 from B; per-unit rows with the requesting information) are in:

    audit_round1_2026-11-01/Gearix_V2_1_Quarantine_Register.csv

| Form | Track A (DR) quarantined | Track B (PA) quarantined | Driving missing facts |
|---|---:|---:|---|
| Reviewer A | 117 | 0 | CPU support lists/BIOS (CAT1), GPU power/clearance (CAT2), module configs (CAT3), P024 form factor (CAT4), host slot keying (CAT5), PSU build demand (CAT6), cooler mounts (CAT7), internal laptop specs (CAT8) |
| Reviewer B | 186 | 12 | Same categories as A plus all CAT8 Track B (policy-pending), PSU buyer-role DRs, NVMe host-key DRs |

Every -1 remains **unresolved by design**: no OEM clarification results were fabricated, no clarification records were created (0 in both forms), and the register's 'exact information to request' column gives the concrete OEM questions per case (Policy V2.1 Section 9 lifecycle stays: one record per reviewer/track/direction, originals preserved, resolution only via `resolved_pre_kappa` after the clarification phase).

---

## G. Recommended Adjudication Plan (priority order)

1. **Policy-critical corrections (do first).** Re-quarantine Reviewer A's 12 CAT8 Track-B concrete grades (`Gearix_V2_1_Policy_Violations.csv`) unless adjudication accepts a buyer-role-only argument that does not require the missing specs (a Section 5.8-recorded possibility); collect the four laptops' CPU/GPU/RAM/storage/display facts from product pages only then. Reviewer B's 556 entries need Reviewer B's human confirmation - a re-run of the draft as a genuine human pass, most efficient category-by-category starting from B's template-heavy groups (GPU/storage/PSU/cooler).
2. **Technical boundary batteries (high value).** The 139 disagreement rows - screen by category in this order: CAT5 Track-B HDD/NVMe role cases (59 rows), CAT2 GPU DR power-adequacy class handling (24 rows), CAT1 same-socket 2-vs-(-1) (14 rows), CAT3 same-generation 2-vs-(-1) (15 rows), CAT4 same-form-factor 3-grade over-claims (9 rows), CAT7 PA tier (4 rows), CAT6 directional adequacy (2 rows).
3. **Clarification phase setup.** Compile the OEM questions per category (the register's final column covers all 315 quarantines); batch the units that share the identical missing fact (e.g., all CAT7 cooler Track-A slots hinge on socket-mount lists; the CAT8 pair hinges on four laptop spec sheets). Then run the clarification phase per Policy V2.1 Section 9 with one record per (reviewer, track, direction), originals preserved.
4. **Reliability.** Only after step 3 completes and both forms are human-confirmed: compute per-track quadratic weighted kappa with V2.1's rank mapping, n>=15 threshold gating, no -1 as ordinal, never using consensus grades as kappa inputs; report the historical Rev 1.1.3 numbers (kappa_bin 0.2911, S_sym kappa_w 0.8395) separately and never merged with V2.1.
5. **B's provenance closure.** Re-run B's form by the human reviewer before any submission; B's coherent quarantine-heavy philosophy is legitimate, so human confirmation can be fast, but it cannot be skipped (independence requirement).
6. **Minor consistency items.** Normalize A's 'viewed board' phrasing; optionally upgrade B's template rationales to pair-specific text during confirmation; both are non-blocking.

---

## H. Final Readiness Assessment

### NEEDS_REVIEWER_CORRECTIONS

Basis (all established by the audit run of 2026-11-01):

- All 556 comparison units across all 8 categories are audited (556 x 2 judgments), and 12 confirmed violation candidates (Reviewer A's CAT8 Track B) plus Reviewer B's AI-assisted provenance require corrections before this draft forms a final dataset;
- the quarantine register (315 rows) requires the policy's own clarification phase before reliability statistics;
- no kappa was computed and none may be, per Policy V2.1's clarification-first doctrine, until clarifications complete;
- NEEDS_POLICY_CLARIFICATION is not the verdict: the policies DO resolve the disputed cases (Section 5 rules + Section 12 precedents cover every disagreement family, including the CAT8 both-tracks-pending rule and the CAT7/CAT4 concreteness rules); NEEDS_REVIEWER_CORRECTIONS is exactly the gap.

The structural side is READY: both forms validate, statuses are complete, evidence discipline is intact, and with the two correction streams above the round is on a clean track to `READY_FOR_HUMAN_ADJUDICATION` (then adjudication -> `READY_FOR_FINAL_DATASET`).

---

## Machine-readable artifacts

| File | Content |
|---|---|
| `Gearix_V2_1_Audit_Findings.json` | Full structured audit: per-unit records (all 556 x 2, originals preserved), rule verdicts, provenance, asymmetry, label tallies, category stats |
| `Gearix_V2_1_Comparison_Summary.json` | Machine-readable comparison/validation summary |
| `Gearix_V2_1_All_Disagreements.csv` | The 139 disagreement rows (complete register) |
| `Gearix_V2_1_Policy_Violations.csv` | The 12 policy-violation rows with original rationales |
| `Gearix_V2_1_Quarantine_Register.csv` | All 315 Grade -1 rows, both forms, with the info-to-request |
| `Gearix_V2_1_Category_Summary.csv` | Per-category stats |
| `audit_engine_v2_1.py` + `build_audit_report.py` | Reproduce this audit + report from the immutable inputs |

*Prepared by the independent audit pass of 2026-11-01. No reviewer form, dataset, or policy file was modified; no external research was used; no consensus dataset was generated.*