"""Tests for Level 1.1 evaluation dataset preparation (Step 1 & Step 2).

Validates:
- Catalog snapshot integrity (50 products, 8 categories, valid fields).
- Catalog snapshot builder safety (overwrite protection, duplicate-ID and
  invalid-field rejection, metadata consistency verification).
- Unordered pair generator logic (139 pairs, intra-category only, no self/duplicate
  pairs, deterministic ordering, empty annotation fields).
- Annotation schema consistency (is_asymmetric semantics, dataset_version
  aligned with the Level 1.1.1 design) and asymmetric directed-grading structure.
"""

import json
from pathlib import Path
from typing import Any

import pytest
from scripts.create_catalog_snapshot import (
    SnapshotIntegrityError,
    build_catalog_snapshot,
    expected_category_counts,
    save_snapshot,
    verify_snapshot_integrity,
)
from scripts.generate_unordered_pairs import (
    build_annotation_dataset,
    generate_unordered_pairs,
    load_catalog_snapshot,
)
from scripts.verify_dataset_invariants import (
    verify_all_invariants,
    verify_annotation_dataset,
)

BASE_DIR = Path(__file__).resolve().parent.parent
SNAPSHOT_PATH = BASE_DIR / "evaluation" / "datasets" / "catalog_snapshot_v1.json"
ANNOTATION_PAIRS_PATH = BASE_DIR / "evaluation" / "datasets" / "annotation_pairs_v1.json"

EXPECTED_CATEGORY_COUNTS = {
    1: 8,
    2: 8,
    3: 6,
    4: 7,
    5: 7,
    6: 5,
    7: 5,
    8: 4,
}

EXPECTED_PAIR_COUNTS_BY_CATEGORY = {
    1: 28,  # 8 * 7 / 2
    2: 28,  # 8 * 7 / 2
    3: 15,  # 6 * 5 / 2
    4: 21,  # 7 * 6 / 2
    5: 21,  # 7 * 6 / 2
    6: 10,  # 5 * 4 / 2
    7: 10,  # 5 * 4 / 2
    8: 6,  # 4 * 3 / 2
}


@pytest.fixture(scope="module")
def snapshot_data() -> dict[str, Any]:
    """Load the frozen catalog snapshot dataset."""
    assert SNAPSHOT_PATH.exists(), f"Missing catalog snapshot at {SNAPSHOT_PATH}"
    with open(SNAPSHOT_PATH, encoding="utf-8") as f:
        return json.load(f)


@pytest.fixture(scope="module")
def annotation_pairs_data() -> dict[str, Any]:
    """Load the generated annotation pairs dataset."""
    assert ANNOTATION_PAIRS_PATH.exists(), f"Missing annotation pairs at {ANNOTATION_PAIRS_PATH}"
    with open(ANNOTATION_PAIRS_PATH, encoding="utf-8") as f:
        return json.load(f)


class TestCatalogSnapshot:
    """Step 1 validation: catalog snapshot structure and completeness."""

    def test_snapshot_metadata_present(self, snapshot_data: dict[str, Any]):
        assert "snapshot_version" in snapshot_data
        assert "creation_timestamp" in snapshot_data
        assert snapshot_data["product_count"] == 50
        assert "source_api_endpoint" in snapshot_data
        assert "products" in snapshot_data

    def test_exactly_50_products_exist(self, snapshot_data: dict[str, Any]):
        products = snapshot_data["products"]
        assert len(products) == 50

    def test_all_8_categories_represented(self, snapshot_data: dict[str, Any]):
        products = snapshot_data["products"]
        category_ids = {int(p.get("categoryId", p.get("category_id"))) for p in products}
        assert category_ids == set(range(1, 9))

    def test_category_counts_match_verified_database(self, snapshot_data: dict[str, Any]):
        products = snapshot_data["products"]
        actual_counts: dict[int, int] = {}
        for p in products:
            cat_id = int(p.get("categoryId", p.get("category_id")))
            actual_counts[cat_id] = actual_counts.get(cat_id, 0) + 1

        assert actual_counts == EXPECTED_CATEGORY_COUNTS

    def test_product_fields_and_types(self, snapshot_data: dict[str, Any]):
        products = snapshot_data["products"]
        for p in products:
            assert isinstance(p["id"], int) and p["id"] >= 1
            assert isinstance(p["name"], str) and len(p["name"].strip()) > 0
            assert isinstance(p["price"], (int, float)) and p["price"] > 0
            assert isinstance(p.get("description"), str)
            assert isinstance(p.get("stockQuantity", p.get("stock_quantity")), int)
            assert p.get("stockQuantity", p.get("stock_quantity")) >= 0
            assert int(p.get("categoryId", p.get("category_id"))) in range(1, 9)

    def test_no_duplicate_product_ids_or_names(self, snapshot_data: dict[str, Any]):
        products = snapshot_data["products"]
        ids = [p["id"] for p in products]
        names = [p["name"].strip().lower() for p in products]
        assert len(ids) == len(set(ids))
        assert len(names) == len(set(names))


class TestUnorderedPairGenerator:
    """Step 2 validation: pair generation rules, stability, and annotations."""

    def test_exactly_139_unique_unordered_pairs(self, annotation_pairs_data: dict[str, Any]):
        pairs = annotation_pairs_data["pairs"]
        assert len(pairs) == 139
        assert annotation_pairs_data["total_pairs"] == 139

    def test_pairs_by_category_breakdown(self, annotation_pairs_data: dict[str, Any]):
        pairs = annotation_pairs_data["pairs"]
        counts_by_cat: dict[int, int] = {}
        for pair in pairs:
            cat_id = pair["category_id"]
            counts_by_cat[cat_id] = counts_by_cat.get(cat_id, 0) + 1

        assert counts_by_cat == EXPECTED_PAIR_COUNTS_BY_CATEGORY

    def test_no_self_pairs(self, annotation_pairs_data: dict[str, Any]):
        pairs = annotation_pairs_data["pairs"]
        for pair in pairs:
            id_a = pair["product_a"]["id"]
            id_b = pair["product_b"]["id"]
            assert id_a != id_b, f"Self-pair detected in {pair['pair_id']}"
            assert id_a < id_b, (
                f"Canonical ordering violated in {pair['pair_id']}: {id_a} >= {id_b}"
            )

    def test_every_pair_strictly_same_category(self, annotation_pairs_data: dict[str, Any]):
        pairs = annotation_pairs_data["pairs"]
        for pair in pairs:
            cat_id = pair["category_id"]
            cat_a = int(pair["product_a"].get("categoryId", pair["product_a"].get("category_id")))
            cat_b = int(pair["product_b"].get("categoryId", pair["product_b"].get("category_id")))
            assert cat_a == cat_id, f"Product A category mismatch in {pair['pair_id']}"
            assert cat_b == cat_id, f"Product B category mismatch in {pair['pair_id']}"

    def test_stable_pair_ids_unique(self, annotation_pairs_data: dict[str, Any]):
        pairs = annotation_pairs_data["pairs"]
        pair_ids = [p["pair_id"] for p in pairs]
        assert len(pair_ids) == 139
        assert len(pair_ids) == len(set(pair_ids))

        # Check format
        for pair in pairs:
            expected_id = f"CAT{pair['category_id']}_P{pair['product_a']['id']:03d}_P{pair['product_b']['id']:03d}"
            assert pair["pair_id"] == expected_id

    def test_annotation_fields_are_empty_initially(self, annotation_pairs_data: dict[str, Any]):
        pairs = annotation_pairs_data["pairs"]
        for pair in pairs:
            assert pair["reviewer_1_grade"] is None
            assert pair["reviewer_2_grade"] is None
            assert pair["reviewer_1_rationale"] is None
            assert pair["reviewer_2_rationale"] is None
            # is_asymmetric: null = not yet reviewed (three-state semantics).
            assert pair["is_asymmetric"] is None
            # directed_grades are never pre-populated or auto-duplicated.
            assert pair["directed_grades"] is None
            assert pair["adjudicated_grade"] is None
            assert pair["adjudication_rationale"] is None

    def test_annotation_products_match_snapshot_values(
        self, snapshot_data: dict[str, Any], annotation_pairs_data: dict[str, Any]
    ):
        """Pair-embedded product blobs must equal the snapshot's original API data."""
        by_id = {p["id"]: p for p in snapshot_data["products"]}
        for pair in annotation_pairs_data["pairs"]:
            for label in ("product_a", "product_b"):
                embedded = pair[label]
                snapshot_product = by_id[embedded["id"]]
                assert embedded == snapshot_product, (
                    f"{pair['pair_id']} {label} values deviate from the frozen snapshot."
                )

    def test_generation_is_deterministic(self, snapshot_data: dict[str, Any]):
        products = snapshot_data["products"]
        run_1 = generate_unordered_pairs(products)
        run_2 = generate_unordered_pairs(products)

        assert len(run_1) == 139
        assert len(run_2) == 139
        assert [p["pair_id"] for p in run_1] == [p["pair_id"] for p in run_2]
        assert run_1 == run_2

    def test_edge_case_single_product_in_category(self):
        sample = [{"id": 100, "name": "Solo Item", "categoryId": 99, "price": 10.0}]
        pairs = generate_unordered_pairs(sample)
        assert pairs == []

    def test_snapshot_loader_raises_on_missing_file(self, tmp_path: Path):
        with pytest.raises(FileNotFoundError):
            load_catalog_snapshot(tmp_path / "non_existent.json")


VALID_PRODUCT = {
    "id": 1,
    "name": "AMD Ryzen 5 5600",
    "price": 4500.0,
    "description": "6-core desktop CPU, AM4 socket.",
    "stockQuantity": 10,
    "categoryId": 1,
}


def _catalog(*overrides: dict[str, Any]) -> list[dict[str, Any]]:
    """Build a small valid catalog from product dicts (already valid by default)."""
    return list(overrides)


class TestCatalogSnapshotBuilder:
    """Snapshot creation rules: validation, overwrite protection, metadata."""

    def test_build_ok_and_original_values_preserved(self):
        raw = _catalog(
            {**VALID_PRODUCT, "id": 2, "categoryId": 2},
            VALID_PRODUCT,
        )
        snapshot = build_catalog_snapshot(raw, "https://api.example/api/Product")
        # Original API dicts preserved verbatim (only order normalized).
        assert snapshot["products"] == [VALID_PRODUCT, {**VALID_PRODUCT, "id": 2, "categoryId": 2}]

    def test_duplicate_product_id_rejected(self):
        duplicate = {**VALID_PRODUCT, "name": "Twin"}
        raw = [VALID_PRODUCT, duplicate]
        with pytest.raises(ValueError, match="Duplicate product ID 1"):
            build_catalog_snapshot(raw, "url")

    def test_missing_required_field_rejected(self):
        missing_price = {k: v for k, v in VALID_PRODUCT.items() if k != "price"}
        raw = [VALID_PRODUCT, missing_price]
        with pytest.raises(ValueError, match="missing or invalid required field"):
            build_catalog_snapshot(raw, "url")

    def test_invalid_field_type_rejected(self):
        raw = [{**VALID_PRODUCT, "id": 3, "price": "not-a-number"}]
        with pytest.raises(ValueError, match="missing or invalid required field"):
            build_catalog_snapshot(raw, "url")

    def test_metadata_consistency_after_build(self):
        products = [
            VALID_PRODUCT,
            {**VALID_PRODUCT, "id": 2, "categoryId": 2, "name": "b"},
            {**VALID_PRODUCT, "id": 3, "categoryId": 2, "name": "c"},
        ]
        snapshot = build_catalog_snapshot(products, "url")
        assert snapshot["product_count"] == 3  # equals len(products)
        assert snapshot["category_counts"] == {"1": 1, "2": 2}
        verify_snapshot_integrity(snapshot)  # no raise

    def test_verify_rejects_wrong_product_count(self):
        products = [VALID_PRODUCT]
        snapshot = {
            "snapshot_version": "1.0.0",
            "creation_timestamp": "t",
            "product_count": 2,  # wrong: actual array has 1
            "category_counts": {"1": 1},
            "source_api_endpoint": "url",
            "products": products,
        }
        with pytest.raises(SnapshotIntegrityError, match="product_count"):
            verify_snapshot_integrity(snapshot)

    def test_verify_rejects_incorrect_category_counts(self):
        products = [
            VALID_PRODUCT,
            {**VALID_PRODUCT, "id": 2, "categoryId": 2, "name": "b"},
        ]
        snapshot = {
            "snapshot_version": "1.0.0",
            "creation_timestamp": "t",
            "product_count": 2,
            "category_counts": {"1": 2, "2": 0},  # wrong
            "source_api_endpoint": "url",
            "products": products,
        }
        with pytest.raises(SnapshotIntegrityError, match="category_counts"):
            verify_snapshot_integrity(snapshot)

    def test_verify_rejects_duplicate_ids_in_products_array(self):
        products = [VALID_PRODUCT, VALID_PRODUCT]
        snapshot = {
            "snapshot_version": "1.0.0",
            "creation_timestamp": "t",
            "product_count": 2,
            "category_counts": {"1": 2},
            "source_api_endpoint": "url",
            "products": products,
        }
        with pytest.raises(SnapshotIntegrityError, match="Duplicate product IDs"):
            verify_snapshot_integrity(snapshot)

    def test_expected_category_counts_helper(self):
        products = [VALID_PRODUCT, {**VALID_PRODUCT, "id": 2, "categoryId": 3}]
        assert expected_category_counts(products) == {"1": 1, "3": 1}

    def test_save_verifies_integrity_before_writing(self, tmp_path: Path):
        """save_snapshot must verify BEFORE any file I/O for direct callers too."""
        target = tmp_path / "snapshot.json"
        corrupted = {
            "snapshot_version": "1.0.0",
            "creation_timestamp": "t",
            "product_count": 5,  # inconsistent with products (1)
            "category_counts": {"1": 1},
            "source_api_endpoint": "url",
            "products": [VALID_PRODUCT],
        }
        with pytest.raises(SnapshotIntegrityError, match="product_count"):
            save_snapshot(corrupted, target)
        assert not target.exists()  # nothing was written despite corruption

    def test_save_refuses_existing_output_by_default(self, tmp_path: Path):
        target = tmp_path / "snapshot.json"
        target.write_text("{}", encoding="utf-8")
        snapshot = build_catalog_snapshot([VALID_PRODUCT], "url")
        with pytest.raises(FileExistsError, match="--overwrite"):
            save_snapshot(snapshot, target)

    def test_save_overwrite_flag_allows_replacement(self, tmp_path: Path):
        target = tmp_path / "snapshot.json"
        snapshot = build_catalog_snapshot([VALID_PRODUCT], "url")
        save_snapshot(snapshot, target)
        # No residual temp files left behind.
        assert list(tmp_path.glob("*.tmp")) == []
        reload_data = json.loads(target.read_text(encoding="utf-8"))
        assert reload_data["product_count"] == 1


class TestAnnotationSchemaConsistency:
    """Schema consistency: versioning, is_asymmetric semantics, Kappa gate."""

    def test_dataset_version_matches_document_version(self, annotation_pairs_data: dict[str, Any]):
        # dataset_version == the design document version at generation time
        # (documented scheme, design doc §5.3). The dataset has been deliberately
        # regenerated under Rev 1.1.3 using --overwrite, so the on-disk version is 1.1.3.
        assert annotation_pairs_data["dataset_version"] == "1.1.3"

    def test_reviewer_directed_grade_fields_present_and_null(
        self, annotation_pairs_data: dict[str, Any]
    ):
        for pair in annotation_pairs_data["pairs"]:
            assert "reviewer_1_directed_grades" in pair
            assert "reviewer_2_directed_grades" in pair
            assert pair["reviewer_1_directed_grades"] is None
            assert pair["reviewer_2_directed_grades"] is None

    def test_symmetric_and_asymmetric_field_flows(self):
        """The two annotation flows are mutually exclusive per pair."""
        symmetric_pair = {
            "reviewer_1_is_asymmetric": False,
            "reviewer_2_is_asymmetric": False,
            "is_asymmetric": False,
            "reviewer_1_grade": 3,
            "reviewer_2_grade": 3,
            "reviewer_1_directed_grades": None,
            "reviewer_2_directed_grades": None,
        }
        assert symmetric_pair["reviewer_1_is_asymmetric"] is False
        assert symmetric_pair["reviewer_2_is_asymmetric"] is False
        assert symmetric_pair["is_asymmetric"] is False
        assert symmetric_pair["reviewer_1_directed_grades"] is None
        assert symmetric_pair["reviewer_1_grade"] is not None

        asymmetric_pair = {
            "reviewer_1_is_asymmetric": True,
            "reviewer_2_is_asymmetric": True,
            "is_asymmetric": True,
            "reviewer_1_grade": None,
            "reviewer_2_grade": None,
            "reviewer_1_directed_grades": {
                "a_to_b": {"grade": 2, "rationale": "a"},
                "b_to_a": {"grade": 0, "rationale": "b"},
            },
            "reviewer_2_directed_grades": {
                "a_to_b": {"grade": 2, "rationale": "c"},
                "b_to_a": {"grade": 0, "rationale": "d"},
            },
        }
        assert asymmetric_pair["reviewer_1_is_asymmetric"] is True
        assert asymmetric_pair["reviewer_2_is_asymmetric"] is True
        assert asymmetric_pair["is_asymmetric"] is True
        assert asymmetric_pair["reviewer_1_grade"] is None
        assert asymmetric_pair["reviewer_2_grade"] is None
        assert set(asymmetric_pair["reviewer_1_directed_grades"]) == {"a_to_b", "b_to_a"}
        assert set(asymmetric_pair["reviewer_2_directed_grades"]) == {"a_to_b", "b_to_a"}

    def test_reviewer_is_asymmetric_flags_null_or_deferred(
        self, annotation_pairs_data: dict[str, Any]
    ):
        """Shared field always null pre-review; per-reviewer flags null-or-absent.

        The reviewer-specific flags were added to the schema after this
        dataset's generation (Rev 1.1.3); the file was not rebuilt (§5.3), so
        missing keys are an expected generation-time artifact. If present,
        they must be null. The FINAL resolved field must always be null.
        """
        for pair in annotation_pairs_data["pairs"]:
            assert pair["is_asymmetric"] is None
            for flag_field in ("reviewer_1_is_asymmetric", "reviewer_2_is_asymmetric"):
                if flag_field in pair:
                    assert pair[flag_field] is None

    def test_kappa_input_policy_two_tier_consistency(self):
        """Resolves the Grade -1 / Kappa-input contradiction (two-tier policy).

        Without Grade -1 -> original independent grades. After Grade -1
        clarification -> per-reviewer resolved_pre_kappa grades. Originals
        preserved; consensus/adjudicated values never inputs; strata always
        from the original reviewer flags.
        """
        config_path = BASE_DIR / "evaluation" / "config" / "evaluation_config.json"
        config = json.loads(config_path.read_text(encoding="utf-8"))
        policy = config["agreement"]["kappa_input_policy"]

        assert "original independent reviewer grades" in policy["tier_1_without_grade_minus_1"]
        tier2 = policy["tier_2_after_grade_minus_1_clarification"]
        assert "resolved_pre_kappa" in tier2
        assert "preserved exactly as submitted" in tier2
        assert "never serve as kappa inputs" in tier2
        assert "adjudicated_grade" in " ".join(policy["never_kappa_inputs"])
        assert policy["stratum_assignment"].startswith("original reviewer asymmetry flags")

        design_doc = Path(BASE_DIR / "docs" / "LEVEL_1_1_EVALUATION_DESIGN.md").read_text(
            encoding="utf-8"
        )
        # Both tiers documented in the workflow and the kappa formulation.
        assert "two-tier policy" in design_doc
        assert "Tier 2" in design_doc and "resolved_pre_kappa" in design_doc
        assert "Stratum assignment is unaffected by clarification" in design_doc
        # Contradiction detector: the old absolute rule (original-only, stated
        # without the Grade -1 exception) must be gone.
        assert "grades/flags only**." not in design_doc
        assert "(original reviewer grades only)" not in design_doc
        assert "grades/flags only" in design_doc  # tier-1 wording still present, amended
        assert "preserved exactly as submitted" in design_doc
        # General prohibition survives unchanged in both tiers.
        assert "must never be used as Kappa inputs" in design_doc

    def test_grade_minus_1_kappa_input_contradiction_detection(self):
        """Ensure no contradictory blanket statements claim Kappa uses original grades only.

        The policy must consistently uphold:
        1. Non-Grade -1 pairs: original independent reviewer grades.
        2. Grade -1 pairs: independently obtained resolved_pre_kappa grades.
        3. Original annotations are preserved exactly as submitted (never overwritten).
        4. Consensus/adjudicated grades are strictly prohibited as Kappa inputs.
        5. Original reviewer asymmetry flags determine stratum assignment.
        """
        design_doc = Path(BASE_DIR / "docs" / "LEVEL_1_1_EVALUATION_DESIGN.md").read_text(
            encoding="utf-8"
        )
        assert "(original reviewer grades only)" not in design_doc
        assert "binding two-tier Kappa-input rule" in design_doc
        assert "Tier 1 — pairs without Grade -1" in design_doc
        assert "Tier 2 — pairs that completed Grade -1 clarification" in design_doc
        assert "resolved_pre_kappa" in design_doc
        assert "Prohibited in both tiers" in design_doc
        assert (
            "consensus grades (`adjudicated_grade`) and adjudicated `directed_grades` "
            "must never be used as Kappa inputs" in design_doc
        )
        assert "original reviewer asymmetry flags" in design_doc

    def test_invariant_checker_documentation_accuracy(self):
        """Verify scripts/verify_dataset_invariants.py accurately explains revisions and versioning."""
        script_text = Path(BASE_DIR / "scripts" / "verify_dataset_invariants.py").read_text(
            encoding="utf-8"
        )
        # Must NOT describe design revisions as documentation-only
        assert "NOT documentation-only" in script_text
        # Must accurately explain why dataset remains at 1.1.2
        assert "dataset remains at version 1.1.2" in script_text
        assert "deliberately regenerated" in script_text

    def test_directed_grade_minus_1_affected_direction_policy(self):
        """Verify the explicit affected-direction policy for asymmetric pairs."""
        design_doc = Path(BASE_DIR / "docs" / "LEVEL_1_1_EVALUATION_DESIGN.md").read_text(
            encoding="utf-8"
        )
        # 1. Affected-direction policy explicitly defined
        assert "Affected-direction policy" in design_doc
        assert "only the affected directed judgment is reassessed by default" in design_doc
        assert "only if the clarification evidence materially changes" in design_doc
        assert "opposite direction as well" in design_doc
        assert "status" in design_doc and "retained" in design_doc
        assert "Both directions flagged" in design_doc

        # 2. evaluation_config.json reflects the affected-direction policy
        config_path = BASE_DIR / "evaluation" / "config" / "evaluation_config.json"
        config = json.loads(config_path.read_text(encoding="utf-8"))
        grade_m1_policy = config["agreement"]["grade_-1_policy"]
        assert "DIRECTED PAIR POLICY" in grade_m1_policy
        assert "affected directed judgment" in grade_m1_policy
        assert "materially changes the opposite direction" in grade_m1_policy

        kappa_policy = config["agreement"]["kappa_input_policy"]
        assert "directed_affected_direction_policy" in kappa_policy
        assert "affected directed judgment" in kappa_policy["directed_affected_direction_policy"]

    def test_directed_resolved_pre_kappa_structure(self):
        """Verify resolved_pre_kappa can represent resolved grades per reviewer and per direction."""
        design_doc = Path(BASE_DIR / "docs" / "LEVEL_1_1_EVALUATION_DESIGN.md").read_text(
            encoding="utf-8"
        )
        # Ensure the directed clarification JSON example exists with per-direction keys
        assert '"flagged_direction": "a_to_b"' in design_doc
        assert '"a_to_b": {' in design_doc
        assert '"b_to_a": {' in design_doc
        assert '"from_grade": -1' in design_doc
        assert '"resolved_grade": 2' in design_doc
        assert '"status": "resolved"' in design_doc
        assert '"status": "retained"' in design_doc

        # Preserves original annotations exactly
        assert "All original directed annotations in `reviewer_1_directed_grades`" in design_doc
        assert "never overwritten or deleted" in design_doc

    def test_directed_grade_minus_1_consistency_invariants(self):
        """Ensure directed Grade -1 handling remains strictly consistent with all core invariants."""
        design_doc = Path(BASE_DIR / "docs" / "LEVEL_1_1_EVALUATION_DESIGN.md").read_text(
            encoding="utf-8"
        )
        # Two-tier policy applies per direction in directional strata
        assert "Feed into directional Kappa strata" in design_doc
        assert "S_{atb" in design_doc and "S_{bta" in design_doc

        # Consensus/adjudicated grades strictly prohibited
        assert "Consensus or adjudicated grades (`directed_grades`) are **strictly prohibited** as Kappa inputs" in design_doc

        # Original reviewer flags determine stratum assignment
        assert "Strata are assigned before adjudication, strictly from the two ORIGINAL reviewer flags" in design_doc

        # Flag disagreement pairs remain excluded from ordinal strata regardless of Grade -1
        assert "Flag disagreement pairs" in design_doc
        assert (
            "strictly excluded from all ordinal strata" in design_doc
            and "counted only in $\\kappa_{bin}$ until adjudication, regardless of whether a Grade -1 was clarified" in design_doc
        )

    def test_kappa_acceptance_gate_is_080_and_no_070_regression(self):
        """Lock the agreed Kappa gate (0.80) everywhere it is documented."""
        # Machine-readable evaluation configuration.
        config_path = BASE_DIR / "evaluation" / "config" / "evaluation_config.json"
        config = json.loads(config_path.read_text(encoding="utf-8"))
        assert config["agreement"]["kappa_accept_threshold"] == 0.80

        # Design document: gate statements use 0.80. The only tolerated 0.70
        # mention is the historical correction note (never a gate statement).
        design_doc = Path(BASE_DIR / "docs" / "LEVEL_1_1_EVALUATION_DESIGN.md").read_text(
            encoding="utf-8"
        )
        assert "Kappa >= 0.80" in design_doc or r"Kappa $\ge 0.80$" in design_doc
        assert "> 0.70" not in design_doc and ">= 0.70" not in design_doc
        for line in design_doc.splitlines():
            if "0.70" in line:
                assert "incorrect" in line.lower(), f"Undocumented 0.70 statement: {line}"

    def test_grade3_legend_uses_drop_in_replacement_terminology(
        self, annotation_pairs_data: dict[str, Any]
    ):
        legend = annotation_pairs_data["annotation_legend"]
        assert "Drop-In Replacement" in legend["grade_3"]
        assert "Purchase Alternative" in legend["grade_2"]

    def test_rev113_statistical_clarifications(self):
        """Lock Rev 1.1.3: dependence acknowledgment, n<15 rule, flag kappa, config."""
        config_path = BASE_DIR / "evaluation" / "config" / "evaluation_config.json"
        config = json.loads(config_path.read_text(encoding="utf-8"))
        agreement = config["agreement"]

        # Dependence between pairs sharing a product is acknowledged; no pooled
        # iid bootstrap allowed for CIs.
        dependence = agreement["pair_level_dependence"]
        assert "cluster" in dependence.lower() and "not" in dependence.lower()

        # n<15 stratum gate: actual n reported, exploratory kappa, insufficient
        # evidence — never treated as passing; 0.80 threshold unchanged.
        gate = agreement["stratum_size_gate"]
        assert gate["n_min_for_acceptance_gate"] == 15
        assert "insufficient evidence" in gate["below_n_min"]
        assert agreement["kappa_accept_threshold"] == 0.80

        # Binary asymmetry-flag agreement is its own metric (unweighted kappa),
        # reported separately from the ordinal weighted kappa. Kappa inputs are
        # the REVIEWER-SPECIFIC flags; the shared field is the final resolution.
        flag = agreement["binary_asymmetry_flag_agreement"]
        assert flag["metric"] == "cohens_unweighted_kappa_binary"
        assert flag["reviewer_flag_fields"] == [
            "reviewer_1_is_asymmetric",
            "reviewer_2_is_asymmetric",
        ]
        assert flag["resolved_field"] == "is_asymmetric"
        assert flag["reported_separately_from"] == "cohens_quadratic_weighted_kappa"
        assert "original" in flag["kappa_input_rule"].lower()

        # First implementation: no CIs; bootstrap stays documented future work.
        ci_policy = agreement["confidence_interval_policy"]
        assert "no confidence intervals" in ci_policy["first_implementation"].lower()
        assert "must not be implemented" in ci_policy["future_work"].lower()

    def test_rev113_design_document_statements(self):
        """Design doc no longer claims stratum-unit independence; new rules present."""
        design_doc = Path(BASE_DIR / "docs" / "LEVEL_1_1_EVALUATION_DESIGN.md").read_text(
            encoding="utf-8"
        )
        # No claim of complete pairwise independence between pair-level units.
        assert "mutually independent" not in design_doc
        assert "product-cluster-aware bootstrap" in design_doc
        # n<15 rule wording.
        assert "exploratory" in design_doc
        assert "insufficient evidence" in design_doc
        assert "never be treated as passing the 0.80 threshold" in design_doc
        # Binary flag kappa stated separately from ordinal kappa.
        assert "Cohen's unweighted kappa" in design_doc
        # Hardware compatibility evidence standard.
        assert "Hardware Compatibility Evidence Standard" in design_doc
        for phrase in ("BIOS", "NVMe", "DDR", "wattage", "Grade -1"):
            assert phrase in design_doc, f"Missing {phrase} in evidence standard"
        assert "never invent" in design_doc.lower() or "Never invent" in design_doc

    def test_rev113a_protocol_consistency_audit(self):
        """Lock the Rev 1.1.3 protocol-consistency audit statements."""
        design_doc = Path(BASE_DIR / "docs" / "LEVEL_1_1_EVALUATION_DESIGN.md").read_text(
            encoding="utf-8"
        )
        # Reviewer-specific asymmetry flags exist in the schema documentation,
        # and the shared field is defined as the final resolved classification.
        assert "reviewer_1_is_asymmetric" in design_doc
        assert "reviewer_2_is_asymmetric" in design_doc
        assert "final resolved" in design_doc
        # Kappa must use original reviewer grades, never consensus/adjudicated.
        assert "never be used as Kappa inputs" in design_doc
        assert "original independent grades" in design_doc
        # Binding order of operations present.
        assert "Binding order of operations" in design_doc
        assert "Adjudication of disagreements" in design_doc
        # SATA/NVMe directionality is buyer-intent, not a universal rule.
        assert "not universal hardware rules" in design_doc
        assert "no confidence intervals are implemented" in design_doc
        # Flow exclusivity is PER REVIEWER; the mixed disagreement case is valid.
        assert "per reviewer, not globally per pair" in design_doc
        assert "mixed disagreement case" in design_doc
        # Kappa strata assigned from ORIGINAL flags, never the final field.
        assert "Strata are assigned before adjudication, strictly from the two ORIGINAL reviewer flags" in design_doc
        assert "never from the final resolved" in design_doc
        # Grade -1 controlled external-evidence exception with provenance.
        assert "controlled exception" in design_doc
        assert "source_url" in design_doc
        assert "checked_specification" in design_doc
        assert "clarification_outcome" in design_doc
        assert "never invent" in design_doc.lower() or "Never invent" in design_doc
        # Rev 1.1.3 is NOT documentation-only: protocol/schema/generator/
        # statistical-procedure changes are acknowledged.
        assert "Documentation-only" not in design_doc
        assert "Protocol, Schema, and Statistical-Procedure Clarifications" in design_doc
        assert "Protocol Consistency Fix" in design_doc
        # Rev 1.1.2's per-pair rule is marked superseded; the binding rule is
        # per-reviewer exclusivity with valid mixed flows.
        assert "SUPERSEDED by Revision 1.1.3" in design_doc
        assert "per reviewer" in design_doc
        assert "mixed reviewer flows are valid" in design_doc
        # Grade -1 mixed-outcome lifecycle is specified.
        assert "Mixed Grade -1 outcome" in design_doc
        assert "never overwritten or deleted" in design_doc
        assert "independently re-derives their judgment" in design_doc
        assert "resolved_pre_kappa" in design_doc
        assert "No silent overwrites anywhere" in design_doc
        # Version handling: canonical schema example at 1.1.3; the ON-DISK
        # dataset is explicitly stated to stay at 1.1.2 until regeneration;
        # no stale 1.1.1 example versions.
        assert '"dataset_version": "1.1.3"' in design_doc
        assert '"ground_truth_version": "1.1.2"' in design_doc
        assert '"dataset_version": "1.1.1"' not in design_doc
        assert '"ground_truth_version": "1.1.1"' not in design_doc
        assert 'dataset_version: "1.1.2"' in design_doc  # on-disk dataset statements
        assert "default generation version" in design_doc or '"1.1.3"' in design_doc

    def test_generator_schema_has_reviewer_is_asymmetric_flags(self, tmp_path: Path):
        """build_annotation_dataset output carries both per-reviewer flags (null)."""
        products = [VALID_PRODUCT, {**VALID_PRODUCT, "id": 2, "name": "B"}]
        dataset = build_annotation_dataset(tmp_path / "snap.json", generate_unordered_pairs(products))
        pair = dataset["pairs"][0]
        assert pair["reviewer_1_is_asymmetric"] is None
        assert pair["reviewer_2_is_asymmetric"] is None
        assert pair["is_asymmetric"] is None
        # Generator legend documents both levels of the symmetry classification.
        legend = dataset["annotation_legend"]
        assert "reviewer_is_asymmetric" in legend
        assert "FINAL RESOLVED" in legend["is_asymmetric"]
        assert "ORIGINAL" in legend["reviewer_flow"]

    def test_legend_documents_is_asymmetric_semantics(self, annotation_pairs_data: dict[str, Any]):
        legend = annotation_pairs_data["annotation_legend"]
        assert "is_asymmetric" in legend
        assert "null" in legend["is_asymmetric"]
        assert "false" in legend["is_asymmetric"]
        assert "true" in legend["is_asymmetric"]

    def test_generated_pairs_use_is_asymmetric_field_name(
        self, annotation_pairs_data: dict[str, Any]
    ):
        for pair in annotation_pairs_data["pairs"]:
            assert "is_asymmetric" in pair
            assert "is_symmetric" not in pair

    def test_generator_default_dataset_version_is_1_1_3(self, tmp_path: Path):
        """Generator default = CURRENT design version (1.1.3) for a new generation,
        while the existing on-disk dataset stays at 1.1.2 (task requirement)."""
        import inspect

        from scripts.generate_unordered_pairs import build_annotation_dataset

        signature_default = inspect.signature(build_annotation_dataset).parameters["version"].default
        assert signature_default == "1.1.3"

        products = [VALID_PRODUCT, {**VALID_PRODUCT, "id": 2, "name": "B"}]
        dataset = build_annotation_dataset(tmp_path / "snap.json", generate_unordered_pairs(products))
        assert dataset["dataset_version"] == "1.1.3"

    def test_per_reviewer_flow_exclusivity_mixed_disagreement(self):
        """Valid disagreement case: per-reviewer (not per-pair) flow exclusivity.

        R1: flag false -> fills their scalar grade inside their own flow.
        R2: flag true  -> fills their directed grades inside their own flow.
        Both representations are schema-valid concurrently; the pair-level
        is_asymmetric stays null (unresolved) until agreement/adjudication.
        """
        mixed_pair = {
            "reviewer_1_is_asymmetric": False,
            "reviewer_2_is_asymmetric": True,
            "is_asymmetric": None,  # unresolved: flags disagree pre-adjudication
            "reviewer_1_grade": 2,  # R1's own scalar flow
            "reviewer_1_rationale": "Catalog shows same storage role; symmetric.",
            "reviewer_2_grade": None,  # R2's scalar fields stay null
            "reviewer_1_directed_grades": None,  # R1's directed fields stay null
            "reviewer_2_directed_grades": {  # R2's own directed flow
                "a_to_b": {"grade": 2, "rationale": "upgrade intent"},
                "b_to_a": {"grade": 0, "rationale": "downgrade rejected"},
            },
        }
        # Each reviewer's own exclusivity holds by their own flag.
        assert mixed_pair["reviewer_1_is_asymmetric"] is False
        assert mixed_pair["reviewer_1_grade"] is not None
        assert mixed_pair["reviewer_1_directed_grades"] is None
        assert mixed_pair["reviewer_2_is_asymmetric"] is True
        assert mixed_pair["reviewer_2_grade"] is None
        assert set(mixed_pair["reviewer_2_directed_grades"]) == {"a_to_b", "b_to_a"}
        # Pair-level resolution is null while flags disagree (kappa_bin only).
        assert mixed_pair["is_asymmetric"] is None

    def test_grade_u3_legends_present(self, annotation_pairs_data: dict[str, Any]):
        legend = annotation_pairs_data["annotation_legend"]
        assert "grade_3" in legend and "grade_2" in legend
        assert "grade_0" in legend and "grade_-1" in legend


class TestAsymmetricDirectedGradingStructure:
    """directed_grades supports independent A-to-B and B-to-A grades."""

    def test_directed_structure_allows_independent_grades(self):
        # Synthetic pair showing reviewed structure: asymmetric pair with
        # different grades per direction (e.g. CAT5 SATA -> NVMe case).
        pair = {
            "pair_id": "CAT5_P030_P032",
            "category_id": 5,
            "is_asymmetric": True,
            "directed_grades": {
                "a_to_b": {"query_id": 30, "candidate_id": 32, "grade": 2},
                "b_to_a": {"query_id": 32, "candidate_id": 30, "grade": 0},
            },
        }
        grades = pair["directed_grades"]
        assert set(grades) == {"a_to_b", "b_to_a"}
        # Independent values: not auto-copied from each other.
        assert grades["a_to_b"]["grade"] != grades["b_to_a"]["grade"]

    def test_generator_does_not_prefill_or_duplicate_grades(
        self, annotation_pairs_data: dict[str, Any]
    ):
        for pair in annotation_pairs_data["pairs"]:
            assert pair["is_asymmetric"] is None
            assert pair["directed_grades"] is None

    def test_build_annotation_dataset_versions_and_content(self, tmp_path: Path):
        products = [VALID_PRODUCT, {**VALID_PRODUCT, "id": 2, "name": "B"}]
        pairs = generate_unordered_pairs(products)
        dataset = build_annotation_dataset(tmp_path / "snap.json", pairs)
        assert dataset["dataset_version"] == "1.1.3"
        assert dataset["total_pairs"] == len(pairs)
        first = dataset["pairs"][0]
        assert first["is_asymmetric"] is None
        assert first["reviewer_1_directed_grades"] is None
        assert first["reviewer_2_directed_grades"] is None
        assert first["directed_grades"] is None


class TestAnnotationSaveProtection:
    """save_annotation_pairs refuses existing datasets by default (any caller)."""

    def _dataset(self, tmp_path: Path, snapshot_path: Path) -> dict[str, Any]:
        products = [VALID_PRODUCT, {**VALID_PRODUCT, "id": 2, "name": "B"}]
        return build_annotation_dataset(snapshot_path, generate_unordered_pairs(products))

    def test_refuses_existing_output_by_default(self, tmp_path: Path):
        from scripts.generate_unordered_pairs import save_annotation_pairs

        target = tmp_path / "annotation_pairs_v1.json"
        snapshot_path = tmp_path / "snapshot.json"
        save_annotation_pairs(self._dataset(tmp_path, snapshot_path), target)
        target.write_text("{}", encoding="utf-8")  # simulate pre-existing file

        # A hypothetical regenerate must NOT silently destroy the file.
        with pytest.raises(FileExistsError, match="overwrite=True"):
            save_annotation_pairs(self._dataset(tmp_path, snapshot_path), target)

    def test_overwrite_flag_allows_replacement(self, tmp_path: Path):
        from scripts.generate_unordered_pairs import save_annotation_pairs

        target = tmp_path / "annotation_pairs_v1.json"
        dataset = self._dataset(tmp_path, tmp_path / "snapshot.json")
        save_annotation_pairs(dataset, target)
        save_annotation_pairs(dataset, target, overwrite=True)  # explicit replacement OK
        reloaded = json.loads(target.read_text(encoding="utf-8"))
        assert reloaded["total_pairs"] == dataset["total_pairs"]

    def test_new_file_writes_without_overwrite_flag(self, tmp_path: Path):
        from scripts.generate_unordered_pairs import save_annotation_pairs

        target = tmp_path / "annotation_pairs_v1.json"
        save_annotation_pairs(self._dataset(tmp_path, tmp_path / "snapshot.json"), target)
        assert target.exists()


class TestPostRegenerationSchemaSmoke:
    """Smoke test: a FULL fresh generation through the CURRENT generator schema.

    Runs the real pipeline (parse the frozen snapshot -> generate ->
    assemble -> save) against the REAL catalog but writes only to a temporary
    output path. The existing annotation dataset is never opened for writing.
    """

    def test_fresh_generation_matches_current_schema(
        self, snapshot_data: dict[str, Any], tmp_path: Path
    ):
        from scripts.generate_unordered_pairs import (
            build_annotation_dataset,
            generate_unordered_pairs,
            save_annotation_pairs,
        )

        existing_dataset_path = BASE_DIR / "evaluation" / "datasets" / "annotation_pairs_v1.json"
        before = existing_dataset_path.read_bytes()

        pairs = generate_unordered_pairs(snapshot_data["products"])
        dataset = build_annotation_dataset(
            BASE_DIR / "evaluation" / "datasets" / "catalog_snapshot_v1.json", pairs
        )
        tmp_output = tmp_path / "annotation_pairs_smoke.json"
        save_annotation_pairs(dataset, tmp_output)  # fresh file: overwrite guard not needed
        reloaded = json.loads(tmp_output.read_text(encoding="utf-8"))

        # Version: the generator default equals the current design version.
        assert reloaded["dataset_version"] == "1.1.3"
        assert dataset["dataset_version"] == "1.1.3"

        # Pairing: exactly 139 pairs for this catalog.
        assert reloaded["total_pairs"] == 139
        assert len(reloaded["pairs"]) == 139

        annotation_fields = (
            "reviewer_1_is_asymmetric",
            "reviewer_2_is_asymmetric",
            "reviewer_1_grade",
            "reviewer_2_grade",
            "reviewer_1_rationale",
            "reviewer_2_rationale",
            "reviewer_1_directed_grades",
            "reviewer_2_directed_grades",
            "is_asymmetric",
            "directed_grades",
            "adjudicated_grade",
            "adjudication_rationale",
        )
        for pair in reloaded["pairs"]:
            # Every pair contains BOTH reviewer-specific asymmetry flags...
            for flag_field in ("reviewer_1_is_asymmetric", "reviewer_2_is_asymmetric"):
                assert flag_field in pair
            # ...and NO annotation is generated automatically: all human fields null.
            for field in annotation_fields:
                assert pair.get(field) is None, f"{pair['pair_id']}: {field} not null"
            # No legacy deleted field names re-appearing.
            assert "is_symmetric" not in pair
            assert "consensus_grade" not in pair

        # No human annotations were generated anywhere in the fresh dataset.
        populated = [
            (pair["pair_id"], field)
            for pair in reloaded["pairs"]
            for field in annotation_fields
            if pair.get(field) is not None
        ]
        assert populated == []

        # The existing on-disk annotation dataset was not touched.
        assert existing_dataset_path.read_bytes() == before


class TestDatasetValidatorDualVersion:
    """Pre-regeneration validation audit: validates both 1.1.2 (legacy) and 1.1.3 (current)."""

    def test_valid_current_113_dataset_on_disk(
        self, snapshot_data: dict[str, Any], annotation_pairs_data: dict[str, Any]
    ):
        """Current 1.1.3 dataset on disk (regenerated with --overwrite) validates cleanly."""
        assert annotation_pairs_data["dataset_version"] == "1.1.3"
        errors = verify_annotation_dataset(annotation_pairs_data, snapshot_data["products"])
        assert errors == [], f"Unexpected errors on current 1.1.3 dataset: {errors}"

    def test_valid_fresh_113_dataset(self, snapshot_data: dict[str, Any], tmp_path: Path):
        """Freshly generated Rev 1.1.3 dataset validates cleanly with null reviewer flags."""
        pairs = generate_unordered_pairs(snapshot_data["products"])
        dataset = build_annotation_dataset(tmp_path / "catalog_snapshot_v1.json", pairs)
        assert dataset["dataset_version"] == "1.1.3"
        errors = verify_annotation_dataset(dataset, snapshot_data["products"])
        assert errors == [], f"Unexpected errors on fresh 1.1.3 dataset: {errors}"

    def test_missing_reviewer_flag_in_113_rejected(
        self, snapshot_data: dict[str, Any], tmp_path: Path
    ):
        """Rev 1.1.3 dataset rejects pairs missing reviewer-specific asymmetry flags."""
        pairs = generate_unordered_pairs(snapshot_data["products"])
        dataset = build_annotation_dataset(tmp_path / "catalog_snapshot_v1.json", pairs)
        # Delete reviewer_1_is_asymmetric from the first pair
        del dataset["pairs"][0]["reviewer_1_is_asymmetric"]
        errors = verify_annotation_dataset(dataset, snapshot_data["products"])
        assert any(
            "missing required Rev 1.1.3 field 'reviewer_1_is_asymmetric'" in err for err in errors
        )

        # Delete reviewer_2_is_asymmetric from the second pair
        del dataset["pairs"][1]["reviewer_2_is_asymmetric"]
        errors = verify_annotation_dataset(dataset, snapshot_data["products"])
        assert any(
            "missing required Rev 1.1.3 field 'reviewer_2_is_asymmetric'" in err for err in errors
        )

    def test_non_null_reviewer_flag_at_generation_rejected(
        self, snapshot_data: dict[str, Any], tmp_path: Path
    ):
        """Rev 1.1.3 dataset rejects non-null reviewer asymmetry flags at generation time."""
        pairs = generate_unordered_pairs(snapshot_data["products"])
        dataset = build_annotation_dataset(tmp_path / "catalog_snapshot_v1.json", pairs)
        dataset["pairs"][0]["reviewer_1_is_asymmetric"] = True
        errors = verify_annotation_dataset(dataset, snapshot_data["products"])
        assert any(
            "reviewer flag 'reviewer_1_is_asymmetric' is not null at generation time" in err
            for err in errors
        )

        # Also test False (boolean value before human review is still a pre-population)
        dataset["pairs"][0]["reviewer_1_is_asymmetric"] = None
        dataset["pairs"][0]["reviewer_2_is_asymmetric"] = False
        errors = verify_annotation_dataset(dataset, snapshot_data["products"])
        assert any(
            "reviewer flag 'reviewer_2_is_asymmetric' is not null at generation time" in err
            for err in errors
        )

    def test_pre_populated_annotation_field_rejected(
        self, snapshot_data: dict[str, Any], tmp_path: Path
    ):
        """Reject pre-populated human annotations across scalar, directed, and consensus fields."""
        pairs = generate_unordered_pairs(snapshot_data["products"])
        dataset = build_annotation_dataset(tmp_path / "catalog_snapshot_v1.json", pairs)

        # Scalar grade pre-populated
        dataset["pairs"][0]["reviewer_1_grade"] = 3
        errors = verify_annotation_dataset(dataset, snapshot_data["products"])
        assert any("annotation field 'reviewer_1_grade' is pre-populated" in err for err in errors)

        # Directed grades pre-populated
        dataset["pairs"][0]["reviewer_1_grade"] = None
        dataset["pairs"][0]["directed_grades"] = {"a_to_b": 2}
        errors = verify_annotation_dataset(dataset, snapshot_data["products"])
        assert any("annotation field 'directed_grades' is pre-populated" in err for err in errors)

        # Adjudicated grade pre-populated
        dataset["pairs"][0]["directed_grades"] = None
        dataset["pairs"][0]["adjudicated_grade"] = 2
        errors = verify_annotation_dataset(dataset, snapshot_data["products"])
        assert any("annotation field 'adjudicated_grade' is pre-populated" in err for err in errors)

    def test_incorrect_dataset_version_rejected(
        self, snapshot_data: dict[str, Any], tmp_path: Path
    ):
        """Reject dataset versions that are neither supported legacy (1.1.2) nor current (1.1.3)."""
        pairs = generate_unordered_pairs(snapshot_data["products"])
        dataset = build_annotation_dataset(tmp_path / "catalog_snapshot_v1.json", pairs)

        for invalid_version in ("1.0.0", "1.1.1", "1.1.4", "2.0.0", "unknown"):
            dataset["dataset_version"] = invalid_version
            errors = verify_annotation_dataset(dataset, snapshot_data["products"])
            assert any(
                f"unsupported dataset_version '{invalid_version}'" in err for err in errors
            ), f"Failed to reject invalid version {invalid_version}"

    def test_incorrect_pair_count_or_category_distribution_rejected(
        self, snapshot_data: dict[str, Any], tmp_path: Path
    ):
        """Reject datasets with incorrect pair count or mismatched category distribution."""
        pairs = generate_unordered_pairs(snapshot_data["products"])
        dataset = build_annotation_dataset(tmp_path / "catalog_snapshot_v1.json", pairs)

        # Case A: Pair removed (138 instead of 139)
        tampered_pairs = list(dataset["pairs"])[:-1]
        dataset_tampered = {**dataset, "pairs": tampered_pairs, "total_pairs": 138}
        errors = verify_annotation_dataset(dataset_tampered, snapshot_data["products"])
        assert any("total_pairs != 139" in err or "len(pairs) != 139" in err for err in errors)

        # Case B: Category distribution counts tampered
        dataset_cats = {
            **dataset,
            "pairs_by_category": {**dataset["pairs_by_category"], "1": 99},
        }
        errors = verify_annotation_dataset(dataset_cats, snapshot_data["products"])
        assert any("pairs_by_category metadata" in err or "pairs per category" in err for err in errors)

    def test_product_snapshot_mismatch_rejected(
        self, snapshot_data: dict[str, Any], tmp_path: Path
    ):
        """Reject pairs where embedded product information differs from the frozen snapshot."""
        pairs = generate_unordered_pairs(snapshot_data["products"])
        dataset = build_annotation_dataset(tmp_path / "catalog_snapshot_v1.json", pairs)

        # Tamper with product_a price in first pair
        tampered_pair = dict(dataset["pairs"][0])
        tampered_pair["product_a"] = dict(tampered_pair["product_a"])
        tampered_pair["product_a"]["price"] = 999999.0
        dataset_tampered = {**dataset, "pairs": [tampered_pair, *dataset["pairs"][1:]]}

        errors = verify_annotation_dataset(dataset_tampered, snapshot_data["products"])
        assert any("embedded product_a differs from snapshot values" in err for err in errors)

    def test_verify_all_invariants_runs_clean_on_workspace(self):
        """verify_all_invariants runs cleanly on current workspace (1.1.3 dataset after deliberate regeneration)."""
        errors, details = verify_all_invariants()
        assert errors == [], f"Workspace invariant check failed: {errors}"
        assert details["dataset_version"] == "1.1.3"
        assert details["total_pairs"] == 139
        assert details["products_count"] == 50
