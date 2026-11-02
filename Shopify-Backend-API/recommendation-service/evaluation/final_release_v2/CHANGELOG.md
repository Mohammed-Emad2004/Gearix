# Gearix Recommendation System — Release V2 Changelog
**Release Version:** 2.1.1  
**Date:** 2026-11-01  
**Author:** Lead AI Engineer & Recommendation Systems Architect  

---

## 1. Summary of Changes

This release addresses critical methodological defects in offline evaluation metrics, hardens hardware compatibility rules across all 8 catalog categories, and implements dynamic, verifiable quality auditing.

---

## 2. Modified Files and Detailed Rationale

### 2.1 `evaluation/evaluation_framework.py`
- **Fix NDCG@K Self-Comparison Bug:**
  - *Previous:* Passed `actual_grades` as `ideal_grades`, producing trivial $\approx 1.0$ scores.
  - *Correction:* Rebuilt the ideal ranking by evaluating the complete eligible, adjudicated candidate pool for each source product and recommendation track. Proved monotonic sensitivity to suboptimal rankings.
- **Statistically Honest Precision Metrics:**
  - *Previous:* Calculated precision only over judged candidates, artificially inflating precision when items were unjudged or quarantined.
  - *Correction:* Preserved total recommendation count ($K$) and reported both Evaluated Precision (denominator: judged) and Strict Lower-Bound Precision (denominator: recommended) alongside Judged Coverage Ratio.
- **Hardware Compatibility Alignment:**
  - Reclassified desktop GPUs and matching-wattage PSUs as `CONDITIONAL_COMPATIBLE` with mandatory warnings regarding unstated host system load, 12V rail delivery, and physical chassis clearances.
- **Quarantine Preservation:**
  - Strictly excluded `DEFERRED_QUARANTINE` and Grade -1 records from ranking evaluation without synthesizing Grade 0.

### 2.2 `app/services/content_recommender.py`
- **Hardware Compatibility Enforcement:**
  - Reclassified GPU replacements as `CONDITIONAL_COMPATIBLE` with explicit power connector and case clearance warnings (preventing over-claiming confirmed compatibility based on PCIe slot alone).
  - Reclassified PSU replacements with matching wattage as `CONDITIONAL_COMPATIBLE` with warnings that host power load and modular cables require customer verification.
  - Added missing capacity delta warning for M.2 NVMe storage replacements where candidate capacity differs from source capacity.
  - Verified that hard compatibility gates (socket, DDR, protocol, wattage adequacy) execute prior to candidate ranking in Track A.

### 2.3 `app/api/routes.py`
- **Standardized Health Probes:**
  - Added explicit `GET /health/ready` (returns 200 OK when model is loaded with product count; returns 503 Service Unavailable when unloaded).
  - Added explicit `GET /health/live` (returns 200 OK process liveness probe).

### 2.4 `scripts/run_final_quality_audit.py`
- **Dynamic Audit Status Derivation:**
  - Removed hardcoded `audit_status = "COMPLIANT"`.
  - Derived audit status dynamically from the conjunction of 8 quality gates; any failure automatically sets status to `"FAILED"`.
- **Dynamic Category Isolation Calculation:**
  - Removed hardcoded `100.0%` in CSV generation; computed category isolation directly from intra-category and cross-category item counts.
- **Warning Completeness Gate:**
  - Added mandatory check that all non-confirmed items provide non-empty warning strings.
- **Reported vs Audited Status Validation:**
  - Added gate verifying that `item.compatibility_status` produced by the recommender matches the independently audited outcome from `evaluate_hardware_compatibility`.

### 2.5 `tests/test_evaluation_corrections_regression.py` (New File)
- Added 15 comprehensive regression tests:
  1. NDCG monotonicity (ideal > suboptimal > inverted).
  2. Precision with partially judged lists.
  3. Fully quarantined lists (zero-division safe).
  4. Missing ground-truth pairs (unjudged tracked without synthesizing Grade 0).
  5. Directional A->B and B->A grade lookup.
  6. CPU socket mismatch (INCOMPATIBLE).
  7. DDR4 vs DDR5 mismatch (INCOMPATIBLE).
  8. Unknown PSU system load (CONDITIONAL_COMPATIBLE).
  9. Unknown GPU power/clearance (CONDITIONAL_COMPATIBLE).
  10. Unknown motherboard BIOS support / P024 form factor (UNKNOWN_COMPATIBILITY).
  11. Unsupported storage interface (NVMe vs SATA INCOMPATIBLE).
  12. Missing cooler mounting information (UNKNOWN_COMPATIBILITY).
  13. Hardcoded audit status regression (dynamic COMPLIANT vs FAILED).
  14. Category isolation calculation (derived from actual counts).
  15. Reported vs independently audited compatibility status (zero mismatch).

### 2.6 `tests/test_spec_compatibility_validation.py`
- Updated `test_psu_exact_wattage_conditional` to verify `CONDITIONAL_COMPATIBLE` (with host load warning) instead of `CONFIRMED_COMPATIBLE`, aligning with hardware doctrine.

### 2.7 Documentation Files
- **`README.md`**: Updated with corrected architecture, dual tracks, and probe routes.
- **`ARCHITECTURE.md`**: Updated data isolation layers and typed HTTP client integration.
- **`RECOMMENDATION_ALGORITHM.md`**: Detailed hardware feature extraction across all 8 categories, 4 discrete states, and composite ranking equations.
- **`ADJUDICATION_WORKFLOW.md`**: Documented immutable reviewer layers, 46 deferred quarantine pairs, and directional lookup semantics.

