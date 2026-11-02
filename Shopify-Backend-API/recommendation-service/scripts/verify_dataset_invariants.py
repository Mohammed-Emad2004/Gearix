"""Verify all Level 1.1 dataset invariants and exit 0 on success, 1 on failure.

Checks the frozen catalog snapshot and the annotation pairs dataset against
every invariant documented in docs/LEVEL_1_1_EVALUATION_DESIGN.md:

Design and Schema Versioning Note:
  Design revisions (such as Rev 1.1.3) are NOT documentation-only: they include
  substantive protocol, schema, generator, and procedure changes (including
  independent reviewer asymmetry flags, the two-tier Kappa input policy, and
  controlled Grade -1 external-evidence clarification).
  The existing dataset remains at version 1.1.2 because it has not yet been
  deliberately regenerated under the 1.1.3 schema. Until a deliberate
  regeneration with explicit overwrite happens prior to human review, the
  on-disk file legitimately lacks the new flag keys (design doc §5.3, deferred
  migration).

Dual Version Validation Support:
  The invariant checker explicitly supports and differentiates:
    - Legacy dataset: dataset_version == "1.1.2"
      Accepts the documented absence of reviewer-specific asymmetry flags.
      Reports that the file has not yet migrated to the Rev 1.1.3 schema.
    - Current dataset: dataset_version == "1.1.3"
      Enforces presence of both reviewer_1_is_asymmetric and
      reviewer_2_is_asymmetric on every pair. Enforces that both flags are null
      at generation time, along with all scalar and directed annotation fields.

Snapshot invariants:
  - correct metadata keys and versions
  - product_count == len(products)
  - category_counts == counts recomputed from the products array
  - 50 products, 8 categories (counts {1:8, 2:8, 3:6, 4:7, 5:7, 6:5, 7:5, 8:4})
  - no duplicate product IDs or names, valid required fields on every product

Annotation pairs invariants (applicable to both 1.1.2 and 1.1.3):
  - dataset_version in ("1.1.2", "1.1.3")
  - total_pairs == 139 with per-category breakdown (28/28/15/21/21/10/10/6)
  - unique pair_ids in canonical ordering (p_a.id < p_b.id), no self-pairs
  - strictly intra-category pairs
  - embedded product blobs identical to the frozen snapshot values
  - schema uses is_asymmetric (not is_symmetric), null for all pairs
  - all annotation fields unpopulated (null) at generation time
  - legend documents the is_asymmetric semantics

Usage:
    .\\.venv\\Scripts\\python.exe .\\scripts\\verify_dataset_invariants.py
"""

import json
import sys
from collections import Counter
from datetime import UTC, datetime
from pathlib import Path
from typing import Any

BASE_DIR = Path(__file__).resolve().parent.parent
SNAPSHOT_PATH = BASE_DIR / "evaluation" / "datasets" / "catalog_snapshot_v1.json"
ANNOTATION_PATH = BASE_DIR / "evaluation" / "datasets" / "annotation_pairs_v1.json"
CONFIG_PATH = BASE_DIR / "evaluation" / "config" / "evaluation_config.json"

EXPECTED_CATEGORY_COUNTS = {"1": 8, "2": 8, "3": 6, "4": 7, "5": 7, "6": 5, "7": 5, "8": 4}
EXPECTED_PAIR_COUNTS = {"1": 28, "2": 28, "3": 15, "4": 21, "5": 21, "6": 10, "7": 10, "8": 6}
DESIGN_VERSION = "1.1.3"                  # current design document version (Rev 1.1.3)
SUPPORTED_DATASET_VERSIONS = ("1.1.2", "1.1.3")
LEGACY_DATASET_VERSION = "1.1.2"          # version of existing on-disk legacy dataset
CURRENT_DATASET_VERSION = "1.1.3"         # version for freshly generated datasets

REQUIRED_PRODUCT_FIELDS = ("id", "name", "price", "stockQuantity", "categoryId")

# Fields common to both 1.1.2 and 1.1.3 that must be null if present
COMMON_ANNOTATION_FIELDS = (
    "reviewer_1_grade",
    "reviewer_2_grade",
    "reviewer_1_rationale",
    "reviewer_2_rationale",
    "is_asymmetric",
    "reviewer_1_directed_grades",
    "reviewer_2_directed_grades",
    "directed_grades",
    "adjudicated_grade",
    "adjudication_rationale",
)

# Reviewer-specific flags required in Rev 1.1.3 schema
REV_113_REVIEWER_FLAGS = ("reviewer_1_is_asymmetric", "reviewer_2_is_asymmetric")


def verify_catalog_snapshot(snap: dict[str, Any]) -> tuple[list[str], list[dict[str, Any]]]:
    """Verify invariants of a catalog snapshot dict.

    Returns:
        tuple[list[str], list[dict[str, Any]]]: (errors, list of products)
    """
    errors: list[str] = []
    products = snap.get("products", [])
    if not isinstance(products, list) or not products:
        errors.append("snapshot.products must be a non-empty list")
        return errors, []

    if snap.get("product_count") != len(products):
        errors.append(f"product_count {snap.get('product_count')} != len(products) {len(products)}")

    actual_cats = dict(
        sorted(Counter(str(p.get("categoryId")) for p in products).items(), key=lambda x: int(x[0]))
    )
    if snap.get("category_counts") != actual_cats:
        errors.append(f"category_counts {snap.get('category_counts')} != actual {actual_cats}")

    if actual_cats != EXPECTED_CATEGORY_COUNTS:
        errors.append(f"category counts {actual_cats} != {EXPECTED_CATEGORY_COUNTS}")

    if len(products) != 50:
        errors.append(f"expected 50 products, found {len(products)}")

    ids = [p.get("id") for p in products]
    names = [str(p.get("name", "")).strip().lower() for p in products]
    if len(ids) != len(set(ids)):
        errors.append("duplicate product IDs in snapshot")
    if len(names) != len(set(names)):
        errors.append("duplicate product names in snapshot")

    for p in products:
        pid = p.get("id")
        for field in REQUIRED_PRODUCT_FIELDS:
            if field not in p or p[field] is None:
                errors.append(f"product {pid} missing required field '{field}'")
        cat_id = p.get("categoryId")
        if cat_id not in range(1, 9):
            errors.append(f"product {pid}: categoryId {cat_id} out of range")
        price = p.get("price")
        if not isinstance(price, (int, float)) or price <= 0:
            errors.append(f"product {pid}: invalid price {price}")

    return errors, products


def verify_annotation_dataset(
    ann: dict[str, Any],
    products: list[dict[str, Any]],
) -> list[str]:
    """Verify invariants of an annotation dataset against catalog snapshot products.

    Explicitly supports:
      - dataset_version == "1.1.2" (legacy: absence of reviewer flags accepted)
      - dataset_version == "1.1.3" (current: reviewer flags must exist and be null)

    Returns:
        list[str]: error list (empty if all invariants pass)
    """
    errors: list[str] = []
    version = ann.get("dataset_version")
    if version not in SUPPORTED_DATASET_VERSIONS:
        errors.append(
            f"unsupported dataset_version '{version}': must be one of {SUPPORTED_DATASET_VERSIONS}"
        )
        return errors

    pairs = ann.get("pairs")
    if not isinstance(pairs, list):
        errors.append("dataset.pairs must be a list")
        return errors

    if ann.get("total_pairs") != 139:
        errors.append(f"total_pairs != 139 (={ann.get('total_pairs')})")
    if len(pairs) != 139:
        errors.append(f"len(pairs) != 139 (={len(pairs)})")

    pair_cats = dict(
        sorted(
            Counter(str(p.get("category_id")) for p in pairs).items(), key=lambda x: int(x[0])
        )
    )
    if pair_cats != EXPECTED_PAIR_COUNTS:
        errors.append(f"pairs per category {pair_cats} != {EXPECTED_PAIR_COUNTS}")
    if ann.get("pairs_by_category") != EXPECTED_PAIR_COUNTS:
        errors.append(
            f"pairs_by_category metadata {ann.get('pairs_by_category')} != {EXPECTED_PAIR_COUNTS}"
        )

    pair_ids = [p.get("pair_id") for p in pairs]
    if len(pair_ids) != len(set(pair_ids)):
        errors.append("duplicate pair_ids found in dataset")

    products_by_id = {p["id"]: p for p in products if "id" in p}

    for pair in pairs:
        pair_id = pair.get("pair_id", "UNKNOWN")
        a = pair.get("product_a")
        b = pair.get("product_b")
        if not isinstance(a, dict) or not isinstance(b, dict):
            errors.append(f"{pair_id}: product_a or product_b is not an object")
            continue

        id_a, id_b = a.get("id"), b.get("id")
        if id_a is None or id_b is None or id_a >= id_b:
            errors.append(f"{pair_id}: canonical ordering violated (p_a.id must be < p_b.id)")

        cat_id = pair.get("category_id")
        if a.get("categoryId") != cat_id or b.get("categoryId") != cat_id:
            errors.append(f"{pair_id}: not strictly intra-category")

        # Snapshot match
        if id_a in products_by_id and a != products_by_id[id_a]:
            errors.append(f"{pair_id}: embedded product_a differs from snapshot values")
        if id_b in products_by_id and b != products_by_id[id_b]:
            errors.append(f"{pair_id}: embedded product_b differs from snapshot values")

        # Asymmetry field naming
        if "is_asymmetric" not in pair:
            errors.append(f"{pair_id}: missing 'is_asymmetric' field")
        if "is_symmetric" in pair:
            errors.append(f"{pair_id}: schema must use 'is_asymmetric', not 'is_symmetric'")

        # Common annotation fields must be null
        for field in COMMON_ANNOTATION_FIELDS:
            if pair.get(field) is not None:
                errors.append(
                    f"{pair_id}: annotation field '{field}' is pre-populated "
                    "(human labels must not be auto-generated)"
                )

        # Version-specific reviewer flag checks
        if version == "1.1.3":
            for flag in REV_113_REVIEWER_FLAGS:
                if flag not in pair:
                    errors.append(f"{pair_id}: missing required Rev 1.1.3 field '{flag}'")
                elif pair[flag] is not None:
                    errors.append(
                        f"{pair_id}: reviewer flag '{flag}' is not null at generation time"
                    )
        elif version == "1.1.2":
            # For 1.1.2: if flags happen to exist, they must not be pre-populated
            for flag in REV_113_REVIEWER_FLAGS:
                if flag in pair and pair[flag] is not None:
                    errors.append(
                        f"{pair_id}: reviewer flag '{flag}' is pre-populated in legacy dataset"
                    )

    # Legend checks
    legend = ann.get("annotation_legend", {})
    required_legend_keys = (
        "grade_3",
        "grade_2",
        "grade_0",
        "grade_-1",
        "is_asymmetric",
        "reviewer_flow",
    )
    for key in required_legend_keys:
        if key not in legend:
            errors.append(f"annotation_legend missing required key '{key}'")

    if version == "1.1.3" and "reviewer_is_asymmetric" not in legend:
        errors.append("Rev 1.1.3 annotation_legend missing 'reviewer_is_asymmetric'")

    return errors


def verify_evaluation_config(config_path: Path) -> list[str]:
    """Verify evaluation_config.json invariants."""
    errors: list[str] = []
    if not config_path.exists():
        errors.append(f"Missing evaluation config: {config_path}")
        return errors

    config = json.loads(config_path.read_text(encoding="utf-8"))
    if config.get("agreement", {}).get("kappa_accept_threshold") != 0.80:
        errors.append("evaluation_config.json kappa_accept_threshold != 0.80")
    if config.get("config_version") != DESIGN_VERSION:
        errors.append("evaluation_config.json config_version != design version")

    gate = config.get("agreement", {}).get("stratum_size_gate", {})
    if gate.get("n_min_for_acceptance_gate") != 15:
        errors.append("evaluation_config.json stratum_size_gate.n_min_for_acceptance_gate != 15")

    flag_agreement = config.get("agreement", {}).get("binary_asymmetry_flag_agreement", {})
    if not (
        flag_agreement.get("reviewer_flag_fields")
        == ["reviewer_1_is_asymmetric", "reviewer_2_is_asymmetric"]
        and flag_agreement.get("resolved_field") == "is_asymmetric"
        and flag_agreement.get("metric") == "cohens_unweighted_kappa_binary"
        and flag_agreement.get("reported_separately_from") == "cohens_quadratic_weighted_kappa"
    ):
        errors.append("evaluation_config.json binary_asymmetry_flag_agreement missing/unexpected")

    if "pair_level_dependence" not in config.get("agreement", {}):
        errors.append("evaluation_config.json missing pair_level_dependence acknowledgment")

    desc = config.get("description", "").lower()
    if "documentation-only" in desc:
        errors.append("evaluation_config.json description mischaracterizes Rev 1.1.3 as documentation-only")
    if "deliberate regeneration" not in desc:
        errors.append("evaluation_config.json description missing deliberate-regeneration dataset-version rule")

    grade_m1 = config.get("agreement", {}).get("grade_-1_policy", "")
    for token in ("source_name", "source_url", "checked_specification", "clarification_outcome"):
        if token not in grade_m1:
            errors.append(f"evaluation_config.json grade_-1_policy missing {token}")
    for token in ("never overwritten", "independently reassess", "resolved_pre_kappa"):
        if token not in grade_m1:
            errors.append(f"evaluation_config.json grade_-1_policy missing lifecycle token '{token}'")
    if "affected directed judgment" not in grade_m1:
        errors.append("evaluation_config.json grade_-1_policy missing directed affected-direction rule")

    kappa_inputs = config.get("agreement", {}).get("kappa_input_policy", {})
    if "original independent reviewer grades" not in kappa_inputs.get("tier_1_without_grade_minus_1", ""):
        errors.append("evaluation_config.json kappa_input_policy tier_1 missing")
    tier2 = kappa_inputs.get("tier_2_after_grade_minus_1_clarification", "")
    if "resolved_pre_kappa" not in tier2 or "never serve as kappa inputs" not in tier2:
        errors.append("evaluation_config.json kappa_input_policy tier_2 missing/broken")
    if "adjudicated_grade" not in " ".join(kappa_inputs.get("never_kappa_inputs", [])):
        errors.append("evaluation_config.json kappa_input_policy prohibited-inputs missing adjudicated_grade")
    if not kappa_inputs.get("stratum_assignment", "").startswith("original reviewer asymmetry flags"):
        errors.append("evaluation_config.json kappa_input_policy stratum rule broken")

    ci_policy = config.get("agreement", {}).get("confidence_interval_policy", {})
    if not (
        "no confidence intervals" in ci_policy.get("first_implementation", "")
        and "not be implemented" in ci_policy.get("future_work", "")
    ):
        errors.append("evaluation_config.json confidence_interval_policy unexpected")

    return errors


def verify_all_invariants(
    snapshot_path: Path = SNAPSHOT_PATH,
    annotation_path: Path = ANNOTATION_PATH,
    config_path: Path | None = None,
) -> tuple[list[str], dict[str, Any]]:
    """Verify all invariants and return (errors, details_dict)."""
    if config_path is None:
        config_path = CONFIG_PATH

    errors: list[str] = []
    details: dict[str, Any] = {}

    if not snapshot_path.exists():
        errors.append(f"Missing snapshot: {snapshot_path}")
        return errors, details

    snap = json.loads(snapshot_path.read_text(encoding="utf-8"))
    snap_errors, products = verify_catalog_snapshot(snap)
    errors.extend(snap_errors)
    details["products_count"] = len(products)
    details["category_counts"] = snap.get("category_counts")

    if not annotation_path.exists():
        errors.append(f"Missing annotation dataset: {annotation_path}")
        return errors, details

    ann = json.loads(annotation_path.read_text(encoding="utf-8"))
    ann_errors = verify_annotation_dataset(ann, products)
    errors.extend(ann_errors)
    details["dataset_version"] = ann.get("dataset_version")
    details["total_pairs"] = ann.get("total_pairs")
    details["pairs_by_category"] = ann.get("pairs_by_category")

    cfg_errors = verify_evaluation_config(config_path)
    errors.extend(cfg_errors)

    return errors, details


def main() -> int:
    print("Level 1.1 dataset invariant verification")
    print("=" * 60)

    errors, details = verify_all_invariants()

    if "products_count" in details:
        print(f"Snapshot: {details['products_count']} products, categories {details.get('category_counts')}")

    if "total_pairs" in details:
        print(f"Annotation pairs: {details['total_pairs']} pairs, per category {details.get('pairs_by_category')}")
        version = details.get("dataset_version")
        if version == "1.1.2":
            ann = json.loads(ANNOTATION_PATH.read_text(encoding="utf-8"))
            pairs = ann.get("pairs", [])
            flag_slots_missing = sum(
                1 for p in pairs for f in REV_113_REVIEWER_FLAGS if f not in p
            )
            print(
                f"Schema migration note: dataset_version is 1.1.2 (legacy); "
                f"reviewer-specific asymmetry flags absent in {flag_slots_missing} field slots — "
                f"fields added to the generator schema in Rev 1.1.3; existing dataset "
                f"remains at version 1.1.2 because it has not yet been deliberately "
                f"regenerated under the 1.1.3 schema (design doc §5.3)"
            )
            print("Schema: is_asymmetric used, dataset_version 1.1.2, all annotation fields unpopulated")
        elif version == "1.1.3":
            print(
                "Schema validation: dataset_version is 1.1.3 (current); "
                "both reviewer-specific asymmetry flags verified present and null across all 139 pairs"
            )
            print("Schema: is_asymmetric used, dataset_version 1.1.3, all annotation fields unpopulated")

    print("=" * 60)
    if errors:
        print(f"FAILED: {len(errors)} invariant violation(s):")
        for error in errors:
            print(f"  - {error}")
        return 1

    print(f"OK: all dataset invariants verified at {datetime.now(UTC).isoformat()}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
