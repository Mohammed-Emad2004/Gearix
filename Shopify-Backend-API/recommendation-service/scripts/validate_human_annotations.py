"""Post-annotation validation module for Level 1.1 evaluation (Rev 1.1.3).

Validates completed human reviewer submissions before they are merged into
the master evaluation dataset or used for inter-rater agreement (Kappa) analysis.

Key Responsibilities:
1. Reviewer Flow Validation:
   - Validates each reviewer independently.
   - Symmetric flow (asymmetry flag False): scalar grade in {-1, 0, 2, 3},
     non-empty rationale, directed_grades must be None.
   - Asymmetric flow (asymmetry flag True): scalar fields must be None,
     both a_to_b and b_to_a directed grades must be in {-1, 0, 2, 3} with
     non-empty rationales.
   - Validates mixed reviewer flows: Reviewer 1 choosing False while Reviewer 2
     chooses True is fully supported without cross-forcing.
2. Grade -1 Clarification Validation:
   - Validates evidence provenance: source_name, source_url, checked_specification,
     clarification_outcome.
   - Enforces immutability: original annotations (including -1) must be preserved.
   - Validates resolved_pre_kappa schema for scalar and directed pairs.
   - Validates resolution status ('resolved', 'retained', 'revised').
   - Validates affected-direction policy for directed pairs.
3. Kappa Input Extraction & Integrity:
   - Preserves original reviewer asymmetry flags as sole basis for stratum assignment.
   - Excludes flag-disagreement pairs from ordinal Kappa strata.
   - Consumes two-tier Kappa inputs: original grades for unflagged pairs,
     resolved_pre_kappa for clarified pairs.
   - Strictly rejects consensus or adjudicated values from ever serving as Kappa inputs.
4. Schema Naming Consistency:
   - Supports both 'grade_minus_1_clarification' (canonical, identifier-safe)
     and 'grade_-1_clarification' (design doc illustrative snippet).
"""

import argparse
import json
import logging
import sys
from collections import defaultdict
from pathlib import Path
from typing import Any

logger = logging.getLogger(__name__)

# Valid relevance grades under Level 1.1 rating scale
VALID_GRADES = {-1, 0, 2, 3}
CONCRETE_GRADES = {0, 2, 3}
ALLOWED_RESOLUTION_STATUSES = {"resolved", "retained", "revised"}

EXPECTED_TOTAL_PAIRS = 139
EXPECTED_CATEGORY_PAIRS: dict[int, int] = {
    1: 28,  # CPUs (8 products)
    2: 28,  # GPUs (8 products)
    3: 15,  # RAM (6 products)
    4: 21,  # Motherboards (7 products)
    5: 21,  # Storage (7 products)
    6: 10,  # PSUs (5 products)
    7: 10,  # Coolers (5 products)
    8: 6,   # Laptops (4 products)
}

CANONICAL_CLARIFICATION_KEY = "grade_minus_1_clarification"
LEGACY_CLARIFICATION_KEY = "grade_-1_clarification"
CLARIFICATION_KEYS = (CANONICAL_CLARIFICATION_KEY, LEGACY_CLARIFICATION_KEY)

FORBIDDEN_KAPPA_INPUT_KEYS = {
    "is_asymmetric",
    "directed_grades",
    "adjudicated_grade",
    "adjudication_rationale",
}


def get_clarification_record(pair: dict[str, Any]) -> tuple[str | None, dict[str, Any] | None]:
    """Retrieve clarification block supporting both canonical and legacy key names.

    Returns:
        tuple (key_found, clarification_dict) or (None, None) if neither is present.
    """
    found_key = None
    clarification = None

    for k in CLARIFICATION_KEYS:
        if k in pair and pair[k] is not None:
            if found_key is not None and pair[k] != clarification:
                raise ValueError(
                    f"Conflicting clarification keys in pair {pair.get('pair_id')}: "
                    f"both '{found_key}' and '{k}' are present with different values."
                )
            found_key = k
            clarification = pair[k]

    return found_key, clarification


def validate_clarification_record(
    clarification: Any,
    pair_id: str,
    reviewer_role: str,
    is_asymmetric: bool,
    original_scalar_grade: Any,
    original_directed_grades: dict[str, Any] | None,
) -> list[str]:
    """Validate a Grade -1 clarification record against the Rev 1.1.3 specification.

    Checks:
    - Provenance fields (source_name, source_url, checked_specification, clarification_outcome)
    - Original annotations preservation
    - resolved_pre_kappa structure and status
    - Affected-direction policy for directed pairs
    """
    errors: list[str] = []

    if not isinstance(clarification, dict):
        errors.append(f"Pair {pair_id}: clarification block must be an object, got {type(clarification).__name__}")
        return errors

    # 1. Provenance Fields
    for field in ["source_name", "source_url", "checked_specification", "clarification_outcome"]:
        val = clarification.get(field)
        if not isinstance(val, str) or not val.strip():
            errors.append(
                f"Pair {pair_id}: clarification missing or empty provenance field '{field}'"
            )

    # 2. Original Annotations Preservation Flag
    if clarification.get("original_annotations_retained") is not True:
        errors.append(
            f"Pair {pair_id}: clarification must explicitly specify 'original_annotations_retained': true"
        )

    # 3. resolved_pre_kappa Structure
    resolved_block = clarification.get("resolved_pre_kappa")
    if not isinstance(resolved_block, dict):
        errors.append(
            f"Pair {pair_id}: clarification missing 'resolved_pre_kappa' dictionary"
        )
        return errors

    # Check whether resolved_block is nested under reviewer_role or direct
    rev_resolved = resolved_block.get(reviewer_role, resolved_block)

    if not is_asymmetric:
        # Scalar Flow Clarification
        # Verify original grade was preserved as -1 in the primary field
        if original_scalar_grade != -1:
            errors.append(
                f"Pair {pair_id}: original scalar grade must be preserved as -1, got {original_scalar_grade}"
            )

        if not isinstance(rev_resolved, dict):
            errors.append(
                f"Pair {pair_id}: scalar resolved_pre_kappa for {reviewer_role} must be an object"
            )
            return errors

        # Validate from_grade
        from_grade = rev_resolved.get("from_grade")
        if from_grade != -1:
            errors.append(f"Pair {pair_id}: resolved_pre_kappa 'from_grade' must be -1, got {from_grade}")

        # Validate resolved_grade
        res_grade = rev_resolved.get("resolved_grade")
        if res_grade not in CONCRETE_GRADES:
            errors.append(
                f"Pair {pair_id}: resolved_grade must be in {sorted(CONCRETE_GRADES)}, got {res_grade}"
            )

        # Validate status
        status = rev_resolved.get("status")
        if status not in ALLOWED_RESOLUTION_STATUSES:
            errors.append(
                f"Pair {pair_id}: status '{status}' not in {sorted(ALLOWED_RESOLUTION_STATUSES)}"
            )
        elif status != "resolved":
            errors.append(
                f"Pair {pair_id}: scalar Grade -1 resolution status must be 'resolved', got '{status}'"
            )

        # Validate basis
        basis = rev_resolved.get("basis")
        if not isinstance(basis, str) or not basis.strip():
            errors.append(f"Pair {pair_id}: resolved_pre_kappa missing non-empty 'basis'")

    else:
        # Directed Flow Clarification
        if not isinstance(original_directed_grades, dict):
            errors.append(f"Pair {pair_id}: missing original directed grades for asymmetric pair")
            return errors

        if not isinstance(rev_resolved, dict):
            errors.append(
                f"Pair {pair_id}: directed resolved_pre_kappa for {reviewer_role} must be an object"
            )
            return errors

        for direction in ["a_to_b", "b_to_a"]:
            if direction not in rev_resolved:
                errors.append(
                    f"Pair {pair_id}: directed resolved_pre_kappa missing direction '{direction}'"
                )
                continue

            dir_res = rev_resolved[direction]
            if not isinstance(dir_res, dict):
                errors.append(
                    f"Pair {pair_id}: resolved_pre_kappa '{direction}' must be an object"
                )
                continue

            orig_dir_grade = original_directed_grades.get(direction, {}).get("grade")
            from_grade = dir_res.get("from_grade")
            res_grade = dir_res.get("resolved_grade")
            status = dir_res.get("status")
            basis = dir_res.get("basis")

            if from_grade != orig_dir_grade:
                errors.append(
                    f"Pair {pair_id} [{direction}]: from_grade ({from_grade}) does not match "
                    f"original directed grade ({orig_dir_grade})"
                )

            if res_grade not in CONCRETE_GRADES:
                errors.append(
                    f"Pair {pair_id} [{direction}]: resolved_grade must be in {sorted(CONCRETE_GRADES)}, got {res_grade}"
                )

            if status not in ALLOWED_RESOLUTION_STATUSES:
                errors.append(
                    f"Pair {pair_id} [{direction}]: status '{status}' not in {sorted(ALLOWED_RESOLUTION_STATUSES)}"
                )

            if not isinstance(basis, str) or not basis.strip():
                errors.append(
                    f"Pair {pair_id} [{direction}]: resolved_pre_kappa missing non-empty 'basis'"
                )

            # Affected-direction policy verification:
            # If original direction was -1, it must be resolved
            if orig_dir_grade == -1:
                if status != "resolved":
                    errors.append(
                        f"Pair {pair_id} [{direction}]: flagged Grade -1 direction status must be 'resolved', got '{status}'"
                    )
            else:
                # If original direction was concrete, default is 'retained' unless materially revised
                if status == "retained" and res_grade != orig_dir_grade:
                    errors.append(
                        f"Pair {pair_id} [{direction}]: status 'retained' requires resolved_grade == from_grade"
                    )
                elif status == "revised" and res_grade == orig_dir_grade:
                    errors.append(
                        f"Pair {pair_id} [{direction}]: status 'revised' requires resolved_grade != from_grade"
                    )

    return errors


def validate_single_reviewer_submission(
    form_data: dict[str, Any],
    catalog_products: list[dict[str, Any]] | None = None,
    allow_unannotated: bool = False,
    require_clarified: bool = False,
) -> list[str]:
    """Validate a single completed reviewer annotation package.

    Args:
        form_data: Loaded JSON object from annotation_form.json.
        catalog_products: Optional list of validated catalog products from snapshot.
        allow_unannotated: If True, allows null annotation fields (for generator test).
        require_clarified: If True, requires any Grade -1 to have a valid clarification block.

    Returns:
        List of error strings (empty list indicates valid submission).
    """
    errors: list[str] = []

    # Metadata validation
    rev_id = form_data.get("reviewer_id")
    rev_role = form_data.get("reviewer_role")

    if rev_role not in ["reviewer_1", "reviewer_2"]:
        errors.append(f"Invalid or missing reviewer_role: '{rev_role}' (must be reviewer_1 or reviewer_2)")
        return errors

    other_role = "reviewer_2" if rev_role == "reviewer_1" else "reviewer_1"

    pairs = form_data.get("pairs", [])
    if len(pairs) != EXPECTED_TOTAL_PAIRS:
        errors.append(f"Submission contains {len(pairs)} pairs, expected {EXPECTED_TOTAL_PAIRS}")

    flag_field = f"{rev_role}_is_asymmetric"
    grade_field = f"{rev_role}_grade"
    rationale_field = f"{rev_role}_rationale"
    directed_field = f"{rev_role}_directed_grades"

    seen_pair_ids: set[str] = set()
    category_counts: dict[int, int] = defaultdict(int)

    catalog_by_id = {p["id"]: p for p in catalog_products} if catalog_products else None

    for i, pair in enumerate(pairs):
        pair_id = pair.get("pair_id")
        if not pair_id:
            errors.append(f"Pair index {i}: missing 'pair_id'")
            continue

        if pair_id in seen_pair_ids:
            errors.append(f"Duplicate pair_id '{pair_id}' in submission")
        seen_pair_ids.add(pair_id)

        cat_id = pair.get("category_id")
        if not isinstance(cat_id, int) or cat_id not in EXPECTED_CATEGORY_PAIRS:
            errors.append(f"Pair {pair_id}: invalid category_id '{cat_id}'")
        else:
            category_counts[cat_id] += 1

        # Validate product data
        prod_a = pair.get("product_a")
        prod_b = pair.get("product_b")
        if not isinstance(prod_a, dict) or not isinstance(prod_b, dict):
            errors.append(f"Pair {pair_id}: product_a and product_b must be valid objects")
        elif catalog_by_id and (prod_a["id"] not in catalog_by_id or prod_b["id"] not in catalog_by_id):
            errors.append(f"Pair {pair_id}: products {prod_a['id']}, {prod_b['id']} not in catalog snapshot")

        # Isolation check: other reviewer's fields must NOT exist
        for k in pair:
            if k.startswith(other_role) or k in FORBIDDEN_KAPPA_INPUT_KEYS:
                errors.append(f"Pair {pair_id}: forbidden key '{k}' found in {rev_id} form (leakage/adjudication)")

        # Required fields presence check
        for req in [flag_field, grade_field, rationale_field, directed_field]:
            if req not in pair:
                errors.append(f"Pair {pair_id}: missing required schema field '{req}'")

        flag_val = pair.get(flag_field)

        if allow_unannotated and flag_val is None:
            # Generator unannotated state validation: all annotation fields must be None
            for req in [grade_field, rationale_field, directed_field]:
                if pair.get(req) is not None:
                    errors.append(f"Pair {pair_id}: unannotated pair field '{req}' must be null")
            continue

        # Completed Submission Flow Validation
        if not isinstance(flag_val, bool):
            errors.append(
                f"Pair {pair_id}: '{flag_field}' must be a boolean (true/false), got {flag_val!r}"
            )
            continue

        has_grade_minus_1 = False

        if flag_val is False:
            # 1. Symmetric Scalar Flow
            scalar_grade = pair.get(grade_field)
            scalar_rationale = pair.get(rationale_field)
            directed_grades = pair.get(directed_field)

            # Scalar grade must be in VALID_GRADES
            if isinstance(scalar_grade, bool) or scalar_grade not in VALID_GRADES:
                errors.append(
                    f"Pair {pair_id}: scalar grade '{grade_field}' must be in {sorted(VALID_GRADES)}, "
                    f"got {scalar_grade!r}"
                )
            elif scalar_grade == -1:
                has_grade_minus_1 = True

            # Scalar rationale must be non-empty string
            if not isinstance(scalar_rationale, str) or not scalar_rationale.strip():
                errors.append(
                    f"Pair {pair_id}: missing non-empty rationale '{rationale_field}' for scalar grade"
                )

            # Directed grades MUST remain null
            if directed_grades is not None:
                errors.append(
                    f"Pair {pair_id}: '{directed_field}' must be null when '{flag_field}' is false (mutual exclusivity violation)"
                )

        else:
            # 2. Asymmetric Directed Flow
            scalar_grade = pair.get(grade_field)
            scalar_rationale = pair.get(rationale_field)
            directed_grades = pair.get(directed_field)

            # Scalar fields MUST remain null
            if scalar_grade is not None:
                errors.append(
                    f"Pair {pair_id}: '{grade_field}' must be null when '{flag_field}' is true (mutual exclusivity violation)"
                )
            if scalar_rationale is not None:
                errors.append(
                    f"Pair {pair_id}: '{rationale_field}' must be null when '{flag_field}' is true (mutual exclusivity violation)"
                )

            # Directed grades must contain both a_to_b and b_to_a
            if not isinstance(directed_grades, dict):
                errors.append(
                    f"Pair {pair_id}: '{directed_field}' must be an object with 'a_to_b' and 'b_to_a'"
                )
            else:
                for direction in ["a_to_b", "b_to_a"]:
                    if direction not in directed_grades:
                        errors.append(
                            f"Pair {pair_id}: '{directed_field}' missing direction '{direction}'"
                        )
                        continue

                    dir_entry = directed_grades[direction]
                    if not isinstance(dir_entry, dict):
                        errors.append(
                            f"Pair {pair_id}: directed entry '{direction}' must be an object"
                        )
                        continue

                    d_grade = dir_entry.get("grade")
                    d_rationale = dir_entry.get("rationale")

                    if isinstance(d_grade, bool) or d_grade not in VALID_GRADES:
                        errors.append(
                            f"Pair {pair_id} [{direction}]: directed grade must be in {sorted(VALID_GRADES)}, got {d_grade!r}"
                        )
                    elif d_grade == -1:
                        has_grade_minus_1 = True

                    if not isinstance(d_rationale, str) or not d_rationale.strip():
                        errors.append(
                            f"Pair {pair_id} [{direction}]: missing non-empty directed rationale"
                        )

        # Clarification Validation (if present or required)
        _found_key, clarification = get_clarification_record(pair)
        if has_grade_minus_1 and require_clarified and clarification is None:
            errors.append(
                f"Pair {pair_id}: Grade -1 is flagged but missing required clarification block"
            )
        elif clarification is not None:
            clarif_errors = validate_clarification_record(
                clarification=clarification,
                pair_id=pair_id,
                reviewer_role=rev_role,
                is_asymmetric=flag_val,
                original_scalar_grade=pair.get(grade_field),
                original_directed_grades=pair.get(directed_field),
            )
            errors.extend(clarif_errors)

    # Category counts validation
    for cat_id, expected_cnt in EXPECTED_CATEGORY_PAIRS.items():
        actual_cnt = category_counts.get(cat_id, 0)
        if actual_cnt != expected_cnt:
            errors.append(
                f"Category {cat_id} count mismatch: got {actual_cnt}, expected {expected_cnt}"
            )

    return errors


def validate_joint_reviewer_submissions(
    form_a: dict[str, Any],
    form_b: dict[str, Any],
    catalog_products: list[dict[str, Any]] | None = None,
    require_clarified: bool = False,
) -> list[str]:
    """Validate both Reviewer A and Reviewer B submissions together.

    Verifies:
    - Both packages are independently valid.
    - Matching pair IDs and product definitions across both forms.
    - Preserved independence: Reviewer A and Reviewer B rationales are not carbon copies.
    - Support for mixed decisions (R1 false, R2 true).
    """
    errors: list[str] = []

    # 1. Independent validation of each form
    errors_a = validate_single_reviewer_submission(
        form_a,
        catalog_products=catalog_products,
        allow_unannotated=False,
        require_clarified=require_clarified,
    )
    errors_b = validate_single_reviewer_submission(
        form_b,
        catalog_products=catalog_products,
        allow_unannotated=False,
        require_clarified=require_clarified,
    )
    errors.extend(errors_a)
    errors.extend(errors_b)

    if errors:
        return errors

    # 2. Pair alignment
    pairs_a = {p["pair_id"]: p for p in form_a["pairs"]}
    pairs_b = {p["pair_id"]: p for p in form_b["pairs"]}

    if set(pairs_a.keys()) != set(pairs_b.keys()):
        errors.append("Mismatch in pair_ids between Reviewer A and Reviewer B submissions")
        return errors

    # 3. Product alignment & Independence checks
    identical_rationales = 0
    for pair_id, pa in pairs_a.items():
        pb = pairs_b[pair_id]

        if pa["category_id"] != pb["category_id"]:
            errors.append(f"Pair {pair_id}: category_id mismatch between reviewers")
        if pa["product_a"] != pb["product_a"]:
            errors.append(f"Pair {pair_id}: product_a mismatch between reviewers")
        if pa["product_b"] != pb["product_b"]:
            errors.append(f"Pair {pair_id}: product_b mismatch between reviewers")

        # Independence sanity check: rationales should not be identical non-trivial strings
        r1_rat = pa.get("reviewer_1_rationale")
        r2_rat = pb.get("reviewer_2_rationale")
        if r1_rat and r2_rat and r1_rat.strip() == r2_rat.strip() and len(r1_rat.strip()) > 20:
            identical_rationales += 1

    if identical_rationales > 10:
        errors.append(
            f"Suspiciously high number of verbatim identical rationales ({identical_rationales}/139) "
            f"between Reviewer A and Reviewer B; potential violation of blind review mandate"
        )

    return errors


def extract_kappa_evaluation_units(
    form_a: dict[str, Any],
    form_b: dict[str, Any],
) -> dict[str, Any]:
    """Extract statistical units for inter-rater agreement (Kappa) analysis.

    Strictly implements §4.3 two-tier Kappa input policy:
    1. Stratum assignment is dictated solely by original reviewer flags:
       - Both False -> Symmetric scalar stratum (S_sym)
       - Both True -> Directional strata (S_atb, S_bta)
       - Disagreement -> Excluded from ordinal strata; counted in kappa_bin only.
    2. Input grades:
       - Pairs without Grade -1: original independent reviewer grades.
       - Pairs with Grade -1 clarification: resolved_pre_kappa concrete grades.
       - Consensus and adjudicated fields are NEVER used.

    Returns:
        Dictionary containing stratified comparison units:
        - 'S_sym': list of dicts for symmetric comparisons
        - 'S_atb': list of dicts for query A -> candidate B comparisons
        - 'S_bta': list of dicts for query B -> candidate A comparisons
        - 'flag_disagreements': list of dicts for pairs excluded from ordinal strata
        - 'kappa_bin_units': list of dicts for binary asymmetry flag agreement
    """
    pairs_a = {p["pair_id"]: p for p in form_a["pairs"]}
    pairs_b = {p["pair_id"]: p for p in form_b["pairs"]}

    s_sym: list[dict[str, Any]] = []
    s_atb: list[dict[str, Any]] = []
    s_bta: list[dict[str, Any]] = []
    flag_disagreements: list[dict[str, Any]] = []
    kappa_bin_units: list[dict[str, Any]] = []

    for pair_id, pa in pairs_a.items():
        pb = pairs_b[pair_id]

        # Security check: forbid adjudicated fields from being accepted
        for forbidden in FORBIDDEN_KAPPA_INPUT_KEYS:
            if forbidden in pa or forbidden in pb:
                raise ValueError(
                    f"Integrity violation on {pair_id}: forbidden key '{forbidden}' found in input forms"
                )

        f1 = pa["reviewer_1_is_asymmetric"]
        f2 = pb["reviewer_2_is_asymmetric"]

        if not isinstance(f1, bool) or not isinstance(f2, bool):
            raise ValueError(f"Pair {pair_id}: reviewer asymmetry flags must be booleans")

        # Binary flag agreement unit (all 139 pairs)
        kappa_bin_units.append({
            "pair_id": pair_id,
            "category_id": pa["category_id"],
            "r1_flag": f1,
            "r2_flag": f2,
        })

        if f1 is False and f2 is False:
            # Stratum S_sym (Scalar)
            g1 = pa["reviewer_1_grade"]
            g2 = pb["reviewer_2_grade"]

            # Check for clarification on reviewer 1
            _, clarif_a = get_clarification_record(pa)
            if clarif_a:
                res_a = clarif_a.get("resolved_pre_kappa", {})
                rev1_res = res_a.get("reviewer_1", res_a)
                g1 = rev1_res.get("resolved_grade", g1)

            # Check for clarification on reviewer 2
            _, clarif_b = get_clarification_record(pb)
            if clarif_b:
                res_b = clarif_b.get("resolved_pre_kappa", {})
                rev2_res = res_b.get("reviewer_2", res_b)
                g2 = rev2_res.get("resolved_grade", g2)

            if g1 not in CONCRETE_GRADES or g2 not in CONCRETE_GRADES:
                raise ValueError(
                    f"Pair {pair_id}: unresolved Grade -1 cannot enter Kappa calculation (g1={g1}, g2={g2})"
                )

            s_sym.append({
                "pair_id": pair_id,
                "category_id": pa["category_id"],
                "r1_grade": g1,
                "r2_grade": g2,
            })

        elif f1 is True and f2 is True:
            # Stratum S_atb and S_bta (Directed)
            dir_a = pa["reviewer_1_directed_grades"]
            dir_b = pb["reviewer_2_directed_grades"]

            g1_atb = dir_a["a_to_b"]["grade"]
            g1_bta = dir_a["b_to_a"]["grade"]
            g2_atb = dir_b["a_to_b"]["grade"]
            g2_bta = dir_b["b_to_a"]["grade"]

            # Check clarification for A
            _, clarif_a = get_clarification_record(pa)
            if clarif_a:
                res_a = clarif_a.get("resolved_pre_kappa", {})
                rev1_res = res_a.get("reviewer_1", res_a)
                if "a_to_b" in rev1_res:
                    g1_atb = rev1_res["a_to_b"].get("resolved_grade", g1_atb)
                if "b_to_a" in rev1_res:
                    g1_bta = rev1_res["b_to_a"].get("resolved_grade", g1_bta)

            # Check clarification for B
            _, clarif_b = get_clarification_record(pb)
            if clarif_b:
                res_b = clarif_b.get("resolved_pre_kappa", {})
                rev2_res = res_b.get("reviewer_2", res_b)
                if "a_to_b" in rev2_res:
                    g2_atb = rev2_res["a_to_b"].get("resolved_grade", g2_atb)
                if "b_to_a" in rev2_res:
                    g2_bta = rev2_res["b_to_a"].get("resolved_grade", g2_bta)

            for g, label in [(g1_atb, "g1_atb"), (g2_atb, "g2_atb"), (g1_bta, "g1_bta"), (g2_bta, "g2_bta")]:
                if g not in CONCRETE_GRADES:
                    raise ValueError(
                        f"Pair {pair_id} [{label}]: unresolved Grade -1 ({g}) cannot enter Kappa calculation"
                    )

            s_atb.append({
                "pair_id": pair_id,
                "category_id": pa["category_id"],
                "direction": "a_to_b",
                "r1_grade": g1_atb,
                "r2_grade": g2_atb,
            })
            s_bta.append({
                "pair_id": pair_id,
                "category_id": pa["category_id"],
                "direction": "b_to_a",
                "r1_grade": g1_bta,
                "r2_grade": g2_bta,
            })

        else:
            # Asymmetry Flag Disagreement (Excluded from Ordinal Kappa)
            flag_disagreements.append({
                "pair_id": pair_id,
                "category_id": pa["category_id"],
                "reviewer_1_is_asymmetric": f1,
                "reviewer_2_is_asymmetric": f2,
                "reason": "Reviewer flags disagree on asymmetry; excluded from ordinal Kappa until adjudication",
            })

    return {
        "S_sym": s_sym,
        "S_atb": s_atb,
        "S_bta": s_bta,
        "flag_disagreements": flag_disagreements,
        "kappa_bin_units": kappa_bin_units,
        "summary": {
            "total_pairs": len(pairs_a),
            "S_sym_units": len(s_sym),
            "S_atb_units": len(s_atb),
            "S_bta_units": len(s_bta),
            "flag_disagreements_count": len(flag_disagreements),
            "kappa_bin_count": len(kappa_bin_units),
        },
    }


def main() -> None:
    logging.basicConfig(level=logging.INFO, format="%(asctime)s | %(levelname)s | %(message)s")

    parser = argparse.ArgumentParser(
        description="Validate completed human annotation packages for Level 1.1 evaluation."
    )
    parser.add_argument("--submission", type=Path, help="Path to a single annotation_form.json to validate")
    parser.add_argument("--reviewer-a", type=Path, help="Path to Reviewer A annotation_form.json")
    parser.add_argument("--reviewer-b", type=Path, help="Path to Reviewer B annotation_form.json")
    parser.add_argument(
        "--snapshot",
        type=Path,
        default=Path("evaluation/datasets/catalog_snapshot_v1.json"),
        help="Path to catalog snapshot",
    )
    parser.add_argument(
        "--require-clarified",
        action="store_true",
        help="Require Grade -1 entries to have valid clarification records",
    )

    args = parser.parse_args()

    snapshot_products = None
    if args.snapshot.exists():
        with open(args.snapshot, encoding="utf-8") as f:
            snapshot_products = json.load(f).get("products")

    if args.submission:
        with open(args.submission, encoding="utf-8") as f:
            data = json.load(f)
        errors = validate_single_reviewer_submission(
            data,
            catalog_products=snapshot_products,
            require_clarified=args.require_clarified,
        )
        if errors:
            print(f"Validation FAILED ({len(errors)} errors):")
            for err in errors:
                print(f"  - {err}")
            sys.exit(1)
        else:
            print(f"OK: Single submission '{args.submission}' is valid.")

    elif args.reviewer_a and args.reviewer_b:
        with open(args.reviewer_a, encoding="utf-8") as f:
            fa = json.load(f)
        with open(args.reviewer_b, encoding="utf-8") as f:
            fb = json.load(f)

        errors = validate_joint_reviewer_submissions(
            fa,
            fb,
            catalog_products=snapshot_products,
            require_clarified=args.require_clarified,
        )
        if errors:
            print(f"Joint validation FAILED ({len(errors)} errors):")
            for err in errors:
                print(f"  - {err}")
            sys.exit(1)
        else:
            units = extract_kappa_evaluation_units(fa, fb)
            print("OK: Joint submissions are valid.")
            print(f"  - S_sym units: {units['summary']['S_sym_units']}")
            print(f"  - S_atb units: {units['summary']['S_atb_units']}")
            print(f"  - S_bta units: {units['summary']['S_bta_units']}")
            print(f"  - Flag disagreements (excluded from ordinal Kappa): {units['summary']['flag_disagreements_count']}")
    else:
        parser.print_help()


if __name__ == "__main__":
    main()
