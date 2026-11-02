"""Automated tests for post-annotation validation (Level 1.1, Rev 1.1.3).

Verifies the validation layer for completed human reviewer submissions:
- Valid scalar submissions.
- Valid directed submissions.
- Invalid scalar/directed combinations (mutual exclusivity violations).
- Valid mixed reviewer flows (Reviewer 1 scalar, Reviewer 2 directed).
- Missing or empty rationales.
- Invalid grade scale values.
- Malformed clarification provenance records.
- Incorrect resolved_pre_kappa structures.
- Original Grade -1 preservation enforcement.
- Affected-direction policy for one-direction and two-direction clarifications.
- Asymmetry flag disagreement handling and exclusion from ordinal Kappa.
- Prevention of consensus or adjudicated values from being accepted as Kappa inputs.
- Schema naming consistency (grade_minus_1_clarification vs grade_-1_clarification).

NOTE: Uses synthetic test fixtures only; never modifies actual reviewer packages.
"""

import copy
import json
from pathlib import Path
from typing import Any

import pytest
from scripts.validate_human_annotations import (
    CANONICAL_CLARIFICATION_KEY,
    LEGACY_CLARIFICATION_KEY,
    extract_kappa_evaluation_units,
    get_clarification_record,
    validate_joint_reviewer_submissions,
    validate_single_reviewer_submission,
)

BASE_DIR = Path(__file__).resolve().parent.parent
ANNOTATION_DIR = BASE_DIR / "evaluation" / "annotation"
SNAPSHOT_PATH = BASE_DIR / "evaluation" / "datasets" / "catalog_snapshot_v1.json"


@pytest.fixture(scope="module")
def raw_reviewer_a_form() -> dict[str, Any]:
    with open(ANNOTATION_DIR / "reviewer_A" / "annotation_form.json", encoding="utf-8") as f:
        return json.load(f)


@pytest.fixture(scope="module")
def raw_reviewer_b_form() -> dict[str, Any]:
    with open(ANNOTATION_DIR / "reviewer_B" / "annotation_form.json", encoding="utf-8") as f:
        return json.load(f)


@pytest.fixture(scope="module")
def catalog_products() -> list[dict[str, Any]]:
    with open(SNAPSHOT_PATH, encoding="utf-8") as f:
        return json.load(f)["products"]


def build_synthetic_scalar_submission(template_form: dict[str, Any]) -> dict[str, Any]:
    """Helper: builds a valid synthetic completed submission using scalar flow."""
    form = copy.deepcopy(template_form)
    rev_role = form["reviewer_role"]
    flag_field = f"{rev_role}_is_asymmetric"
    grade_field = f"{rev_role}_grade"
    rationale_field = f"{rev_role}_rationale"
    directed_field = f"{rev_role}_directed_grades"

    for i, pair in enumerate(form["pairs"]):
        pair[flag_field] = False
        # Assign varying valid concrete grades
        pair[grade_field] = 3 if i % 2 == 0 else 2
        pair[rationale_field] = f"Synthetic technical rationale for pair {pair['pair_id']}"
        pair[directed_field] = None
        pair[CANONICAL_CLARIFICATION_KEY] = None

    return form


def build_synthetic_directed_submission(template_form: dict[str, Any]) -> dict[str, Any]:
    """Helper: builds a valid synthetic completed submission using directed flow."""
    form = copy.deepcopy(template_form)
    rev_role = form["reviewer_role"]
    flag_field = f"{rev_role}_is_asymmetric"
    grade_field = f"{rev_role}_grade"
    rationale_field = f"{rev_role}_rationale"
    directed_field = f"{rev_role}_directed_grades"

    for i, pair in enumerate(form["pairs"]):
        pair[flag_field] = True
        pair[grade_field] = None
        pair[rationale_field] = None
        pair[directed_field] = {
            "a_to_b": {
                "grade": 2 if i % 2 == 0 else 0,
                "rationale": f"Synthetic a_to_b rationale for pair {pair['pair_id']}",
            },
            "b_to_a": {
                "grade": 0,
                "rationale": f"Synthetic b_to_a rationale for pair {pair['pair_id']}",
            },
        }
        pair[CANONICAL_CLARIFICATION_KEY] = None

    return form


# ==============================================================================
# 1. Valid Submission Tests
# ==============================================================================


class TestValidSubmissions:
    """Verifies that correctly completed reviewer submissions pass validation."""

    def test_valid_scalar_submission_passes(
        self, raw_reviewer_a_form: dict[str, Any], catalog_products: list[dict[str, Any]]
    ):
        sub = build_synthetic_scalar_submission(raw_reviewer_a_form)
        errors = validate_single_reviewer_submission(sub, catalog_products=catalog_products)
        assert errors == [], f"Expected clean validation for scalar submission, got: {errors}"

    def test_valid_directed_submission_passes(
        self, raw_reviewer_a_form: dict[str, Any], catalog_products: list[dict[str, Any]]
    ):
        sub = build_synthetic_directed_submission(raw_reviewer_a_form)
        errors = validate_single_reviewer_submission(sub, catalog_products=catalog_products)
        assert errors == [], f"Expected clean validation for directed submission, got: {errors}"

    def test_valid_mixed_reviewer_flows(
        self,
        raw_reviewer_a_form: dict[str, Any],
        raw_reviewer_b_form: dict[str, Any],
        catalog_products: list[dict[str, Any]],
    ):
        """Reviewer A chooses scalar flow while Reviewer B chooses directed flow."""
        sub_a = build_synthetic_scalar_submission(raw_reviewer_a_form)
        sub_b = build_synthetic_directed_submission(raw_reviewer_b_form)

        errors = validate_joint_reviewer_submissions(
            sub_a, sub_b, catalog_products=catalog_products
        )
        assert errors == [], f"Mixed reviewer flows should be valid and accepted, got: {errors}"


# ==============================================================================
# 2. Reviewer Flow & Mutual Exclusivity Violations
# ==============================================================================


class TestFlowExclusivityViolations:
    """Verifies rejection of invalid combinations of scalar and directed fields."""

    def test_scalar_flow_with_directed_grades_rejected(self, raw_reviewer_a_form: dict[str, Any]):
        sub = build_synthetic_scalar_submission(raw_reviewer_a_form)
        # Tamper: set directed_grades when flag is False
        sub["pairs"][0]["reviewer_1_directed_grades"] = {
            "a_to_b": {"grade": 3, "rationale": "valid"},
            "b_to_a": {"grade": 3, "rationale": "valid"},
        }
        errors = validate_single_reviewer_submission(sub)
        assert any(
            "mutual exclusivity violation" in e and sub["pairs"][0]["pair_id"] in e
            for e in errors
        )

    def test_directed_flow_with_scalar_grade_rejected(self, raw_reviewer_a_form: dict[str, Any]):
        sub = build_synthetic_directed_submission(raw_reviewer_a_form)
        # Tamper: set scalar grade when flag is True
        sub["pairs"][0]["reviewer_1_grade"] = 2
        errors = validate_single_reviewer_submission(sub)
        assert any(
            "mutual exclusivity violation" in e and "reviewer_1_grade" in e for e in errors
        )

    def test_directed_flow_with_scalar_rationale_rejected(
        self, raw_reviewer_a_form: dict[str, Any]
    ):
        sub = build_synthetic_directed_submission(raw_reviewer_a_form)
        # Tamper: set scalar rationale when flag is True
        sub["pairs"][0]["reviewer_1_rationale"] = "Spurious scalar rationale"
        errors = validate_single_reviewer_submission(sub)
        assert any(
            "mutual exclusivity violation" in e and "reviewer_1_rationale" in e for e in errors
        )

    def test_unannotated_flag_in_completed_submission_rejected(
        self, raw_reviewer_a_form: dict[str, Any]
    ):
        sub = build_synthetic_scalar_submission(raw_reviewer_a_form)
        sub["pairs"][0]["reviewer_1_is_asymmetric"] = None
        errors = validate_single_reviewer_submission(sub)
        assert any("must be a boolean" in e and sub["pairs"][0]["pair_id"] in e for e in errors)


# ==============================================================================
# 3. Rationales and Grade Scale Violations
# ==============================================================================


class TestGradeAndRationaleValidation:
    """Verifies rejection of invalid grades and missing/empty rationales."""

    @pytest.mark.parametrize("invalid_grade", [1, 4, -2, "3", True, None])
    def test_invalid_scalar_grade_rejected(
        self, raw_reviewer_a_form: dict[str, Any], invalid_grade: Any
    ):
        sub = build_synthetic_scalar_submission(raw_reviewer_a_form)
        sub["pairs"][0]["reviewer_1_grade"] = invalid_grade
        errors = validate_single_reviewer_submission(sub)
        assert any("scalar grade" in e and "must be in" in e for e in errors)

    @pytest.mark.parametrize("empty_rationale", ["", "   ", "\t\n", None])
    def test_empty_scalar_rationale_rejected(
        self, raw_reviewer_a_form: dict[str, Any], empty_rationale: Any
    ):
        sub = build_synthetic_scalar_submission(raw_reviewer_a_form)
        sub["pairs"][0]["reviewer_1_rationale"] = empty_rationale
        errors = validate_single_reviewer_submission(sub)
        assert any("missing non-empty rationale" in e for e in errors)

    def test_missing_directed_rationale_rejected(self, raw_reviewer_a_form: dict[str, Any]):
        sub = build_synthetic_directed_submission(raw_reviewer_a_form)
        sub["pairs"][0]["reviewer_1_directed_grades"]["a_to_b"]["rationale"] = "   "
        errors = validate_single_reviewer_submission(sub)
        assert any("missing non-empty directed rationale" in e for e in errors)

    def test_incomplete_directed_dictionary_rejected(self, raw_reviewer_a_form: dict[str, Any]):
        sub = build_synthetic_directed_submission(raw_reviewer_a_form)
        # Delete b_to_a
        del sub["pairs"][0]["reviewer_1_directed_grades"]["b_to_a"]
        errors = validate_single_reviewer_submission(sub)
        assert any("missing direction 'b_to_a'" in e for e in errors)


# ==============================================================================
# 4. Grade -1 Clarification Schema & Provenance
# ==============================================================================


class TestGradeMinus1ClarificationValidation:
    """Verifies the Grade -1 specification clarification protocol under Rev 1.1.3."""

    def test_valid_scalar_clarification_passes(self, raw_reviewer_a_form: dict[str, Any]):
        sub = build_synthetic_scalar_submission(raw_reviewer_a_form)
        p = sub["pairs"][0]
        p["reviewer_1_grade"] = -1
        p["reviewer_1_rationale"] = "Catalog evidence: socket unstated; quarantined."
        p[CANONICAL_CLARIFICATION_KEY] = {
            "source_name": "Vendor Motherboard Spec Sheet",
            "source_url": "https://oem.example.com/specs",
            "checked_specification": "Socket support AM4",
            "clarification_outcome": "AM4 confirmed",
            "original_annotations_retained": True,
            "resolved_pre_kappa": {
                "reviewer_1": {
                    "from_grade": -1,
                    "resolved_grade": 3,
                    "status": "resolved",
                    "basis": "Vendor confirms AM4 drop-in.",
                }
            },
        }
        errors = validate_single_reviewer_submission(sub, require_clarified=True)
        assert errors == [], f"Valid scalar clarification should pass, got: {errors}"

    def test_overwriting_original_minus_1_rejected(self, raw_reviewer_a_form: dict[str, Any]):
        """Original grade field must NOT be overwritten with the resolved grade."""
        sub = build_synthetic_scalar_submission(raw_reviewer_a_form)
        p = sub["pairs"][0]
        # Overwrote original field with resolved grade 3!
        p["reviewer_1_grade"] = 3
        p[CANONICAL_CLARIFICATION_KEY] = {
            "source_name": "Vendor Spec",
            "source_url": "https://oem.example.com",
            "checked_specification": "Spec",
            "clarification_outcome": "Outcome",
            "original_annotations_retained": True,
            "resolved_pre_kappa": {
                "from_grade": -1,
                "resolved_grade": 3,
                "status": "resolved",
                "basis": "Resolved",
            },
        }
        errors = validate_single_reviewer_submission(sub, require_clarified=True)
        assert any("original scalar grade must be preserved as -1" in e for e in errors)

    def test_malformed_provenance_rejected(self, raw_reviewer_a_form: dict[str, Any]):
        sub = build_synthetic_scalar_submission(raw_reviewer_a_form)
        p = sub["pairs"][0]
        p["reviewer_1_grade"] = -1
        # Missing source_url
        p[CANONICAL_CLARIFICATION_KEY] = {
            "source_name": "Vendor Spec",
            "source_url": "",
            "checked_specification": "Socket",
            "clarification_outcome": "Confirmed",
            "original_annotations_retained": True,
            "resolved_pre_kappa": {
                "from_grade": -1,
                "resolved_grade": 2,
                "status": "resolved",
                "basis": "Basis",
            },
        }
        errors = validate_single_reviewer_submission(sub, require_clarified=True)
        assert any("source_url" in e for e in errors)

    def test_invalid_resolved_status_rejected(self, raw_reviewer_a_form: dict[str, Any]):
        sub = build_synthetic_scalar_submission(raw_reviewer_a_form)
        p = sub["pairs"][0]
        p["reviewer_1_grade"] = -1
        p[CANONICAL_CLARIFICATION_KEY] = {
            "source_name": "Vendor Spec",
            "source_url": "https://oem.example.com",
            "checked_specification": "Socket",
            "clarification_outcome": "Confirmed",
            "original_annotations_retained": True,
            "resolved_pre_kappa": {
                "from_grade": -1,
                "resolved_grade": 2,
                "status": "guessed",  # Invalid status!
                "basis": "Basis",
            },
        }
        errors = validate_single_reviewer_submission(sub, require_clarified=True)
        assert any("status 'guessed' not in" in e for e in errors)

    def test_affected_direction_policy_one_direction_clarification(
        self, raw_reviewer_a_form: dict[str, Any]
    ):
        """Only a_to_b was flagged -1; opposite direction b_to_a remains retained at 0."""
        sub = build_synthetic_directed_submission(raw_reviewer_a_form)
        p = sub["pairs"][0]
        p["reviewer_1_directed_grades"]["a_to_b"]["grade"] = -1
        p["reviewer_1_directed_grades"]["b_to_a"]["grade"] = 0

        p[CANONICAL_CLARIFICATION_KEY] = {
            "source_name": "Vendor Manual",
            "source_url": "https://oem.example.com/manual",
            "checked_specification": "PCIe protocol support",
            "clarification_outcome": "Confirmed PCIe 4.0 x4 NVMe",
            "original_annotations_retained": True,
            "resolved_pre_kappa": {
                "reviewer_1": {
                    "a_to_b": {
                        "from_grade": -1,
                        "resolved_grade": 2,
                        "status": "resolved",
                        "basis": "Vendor manual confirms NVMe.",
                    },
                    "b_to_a": {
                        "from_grade": 0,
                        "resolved_grade": 0,
                        "status": "retained",
                        "basis": "Opposite direction unaffected.",
                    },
                }
            },
        }
        errors = validate_single_reviewer_submission(sub, require_clarified=True)
        assert errors == [], f"Affected direction policy clarification should pass, got: {errors}"

    def test_affected_direction_policy_violation_detected(
        self, raw_reviewer_a_form: dict[str, Any]
    ):
        """Opposite direction claims 'retained' but alters grade from 0 to 2."""
        sub = build_synthetic_directed_submission(raw_reviewer_a_form)
        p = sub["pairs"][0]
        p["reviewer_1_directed_grades"]["a_to_b"]["grade"] = -1
        p["reviewer_1_directed_grades"]["b_to_a"]["grade"] = 0

        p[CANONICAL_CLARIFICATION_KEY] = {
            "source_name": "Vendor Manual",
            "source_url": "https://oem.example.com/manual",
            "checked_specification": "PCIe protocol support",
            "clarification_outcome": "Confirmed PCIe 4.0 x4 NVMe",
            "original_annotations_retained": True,
            "resolved_pre_kappa": {
                "reviewer_1": {
                    "a_to_b": {
                        "from_grade": -1,
                        "resolved_grade": 2,
                        "status": "resolved",
                        "basis": "Resolved.",
                    },
                    "b_to_a": {
                        "from_grade": 0,
                        "resolved_grade": 2,  # Grade changed!
                        "status": "retained",  # But claimed retained!
                        "basis": "Inconsistent.",
                    },
                }
            },
        }
        errors = validate_single_reviewer_submission(sub, require_clarified=True)
        assert any(
            "status 'retained' requires resolved_grade == from_grade" in e for e in errors
        )


# ==============================================================================
# 5. Kappa Extraction, Stratum Assignment & Disagreement Integrity
# ==============================================================================


class TestKappaInputExtractionAndIntegrity:
    """Verifies that inter-rater agreement statistical units strictly follow Rev 1.1.3."""

    def test_pure_scalar_agreement_stratum_extraction(
        self, raw_reviewer_a_form: dict[str, Any], raw_reviewer_b_form: dict[str, Any]
    ):
        sub_a = build_synthetic_scalar_submission(raw_reviewer_a_form)
        sub_b = build_synthetic_scalar_submission(raw_reviewer_b_form)

        units = extract_kappa_evaluation_units(sub_a, sub_b)
        assert len(units["S_sym"]) == 139
        assert len(units["S_atb"]) == 0
        assert len(units["S_bta"]) == 0
        assert len(units["flag_disagreements"]) == 0
        assert len(units["kappa_bin_units"]) == 139

    def test_pure_directed_agreement_strata_extraction(
        self, raw_reviewer_a_form: dict[str, Any], raw_reviewer_b_form: dict[str, Any]
    ):
        sub_a = build_synthetic_directed_submission(raw_reviewer_a_form)
        sub_b = build_synthetic_directed_submission(raw_reviewer_b_form)

        units = extract_kappa_evaluation_units(sub_a, sub_b)
        assert len(units["S_sym"]) == 0
        assert len(units["S_atb"]) == 139
        assert len(units["S_bta"]) == 139
        assert len(units["flag_disagreements"]) == 0
        assert len(units["kappa_bin_units"]) == 139

    def test_flag_disagreement_pairs_excluded_from_ordinal_strata(
        self, raw_reviewer_a_form: dict[str, Any], raw_reviewer_b_form: dict[str, Any]
    ):
        """Mixed flags (R1 False, R2 True) must be excluded from ordinal Kappa."""
        sub_a = build_synthetic_scalar_submission(raw_reviewer_a_form)
        sub_b = build_synthetic_directed_submission(raw_reviewer_b_form)

        units = extract_kappa_evaluation_units(sub_a, sub_b)
        # All 139 pairs disagree on asymmetry flags!
        assert len(units["S_sym"]) == 0
        assert len(units["S_atb"]) == 0
        assert len(units["S_bta"]) == 0
        assert len(units["flag_disagreements"]) == 139
        assert len(units["kappa_bin_units"]) == 139

    def test_clarified_grade_consumed_by_kappa_instead_of_minus_1(
        self, raw_reviewer_a_form: dict[str, Any], raw_reviewer_b_form: dict[str, Any]
    ):
        """Tier 2 Kappa input policy: Kappa consumes resolved_pre_kappa grade."""
        sub_a = build_synthetic_scalar_submission(raw_reviewer_a_form)
        sub_b = build_synthetic_scalar_submission(raw_reviewer_b_form)

        # Flag pair 0 with -1 on reviewer A and clarify to 3
        p0 = sub_a["pairs"][0]
        p0["reviewer_1_grade"] = -1
        p0[CANONICAL_CLARIFICATION_KEY] = {
            "source_name": "OEM Sheet",
            "source_url": "https://oem.example.com",
            "checked_specification": "Socket",
            "clarification_outcome": "AM4",
            "original_annotations_retained": True,
            "resolved_pre_kappa": {
                "reviewer_1": {
                    "from_grade": -1,
                    "resolved_grade": 3,
                    "status": "resolved",
                    "basis": "Confirmed AM4",
                }
            },
        }

        units = extract_kappa_evaluation_units(sub_a, sub_b)
        first_unit = units["S_sym"][0]
        assert first_unit["pair_id"] == p0["pair_id"]
        assert first_unit["r1_grade"] == 3  # Consumed resolved grade!

    @pytest.mark.parametrize(
        "forbidden_key",
        ["is_asymmetric", "directed_grades", "adjudicated_grade", "adjudication_rationale"],
    )
    def test_forbidden_adjudication_keys_rejected_from_kappa_extraction(
        self,
        raw_reviewer_a_form: dict[str, Any],
        raw_reviewer_b_form: dict[str, Any],
        forbidden_key: str,
    ):
        """Security check: consensus or adjudicated fields must NEVER be accepted as Kappa inputs."""
        sub_a = build_synthetic_scalar_submission(raw_reviewer_a_form)
        sub_b = build_synthetic_scalar_submission(raw_reviewer_b_form)

        # Inject forbidden adjudication key into pair 0
        sub_a["pairs"][0][forbidden_key] = True

        with pytest.raises(ValueError, match="forbidden key"):
            extract_kappa_evaluation_units(sub_a, sub_b)


# ==============================================================================
# 6. Schema Naming Consistency
# ==============================================================================


class TestSchemaNamingConsistency:
    """Verifies dual support for canonical and legacy clarification key names."""

    def test_canonical_and_legacy_clarification_keys_both_supported(self):
        pair_canonical = {
            "pair_id": "CAT1_P001_P002",
            CANONICAL_CLARIFICATION_KEY: {"source_name": "OEM"},
        }
        pair_legacy = {
            "pair_id": "CAT1_P001_P002",
            LEGACY_CLARIFICATION_KEY: {"source_name": "OEM"},
        }

        key_c, val_c = get_clarification_record(pair_canonical)
        assert key_c == CANONICAL_CLARIFICATION_KEY
        assert val_c == {"source_name": "OEM"}

        key_l, val_l = get_clarification_record(pair_legacy)
        assert key_l == LEGACY_CLARIFICATION_KEY
        assert val_l == {"source_name": "OEM"}

    def test_conflicting_clarification_keys_rejected(self):
        conflicting_pair = {
            "pair_id": "CAT1_P001_P002",
            CANONICAL_CLARIFICATION_KEY: {"source_name": "OEM_A"},
            LEGACY_CLARIFICATION_KEY: {"source_name": "OEM_B"},
        }
        with pytest.raises(ValueError, match="Conflicting clarification keys"):
            get_clarification_record(conflicting_pair)

