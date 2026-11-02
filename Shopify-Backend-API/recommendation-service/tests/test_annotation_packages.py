"""Tests for independent human annotation packages (Level 1.1, Rev 1.1.3).

Verifies:
- Both Reviewer A and Reviewer B packages exist in separate directories.
- Each package contains exactly 139 canonical pairs with unique pair IDs.
- Both packages contain identical product information matching catalog snapshot.
- Category distribution matches the canonical 28/28/15/21/21/10/10/6 distribution.
- Reviewer A has only reviewer_1 fields; Reviewer B has only reviewer_2 fields.
- No cross-exposure or field leakage between packages.
- No annotation fields are pre-populated (all None).
- Directional fields and Grade -1 clarification fields follow Rev 1.1.3 schema.
- Progress trackers and instruction files exist and are correctly initialized.
- Master dataset and catalog snapshot remain untouched and unmodified.
"""

import hashlib
import json
from pathlib import Path
from typing import Any

import pytest
from scripts.prepare_annotation_packages import (
    EXPECTED_CATEGORY_PAIRS,
    EXPECTED_TOTAL_PAIRS,
    PACKAGE_VERSION,
    generate_instructions,
    generate_progress_tracker,
    generate_reviewer_form,
    validate_annotation_package,
)

BASE_DIR = Path(__file__).resolve().parent.parent
DATASETS_DIR = BASE_DIR / "evaluation" / "datasets"
ANNOTATION_DIR = BASE_DIR / "evaluation" / "annotation"
SNAPSHOT_PATH = DATASETS_DIR / "catalog_snapshot_v1.json"
MASTER_PAIRS_PATH = DATASETS_DIR / "annotation_pairs_v1.json"

EXPECTED_SNAPSHOT_SHA256 = "8bbb9ebc728cb36fa212f91cf5886ccf3d3f4d257d135e27c81403e533b9ac2c".lower()
# Master dataset regenerated in Rev 1.1.3
EXPECTED_MASTER_SHA256 = "dbe0f8e50dee182e6ac374a5b91efc899359fde746b474cfd81294c4afea5a31".lower()


@pytest.fixture(scope="module")
def master_dataset() -> dict[str, Any]:
    with open(MASTER_PAIRS_PATH, encoding="utf-8") as f:
        return json.load(f)


@pytest.fixture(scope="module")
def snapshot_data() -> dict[str, Any]:
    with open(SNAPSHOT_PATH, encoding="utf-8") as f:
        return json.load(f)


@pytest.fixture(scope="module")
def reviewer_a_form() -> dict[str, Any]:
    form_path = ANNOTATION_DIR / "reviewer_A" / "annotation_form.json"
    with open(form_path, encoding="utf-8") as f:
        return json.load(f)


@pytest.fixture(scope="module")
def reviewer_b_form() -> dict[str, Any]:
    form_path = ANNOTATION_DIR / "reviewer_B" / "annotation_form.json"
    with open(form_path, encoding="utf-8") as f:
        return json.load(f)


@pytest.fixture(scope="module")
def reviewer_a_progress() -> dict[str, Any]:
    prog_path = ANNOTATION_DIR / "reviewer_A" / "annotation_progress.json"
    with open(prog_path, encoding="utf-8") as f:
        return json.load(f)


@pytest.fixture(scope="module")
def reviewer_b_progress() -> dict[str, Any]:
    prog_path = ANNOTATION_DIR / "reviewer_B" / "annotation_progress.json"
    with open(prog_path, encoding="utf-8") as f:
        return json.load(f)


class TestAnnotationPackageStructure:
    """Verifies physical layout and file existence of both packages."""

    def test_directories_exist(self):
        assert (ANNOTATION_DIR / "reviewer_A").is_dir()
        assert (ANNOTATION_DIR / "reviewer_B").is_dir()

    def test_reviewer_a_files_exist(self):
        pkg = ANNOTATION_DIR / "reviewer_A"
        assert (pkg / "annotation_form.json").is_file()
        assert (pkg / "annotation_instructions.md").is_file()
        assert (pkg / "annotation_progress.json").is_file()

    def test_reviewer_b_files_exist(self):
        pkg = ANNOTATION_DIR / "reviewer_B"
        assert (pkg / "annotation_form.json").is_file()
        assert (pkg / "annotation_instructions.md").is_file()
        assert (pkg / "annotation_progress.json").is_file()

    def test_package_metadata(
        self, reviewer_a_form: dict[str, Any], reviewer_b_form: dict[str, Any]
    ):
        assert reviewer_a_form["package_version"] == PACKAGE_VERSION
        assert reviewer_a_form["dataset_version"] == PACKAGE_VERSION
        assert reviewer_a_form["reviewer_id"] == "reviewer_A"
        assert reviewer_a_form["reviewer_role"] == "reviewer_1"
        assert reviewer_a_form["total_pairs"] == EXPECTED_TOTAL_PAIRS

        assert reviewer_b_form["package_version"] == PACKAGE_VERSION
        assert reviewer_b_form["dataset_version"] == PACKAGE_VERSION
        assert reviewer_b_form["reviewer_id"] == "reviewer_B"
        assert reviewer_b_form["reviewer_role"] == "reviewer_2"
        assert reviewer_b_form["total_pairs"] == EXPECTED_TOTAL_PAIRS


class TestAnnotationPackagePairs:
    """Verifies pair integrity, counting, uniqueness, and consistency."""

    def test_exact_pair_counts(
        self, reviewer_a_form: dict[str, Any], reviewer_b_form: dict[str, Any]
    ):
        assert len(reviewer_a_form["pairs"]) == EXPECTED_TOTAL_PAIRS
        assert len(reviewer_b_form["pairs"]) == EXPECTED_TOTAL_PAIRS

    def test_pair_ids_unique_within_packages(
        self, reviewer_a_form: dict[str, Any], reviewer_b_form: dict[str, Any]
    ):
        ids_a = [p["pair_id"] for p in reviewer_a_form["pairs"]]
        ids_b = [p["pair_id"] for p in reviewer_b_form["pairs"]]
        assert len(set(ids_a)) == EXPECTED_TOTAL_PAIRS
        assert len(set(ids_b)) == EXPECTED_TOTAL_PAIRS

    def test_pair_ids_identical_and_in_same_order(
        self,
        master_dataset: dict[str, Any],
        reviewer_a_form: dict[str, Any],
        reviewer_b_form: dict[str, Any],
    ):
        master_ids = [p["pair_id"] for p in master_dataset["pairs"]]
        ids_a = [p["pair_id"] for p in reviewer_a_form["pairs"]]
        ids_b = [p["pair_id"] for p in reviewer_b_form["pairs"]]
        assert ids_a == master_ids
        assert ids_b == master_ids

    def test_category_distribution_exact(
        self, reviewer_a_form: dict[str, Any], reviewer_b_form: dict[str, Any]
    ):
        for form in [reviewer_a_form, reviewer_b_form]:
            cat_counts: dict[int, int] = {}
            for p in form["pairs"]:
                cat_counts[p["category_id"]] = cat_counts.get(p["category_id"], 0) + 1
            assert cat_counts == EXPECTED_CATEGORY_PAIRS

    def test_product_information_identical_to_master(
        self,
        master_dataset: dict[str, Any],
        reviewer_a_form: dict[str, Any],
        reviewer_b_form: dict[str, Any],
    ):
        for i in range(EXPECTED_TOTAL_PAIRS):
            m_pair = master_dataset["pairs"][i]
            a_pair = reviewer_a_form["pairs"][i]
            b_pair = reviewer_b_form["pairs"][i]

            assert a_pair["product_a"] == m_pair["product_a"]
            assert a_pair["product_b"] == m_pair["product_b"]
            assert b_pair["product_a"] == m_pair["product_a"]
            assert b_pair["product_b"] == m_pair["product_b"]
            assert a_pair["category_id"] == m_pair["category_id"]
            assert b_pair["category_id"] == m_pair["category_id"]


class TestAnnotationIsolationAndSchema:
    """Verifies isolation, schema compliance, and zero field leakage."""

    def test_reviewer_a_fields_exclusive(self, reviewer_a_form: dict[str, Any]):
        expected_keys = {
            "pair_id",
            "category_id",
            "product_a",
            "product_b",
            "reviewer_1_is_asymmetric",
            "reviewer_1_grade",
            "reviewer_1_rationale",
            "reviewer_1_directed_grades",
            "grade_minus_1_clarification",
        }
        for pair in reviewer_a_form["pairs"]:
            assert set(pair.keys()) == expected_keys
            # Must NOT contain reviewer_2 fields
            assert "reviewer_2_is_asymmetric" not in pair
            assert "reviewer_2_grade" not in pair
            assert "reviewer_2_rationale" not in pair
            assert "reviewer_2_directed_grades" not in pair
            # Must NOT contain adjudication fields
            assert "is_asymmetric" not in pair
            assert "directed_grades" not in pair
            assert "adjudicated_grade" not in pair
            assert "adjudication_rationale" not in pair

    def test_reviewer_b_fields_exclusive(self, reviewer_b_form: dict[str, Any]):
        expected_keys = {
            "pair_id",
            "category_id",
            "product_a",
            "product_b",
            "reviewer_2_is_asymmetric",
            "reviewer_2_grade",
            "reviewer_2_rationale",
            "reviewer_2_directed_grades",
            "grade_minus_1_clarification",
        }
        for pair in reviewer_b_form["pairs"]:
            assert set(pair.keys()) == expected_keys
            # Must NOT contain reviewer_1 fields
            assert "reviewer_1_is_asymmetric" not in pair
            assert "reviewer_1_grade" not in pair
            assert "reviewer_1_rationale" not in pair
            assert "reviewer_1_directed_grades" not in pair
            # Must NOT contain adjudication fields
            assert "is_asymmetric" not in pair
            assert "directed_grades" not in pair
            assert "adjudicated_grade" not in pair
            assert "adjudication_rationale" not in pair

    def test_all_annotation_fields_unpopulated(
        self, reviewer_a_form: dict[str, Any], reviewer_b_form: dict[str, Any]
    ):
        for pair in reviewer_a_form["pairs"]:
            assert pair["reviewer_1_is_asymmetric"] is None
            assert pair["reviewer_1_grade"] is None
            assert pair["reviewer_1_rationale"] is None
            assert pair["reviewer_1_directed_grades"] is None
            assert pair["grade_minus_1_clarification"] is None

        for pair in reviewer_b_form["pairs"]:
            assert pair["reviewer_2_is_asymmetric"] is None
            assert pair["reviewer_2_grade"] is None
            assert pair["reviewer_2_rationale"] is None
            assert pair["reviewer_2_directed_grades"] is None
            assert pair["grade_minus_1_clarification"] is None


class TestAnnotationProgressAndInstructions:
    """Verifies progress tracking files and instruction contents."""

    def test_reviewer_a_progress_clean_initial_state(
        self, reviewer_a_progress: dict[str, Any]
    ):
        assert reviewer_a_progress["status"] == "not_started"
        assert reviewer_a_progress["total_pairs"] == EXPECTED_TOTAL_PAIRS
        assert reviewer_a_progress["completed_pairs"] == 0
        assert reviewer_a_progress["remaining_pairs"] == EXPECTED_TOTAL_PAIRS
        assert reviewer_a_progress["completion_percentage"] == 0.0
        assert len(reviewer_a_progress["pair_status"]) == EXPECTED_TOTAL_PAIRS
        assert all(v == "pending" for v in reviewer_a_progress["pair_status"].values())

    def test_reviewer_b_progress_clean_initial_state(
        self, reviewer_b_progress: dict[str, Any]
    ):
        assert reviewer_b_progress["status"] == "not_started"
        assert reviewer_b_progress["total_pairs"] == EXPECTED_TOTAL_PAIRS
        assert reviewer_b_progress["completed_pairs"] == 0
        assert reviewer_b_progress["remaining_pairs"] == EXPECTED_TOTAL_PAIRS
        assert reviewer_b_progress["completion_percentage"] == 0.0
        assert len(reviewer_b_progress["pair_status"]) == EXPECTED_TOTAL_PAIRS
        assert all(v == "pending" for v in reviewer_b_progress["pair_status"].values())

    def test_instructions_content(self):
        for rev_dir, rev_id, role in [("reviewer_A", "reviewer_A", "reviewer_1"), ("reviewer_B", "reviewer_B", "reviewer_2")]:
            inst_path = ANNOTATION_DIR / rev_dir / "annotation_instructions.md"
            text = inst_path.read_text(encoding="utf-8")

            # Check key terms
            assert rev_id in text
            assert f"{role}_is_asymmetric" in text
            assert f"{role}_grade" in text
            assert f"{role}_rationale" in text
            assert f"{role}_directed_grades" in text
            assert "Highly Relevant" in text
            assert "Drop-In Replacement" in text
            assert "Purchase Alternative" in text
            assert "Insufficient Information" in text
            assert "resolved_pre_kappa" in text
            assert "affected_direction_policy" in text or "affected-direction policy" in text
            assert "quarantine" in text.lower()


class TestPackageGeneratorValidationFunction:
    """Tests the validate_annotation_package function on valid and tampered packages."""

    def test_validation_passes_on_clean_packages(
        self, master_dataset: dict[str, Any]
    ):
        errs_a = validate_annotation_package(
            ANNOTATION_DIR / "reviewer_A",
            "reviewer_A",
            "reviewer_1",
            master_dataset["pairs"],
        )
        assert errs_a == []

        errs_b = validate_annotation_package(
            ANNOTATION_DIR / "reviewer_B",
            "reviewer_B",
            "reviewer_2",
            master_dataset["pairs"],
        )
        assert errs_b == []

    def test_validation_detects_leakage(self, tmp_path: Path, master_dataset: dict[str, Any]):
        pkg_dir = tmp_path / "reviewer_leak"
        pkg_dir.mkdir()

        # Generate standard reviewer_A package
        form = generate_reviewer_form(master_dataset, "reviewer_A", "reviewer_1", "Reviewer A")
        # Tamper: inject reviewer_2 field into first pair
        form["pairs"][0]["reviewer_2_grade"] = 2

        with open(pkg_dir / "annotation_form.json", "w", encoding="utf-8") as f:
            json.dump(form, f)
        with open(pkg_dir / "annotation_progress.json", "w", encoding="utf-8") as f:
            json.dump(generate_progress_tracker(master_dataset, "reviewer_A", "reviewer_1", "Reviewer A"), f)
        with open(pkg_dir / "annotation_instructions.md", "w", encoding="utf-8") as f:
            f.write(generate_instructions("reviewer_A", "reviewer_1", "Reviewer A"))

        errors = validate_annotation_package(pkg_dir, "reviewer_A", "reviewer_1", master_dataset["pairs"])
        assert any("LEAK" in e and "reviewer_2_grade" in e for e in errors)


class TestMasterDataImmutability:
    """Verifies that the catalog snapshot and master dataset have not been altered."""

    def test_catalog_snapshot_hash_unchanged(self):
        content = SNAPSHOT_PATH.read_bytes()
        actual_hash = hashlib.sha256(content).hexdigest()
        assert actual_hash == EXPECTED_SNAPSHOT_SHA256

    def test_master_pairs_hash_unchanged(self):
        content = MASTER_PAIRS_PATH.read_bytes()
        actual_hash = hashlib.sha256(content).hexdigest()
        assert actual_hash == EXPECTED_MASTER_SHA256
