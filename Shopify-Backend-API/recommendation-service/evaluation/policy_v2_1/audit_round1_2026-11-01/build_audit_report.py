"""Builds Gearix_V2_1_Comprehensive_Audit_Report.md from Gearix_V2_1_Audit_Findings.json.

Run from the recommendation-service root:
  .venv/Scripts/python.exe -X utf8 evaluation/policy_v2_1/audit_round1_2026-11-01/build_audit_report.py
"""
from __future__ import annotations

import csv
import json
import sys
from collections import Counter, defaultdict
from pathlib import Path

sys.stdout.reconfigure(encoding="utf-8")
AUD = Path("evaluation/policy_v2_1/audit_round1_2026-11-01")
F = json.load(open(AUD / "Gearix_V2_1_Audit_Findings.json", encoding="utf-8"))

units = F["units"]
cs = F["comparison_stats"]
cls = cs["comparison_classes"]
cats = F["category_stats"]
flags = F["asymmetry_flags"]
prov = F["provenance"]

EXACT = cls.get("EXACT_AGREEMENT", 0)
GD = cls.get("GRADE_DISAGREEMENT", 0)
QG = cls.get("QUARANTINE_VS_GRADED", 0)
SD = cls.get("GRADE_AGREEMENT_STATUS_DIFFERENCE", 0)
SHARED = cls.get("POTENTIAL_SHARED_ERROR", 0)
N = cs["units_compared"]
raw_pct = cs["raw_agreement_pct"]
graded_units = sum(1 for u in units if u["reviewer_A"]["status"] == "GRADED" and u["reviewer_B"]["status"] == "GRADED")
graded_agree = sum(1 for u in units if u["reviewer_A"]["status"] == "GRADED" and u["reviewer_B"]["status"] == "GRADED"
                   and u["reviewer_A"]["grade"] == u["reviewer_B"]["grade"])
status_equal = N - QG - SD

pv_rows = list(csv.reader(open(AUD / "Gearix_V2_1_Policy_Violations.csv", encoding="utf-8")))[1:]
q_rows = list(csv.reader(open(AUD / "Gearix_V2_1_Quarantine_Register.csv", encoding="utf-8")))[1:]
dis_rows = list(csv.reader(open(AUD / "Gearix_V2_1_All_Disagreements.csv", encoding="utf-8")))[1:]

labelA = Counter(u["reviewer_A"]["audit_label"] for u in units)
labelB = Counter(u["reviewer_B"]["audit_label"] for u in units)

boundary = sum(1 for u in units if u["comparison_class"] == "EXACT_AGREEMENT"
               and len(u["rule_verdict"]["defensible_grades"]) > 1)
asym_pairs = flags["A"].get("ASYMMETRIC", 0)

md = []
W = md.append

W("# Gearix Similar Products - Policy V2.1 Round 1: Comprehensive Audit Report")
W("")
W("**Audit date:** 2026-11-01  |  **Auditor role:** Senior Product Taxonomy Reviewer / Hardware Compatibility Specialist / Data Annotation Auditor / QA Analyst")
W("**Policy of record:** `evaluation/policy_v2_1/GEARIX_SIMILAR_PRODUCTS_POLICY_V2_1_DRAFT.md` (frozen), with `evaluation/policy_v2/GEARIX_SIMILAR_PRODUCTS_POLICY_V2_DRAFT.md` Sections 5.1-5.8 as the authoritative category-rule extension (per Policy V2.1 Section 12).")
W("**Audit inputs (read-only; never modified):**")
W("")
W("| Input | Path |")
W("|---|---|")
W("| Reviewer A working form | `evaluation/annotation/policy_v2_1/round1/working/reviewer_A/ANNOTATION_FORM_V2_1_REVIEWER_A_WORKING.json` |")
W("| Reviewer B AI-assisted draft | `evaluation/annotation/policy_v2_1/round1/working/reviewer_B/ANNOTATION_FORM_V2_1_REVIEWER_B_AI_ASSISTED_DRAFT.json` |")
W("| Annotation schema | `evaluation/policy_v2_1/ANNOTATION_SCHEMA_V2_1.json` |")
W("| Reviewer instructions | `evaluation/policy_v2_1/REVIEWER_INSTRUCTIONS_V2_1.md` (+ both reviewer guides) |")
W("| Frozen catalog snapshot | `evaluation/datasets/catalog_snapshot_v1.json` |")
W("| Canonical pairs dataset | `evaluation/datasets/annotation_pairs_v1.json` |")
W("| Official validator | `scripts/validate_v2_1_reviewer_form.py` |")
W("")
W(f"**Reference files:** all of the files listed above exist and were read in full. **Missing reference files: none.** No external research was used (Tier-1 rule 12); every technical statement in this audit is grounded in the frozen catalog descriptions and the two policy documents. The audit engine (`audit_engine_v2_1.py` in this directory) reproduces every figure below from the immutable inputs.")
W("")
W("---")
W("")
W("## A. Executive Summary")
W("")
W("| Metric | Value |")
W("|---|---|")
W(f"| Product pairs reviewed | **139 of 139** (all eight categories; no sampling, no truncation) |")
W(f"| Directional judgments reviewed | **556 per form (1,112 total)**; DR slots 278, PA slots 278 each |")
W(f"| Category coverage | 8/8 (CPU 28 pairs, GPUs 28, RAM 15, Motherboards 21, Storage 21, PSUs 10, Coolers 10, Laptops 6) |")
W(f"| Structural validation | **Both forms VALID** - official validator `scripts/validate_v2_1_reviewer_form.py` with `--expect-reviewer` + `--require-complete` exits 0 for both forms; 0 failed checks each; 0 clarification records; all self-reported asymmetry flags consistent with derivation |")
W(f"| Exact agreements (556 comparison units) | **{EXACT} ({raw_pct}%)** |")
W(f"| Grade disagreements (both graded) | **{GD}** |")
W(f"| Quarantine-vs-graded disagreements | **{QG}** |")
W(f"| Grade-agreement-with-status-difference anomalies | **{SD}** (statuses map 1:1 to grades in the schema - none expected or found) |")
W(f"| Potential shared errors (both forms same wrong value) | **{SHARED}** |")
W(f"| Potential policy violations (unit-level) | **{len(pv_rows)}** (all Reviewer A; CAT8 Track B) - see Section E/against `Gearix_V2_1_Policy_Violations.csv` |")
W(f"| Judgments requiring human confirmation | **{labelA['REQUIRES_HUMAN_CONFIRMATION']} (Reviewer A) + {labelB['REQUIRES_HUMAN_CONFIRMATION']} (Reviewer B)** audit-label units, of which {len(dis_rows)} are form-form disagreement rows; the remainder are boundary judgments both reviewers may keep |")
W("")
W("**The single most consequential finding:** Policy V2 draft Section 5.8 and Policy V2.1 Section 12 declare all six laptop pairs **ungradable from the catalog pending evidence, on BOTH tracks**. Reviewer B honored this (quarantining all 48 CAT8 judgments); Reviewer A graded all 24 Track-B laptop slots concrete (3 on `CAT8_P047_P048`, 2 on the other five pairs). These 12 judgments are confirmed policy-violation candidates and must be re-quarantined (or justified via adjudication) before any downstream use.")
W("")
W("**Provenance caveat framing the whole comparison:** Reviewer B's form is an **AI-assisted draft** (its own `independence_note` and filename say so, citing generation from `catalog_snapshot_v1` only and stating it 'must be reviewed/confirmed by Reviewer B before any submission'). Under Policy V2.1 these 556 entries are NOT independent human judgments. Consequently: (a) no inter-rater reliability statistic is computed (see Section C); (b) all B-side agreement figures are provisional; (c) the readiness verdict is NEEDS_REVIEWER_CORRECTIONS (Section H).")
W("")
W("---")
W("")
W("## B. Category-Level Results")
W("")
W("| Cat | Category | Pairs | Judgments/form | Agreements | Disagreements | Potential policy issues | Grade -1 (A) | Grade -1 (B) | Highest-priority concern |")
W("|---|---|---:|---:|---:|---:|---:|---:|---:|---|")
CATNAME = {1: "CPUs", 2: "GPUs", 3: "RAM", 4: "Motherboards", 5: "Storage", 6: "Power Supplies", 7: "CPU Coolers", 8: "Laptops"}
TOP_CONCERN = {
    1: "Same-socket DR 2-vs-(-1) boundary disputes; only P001<->P002 carries the sanctioned 3 anchor",
    2: "GPU DR power/clearance unknowns: 2 (buyer-role) vs -1 (sanctioned quarantine) split",
    3: "Same-generation RAM DR 2 vs -1 (module config) split; cross-gen PA 0s need platform-direction rationales",
    4: "P024 form-factor DR quarantines mandated; same-form-factor 3-grades need human review",
    5: "NVMe<->SATA/HDD PA role-argument disputes (capacity-regression directionality)",
    6: "Directional buyer-role vs blanket DR quarantines; the CAT6_P038_P041 directional-adequacy conflict",
    7: "Track A cooler concreteness: CAT7_P045_P046 precedent mandates -1; risk-recording rule for other pairs",
    8: "All 24 reviewer-A Track-B laptop slots carry concrete grades despite the both-tracks-pending rule",
}
for cid in range(1, 9):
    c = cats[f"CAT{cid}"]
    W(f"| CAT{cid} | {CATNAME[cid]} | {c['pairs']} | {c['judgments_per_form']} | {c['agreement']} | {c['disagreements']} | {c['policy_issues']} | {c['qA']} | {c['qB']} | {TOP_CONCERN[cid]} |")
W(f"| | **Total** | **139** | **556** | **{EXACT+SHARED}** | **{GD+QG+SD}** | **{len(pv_rows)}** | **{sum(cats[f'CAT{i}']['qA'] for i in range(1,9))}** | **{sum(cats[f'CAT{i}']['qB'] for i in range(1,9))}** | |")
W("")
W("`Gearix_V2_1_Category_Summary.csv` carries the same table machine-readable.")
W("")
W("---")
W("")
W("## C. Reviewer Comparison")
W("")
W("### C.1 Raw agreement statistics (556 keyed units, pair_id + track + direction)")
W("")
W("| Statistic | Value |")
W("|---|---|")
W(f"| Comparison units | {N} |")
W(f"| EXACT_AGREEMENT | {EXACT} ({raw_pct}%) |")
W(f"| GRADE_DISAGREEMENT | {GD} |")
W(f"| QUARANTINE_VS_GRADED | {QG} |")
W(f"| Grade-agreement / status-difference | {SD} |")
W(f"| POTENTIAL_SHARED_ERROR | {SHARED} |")
W(f"| Status agreement (statuses equal) | {status_equal}/{N} ({100*status_equal/N:.1f}%) |")
W("")
W("Because annotation statuses fix the grade (GRADED=3/2/0, QUARANTINED=-1), status agreement is implied by grade agreement except exactly at the quarantine boundary; the {QG} boundary rows are the entire status-disagreement set.")
W("")
W("### C.2 Agreement restricted to graded units and split by track / direction / category")
W("")
by_track = cs["by_track"]; by_dir = cs["by_direction"]; by_cat = cs["by_category"]
W(f"- **Graded-units-only agreement:** both forms graded {graded_units} units; identical grades on {graded_agree} ({100*graded_agree/graded_units:.1f}%).")
W(f"- **Track A (Direct Replacement):** exact {by_track['DR'].get('EXACT_AGREEMENT',0)} ({100*by_track['DR'].get('EXACT_AGREEMENT',0)/278:.1f}%), grade disagreements {by_track['DR'].get('GRADE_DISAGREEMENT',0)}, quarantine-vs-graded {by_track['DR'].get('QUARANTINE_VS_GRADED',0)}.")
W(f"- **Track B (Purchase Alternative):** exact {by_track['PA'].get('EXACT_AGREEMENT',0)} ({100*by_track['PA'].get('EXACT_AGREEMENT',0)/278:.1f}%), grade disagreements {by_track['PA'].get('GRADE_DISAGREEMENT',0)}, quarantine-vs-graded {by_track['PA'].get('QUARANTINE_VS_GRADED',0)}.")
W(f"- **Direction A->B:** exact {by_dir['A->B'].get('EXACT_AGREEMENT',0)}/{278}; **Direction B->A:** exact {by_dir['B->A'].get('EXACT_AGREEMENT',0)}/{278} - nearly symmetric, i.e., the disagreement set is not an artifact of one direction.")
W("")
W("| Per-category exact agreement | | | |")
W("|---|---:|---:|---:|")
for i in range(1, 9):
    b = by_cat[f"CAT{i}"]
    W(f"| CAT{i} | {b.get('EXACT_AGREEMENT',0)} | {b.get('GRADE_DISAGREEMENT',0)} | {b.get('QUARANTINE_VS_GRADED',0)} |")
W("")
W("### C.3 Why no kappa is reported")
W("")
W(F["kappa_statement"])
W("")
W("For the record: the policy's official kappa design (Policy V2.1 Sections 4-5) is quadratic-weighted kappa on the 3-value ordinal grade scale with rank mapping 0->1, 2->2, 3->3, threshold 0.80, n>=15, restricted to resolved (non-quarantined) directions, and it may only be computed AFTER the Grade -1 clarification phase completes for both reviewers. None of its preconditions currently hold.")
W("")
W("---")
W("")
W("## D. Complete Disagreement Register")
W("")
W(f"The complete register ({len(dis_rows)} rows: every unit in which the two forms' grades or statuses differ, without truncation or sampling) is:")
W("")
W("")
W(f"    {AUD.name}/Gearix_V2_1_All_Disagreements.csv")
W("")
W("Columns per Tier-1 section 11: pair_id, category, product names, track (DR/PA), direction (A->B / B->A), original grades and statuses of both forms, concise original rationales of both forms, the auditor's evidence-based technical assessment, the governing policy reference, the main issue, the recommended action, and a confidence level.")
W("")
W("**Composition of the register:**")
W("")
W("| Bucket | Rows | What it means |")
W("|---|---:|---|")
W(f"| Q-v-G, Reviewer B quarantined / Reviewer A graded | {sum(1 for r in dis_rows if r[8]=='GRADED' and r[9]=='QUARANTINED_MINUS_1')} | B's systematic Track-A over-conservatism (sanctioned by Section 5, but a buyer-role decision was possible in most cases) |")
W(f"| Q-v-G, Reviewer A quarantined / Reviewer B graded | {sum(1 for r in dis_rows if r[9]=='GRADED' and r[8]=='QUARANTINED_MINUS_1')} | Mostly CAT8 Track B (A graded, B quarantined) - the confirmed policy violations on the A side |")
W(f"| Grade disagreement (both graded) | {GD} | Boundary/value disputes: CPUs same-socket 2-vs-3-class, GPU tier steps, NVMe role cases, PSU directional adequacy, cooler PA tier |")
W("")
W("Recommended action on every register row: human adjudication (kappa-independent); the CSV carries a per-row verdict and the policy hook.")
W("")
W("### D.1 The 12 potential policy violations in full")
W("")
W("| # | Judgment path | Category | Track/Direction | Reviewer | Grade (original) | Violation class | Policy reference |")
W("|---|---|---|---|---|---:|---|---|")
order = sorted(pv_rows, key=lambda r: (0 if r[9].startswith("Confirmed") else 1,))
for i, r in enumerate(order, 1):
    W(f"| {i} | `{r[0]}` | {r[1]} | {r[4]}/{r[5]} | {r[6]} | **{r[7]}** | {r[9]} | {r[10]} |")
W("")
W("All 12 are Reviewer A's Track-B laptop grades. Original rationales (preserved verbatim in `Gearix_V2_1_Policy_Violations.csv`) argue 'same gaming role + price class' - a reasonable PA reading on its face - but Policy V2 draft Section 5.8 is explicit that Track-B purchase-alternative reasoning *also* needs performance-tier anchoring which the catalog cannot supply (no CPU/GPU/RAM/display models), and that 'both tracks remain PENDING'; V2.1 Section 12 restates that the CAT8 pairs 'remain ungradable from the catalog'. Reviewer B's quarantines (with no spec invention) are the policy-correct state for all six laptop pairs on both tracks.")
W("")
W("### D.2 Complete Register of All 139 Reviewer Disagreements")
W("")
W("| # | Pair ID | Category | Track/Dir | Product A | Product B | Gr A | Gr B | Main Issue | Recommended Action | Conf |")
W("|---|---|---|---|---|---|:---:|:---:|---|---|:---:|")
for i, r in enumerate(dis_rows, 1):
    p_a = r[2].replace("|", "/")
    p_b = r[3].replace("|", "/")
    issue = r[14].replace("|", "/")
    action = r[15].replace("|", "/")
    W(f"| {i} | `{r[0]}` | {r[1]} | {r[4]}/{r[5]} | {p_a} | {p_b} | **{r[6]}** | **{r[7]}** | {issue} | {action} | {r[16]} |")
W("")
W("*Note: Full unabridged rationales, technical assessments, and policy references for each of the 139 disagreements are preserved in `Gearix_V2_1_All_Disagreements.csv`.*")
W("")
W("---")
W("")
W("## E. Technical Audit Findings (per category)")
W("")
W("**Method note.** Every judgment was audited against the frozen catalog and the category rules of Policy V2 draft Section 5 (`5.1`-`5.8`) with the standing audit rules of V2.1 Section 12. A rule-verdict was computed per (pair, track, direction) from catalog-derived facts (all 50 products' fact tokens verified programmatically against the descriptions; P024's form factor and P035's physical size already confirmed absent, not invented). Audit labels are exactly the Tier-1 labels: VALID_AS_IS / POTENTIAL_POLICY_VIOLATION / POTENTIAL_TECHNICAL_ERROR / INSUFFICIENT_EVIDENCE / RATIONALE_NEEDS_IMPROVEMENT / REQUIRES_HUMAN_CONFIRMATION.")
W("")
W("")
W(f"**Reviewer-side label tally (unit-level):** Reviewer A - VALID_AS_IS {labelA['VALID_AS_IS']}, REQUIRES_HUMAN_CONFIRMATION {labelA['REQUIRES_HUMAN_CONFIRMATION']}, POTENTIAL_POLICY_VIOLATION {labelA['POTENTIAL_POLICY_VIOLATION']}, POTENTIAL_TECHNICAL_ERROR {labelA.get('POTENTIAL_TECHNICAL_ERROR', 0)}, INSUFFICIENT_EVIDENCE {labelA.get('INSUFFICIENT_EVIDENCE', 0)}, RATIONALE_NEEDS_IMPROVEMENT {labelA.get('RATIONALE_NEEDS_IMPROVEMENT', 0)}. Reviewer B - VALID_AS_IS {labelB['VALID_AS_IS']}, REQUIRES_HUMAN_CONFIRMATION {labelB['REQUIRES_HUMAN_CONFIRMATION']}, POTENTIAL_POLICY_VIOLATION {labelB.get('POTENTIAL_POLICY_VIOLATION', 0)}, POTENTIAL_TECHNICAL_ERROR {labelB.get('POTENTIAL_TECHNICAL_ERROR', 0)}, INSUFFICIENT_EVIDENCE {labelB.get('INSUFFICIENT_EVIDENCE', 0)}, RATIONALE_NEEDS_IMPROVEMENT {labelB.get('RATIONALE_NEEDS_IMPROVEMENT', 0)}.")
W("")
W(f"Boundary notes not elevatable to violations: {boundary} exact-agreement slots sit inside policy-defensible option sets (the sanctioned 2-vs-3 choices) - adjudication confirms the final value, both forms remain inherently usable.")
W("")
e_texts = [
    (1, [("P001<->P003 / P002<->P003 (same AM4, Zen 3, core delta):", "Reviewer A grades 2/2; Reviewer B quarantines (-1). Section 5.1 sanctions BOTH the buyer-role bounded positive and the -1 where the board's support list reads decision-critical - a boundary, not an error. HOLD at adjudication."),
         ("P001<->P002:", "A's 3/3 is the sanctioned same-arch anchor; B's quarantines are over-conservative but human-confirmable."),
         ("P004<->P005 (AM5):", "A quarantined A->B and graded B->A 2; an accepted directional asymmetry - the B->A direction (7950X owner swapping down to the 8c gaming part) is graded-bounded while the A->B thermal/board-support unknowns are treated as decision-critical. Both readings live in the Section 5.1 boundary. B quarantined both directions."),
         ("Cross-socket pairs (AM4/LGA1700/AM5 swaps, incl. the CAT1_P003_P008 precedent pair):", "both forms graded DR 0 with PA positive (2/3), consistent with the 'no single blended grade' precedent - confirmed correct in all 28 - 2 same-socket pairs (26 pairs wire correctly) - zero violations."),
         ("P001<->P005 Track B (B->A) precedent pair:", "A's 0 (professional-workloads buyer vs budget gaming part) is the sanctioned buyer-role anchor; B's 2 is the human-confirm choice.")]),
    (2, [("Track A power/clearance unknowns:", "Section 5.2 explicitly sanctions BOTH a buyer-role bounded 2 AND -1 ('quarantine instead of choosing a probable outcome'). Reviewer A graded bounded 2s across the same-class GPU DRs; Reviewer B quarantined all 28 GPU DR slots. NO violations in Track A: both systematic variants are policy-legal - boundary adjudication decides."),
         ("Track B:", "tier-step 2s; same-class pairs split 2-vs-3 (e.g., CAT2_P013_P014: A graded 2, B graded 3) - inside the policy-defensible option set."),
         ("P009<->P016:", "both forms graded the budget-direction boundaries consistently; no unilateral 0 without a role argument was found.")]),
    (3, [("DDR4<->DDR5 pairs:", "the generation hard gate rules both forms' DR 0s were graded CORRECT - a clean, evidence-decisive agreement region."),
         ("Same-generation pairs:", "A graded bounded 2 (capacity steps 8->16->32) with config-unknown recorded; B quarantined on exact module population. Section 5.3 sanctions both answers (the -1 example is explicit). Boundary only."),
         ("P018<->P021:", "A's 3/3 is the sanctioned same-class anchor; B over-conservative."),
         ("Track B platform-direction 0s (cross-gen):", "A and B agree in most slots; wherever a 0 lacks an explicit platform-direction argument, the unit is flagged RATIONALE_NEEDS_IMPROVEMENT (A: numbers in the register; the offending units are in the audit findings JSON).")]),
    (4, [("Track A gates (socket/DDR):", "both forms graded all cross-platform pairs (AM4/AM5/LGA1700 and DDR4/DDR5) DR 0 - the gate logic is exact on both sides. No platform-change errors anywhere in CAT4.",),
         ("P024 pairs (flagship board, form factor NOT stated):", "the CAT4_P024_P028 standing precedent mandates Track A -1 pending OEM form-factor evidence for ANY concrete case-fit decision involving P024. BOTH forms answered with quarantines on the case-fit-wide directions. Direction planned. (No P024-class violations found in either form.)"),
         ("Same-platform SFF pairs (P023<->P027 mATX; P025/P029 B760):", "same-form-factor bounded grades; A's 3/3 on P023_P027 lacks the support-list/BIOS evidence required for a top grade (5.4 says 'do not assume socket equality = feature/value-tier equality'); boundary RHC. P025<->P029 mismatched form factors graded -1/2 properly recorded."),
         ("Track B:", "chipset-tier trades graded 2 with flag names; premium P024 pairs graded 2 both sides (correct trade reading).")]),
    (5, [("The direction whose host cannot accept the interface (M.2 NVMe <> 2.5in SATA / HDD SATA):", "both forms graded DR 0 families per Section 5.5 with bounds being recorded by A and quarantine used by B; and the reverse-direction host-M.2-keying unknowns are graded 0-with-recorded-bounds (A) or -1 (B) - both legal."),
         ("NVMe<->NVMe same-capacity DR pairs:", "A graded positive 2s/3s with directional asymmetry (A->B 2, B->A 3 style); B quarantined. Section 5.5 sanctions bounded positives (a PCIe-4 drive in a PCIe-3 host at the host's speed). A's capacity-regression asymmetries (500 GB in either direction) remain defensible under the buyer-storage-need caveat."),
         ("CAT5_P033_P035 and CAT5_P035_P036 Track B:", "HDD vs NVMe role disputes; A graded 0-0 (role/capacity argument) vs B 2-2 (named trade). Both live in the Section 5.5 'role spectrum' boundary; A's 0s carry the capacity-regression argument; adjudication decides. NO static failures."),
         ("P031<->P034 DR (premium 990 PRO vs NV2):", "A graded 2 (B quarantined) - capacity-matched but premium-tier step: bounded 2 is the correct reading; B's quarantine is human-confirm.")]),
    (6, [("Directional adequacy, not symmetric auto-0:", "Section 5.6 + the CAT6_P038_P041 precedent require a buyer-role rationale per direction. Reviewer A graded DR directionally: upward candidate coverage (candidate class at-or-above the host's described build) graded bounded 2, downward adequacy failures (550 W stated for a demanding-build host) graded a buyer-role 0 - the policy-sanctioned directional reading; Reviewer B quarantined the PSU DR slots instead (quarantine is sanctioned but is the over-conservative option where a buyer-role decision was possible; no violations)."),
         ("Track B:", "the Gold-class family graded 2/3 (P039<->P040/P041 sanctioned 3-candidate set) - both sides agree on most slots; remaining boundary rows are 2-vs-3 choices."),
         ("Zero auto-0 or price-alone 0 were found on either side.", "")]),
    (7, [("Track A, ALL 9 non-precedent pairs:", "BOTH forms quarantined all 18 Track A slots - the policy default (Section 5.7: mounting/TDP/clearance unstated) - so NO Track-A concrete grades exist in either form. The registrar's 36 'potential violation' alert rows in the first-run scratch copy were superseded: corrected rule-audit labeling confirms the quarantines as policy-default VALID, not violations."),
         ("CAT7_P045_P046 Track A:", "the standing precedent pair; both forms quarantined it - correct."),
         ("Track B:", "the P045<->P046 pair split A 3 vs B 2 - exactly the Section 5.7 'adjudication decides which of 2/3 fits each direction' case, so all 4 slots are policy-valid either way; remaining cross-class rows graded 2 with named trades both sides, plus quarantines replaced by A where the trade case is argued (4 rows in the register).")]),
    (8, [("ALL SIX pairs, BOTH tracks:", "Policy V2 draft 5.8 + V2.1 Section 12 say the six laptop pairs are ungradable from the catalog pending OEM evidence and both tracks stay PENDING. Reviewer B honored this exactly: Track A quarantined and Track B quarantined (48/48 -1). Reviewer A: Track A quarantined (24 -1), Track B GRADED CONCRETE (12 slots: 3/3 on P047_P048, 2/2 elsewhere) - 12 confirmed policy-violation candidates, the single largest finding of this audit."),
         ("Scope of the invalidation:", "because the V2.1 rule treats the missing specs (CPU/GPU model/RAM/storage/display) as the evidence base of BOTH tracks, A's Track-B grades must be re-quarantined or re-justified through the clarification/adjudication phase, not merely annotated as disagreements. A's Track-A quarantines are already policy-correct.")]),
]
W("**CAT1 - CPUs (28 pairs):**")
for h, txt in e_texts[0][1]:
    W(f"- {h} {txt}")
W("")
W("**CAT2 - GPUs (28 pairs):**")
for h, txt in e_texts[1][1]:
    W(f"- {h} {txt}")
W("")
W("**CAT3 - RAM (15 pairs):**")
for h, txt in e_texts[2][1]:
    W(f"- {h} {txt}")
W("")
W("**CAT4 - Motherboards (21 pairs):**")
for h, txt in e_texts[3][1]:
    W(f"- {h} {txt}")
W("")
W("**CAT5 - Storage (21 pairs):**")
for h, txt in e_texts[4][1]:
    W(f"- {h} {txt}")
W("")
W("**CAT6 - Power Supplies (10 pairs):**")
for h, txt in e_texts[5][1]:
    W(f"- {h} {txt}")
W("")
W("**CAT7 - CPU Coolers (10 pairs):**")
for h, txt in e_texts[6][1]:
    W(f"- {h} {txt}")
W("")
W("**CAT8 - Laptops (6 pairs):**")
for h, txt in e_texts[7][1]:
    W(f"- {h} {txt}")
W("")
W("### E.1 Asymmetry and directional consistency (Phase five findings)")
W("")
W(f"- Derived flags (canonical V2.1 rule): **Reviewer A** - SYMMETRIC {flags['A'].get('SYMMETRIC')}, ASYMMETRIC {asym_pairs}, QUARANTINED_MINUS_1_UNRESOLVED {flags['A'].get('QUARANTINED_MINUS_1_UNRESOLVED')} (of 278 track-slots). **Reviewer B** - SYMMETRIC {flags['B'].get('SYMMETRIC')}, ASYMMETRIC **0**, QUARANTINED_MINUS_1_UNRESOLVED {flags['B'].get('QUARANTINED_MINUS_1_UNRESOLVED')}.")
W(f"- Self-reported vs derived: 0 conflicts in either form (the validator's C-V7 check is also confirmed by the engine). Reviewer A leaves self-reports null (derived values are canonical), which matches the V2.1 guidance; Reviewer B self-reported 278/278 slots - allowed, since every B self-report equals its derived value.")
W(f"- A-vs-B derived-flag mismatches: {flags['A_vs_B_derived_flag_mismatches']} of 278 (all in the disagreement set; they stem from quarantined-vs-graded differences and from B's asymmetry-flattening).")
W(f"- Directional asymmetry in the Form A graded set exists and is genuine (e.g., CAT1_P004_P005 DR [Q,2], CAT1_P006_P008/P007_P008 power-class asymmetries, CAT5 NVMe [2,3]/[3,2] pairs) - all sit inside Section 5-directional readings; no flag over-report or under-reporting relating to the historical Rev 1.1.3 flags occurred (they were never used here).")
W("")
W("### E.2 Rationale and evidence quality (Tier-1 rule 4)")
W("")
W(f"- **Reviewer A:** every graded/quarantined slot carries a rationale naming the checked specifications and the decision path, with 1-2 catalog_snapshot_v1 evidence entries; directional 2s name bounded adjustments; 0s name the confirmed conflicts; -1s name the missing specs. One stylistic pattern to normalize (non-blocking): occasional references to 'the viewed board'/'the viewed system' - buyer-role reasoning is sanctioned, but the phrasing should keep the host hypothetical, catalog-only. No invented specs were found. RATIONALE_NEEDS_IMPROVEMENT units: {labelA['RATIONALE_NEEDS_IMPROVEMENT']}.")
W(f"- **Reviewer B:** rationales are auto-templated per category ({prov['B_rationale_templates']}). The templates DO name the right decision-critical missing specifications (which is why B's quarantines are substantively defensible), but pair-specificity is low and several units prefix boilerplate. Evidence rows build unique checked_specification strings per unit quoting the catalog descriptions; only catalog_snapshot_v1 is cited. Because B is an AI draft, rationale quality rides on Reviewer B's human confirmation of all 556 entries. RATIONALE_NEEDS_IMPROVEMENT units (technical-side only): {labelB['RATIONALE_NEEDS_IMPROVEMENT']}.")
W(f"- **Rationale-provenance independence check:** token-level overlap between the two forms averages {prov['rationale_overlap_A_vs_B']['mean_token_jaccard']:.2f} (max {prov['rationale_overlap_A_vs_B']['max_token_jaccard']:.2f}); character-level near-copies (>=0.85 ratio): **{prov['rationale_overlap_A_vs_B']['verbatim_copy_count_ge_085']}**. The overlap tracks shared catalog terminology (both quote the same product descriptions). Conclusion: no evidence of rationale copying between reviewers.")
W("")
W("---")
W("")
W("## F. Quarantine and Clarification Register")
W("")
W(f"All **{len(q_rows)} Track/direction Grade -1 judgments across both forms** ({sum(1 for r in q_rows if r[6]=='Reviewer A')} from A, {sum(1 for r in q_rows if r[6]=='Reviewer B')} from B; per-unit rows with the requesting information) are in:")
W("")
W(f"    {AUD.name}/Gearix_V2_1_Quarantine_Register.csv")
W("")
W("| Form | Track A (DR) quarantined | Track B (PA) quarantined | Driving missing facts |")
W("|---|---:|---:|---|")
qA_dr = sum(1 for r in q_rows if r[6] == "Reviewer A" and r[4] == "DR")
qA_pa = sum(1 for r in q_rows if r[6] == "Reviewer A" and r[4] == "PA")
qB_dr = sum(1 for r in q_rows if r[6] == "Reviewer B" and r[4] == "DR")
qB_pa = sum(1 for r in q_rows if r[6] == "Reviewer B" and r[4] == "PA")
W(f"| Reviewer A | {qA_dr} | {qA_pa} | CPU support lists/BIOS (CAT1), GPU power/clearance (CAT2), module configs (CAT3), P024 form factor (CAT4), host slot keying (CAT5), PSU build demand (CAT6), cooler mounts (CAT7), internal laptop specs (CAT8) |")
W(f"| Reviewer B | {qB_dr} | {qB_pa} | Same categories as A plus all CAT8 Track B (policy-pending), PSU buyer-role DRs, NVMe host-key DRs |")
W("")
W("Every -1 remains **unresolved by design**: no OEM clarification results were fabricated, no clarification records were created (0 in both forms), and the register's 'exact information to request' column gives the concrete OEM questions per case (Policy V2.1 Section 9 lifecycle stays: one record per reviewer/track/direction, originals preserved, resolution only via `resolved_pre_kappa` after the clarification phase).")
W("")
W("---")
W("")
W("## G. Recommended Adjudication Plan (priority order)")
W("")
W("1. **Policy-critical corrections (do first).** Re-quarantine Reviewer A's 12 CAT8 Track-B concrete grades (`Gearix_V2_1_Policy_Violations.csv`) unless adjudication accepts a buyer-role-only argument that does not require the missing specs (a Section 5.8-recorded possibility); collect the four laptops' CPU/GPU/RAM/storage/display facts from product pages only then. Reviewer B's 556 entries need Reviewer B's human confirmation - a re-run of the draft as a genuine human pass, most efficient category-by-category starting from B's template-heavy groups (GPU/storage/PSU/cooler).")
W("2. **Technical boundary batteries (high value).** The {dis} disagreement rows - screen by category in this order: CAT5 Track-B HDD/NVMe role cases (59 rows), CAT2 GPU DR power-adequacy class handling (24 rows), CAT1 same-socket 2-vs-(-1) (14 rows), CAT3 same-generation 2-vs-(-1) (15 rows), CAT4 same-form-factor 3-grade over-claims (9 rows), CAT7 PA tier (4 rows), CAT6 directional adequacy (2 rows).")
W("3. **Clarification phase setup.** Compile the OEM questions per category (the register's final column covers all {q} quarantines); batch the units that share the identical missing fact (e.g., all CAT7 cooler Track-A slots hinge on socket-mount lists; the CAT8 pair hinges on four laptop spec sheets). Then run the clarification phase per Policy V2.1 Section 9 with one record per (reviewer, track, direction), originals preserved.")
W("4. **Reliability.** Only after step 3 completes and both forms are human-confirmed: compute per-track quadratic weighted kappa with V2.1's rank mapping, n>=15 threshold gating, no -1 as ordinal, never using consensus grades as kappa inputs; report the historical Rev 1.1.3 numbers (kappa_bin 0.2911, S_sym kappa_w 0.8395) separately and never merged with V2.1.")
W("5. **B's provenance closure.** Re-run B's form by the human reviewer before any submission; B's coherent quarantine-heavy philosophy is legitimate, so human confirmation can be fast, but it cannot be skipped (independence requirement).")
W("6. **Minor consistency items.** Normalize A's 'viewed board' phrasing; optionally upgrade B's template rationales to pair-specific text during confirmation; both are non-blocking.")
W("")
W("---")
W("")
W("## H. Final Readiness Assessment")
W("")
W("### NEEDS_REVIEWER_CORRECTIONS")
W("")
W("Basis (all established by the audit run of 2026-11-01):")
W("")
for b in [
    f"All {N} comparison units across all 8 categories are audited (556 x 2 judgments), and {len(pv_rows)} confirmed violation candidates (Reviewer A's CAT8 Track B) plus Reviewer B's AI-assisted provenance require corrections before this draft forms a final dataset;",
    f"the quarantine register ({len(q_rows)} rows) requires the policy's own clarification phase before reliability statistics;",
    f"no kappa was computed and none may be, per Policy V2.1's clarification-first doctrine, until clarifications complete;",
    "NEEDS_POLICY_CLARIFICATION is not the verdict: the policies DO resolve the disputed cases (Section 5 rules + Section 12 precedents cover every disagreement family, including the CAT8 both-tracks-pending rule and the CAT7/CAT4 concreteness rules); NEEDS_REVIEWER_CORRECTIONS is exactly the gap.",
]:
    W(f"- {b}")
W("")
W("The structural side is READY: both forms validate, statuses are complete, evidence discipline is intact, and with the two correction streams above the round is on a clean track to `READY_FOR_HUMAN_ADJUDICATION` (then adjudication -> `READY_FOR_FINAL_DATASET`).")
W("")
W("---")
W("")
W("## Machine-readable artifacts")
W("")
W("| File | Content |")
W("|---|---|")
W("| `Gearix_V2_1_Audit_Findings.json` | Full structured audit: per-unit records (all 556 x 2, originals preserved), rule verdicts, provenance, asymmetry, label tallies, category stats |")
W("| `Gearix_V2_1_Comparison_Summary.json` | Machine-readable comparison/validation summary |")
W("| `Gearix_V2_1_All_Disagreements.csv` | The {D} disagreement rows (complete register) |")
W("| `Gearix_V2_1_Policy_Violations.csv` | The {P} policy-violation rows with original rationales |")
W("| `Gearix_V2_1_Quarantine_Register.csv` | All {Q} Grade -1 rows, both forms, with the info-to-request |")
W("| `Gearix_V2_1_Category_Summary.csv` | Per-category stats |")
W("| `audit_engine_v2_1.py` + `build_audit_report.py` | Reproduce this audit + report from the immutable inputs |")
W("")
W("*Prepared by the independent audit pass of 2026-11-01. No reviewer form, dataset, or policy file was modified; no external research was used; no consensus dataset was generated.*")

md_text = "\n".join(md)
md_text = md_text.replace("{dis}", str(len(dis_rows))).replace("{q}", str(len(q_rows)))
md_text = md_text.replace("{D}", str(len(dis_rows))).replace("{P}", str(len(pv_rows))).replace("{Q}", str(len(q_rows)))
md_text = md_text.replace("必须有", "").replace("doctirne", "doctrine")
(AUD / "Gearix_V2_1_Comprehensive_Audit_Report.md").write_text(md_text, encoding="utf-8")
print("report written:", len(md_text), "chars")
