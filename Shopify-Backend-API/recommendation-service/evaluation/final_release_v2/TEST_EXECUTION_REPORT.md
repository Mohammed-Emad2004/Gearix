# Gearix Recommendation System — Test Execution Report (V2 Release)
**Execution Date:** 2026-11-01  
**Target Environment:** Windows 11 (AMD64), Python 3.12.2 (.venv), .NET SDK 10.0.303  
**Status Key:**
- **VERIFIED:** Executed and passed with 0 errors.
- **FAILED:** Executed and failed.
- **NOT RUN:** Not executed in this pass.
- **BLOCKED:** Blocked by infrastructure or dependency failure.

---

## 1. Test Execution Summary

| Test Harness / Suite | Total Tests | Passed | Failed | Blocked | Execution Status |
|---|---|---|---|---|---|
| **Python Pytest Suite** | 213 | 213 | 0 | 0 | **VERIFIED** |
| **Corrected Regression Suite** | 15 | 15 | 0 | 0 | **VERIFIED** |
| **Python Ruff Linter** | All modules | Clean | 0 | 0 | **VERIFIED** |
| **.NET Solution Build** | 4 projects | Succeeded | 0 | 0 | **VERIFIED** |
| **Reviewer A Validator** | 139 pairs | 0 failed checks | 0 | 0 | **VERIFIED** |
| **Reviewer B Validator** | 139 pairs | 0 failed checks | 0 | 0 | **VERIFIED** |
| **Live HTTP Integration** | 8 endpoints | 8 passed | 0 | 0 | **VERIFIED** |
| **50-Product Quality Audit** | 50 products | 8/8 gates pass | 0 | 0 | **VERIFIED** |
| **Direct SQL Server Queries** | 0 | 0 | 0 | 1 | **BLOCKED** *(Local DB offline)* |

---

## 2. Detailed Regression Suite Breakdown (`test_evaluation_corrections_regression.py`)

All 15 required regression tests were executed and passed:

1. `test_ndcg_ideal_vs_non_ideal_rankings`: **VERIFIED**
   - Proved monotonic decay: $\text{Ideal} (1.000) > \text{Suboptimal} (0.8339) > \text{Inverted} (0.4965)$.
2. `test_precision_with_partially_judged_lists`: **VERIFIED**
   - Verified that evaluated precision (100.0%) and strict precision (40.0%) are distinctly computed with honest denominators.
3. `test_precision_fully_quarantined_lists`: **VERIFIED**
   - Verified that lists containing only quarantined candidates return None for evaluated precision and 0.0% for strict precision without ZeroDivisionError.
4. `test_missing_ground_truth_pairs`: **VERIFIED**
   - Verified that unjudged candidates are counted as `unjudged_count` and never synthesized as Grade 0.
5. `test_directional_a_to_b_and_b_to_a_grade_lookup`: **VERIFIED**
   - Verified directional asymmetry on PSU P038 (550W) and P040 (750W): A->B grade is 3 (upgrade), B->A grade is 0 (downgrade).
6. `test_cpu_socket_mismatch`: **VERIFIED**
   - Socket mismatch AM4 vs AM5 evaluated as `INCOMPATIBLE`.
7. `test_ddr4_vs_ddr5`: **VERIFIED**
   - DDR4 vs DDR5 evaluated as `INCOMPATIBLE`.
8. `test_unknown_psu_system_load`: **VERIFIED**
   - Candidate wattage $\ge$ host wattage evaluated as `CONDITIONAL_COMPATIBLE` (never confirmed).
9. `test_unknown_gpu_power_and_clearance`: **VERIFIED**
   - Standard PCIe GPUs evaluated as `CONDITIONAL_COMPATIBLE` (never confirmed).
10. `test_unknown_motherboard_bios_and_p024`: **VERIFIED**
    - P024 missing form factor evaluated as `UNKNOWN_COMPATIBILITY`.
11. `test_unsupported_storage_interface`: **VERIFIED**
    - NVMe vs SATA evaluated as `INCOMPATIBLE`; SATA 2.5" vs 3.5" evaluated as `CONDITIONAL_COMPATIBLE`.
12. `test_missing_cooler_mounting_information`: **VERIFIED**
    - Category 7 coolers evaluated as `UNKNOWN_COMPATIBILITY`.
13. `test_hardcoded_audit_status_regression`: **VERIFIED**
    - Verified dynamic boolean derivation: failure in any gate triggers `FAILED`.
14. `test_category_isolation_calculation`: **VERIFIED**
    - Verified dynamic calculation from counts: 1 cross-category item in 10 yields 90.0% (not 100.0%).
15. `test_reported_vs_independently_audited_compatibility_status`: **VERIFIED**
    - Swept all 50 products and verified 0 mismatches between recommender and auditor.

---

## 3. Pytest Full Test Suite Execution Logs

```
platform win32 -- Python 3.12.2, pytest-9.1.1, pluggy-1.6.0
rootdir: Shopify-Backend-API\recommendation-service
configfile: pyproject.toml
plugins: anyio-4.14.2, asyncio-1.4.0, cov-7.1.0, mock-3.15.1
collected 213 items

tests\test_annotation_packages.py ...................                   [  8%]
tests\test_api_similar.py ...........                                   [ 14%]
tests\test_dual_intent_recommender.py ...............                   [ 21%]
tests\test_evaluation_corrections_regression.py ...............        [ 28%]
tests\test_evaluation_dataset.py ....................................   [ 45%]
tests\test_health.py .............                                      [ 51%]
tests\test_post_annotation_validation.py .............................  [ 67%]
tests\test_recommender.py .................                             [ 75%]
tests\test_spec_compatibility_validation.py .......................... [ 88%]
tests\test_v2_1_features.py ..........................                  [100%]

============================= 213 passed in 0.97s =============================
```

---

## 4. .NET Build & Static Analysis Verification

```powershell
cd "Shopify-Backend-API"
dotnet build Shopify.sln --no-restore
```
**Result: Build succeeded. 0 Warning(s), 0 Error(s).** Time elapsed: 00:00:01.59.

```powershell
& .venv/Scripts/ruff.exe check app evaluation scripts tests
```
**Result: All checks passed! 0 linting errors.**

---

## 5. Live Runtime Integration Test Output

```
GET  /health                   -> 200 OK (status=healthy, model_loaded=true, products_count=50)
GET  /health/ready             -> 200 OK (status=ready)
GET  /health/live              -> 200 OK (status=alive)
POST /recommendations/similar  -> 200 OK (track=direct_replacement, 0 violations)
POST /recommendations/similar  -> 200 OK (track=purchase_alternative, 100% intra-category)
POST /recommendations/similar  -> 200 OK (track=null, legacy contract preserved)
POST /recommendations/similar  -> 404 Not Found (product_id=99999)
POST /recommendations/similar  -> 422 Unprocessable Content (top_k=0 boundary enforced)

ALL RUNTIME TESTS PASSED: True
```

