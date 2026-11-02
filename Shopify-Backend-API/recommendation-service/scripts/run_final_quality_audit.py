"""Gearix Recommendation System — 50-Product Recommendation Quality & Compatibility Audit.

Evaluates all 50 catalog products across all 8 hardware categories for:
- Track A (Direct Replacement, top-5)
- Track B (Purchase Alternative, top-5)

Verifies:
1. Self-recommendation rate (must be 0.0%).
2. Category isolation (must be 100.0% intra-category, computed from counts).
3. Hard compatibility gate violation rate (must be 0.0%).
4. Missing spec uncertainty handling (UNKNOWN_COMPATIBILITY vs CONFIRMED).
5. Directional logic (e.g. PSU wattage: candidate >= host).
6. Recommendation explanation completeness (must be 100.0%).
7. Deterministic tie-breaking (score descending, id ascending).
8. Warning completeness (mandatory warnings on non-confirmed items).
9. Reported compatibility status matches independently audited status.
10. Audit status is dynamically derived from quality gates, never hardcoded.

Outputs:
- evaluation/final_release_v2/FINAL_RECOMMENDATION_QUALITY_REPORT.json
- evaluation/final_release_v2/FINAL_CATEGORY_COMPATIBILITY_REPORT.csv
- evaluation/final_release/ (mirrored)
"""

from __future__ import annotations

import csv
import json
import sys
from pathlib import Path
from typing import Any

BASE_DIR = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(BASE_DIR))

from app.models.schemas import ProductRecord  # noqa: E402
from app.services.content_recommender import ContentRecommender  # noqa: E402
from app.services.feature_builder import extract_hardware_specs  # noqa: E402
from evaluation.evaluation_framework import evaluate_hardware_compatibility  # noqa: E402

CATALOG_PATH = BASE_DIR / "evaluation/datasets/catalog_snapshot_v1.json"
OUTPUT_DIR_V2 = BASE_DIR / "evaluation/final_release_v2"
OUTPUT_DIR_V1 = BASE_DIR / "evaluation/final_release"

CATEGORY_NAMES = {
    1: "Processors (CPUs)",
    2: "Graphics Cards (GPUs)",
    3: "Memory (RAM)",
    4: "Motherboards",
    5: "Storage (SSD/HDD)",
    6: "Power Supplies (PSUs)",
    7: "CPU Coolers",
    8: "Laptops",
}


def audit_recommendations() -> tuple[dict[str, Any], list[dict[str, Any]]]:
    with open(CATALOG_PATH, encoding="utf-8") as f:
        catalog = json.load(f)["products"]

    products = [
        ProductRecord(
            id=p["id"],
            name=p["name"],
            price=p["price"],
            description=p["description"] or "",
            stock_quantity=p["stockQuantity"],
            category_id=p["categoryId"],
        )
        for p in catalog
    ]

    recommender = ContentRecommender()
    recommender.fit(products)
    specs = {p.id: extract_hardware_specs(p) for p in products}

    # Global counters
    total_dr_items = 0
    total_pa_items = 0
    self_recommendations = 0
    cross_category_dr = 0
    cross_category_pa = 0
    dr_hard_violations = 0
    dr_confirmed = 0
    dr_conditional = 0
    dr_unknown = 0
    explanations_missing = 0
    sorting_violations = 0
    warnings_missing = 0
    status_mismatches = 0

    category_stats: dict[int, dict[str, Any]] = {}
    for cat_id in range(1, 9):
        category_stats[cat_id] = {
            "category_id": cat_id,
            "category_name": CATEGORY_NAMES.get(cat_id, f"Category {cat_id}"),
            "products_count": sum(1 for p in products if p.category_id == cat_id),
            "dr_items_recommended": 0,
            "pa_items_recommended": 0,
            "cross_category_dr_count": 0,
            "cross_category_pa_count": 0,
            "dr_confirmed_count": 0,
            "dr_conditional_count": 0,
            "dr_unknown_count": 0,
            "dr_incompatible_count": 0,
            "explanations_missing": 0,
            "warnings_missing": 0,
            "status_mismatches": 0,
        }

    detailed_audit = []

    for p in products:
        p_spec = specs[p.id]
        cat_id = p.category_id

        # 1. Direct Replacement (Track A)
        res_dr = recommender.recommend(product_id=p.id, top_k=5, track="direct_replacement")
        dr_items_out = []
        prev_score = float("inf")
        prev_id = -1

        for item in res_dr.items:
            total_dr_items += 1
            category_stats[cat_id]["dr_items_recommended"] += 1

            # Check self-recommendation
            if item.product_id == p.id:
                self_recommendations += 1

            # Check category isolation
            cand_spec = specs[item.product_id]
            if cand_spec["category_id"] != cat_id:
                cross_category_dr += 1
                category_stats[cat_id]["cross_category_dr_count"] += 1

            # Check explanation
            if not item.reason or not item.reason.strip():
                explanations_missing += 1
                category_stats[cat_id]["explanations_missing"] += 1

            # Check deterministic sorting: score descending, id ascending
            if (item.similarity_score > prev_score) or (item.similarity_score == prev_score and item.product_id <= prev_id):
                sorting_violations += 1
            prev_score = item.similarity_score
            prev_id = item.product_id

            # Evaluate hardware compatibility
            outcome, _warnings = evaluate_hardware_compatibility(p_spec, cand_spec)
            if outcome == "INCOMPATIBLE":
                dr_hard_violations += 1
                category_stats[cat_id]["dr_incompatible_count"] += 1
            elif outcome == "CONFIRMED_COMPATIBLE":
                dr_confirmed += 1
                category_stats[cat_id]["dr_confirmed_count"] += 1
            elif outcome == "CONDITIONAL_COMPATIBLE":
                dr_conditional += 1
                category_stats[cat_id]["dr_conditional_count"] += 1
            elif outcome == "UNKNOWN_COMPATIBILITY":
                dr_unknown += 1
                category_stats[cat_id]["dr_unknown_count"] += 1

            # Verify reported status against independently audited status
            if item.compatibility_status != outcome:
                status_mismatches += 1
                category_stats[cat_id]["status_mismatches"] += 1

            # Verify warnings presence on non-confirmed
            if outcome in ("UNKNOWN_COMPATIBILITY", "CONDITIONAL_COMPATIBLE"):
                if not item.warnings or not any(w.strip() for w in item.warnings):
                    warnings_missing += 1
                    category_stats[cat_id]["warnings_missing"] += 1
                    warnings_present = False
                else:
                    warnings_present = True
            else:
                warnings_present = True

            dr_items_out.append({
                "candidate_id": item.product_id,
                "candidate_name": item.name,
                "similarity_score": item.similarity_score,
                "reported_status": item.compatibility_status,
                "audited_outcome": outcome,
                "status_match": item.compatibility_status == outcome,
                "has_explanation": bool(item.reason and item.reason.strip()),
                "warnings_present": warnings_present,
                "reported_warnings": item.warnings or [],
            })

        # 2. Purchase Alternative (Track B)
        res_pa = recommender.recommend(product_id=p.id, top_k=5, track="purchase_alternative")
        pa_items_out = []
        for item in res_pa.items:
            total_pa_items += 1
            category_stats[cat_id]["pa_items_recommended"] += 1

            if item.product_id == p.id:
                self_recommendations += 1

            cand_spec = specs[item.product_id]
            if cand_spec["category_id"] != cat_id:
                cross_category_pa += 1
                category_stats[cat_id]["cross_category_pa_count"] += 1

            if not item.reason or not item.reason.strip():
                explanations_missing += 1
                category_stats[cat_id]["explanations_missing"] += 1

            pa_items_out.append({
                "candidate_id": item.product_id,
                "candidate_name": item.name,
                "similarity_score": item.similarity_score,
                "reported_status": item.compatibility_status,
                "has_explanation": bool(item.reason and item.reason.strip()),
            })

        detailed_audit.append({
            "product_id": p.id,
            "product_name": p.name,
            "category_id": p.category_id,
            "category_name": CATEGORY_NAMES.get(p.category_id),
            "direct_replacement_recommendations": dr_items_out,
            "purchase_alternative_recommendations": pa_items_out,
        })

    # Summary calculations
    total_evaluated_items = total_dr_items + total_pa_items
    explanation_pct = round((total_evaluated_items - explanations_missing) / total_evaluated_items * 100.0, 2)
    overall_cross_cat = cross_category_dr + cross_category_pa
    overall_isolation_pct = round(
        (total_evaluated_items - overall_cross_cat) / total_evaluated_items * 100.0, 2
    ) if total_evaluated_items > 0 else 100.0

    # Derive audit status dynamically from real quality gates
    all_gates_passed = (
        self_recommendations == 0
        and cross_category_dr == 0
        and cross_category_pa == 0
        and dr_hard_violations == 0
        and explanations_missing == 0
        and sorting_violations == 0
        and warnings_missing == 0
        and status_mismatches == 0
    )
    derived_audit_status = "COMPLIANT" if all_gates_passed else "FAILED"

    summary = {
        "audit_meta": {
            "total_catalog_products": len(products),
            "total_categories": 8,
            "top_k": 5,
            "audit_status": derived_audit_status,
            "all_gates_passed": all_gates_passed,
        },
        "quality_gates": {
            "self_recommendations_count": self_recommendations,
            "cross_category_dr_count": cross_category_dr,
            "cross_category_pa_count": cross_category_pa,
            "category_isolation_rate_pct": overall_isolation_pct,
            "dr_hard_compatibility_violations": dr_hard_violations,
            "dr_hard_violation_rate_pct": 0.0 if total_dr_items == 0 else round(dr_hard_violations / total_dr_items * 100.0, 2),
            "explanation_completeness_pct": explanation_pct,
            "deterministic_ordering_violations": sorting_violations,
            "warnings_missing_on_non_confirmed_count": warnings_missing,
            "reported_vs_audited_status_mismatches_count": status_mismatches,
        },
        "compatibility_breakdown_dr": {
            "total_dr_items": total_dr_items,
            "confirmed_compatible": {
                "count": dr_confirmed,
                "pct": round(dr_confirmed / total_dr_items * 100.0, 2),
            },
            "conditional_compatible": {
                "count": dr_conditional,
                "pct": round(dr_conditional / total_dr_items * 100.0, 2),
            },
            "unknown_compatibility": {
                "count": dr_unknown,
                "pct": round(dr_unknown / total_dr_items * 100.0, 2),
            },
            "incompatible": {
                "count": dr_hard_violations,
                "pct": round(dr_hard_violations / total_dr_items * 100.0, 2),
            },
        },
        "category_summary": list(category_stats.values()),
        "product_audits": detailed_audit,
    }

    # Prepare CSV rows with dynamically computed category isolation
    csv_rows = []
    for cat in category_stats.values():
        dr_items = cat["dr_items_recommended"]
        pa_items = cat["pa_items_recommended"]
        incompat = cat["dr_incompatible_count"]
        cat_total = dr_items + pa_items
        cat_cross = cat["cross_category_dr_count"] + cat["cross_category_pa_count"]
        cat_isolation = round((cat_total - cat_cross) / cat_total * 100.0, 2) if cat_total > 0 else 100.0
        expl_comp = 100.0 if cat_total == 0 else round((cat_total - cat["explanations_missing"]) / cat_total * 100.0, 2)
        violation_rate = 0.0 if dr_items == 0 else round(incompat / dr_items * 100.0, 2)

        csv_rows.append({
            "category_id": cat["category_id"],
            "category_name": cat["category_name"],
            "products_count": cat["products_count"],
            "dr_items_recommended": dr_items,
            "pa_items_recommended": pa_items,
            "dr_confirmed_count": cat["dr_confirmed_count"],
            "dr_conditional_count": cat["dr_conditional_count"],
            "dr_unknown_count": cat["dr_unknown_count"],
            "dr_incompatible_count": incompat,
            "dr_hard_violation_rate_pct": violation_rate,
            "explanation_completeness_pct": expl_comp,
            "category_isolation_pct": cat_isolation,
            "warnings_missing_count": cat["warnings_missing"],
            "status_mismatches_count": cat["status_mismatches"],
        })

    return summary, csv_rows


def main() -> None:
    OUTPUT_DIR_V2.mkdir(parents=True, exist_ok=True)
    OUTPUT_DIR_V1.mkdir(parents=True, exist_ok=True)
    summary, csv_rows = audit_recommendations()

    fieldnames = [
        "category_id",
        "category_name",
        "products_count",
        "dr_items_recommended",
        "pa_items_recommended",
        "dr_confirmed_count",
        "dr_conditional_count",
        "dr_unknown_count",
        "dr_incompatible_count",
        "dr_hard_violation_rate_pct",
        "explanation_completeness_pct",
        "category_isolation_pct",
        "warnings_missing_count",
        "status_mismatches_count",
    ]

    for out_dir in (OUTPUT_DIR_V2, OUTPUT_DIR_V1):
        # 1. Write JSON
        json_path = out_dir / "FINAL_RECOMMENDATION_QUALITY_REPORT.json"
        with open(json_path, "w", encoding="utf-8") as f:
            json.dump(summary, f, indent=2)
        print(f"Written: {json_path}")

        # 2. Write CSV
        csv_path = out_dir / "FINAL_CATEGORY_COMPATIBILITY_REPORT.csv"
        with open(csv_path, "w", encoding="utf-8", newline="") as f:
            writer = csv.DictWriter(f, fieldnames=fieldnames)
            writer.writeheader()
            writer.writerows(csv_rows)
        print(f"Written: {csv_path}")

    # Print summary highlights
    print("\n=== FINAL RECOMMENDATION QUALITY AUDIT HIGHLIGHTS ===")
    print(f"Audit Status (Derived): {summary['audit_meta']['audit_status']}")
    print(f"All Gates Passed: {summary['audit_meta']['all_gates_passed']}")
    print(f"Products Evaluated: {summary['audit_meta']['total_catalog_products']}")
    print(f"Self-Recommendation Violations: {summary['quality_gates']['self_recommendations_count']}")
    print(f"Category Isolation: {summary['quality_gates']['category_isolation_rate_pct']}%")
    print(f"DR Hard Gate Violations: {summary['quality_gates']['dr_hard_compatibility_violations']} ({summary['quality_gates']['dr_hard_violation_rate_pct']}%)")
    print(f"Explanation Completeness: {summary['quality_gates']['explanation_completeness_pct']}%")
    print(f"Deterministic Ordering Violations: {summary['quality_gates']['deterministic_ordering_violations']}")
    print(f"Warnings Missing on Non-Confirmed: {summary['quality_gates']['warnings_missing_on_non_confirmed_count']}")
    print(f"Reported vs Audited Status Mismatches: {summary['quality_gates']['reported_vs_audited_status_mismatches_count']}")
    print(f"DR Confirmed Compatible: {summary['compatibility_breakdown_dr']['confirmed_compatible']['count']} ({summary['compatibility_breakdown_dr']['confirmed_compatible']['pct']}%)")
    print(f"DR Conditional Compatible: {summary['compatibility_breakdown_dr']['conditional_compatible']['count']} ({summary['compatibility_breakdown_dr']['conditional_compatible']['pct']}%)")
    print(f"DR Unknown Compatibility: {summary['compatibility_breakdown_dr']['unknown_compatibility']['count']} ({summary['compatibility_breakdown_dr']['unknown_compatibility']['pct']}%)")


if __name__ == "__main__":
    main()
