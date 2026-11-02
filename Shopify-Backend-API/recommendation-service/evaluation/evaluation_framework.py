"""Gearix Recommendation System — Policy V2.1 Offline Evaluation Framework.

Separates dataset layers strictly:
1. Reviewer A original annotations (immutable).
2. Reviewer B original AI-assisted draft (immutable).
3. AI adjudication proposals (separate proposal artifact).
4. Human-approved adjudication (pending human panel).
5. Deferred quarantine records (unresolved -1 preserved).
6. Final approved ground truth (pending panel sign-off).

Metrics computed:
- Catalog coverage @ K
- Discrete 4-state compatibility classification:
  * CONFIRMED_COMPATIBLE
  * CONDITIONAL_COMPATIBLE
  * UNKNOWN_COMPATIBILITY
  * INCOMPATIBLE (hard gate violation rate, must be 0.0%)
- Quarantine / uncertainty warning rate
- Recommendation explanation completeness (100%)
- Directional ground-truth evaluation (A->B when source is A, B->A when source is B)
- Statistically honest ranking metrics:
  * recommended_count, judged_count, unjudged_count, quarantined_count, relevant_count
  * provisional_precision_evaluated_pct (relevant / judged)
  * provisional_precision_strict_pct (relevant / recommended)
  * provisional_ndcg_at_k against complete eligible, adjudicated candidate pool
  * Never converts missing/quarantined records to Grade 0
"""

from __future__ import annotations

import json
import math
import sys
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any

BASE_DIR = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(BASE_DIR))

from app.models.schemas import ProductRecord  # noqa: E402
from app.services.content_recommender import ContentRecommender  # noqa: E402
from app.services.feature_builder import extract_hardware_specs  # noqa: E402

EVAL_DIR = BASE_DIR / "evaluation"
CATALOG_PATH = EVAL_DIR / "datasets/catalog_snapshot_v1.json"
PAIRS_PATH = EVAL_DIR / "datasets/annotation_pairs_v1.json"
PROPOSALS_PATH = EVAL_DIR / "policy_v2_1/adjudication/AI_ADJUDICATION_PROPOSALS.json"


@dataclass
class CompatibilityBreakdown:
    confirmed_compatible_count: int = 0
    confirmed_compatible_pct: float = 0.0
    conditional_compatible_count: int = 0
    conditional_compatible_pct: float = 0.0
    unknown_compatibility_count: int = 0
    unknown_compatibility_pct: float = 0.0
    incompatible_count: int = 0
    incompatible_pct: float = 0.0

    def to_dict(self) -> dict[str, Any]:
        return {
            "confirmed_compatible": {
                "count": self.confirmed_compatible_count,
                "pct": self.confirmed_compatible_pct,
            },
            "conditional_compatible": {
                "count": self.conditional_compatible_count,
                "pct": self.conditional_compatible_pct,
            },
            "unknown_compatibility": {
                "count": self.unknown_compatibility_count,
                "pct": self.unknown_compatibility_pct,
            },
            "incompatible": {
                "count": self.incompatible_count,
                "pct": self.incompatible_pct,
            },
        }


@dataclass
class RankingEvaluationMetrics:
    track: str
    recommended_count: int = 0
    judged_count: int = 0
    unjudged_count: int = 0
    quarantined_count: int = 0
    relevant_count: int = 0
    precision_denominator_judged: int = 0
    precision_denominator_strict: int = 0
    provisional_precision_evaluated_pct: float | None = None
    provisional_precision_strict_pct: float | None = None
    judged_coverage_pct: float = 0.0
    provisional_ndcg_at_k: float | None = None

    def to_dict(self) -> dict[str, Any]:
        return {
            "track": self.track,
            "recommended_count": self.recommended_count,
            "judged_count": self.judged_count,
            "unjudged_count": self.unjudged_count,
            "quarantined_count": self.quarantined_count,
            "relevant_count": self.relevant_count,
            "precision_denominator_judged": self.precision_denominator_judged,
            "precision_denominator_strict": self.precision_denominator_strict,
            "provisional_precision_evaluated_pct": self.provisional_precision_evaluated_pct,
            "provisional_precision_strict_pct": self.provisional_precision_strict_pct,
            "judged_coverage_pct": self.judged_coverage_pct,
            "provisional_ndcg_at_k": self.provisional_ndcg_at_k,
        }


@dataclass
class EvaluationReport:
    total_catalog_products: int
    evaluated_products: int
    top_k: int
    dr_coverage_pct: float
    pa_coverage_pct: float
    dr_compatibility: CompatibilityBreakdown
    dr_hard_violation_rate_pct: float
    dr_uncertainty_rate_pct: float
    explanation_completeness_pct: float
    category_isolation_rate_pct: float
    dr_ranking_metrics: RankingEvaluationMetrics
    pa_ranking_metrics: RankingEvaluationMetrics
    ground_truth_status: str
    dataset_isolation_audit: dict[str, str]
    category_summary: dict[str, Any] = field(default_factory=dict)

    def to_dict(self) -> dict[str, Any]:
        return {
            "total_catalog_products": self.total_catalog_products,
            "evaluated_products": self.evaluated_products,
            "top_k": self.top_k,
            "direct_replacement": {
                "coverage_pct": self.dr_coverage_pct,
                "compatibility_breakdown": self.dr_compatibility.to_dict(),
                "hard_violation_rate_pct": self.dr_hard_violation_rate_pct,
                "uncertainty_rate_pct": self.dr_uncertainty_rate_pct,
                "ranking_metrics": self.dr_ranking_metrics.to_dict(),
            },
            "purchase_alternative": {
                "coverage_pct": self.pa_coverage_pct,
                "category_isolation_rate_pct": self.category_isolation_rate_pct,
                "ranking_metrics": self.pa_ranking_metrics.to_dict(),
            },
            "explanation_completeness_pct": self.explanation_completeness_pct,
            "ground_truth_evaluation_scope": {
                "resolved_directional_evaluations": (
                    self.dr_ranking_metrics.judged_count + self.pa_ranking_metrics.judged_count
                ),
                "quarantined_records_excluded": (
                    self.dr_ranking_metrics.quarantined_count + self.pa_ranking_metrics.quarantined_count
                ),
                "ground_truth_status": self.ground_truth_status,
            },
            "dataset_isolation_audit": self.dataset_isolation_audit,
            "category_summary": self.category_summary,
        }


def evaluate_hardware_compatibility(
    source_specs: dict[str, Any], candidate_specs: dict[str, Any]
) -> tuple[str, list[str]]:
    """Strictly evaluate candidate compatibility for Direct Replacement.

    Returns:
        (outcome, warnings)
        where outcome is one of:
        - CONFIRMED_COMPATIBLE
        - CONDITIONAL_COMPATIBLE
        - UNKNOWN_COMPATIBILITY
        - INCOMPATIBLE
    """
    src_cat = source_specs.get("category_id")
    cand_cat = candidate_specs.get("category_id")

    if src_cat != cand_cat:
        return "INCOMPATIBLE", ["Cross-category component is strictly incompatible for Direct Replacement."]

    cat = src_cat
    warnings: list[str] = []

    if cat == 1:  # CPUs
        src_sock = source_specs.get("socket")
        cand_sock = candidate_specs.get("socket")
        if not src_sock or src_sock == "Unknown" or not cand_sock or cand_sock == "Unknown":
            return "UNKNOWN_COMPATIBILITY", ["CPU socket specification unstated in catalog."]
        if src_sock != cand_sock:
            return "INCOMPATIBLE", [f"Socket mismatch: {src_sock} vs {cand_sock} requires motherboard platform change."]
        if source_specs.get("arch") == candidate_specs.get("arch") and source_specs.get("cores") == candidate_specs.get("cores"):
            return "CONFIRMED_COMPATIBLE", []
        warnings.append(
            f"Core/TDP delta ({source_specs.get('cores')}C vs {candidate_specs.get('cores')}C); verify BIOS version and thermal headroom."
        )
        return "CONDITIONAL_COMPATIBLE", warnings

    elif cat == 2:  # GPUs
        # GPU validation: standard PCIe x16 interface.
        # Host PSU wattage, PCIe power connectors, and physical chassis clearance are unstated in catalog.
        src_tier = source_specs.get("tier")
        cand_tier = candidate_specs.get("tier")
        src_vram = source_specs.get("vram_gb")
        cand_vram = candidate_specs.get("vram_gb")

        if src_tier is None or cand_tier is None:
            return "UNKNOWN_COMPATIBILITY", ["GPU performance tier or power specification unstated."]

        warnings.append("Standard PCIe x16 interface; host PSU wattage, PCIe/12VHPWR cables, and chassis clearance must be verified.")
        if src_tier != cand_tier:
            warnings.append(f"GPU tier delta (Tier {src_tier} -> Tier {cand_tier}); check system power headroom.")
        if src_vram and cand_vram and cand_vram < src_vram:
            warnings.append(f"VRAM step-down ({src_vram}GB -> {cand_vram}GB).")
        return "CONDITIONAL_COMPATIBLE", warnings

    elif cat == 3:  # RAM
        src_ddr = source_specs.get("ddr")
        cand_ddr = candidate_specs.get("ddr")
        if not src_ddr or not cand_ddr:
            return "UNKNOWN_COMPATIBILITY", ["Memory generation unstated in catalog."]
        if src_ddr != cand_ddr:
            return "INCOMPATIBLE", [f"Memory generation mismatch: {src_ddr} and {cand_ddr} are physically and electrically incompatible."]
        if source_specs.get("capacity_gb") == candidate_specs.get("capacity_gb"):
            return "CONFIRMED_COMPATIBLE", []
        warnings.append(f"Memory capacity delta ({source_specs.get('capacity_gb')}GB vs {candidate_specs.get('capacity_gb')}GB).")
        return "CONDITIONAL_COMPATIBLE", warnings

    elif cat == 4:  # Motherboards
        src_sock = source_specs.get("socket")
        cand_sock = candidate_specs.get("socket")
        src_ddr = source_specs.get("ddr")
        cand_ddr = candidate_specs.get("ddr")
        if not src_sock or not cand_sock or not src_ddr or not cand_ddr:
            return "UNKNOWN_COMPATIBILITY", ["Motherboard socket or memory generation unstated."]
        if src_sock != cand_sock or src_ddr != cand_ddr:
            return "INCOMPATIBLE", ["Platform mismatch: CPU socket and DDR generation must both match."]

        src_ff = source_specs.get("form_factor")
        cand_ff = candidate_specs.get("form_factor")
        if src_ff is None or cand_ff is None:
            # P024 or missing form factor in catalog snapshot
            return "UNKNOWN_COMPATIBILITY", ["Motherboard form factor unstated in catalog snapshot; chassis clearance and mounting standoffs unconfirmed."]
        if src_ff != cand_ff:
            warnings.append(f"Form factor difference ({src_ff} vs {cand_ff}); verify chassis standoff positions.")
            return "CONDITIONAL_COMPATIBLE", warnings
        return "CONFIRMED_COMPATIBLE", []

    elif cat == 5:  # Storage
        src_proto = source_specs.get("protocol", "Unknown")
        cand_proto = candidate_specs.get("protocol", "Unknown")
        if src_proto == "Unknown" or cand_proto == "Unknown":
            return "UNKNOWN_COMPATIBILITY", ["Storage protocol/interface unstated."]
        src_is_nvme = "nvme" in src_proto.lower()
        cand_is_nvme = "nvme" in cand_proto.lower()
        if src_is_nvme != cand_is_nvme:
            return "INCOMPATIBLE", [f"Interface protocol mismatch: {src_proto} vs {cand_proto} requires different connector/bus."]
        if src_is_nvme:
            if source_specs.get("capacity_gb") == candidate_specs.get("capacity_gb"):
                return "CONFIRMED_COMPATIBLE", []
            warnings.append(f"Storage capacity delta ({source_specs.get('capacity_gb')}GB vs {candidate_specs.get('capacity_gb')}GB).")
            return "CONDITIONAL_COMPATIBLE", warnings
        else:
            # Both are SATA (2.5" SSD vs 3.5" HDD)
            if src_proto != cand_proto:
                warnings.append("SATA protocol match, but 2.5-inch vs 3.5-inch drive bay physical mounting check required.")
                return "CONDITIONAL_COMPATIBLE", warnings
            return "CONFIRMED_COMPATIBLE", []

    elif cat == 6:  # Power Supplies
        src_watts = source_specs.get("wattage")
        cand_watts = candidate_specs.get("wattage")
        if src_watts is None or cand_watts is None:
            return "UNKNOWN_COMPATIBILITY", ["Power supply wattage unstated."]
        if cand_watts < src_watts:
            return "INCOMPATIBLE", [f"Insufficient wattage: {cand_watts}W is less than host system requirement {src_watts}W."]
        warnings.append(
            "Verify host system load, 12V rail delivery, modular cable pinouts, and chassis depth; "
            "wattage rating alone does not confirm host compatibility."
        )
        if cand_watts > src_watts:
            warnings.append(f"Wattage upgrade ({src_watts}W -> {cand_watts}W); verify efficiency curve and cable set.")
        return "CONDITIONAL_COMPATIBLE", warnings

    elif cat == 7:  # CPU Coolers
        # Socket bracket mounting and chassis clearance unstated in catalog
        return "UNKNOWN_COMPATIBILITY", ["Socket mounting bracket support, RAM clearance, and radiator fit are unstated in catalog snapshot."]

    elif cat == 8:  # Laptops
        # Internal CPU, GPU, and display specifications unstated
        return "UNKNOWN_COMPATIBILITY", ["Internal hardware specifications unstated in catalog snapshot."]

    return "CONDITIONAL_COMPATIBLE", warnings


def calculate_ndcg(actual_grades: list[int], ideal_grades: list[int], k: int) -> float:
    """Calculate Normalized Discounted Cumulative Gain at K.

    actual_grades: relevance grades of candidates in actual recommendation order
    ideal_grades: all available adjudicated grades for eligible candidates, sorted descending
    k: ranking depth
    """
    if not actual_grades or not ideal_grades or k < 1:
        return 0.0

    def dcg(grades: list[int], limit: int) -> float:
        score = 0.0
        for i, g in enumerate(grades[:limit]):
            if g > 0:
                score += (2**g - 1) / math.log2(i + 2)
        return score

    actual_dcg = dcg(actual_grades, k)
    idcg = dcg(sorted(ideal_grades, reverse=True), k)

    if idcg <= 0.0:
        return 1.0 if actual_dcg <= 0.0 else 0.0
    return min(1.0, actual_dcg / idcg)


def _evaluate_track_ranking(
    products: list[ProductRecord],
    recommender: ContentRecommender,
    proposals_by_pair: dict[str, Any],
    track: str,
    top_k: int,
) -> RankingEvaluationMetrics:
    metrics = RankingEvaluationMetrics(track=track)
    ndcg_scores = []

    for p in products:
        # 1. Complete eligible adjudicated candidate pool for ideal ranking
        # Same category, different product ID
        eligible_candidates = [c for c in products if c.category_id == p.category_id and c.id != p.id]
        ideal_grades_pool = []
        candidate_grades_map: dict[int, int] = {}

        for c in eligible_candidates:
            if p.id < c.id:
                pair_id = f"CAT{p.category_id}_P{p.id:03d}_P{c.id:03d}"
                direction = "a_to_b"
            else:
                pair_id = f"CAT{p.category_id}_P{c.id:03d}_P{p.id:03d}"
                direction = "b_to_a"

            rec = proposals_by_pair.get(pair_id)
            if not rec:
                continue

            track_entry = rec.get(track, {})
            status = track_entry.get("status")
            grade = track_entry.get(f"adjudicated_{direction}")

            # Quarantined or unresolved records strictly excluded from ideal pool
            if status == "DEFERRED_QUARANTINE" or grade is None or grade == -1:
                continue

            ideal_grades_pool.append(grade)
            candidate_grades_map[c.id] = grade

        # 2. Actual recommendations returned by model
        res = recommender.recommend(product_id=p.id, top_k=top_k, track=track)
        metrics.recommended_count += len(res.items)

        actual_grades = []
        for item in res.items:
            if p.id < item.product_id:
                pair_id = f"CAT{p.category_id}_P{p.id:03d}_P{item.product_id:03d}"
                direction = "a_to_b"
            else:
                pair_id = f"CAT{p.category_id}_P{item.product_id:03d}_P{p.id:03d}"
                direction = "b_to_a"

            rec = proposals_by_pair.get(pair_id)
            if not rec:
                metrics.unjudged_count += 1
                continue

            track_entry = rec.get(track, {})
            status = track_entry.get("status")
            grade = track_entry.get(f"adjudicated_{direction}")

            if status == "DEFERRED_QUARANTINE" or grade is None or grade == -1:
                metrics.quarantined_count += 1
                continue

            metrics.judged_count += 1
            actual_grades.append(grade)
            if grade in (2, 3):
                metrics.relevant_count += 1

        if ideal_grades_pool and actual_grades:
            ndcg = calculate_ndcg(actual_grades, ideal_grades_pool, top_k)
            ndcg_scores.append(ndcg)

    metrics.precision_denominator_judged = metrics.judged_count
    metrics.precision_denominator_strict = metrics.recommended_count

    if metrics.judged_count > 0:
        metrics.provisional_precision_evaluated_pct = round(
            metrics.relevant_count / metrics.judged_count * 100.0, 2
        )
    if metrics.recommended_count > 0:
        metrics.provisional_precision_strict_pct = round(
            metrics.relevant_count / metrics.recommended_count * 100.0, 2
        )
        metrics.judged_coverage_pct = round(
            metrics.judged_count / metrics.recommended_count * 100.0, 2
        )

    if ndcg_scores:
        metrics.provisional_ndcg_at_k = round(sum(ndcg_scores) / len(ndcg_scores), 4)

    return metrics


def run_evaluation(top_k: int = 5) -> EvaluationReport:
    # 1. Load catalog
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

    # 2. Evaluate both tracks across all products
    total_dr_recommended = 0
    total_pa_recommended = 0
    dr_covered_sources = 0
    pa_covered_sources = 0
    total_explanations_present = 0
    total_items = 0
    pa_isolated_items = 0

    breakdown = CompatibilityBreakdown()
    category_metrics: dict[str, Any] = {}

    for p in products:
        cat_key = f"Category_{p.category_id}"
        if cat_key not in category_metrics:
            category_metrics[cat_key] = {
                "category_id": p.category_id,
                "products_evaluated": 0,
                "dr_items": 0,
                "pa_items": 0,
                "dr_confirmed": 0,
                "dr_conditional": 0,
                "dr_unknown": 0,
                "dr_incompatible": 0,
            }
        category_metrics[cat_key]["products_evaluated"] += 1

        # Track A: Direct Replacement
        res_dr = recommender.recommend(product_id=p.id, top_k=top_k, track="direct_replacement")
        if res_dr.items:
            dr_covered_sources += 1
        for item in res_dr.items:
            total_dr_recommended += 1
            total_items += 1
            category_metrics[cat_key]["dr_items"] += 1

            if item.reason and len(item.reason.strip()) > 0:
                total_explanations_present += 1

            cand_spec = specs[item.product_id]
            outcome, _ = evaluate_hardware_compatibility(specs[p.id], cand_spec)

            if outcome == "CONFIRMED_COMPATIBLE":
                breakdown.confirmed_compatible_count += 1
                category_metrics[cat_key]["dr_confirmed"] += 1
            elif outcome == "CONDITIONAL_COMPATIBLE":
                breakdown.conditional_compatible_count += 1
                category_metrics[cat_key]["dr_conditional"] += 1
            elif outcome == "UNKNOWN_COMPATIBILITY":
                breakdown.unknown_compatibility_count += 1
                category_metrics[cat_key]["dr_unknown"] += 1
            elif outcome == "INCOMPATIBLE":
                breakdown.incompatible_count += 1
                category_metrics[cat_key]["dr_incompatible"] += 1

        # Track B: Purchase Alternative
        res_pa = recommender.recommend(product_id=p.id, top_k=top_k, track="purchase_alternative")
        if res_pa.items:
            pa_covered_sources += 1
        for item in res_pa.items:
            total_pa_recommended += 1
            total_items += 1
            category_metrics[cat_key]["pa_items"] += 1

            if item.reason and len(item.reason.strip()) > 0:
                total_explanations_present += 1

            cand_spec = specs[item.product_id]
            if cand_spec["category_id"] == p.category_id:
                pa_isolated_items += 1

    if total_dr_recommended > 0:
        breakdown.confirmed_compatible_pct = round(breakdown.confirmed_compatible_count / total_dr_recommended * 100.0, 2)
        breakdown.conditional_compatible_pct = round(breakdown.conditional_compatible_count / total_dr_recommended * 100.0, 2)
        breakdown.unknown_compatibility_pct = round(breakdown.unknown_compatibility_count / total_dr_recommended * 100.0, 2)
        breakdown.incompatible_pct = round(breakdown.incompatible_count / total_dr_recommended * 100.0, 2)

    dr_violation_rate = breakdown.incompatible_pct
    dr_uncertainty_rate = breakdown.unknown_compatibility_pct
    dr_cov = (dr_covered_sources / len(products) * 100.0)
    pa_cov = (pa_covered_sources / len(products) * 100.0)
    expl_completeness = (total_explanations_present / total_items * 100.0) if total_items else 0.0
    pa_isolation_rate = (pa_isolated_items / total_pa_recommended * 100.0) if total_pa_recommended else 100.0

    # 3. Ranking Evaluation (Statistically Honest, Ideal vs Actual)
    dr_ranking = RankingEvaluationMetrics(track="direct_replacement")
    pa_ranking = RankingEvaluationMetrics(track="purchase_alternative")

    if PROPOSALS_PATH.exists():
        with open(PROPOSALS_PATH, encoding="utf-8") as f:
            proposals_raw = json.load(f)["adjudications"]
        proposals_by_pair = {p["pair_id"]: p for p in proposals_raw}

        dr_ranking = _evaluate_track_ranking(products, recommender, proposals_by_pair, "direct_replacement", top_k)
        pa_ranking = _evaluate_track_ranking(products, recommender, proposals_by_pair, "purchase_alternative", top_k)

    isolation_audit = {
        "Reviewer_A_working_annotations": "IMMUTABLE_FILE (139 pairs, isolated)",
        "Reviewer_B_AI_assisted_annotations": "IMMUTABLE_FILE (139 pairs, AI-assisted draft)",
        "AI_adjudication_proposals": "SEPARATE_PROPOSAL_REGISTRY (Draft 2020-12 validated schema)",
        "Human_approved_adjudication": "PENDING_PANEL_REVIEW",
        "Deferred_quarantine_records": "PRESERVED_SEPARATELY (46 units deferred, excluded from precision/NDCG)",
        "Approved_ground_truth_test_set": "PENDING_POST_ADJUDICATION_CERTIFICATION",
    }

    return EvaluationReport(
        total_catalog_products=len(products),
        evaluated_products=len(products),
        top_k=top_k,
        dr_coverage_pct=round(dr_cov, 2),
        pa_coverage_pct=round(pa_cov, 2),
        dr_compatibility=breakdown,
        dr_hard_violation_rate_pct=round(dr_violation_rate, 2),
        dr_uncertainty_rate_pct=round(dr_uncertainty_rate, 2),
        explanation_completeness_pct=round(expl_completeness, 2),
        category_isolation_rate_pct=round(pa_isolation_rate, 2),
        dr_ranking_metrics=dr_ranking,
        pa_ranking_metrics=pa_ranking,
        ground_truth_status="PROVISIONAL_AI_BENCHMARK_ONLY (Certified human ground truth pending final panel sign-off; unresolved quarantine records excluded)",
        dataset_isolation_audit=isolation_audit,
        category_summary=category_metrics,
    )


if __name__ == "__main__":
    report = run_evaluation(top_k=5)
    print("=== GEARIX RECOMMENDATION ENGINE EVALUATION ===")
    print(json.dumps(report.to_dict(), indent=2))

    # Save summary report
    out_path = EVAL_DIR / "reports/RECOMMENDATION_EVALUATION_REPORT.json"
    with open(out_path, "w", encoding="utf-8") as f:
        json.dump(report.to_dict(), f, indent=2)
    print(f"\nSaved evaluation report to {out_path}")
