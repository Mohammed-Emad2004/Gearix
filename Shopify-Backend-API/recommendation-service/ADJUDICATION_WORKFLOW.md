# Gearix Similar Products — Policy V2.1 Adjudication Workflow

## 1. Overview & Data Isolation Architecture

The adjudication workflow for the Gearix Similar Products dataset (139 pairs, 278 directed relationships) strictly separates ground truth layers into immutable and proposal artifacts:

```
[Immutable Reviewer Layers]
├── Reviewer A Working Annotations (evaluation/annotation/.../reviewer_A/ANNOTATION_FORM_V2_1_REVIEWER_A_WORKING.json)
└── Reviewer B AI-Assisted Draft  (evaluation/annotation/.../reviewer_B/ANNOTATION_FORM_V2_1_REVIEWER_B_AI_ASSISTED_DRAFT.json)
       │
       ▼
[AI Adjudication Proposal Layer]
├── AI Adjudication Proposals    (evaluation/policy_v2_1/adjudication/AI_ADJUDICATION_PROPOSALS.json)
├── Disagreements Register        (evaluation/policy_v2_1/adjudication/ADJUDICATION_DISAGREEMENTS.csv)
├── Deferred Quarantine Log       (evaluation/policy_v2_1/adjudication/DEFERRED_QUARANTINE.csv)
└── OEM Clarification Requests   (evaluation/policy_v2_1/adjudication/OEM_CLARIFICATION_REQUESTS.csv)
       │
       ▼
[Human Adjudication Panel Layer]
└── Final Approved Ground Truth   (Pending Human Adjudication Panel Sign-off)
```

### 1.1 Strict Invariants
1. **Immutable Reviewer Files:** The original Reviewer A and Reviewer B JSON files are never modified, overwritten, or stripped.
2. **No OEM Fabrication:** Missing OEM hardware data is never fabricated. Unresolved Grade -1 judgments are quarantined under `DEFERRED_QUARANTINE.csv` and excluded from precision and NDCG benchmark calculations.
3. **Draft 2020-12 Schema Compliance:** `AI_ADJUDICATION_PROPOSALS.json` validates with 0 errors against `adjudication_proposal_schema.json`.

---

## 2. Adjudication Status & Summary Statistics

- **Total Canonical Pairs:** 139 pairs across 8 hardware categories.
- **Total Directed Units:** 278 directed units per track (556 total directional judgments).
- **Adjudicated Proposals:** 93 pairs (66.91%) where consensus or decisive hardware evidence resolved differences.
- **Deferred Quarantine:** 46 pairs (33.09%) deferred to Phase 2 OEM clarification (e.g. CPU coolers with unstated socket brackets, motherboard P024 unstated form factor, unstated laptop display refresh/GPU wattage).

---

## 3. Directional Lookup Methodology

Because product replacement can be asymmetric (e.g. 850W PSU can replace a 650W PSU, but a 650W PSU cannot replace an 850W PSU):
- When evaluating a recommendation for source product $A$ recommending candidate $B$:
  The evaluation framework strictly inspects `adjudicated_a_to_b`.
- When evaluating a recommendation for source product $B$ recommending candidate $A$:
  The evaluation framework strictly inspects `adjudicated_b_to_a`.
- Pairs with status `DEFERRED_QUARANTINE` or null/quarantined grades are excluded from both the numerator and denominator of precision and NDCG metrics.
