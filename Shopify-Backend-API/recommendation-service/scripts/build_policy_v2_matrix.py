"""Build ADJUDICATION_REVIEW_MATRIX_V2.csv (Policy C / Policy V2, draft).

Reads ONLY the immutable source material:
  * evaluation/annotation/reviewer_A/annotation_form_completed_*.json  (Reviewer A originals)
  * evaluation/annotation/reviewer_B/annotation_form_completed_reviewer_B.json (Reviewer B originals)
  * evaluation/datasets/annotation_pairs_v1.json                       (canonical 139 pair IDs)
  * evaluation/datasets/catalog_snapshot_v1.json                       (frozen 50-product catalog)

Writes ONLY the new Policy V2 deliverable:
  * evaluation/policy_v2/ADJUDICATION_REVIEW_MATRIX_V2.csv

Hard guarantees enforced here:
  * Original reviewer grades/flags/rationales are COPIED verbatim; never replaced.
  * New Track A / Track B judgment fields are PENDING (no fabricated adjudications).
  * Historical single-track grades are never re-graded into the new tracks.
  * Sources are opened read-only; nothing else on disk is touched.

Conventions documented in the validation report:
  * "Scalar expansion": for a reviewer with an original symmetric (scalar) flow,
    the scalar grade covers BOTH directed relationships (a_to_b and b_to_a),
    so every row still represents all 4 directed judgments (2 reviewers x 2 directions).
  * policy_version for all rows is "2.0-draft".
"""

from __future__ import annotations

import csv
import json
import sys
from pathlib import Path
from typing import Any

BASE_DIR = Path(__file__).resolve().parent.parent
EVAL_DIR = BASE_DIR / "evaluation"
OUT_DIR = EVAL_DIR / "policy_v2"
OUT_CSV = OUT_DIR / "ADJUDICATION_REVIEW_MATRIX_V2.csv"

POLICY_VERSION = "2.0-draft"

CATEGORY_NAMES: dict[int, str] = {
    1: "CPUs",
    2: "GPUs",
    3: "RAM",
    4: "Motherboards",
    5: "Storage",
    6: "Power Supplies",
    7: "CPU Coolers",
    8: "Laptops",
}

COLUMNS = [
    "pair_id",
    "category",
    "product_a_id",
    "product_a_name",
    "product_b_id",
    "product_b_name",
    "reviewer_a_original_a_to_b",
    "reviewer_a_original_b_to_a",
    "reviewer_a_original_asymmetry_flag",
    "reviewer_b_original_a_to_b",
    "reviewer_b_original_b_to_a",
    "reviewer_b_original_asymmetry_flag",
    "flag_agreement_status",
    "grade_agreement_status",
    "original_grade_minus_one_status",
    "direct_replacement_a_to_b",
    "direct_replacement_b_to_a",
    "purchase_alternative_a_to_b",
    "purchase_alternative_b_to_a",
    "evidence_status",
    "missing_specifications",
    "required_verification",
    "technical_evidence_sources",
    "adjudication_status",
    "adjudicated_by",
    "adjudication_rationale",
    "policy_version",
]

VALID_GRADES = {3, 2, 0, -1}


def load_sources() -> tuple[dict[str, Any], dict[str, Any], dict[str, Any], dict[str, Any], Any]:
    reviewer_a_path = next(EVAL_DIR.glob("annotation/reviewer_A/annotation_form_completed*.json"))
    reviewer_b_path = (
        EVAL_DIR / "annotation/reviewer_B/annotation_form_completed_reviewer_B.json"
    )
    pairs_path = EVAL_DIR / "datasets/annotation_pairs_v1.json"
    snapshot_path = EVAL_DIR / "datasets/catalog_snapshot_v1.json"

    forms_a = json.loads(reviewer_a_path.read_text(encoding="utf-8"))
    forms_b = json.loads(reviewer_b_path.read_text(encoding="utf-8"))
    pairs = json.loads(pairs_path.read_text(encoding="utf-8"))
    snapshot = json.loads(snapshot_path.read_text(encoding="utf-8"))
    return forms_a, forms_b, pairs, snapshot, (reviewer_a_path, reviewer_b_path)


# ---------------------------------------------------------------------------
# Field extraction helpers (verbatim copies only)
# ---------------------------------------------------------------------------


def reviewer_flow(pair_record: dict[str, Any], role_prefix: str) -> dict[str, Any]:
    """Return the reviewer's original judgments expanded to both directions.

    For an original symmetric (scalar) flow the scalar grade is recorded in
    BOTH direction columns -- this "scalar expansion" is a representation
    convention, not a re-grading: the original scalar annotation is preserved
    exactly and the project schema defines the scalar grade as applying to the
    pair in both directions.
    """
    flag = pair_record[f"{role_prefix}_is_asymmetric"]
    if flag is True:
        directed = pair_record[f"{role_prefix}_directed_grades"]
        return {
            "flag": True,
            "flow": "directed",
            "a_to_b": directed["a_to_b"]["grade"],
            "b_to_a": directed["b_to_a"]["grade"],
            "rationale_a_to_b": directed["a_to_b"].get("rationale", ""),
            "rationale_b_to_a": directed["b_to_a"].get("rationale", ""),
        }
    grade = pair_record[f"{role_prefix}_grade"]
    return {
        "flag": False,
        "flow": "scalar",
        "a_to_b": grade,
        "b_to_a": grade,
        "rationale": pair_record[f"{role_prefix}_rationale"],
    }


def flag_agreement_status(fa: str, fb: str) -> str:
    if fa == "true" and fb == "true":
        return "AGREE_ASYMMETRIC"
    if fa == "false" and fb == "false":
        return "AGREE_SYMMETRIC"
    if fa == "false" and fb == "true":
        return "DISAGREE_A_SYM_B_ASYM"
    return "DISAGREE_A_ASYM_B_SYM"


def grade_agreement_status(a: dict[str, Any], b: dict[str, Any]) -> str:
    a_ab, a_ba = a["a_to_b"], a["b_to_a"]
    b_ab, b_ba = b["a_to_b"], b["b_to_a"]
    ab_equal = a_ab == b_ab
    ba_equal = a_ba == b_ba
    if ab_equal and ba_equal:
        return "AGREE_BOTH_DIRECTIONS"
    if ab_equal and not ba_equal:
        return "DISAGREE_B_TO_A"
    if ba_equal and not ab_equal:
        return "DISAGREE_A_TO_B"
    return "DISAGREE_BOTH_DIRECTIONS"


def minus_one_status(a: dict[str, Any], b: dict[str, Any]) -> str:
    status = "NONE"
    founders: list[str] = []
    for tag, flow in (("REVIEWER_A", a), ("REVIEWER_B", b)):
        hits: list[str] = []
        for direction in ("a_to_b", "b_to_a"):
            if flow[direction] == -1:
                hits.append(direction.upper())
        if hits:
            founders.append(tag)
            status = (
                f"{tag}_SCALAR_MINUS_1"
                if flow["flow"] == "scalar"
                else f"{tag}_DIRECTED_MINUS_1_{'_AND_'.join(hits)}"
            )
    if len(founders) > 1:
        status = "MULTIPLE_MINUS_1"
        detail = " | ".join(
            f"{tag}:{flow['flow']}"
            for tag, flow in (("REVIEWER_A", a), ("REVIEWER_B", b))
            if flow["a_to_b"] == -1 or flow["b_to_a"] == -1
        )
        status = f"MULTIPLE_MINUS_1({detail})"
    return status


MISSING_SPECS_ROWS: dict[str, str] = {
    "CAT4_P024_P028": (
        "product_a (P024 ASUS ROG STRIX X670E-E GAMING WIFI) motherboard form "
        "factor is NOT stated in the catalog (description lists only 'premium "
        "connectivity'); Reviewer B asserted ATX, a specification absent from "
        "catalog evidence for P024"
    ),
    "CAT7_P045_P046": (
        "cooler mounting fit and case/ram clearance not stated in the catalog "
        "(noted by Reviewer A; pair was still graded by both reviewers, no -1)"
    ),
}
for laptop_pair in (
    "CAT8_P047_P048",
    "CAT8_P047_P049",
    "CAT8_P047_P050",
    "CAT8_P048_P049",
    "CAT8_P048_P050",
    "CAT8_P049_P050",
):
    MISSING_SPECS_ROWS[laptop_pair] = (
        "CPU model, exact GPU model, RAM capacity/type, storage type and "
        "display specifications omitted from the catalog for all four laptops "
        "(P047 ASUS TUF Gaming F15, P048 Dell G15 Gaming Laptop, "
        "P049 HP Victus 15, P050 Lenovo IdeaPad Gaming 3)"
    )

REQUIRED_VERIFICATION_ROWS: dict[str, str] = {
    "CAT4_P024_P028": "OEM_SPEC_VERIFICATION_REQUIRED(b_to_a minus-1 resolution)",
    "CAT7_P045_P046": ("RECOMMENDED_OEM_VERIFICATION_AT_TRACK_A_ADJUDICATION"),
}
for laptop_pair in (
    "CAT8_P047_P048",
    "CAT8_P047_P049",
    "CAT8_P047_P050",
    "CAT8_P048_P049",
    "CAT8_P048_P050",
    "CAT8_P049_P050",
):
    REQUIRED_VERIFICATION_ROWS[laptop_pair] = (
        "OEM_SPEC_VERIFICATION_REQUIRED(minus-1 resolution; do not invent CPU/"
        "GPU/RAM/storage/display or exact SKUs)"
    )

EVIDENCE_STATUS_ROWS: dict[str, str] = {
    "CAT4_P024_P028": "INSUFFICIENT_GRADE_MINUS_1_QUARANTINE",
    "CAT7_P045_P046": "CATALOG_ONLY_PARTIAL_FIT_INFO_GAP",
}
for laptop_pair in (
    "CAT8_P047_P048",
    "CAT8_P047_P049",
    "CAT8_P047_P050",
    "CAT8_P048_P049",
    "CAT8_P048_P050",
    "CAT8_P049_P050",
):
    EVIDENCE_STATUS_ROWS[laptop_pair] = "INSUFFICIENT_GRADE_MINUS_1_QUARANTINE"

SPECIAL_CASE_RATIONALE: dict[str, str] = {
    "CAT1_P003_P008": (
        "Special case (task order, CPU): cross-socket pair AM4 vs LGA1700. "
        "Original single-track judgments copied verbatim (A directed 2/0, "
        "B directed 2/0). Under Policy V2 the Track A (Direct Replacement) "
        "grade may be 0 while Track B (Purchase Alternative) is graded "
        "independently; one global grade must not be carried into both "
        "tracks. Adjudication pending."
    ),
    "CAT4_P024_P028": (
        "Special case (task order, Motherboards) plus Grade -1. Reviewer A "
        "quarantined b_to_a (-1): the catalog does not state P024's form "
        "factor. Reviewer B graded 3 symmetric and asserted ATX for P024, a "
        "specification absent from catalog evidence. The disagreement is "
        "partly evidence-rooted (missing form factor), not purely judgment "
        "divergence. Socket equality (AM5) must not be read as feature- or "
        "value-tier equality (X670E flagship vs B650 mid-range). OEM "
        "verification of P024's form factor required before resolution."
    ),
    "CAT6_P038_P041": (
        "Special case (task order, Power Supplies): flag disagreement. "
        "Reviewer A symmetric Grade 0; Reviewer B asymmetric (550W buyer -> "
        "850W = 2; 850W buyer -> 550W = 0). Wattage or price difference alone "
        "does not force Grade 0 under Policy V2; the buyer-role criterion "
        "(can each product serve the same general build role for its buyer?) "
        "applies. Adjudication pending."
    ),
}
for laptop_pair in (
    "CAT8_P047_P048",
    "CAT8_P047_P049",
    "CAT8_P047_P050",
    "CAT8_P048_P049",
    "CAT8_P048_P050",
    "CAT8_P049_P050",
):
    SPECIAL_CASE_RATIONALE[laptop_pair] = (
        "Special case (task order, Laptops) plus Grade -1. Reviewer B "
        "quarantined all six intra-laptop pairs (-1): catalog omits CPU, GPU, "
        "RAM, storage and display specs. Reviewer A graded 2 judged on role "
        "and price tier only. No CPU/GPU/RAM/display/SKU specifications may be "
        "invented during adjudication; OEM verification must precede any "
        "resolution, otherwise the Track B (Purchase Alternative) judgment "
        "stays PENDING."
    )
SPECIAL_CASE_RATIONALE["CAT7_P045_P046"] = (
    "Evidence note (CPU Coolers): cooler mounting fit/case clearance is not "
    "stated in the catalog (Reviewer A rationale, no -1 assigned). OEM "
    "compatibility verification is recommended when this pair reaches Track A "
    "(Direct Replacement) adjudication; no historical grade is revised."
)


def base_rationale(a: dict[str, Any], b: dict[str, Any], grade_status: str) -> str:
    return (
        "Original annotations imported verbatim (Reviewer A flow: "
        f"{a['flow']}, flag={str(a['flag']).lower()}; Reviewer B flow: "
        f"{b['flow']}, flag={str(b['flag']).lower()}). Original directional "
        f"grade agreement: {grade_status}. Two-track Policy C adjudication "
        "not yet performed; Track A / Track B fields remain PENDING."
    )


def compose_rationale(pair_id: str, a: dict[str, Any], b: dict[str, Any], grade_status: str) -> str:
    special = SPECIAL_CASE_RATIONALE.get(pair_id, "")
    base = base_rationale(a, b, grade_status)
    return f"{base} SPECIAL-CASE NOTE: {special}" if special else base


# ---------------------------------------------------------------------------
# Validation
# ---------------------------------------------------------------------------


def validate(
    forms_a: dict[str, Any],
    forms_b: dict[str, Any],
    pairs: dict[str, Any],
    snapshot: dict[str, Any],
) -> None:
    errors: list[str] = []

    pair_ids = [p["pair_id"] for p in pairs["pairs"]]
    if len(pair_ids) != 139 or len(set(pair_ids)) != 139:
        errors.append(f"canonical dataset: expected 139 unique pair ids, got {len(pair_ids)}")
    snapshot_ids = {p["id"]: p for p in snapshot["products"]}

    for tag, form in (("A", forms_a), ("B", forms_b)):
        if len(form["pairs"]) != 139:
            errors.append(f"reviewer {tag}: 139 pairs expected, got {len(form['pairs'])}")
        ids = [p["pair_id"] for p in form["pairs"]]
        if set(ids) != set(pair_ids):
            errors.append(f"reviewer {tag}: pair id set does not match canonical dataset")
        prefix = "reviewer_1" if form["reviewer_role"] == "reviewer_1" else "reviewer_2"
        for p in form["pairs"]:
            grades = []
            if p[f"{prefix}_is_asymmetric"] is True:
                directed = p[f"{prefix}_directed_grades"]
                grades = [directed["a_to_b"]["grade"], directed["b_to_a"]["grade"]]
                if p[f"{prefix}_grade"] is not None or p[f"{prefix}_rationale"] is not None:
                    errors.append(f"{p['pair_id']} ({tag}): flow exclusivity violated (scalar set on directed row)")
            else:
                grades = [p[f"{prefix}_grade"]]
                if p[f"{prefix}_directed_grades"] is not None:
                    errors.append(f"{p['pair_id']} ({tag}): flow exclusivity violated (directed set on scalar row)")
            for grade in grades:
                if grade not in VALID_GRADES:
                    errors.append(f"{p['pair_id']} ({tag}): invalid grade {grade}")
            for side in ("a", "b"):
                prod = p["product_" + side]
                ref = snapshot_ids.get(prod["id"])
                if ref is None or ref["name"] != prod["name"] or ref["categoryId"] != prod["categoryId"]:
                    errors.append(f"{p['pair_id']} ({tag}): product {side} mismatch vs snapshot")

    coverage = 2 * len(pair_ids)
    if errors:
        for e in errors:
            print("VALIDATION ERROR:", e, file=sys.stderr)
        raise SystemExit(1)
    print(f"Validation passed: 139 unique pair ids, {coverage} directed relationships x 2 reviewers covered.")


# ---------------------------------------------------------------------------
# Matrix assembly
# ---------------------------------------------------------------------------


def build_rows(
    forms_a: dict[str, Any],
    forms_b: dict[str, Any],
    snapshot: dict[str, Any],
) -> list[dict[str, str]]:
    snapshot_ids = {p["id"]: p for p in snapshot["products"]}
    a_by_pair = {p["pair_id"]: p for p in forms_a["pairs"]}
    b_by_pair = {p["pair_id"]: p for p in forms_b["pairs"]}

    rows: list[dict[str, str]] = []
    for pair_id in sorted(a_by_pair):
        pa, pb = a_by_pair[pair_id], b_by_pair[pair_id]
        flow_a = reviewer_flow(pa, "reviewer_1")
        flow_b = reviewer_flow(pb, "reviewer_2")
        fa_flag = "true" if flow_a["flag"] else "false"
        fb_flag = "true" if flow_b["flag"] else "false"
        fmt = lambda v: "" if v is None else str(v)  # noqa: E731
        grade_status = grade_agreement_status(flow_a, flow_b)
        prod_a = snapshot_ids[pa["product_a"]["id"]]
        prod_b = snapshot_ids[pa["product_b"]["id"]]
        rows.append(
            {
                "pair_id": pair_id,
                "category": CATEGORY_NAMES[pa["category_id"]],
                "product_a_id": str(prod_a["id"]),
                "product_a_name": prod_a["name"],
                "product_b_id": str(prod_b["id"]),
                "product_b_name": prod_b["name"],
                "reviewer_a_original_a_to_b": fmt(flow_a["a_to_b"]),
                "reviewer_a_original_b_to_a": fmt(flow_a["b_to_a"]),
                "reviewer_a_original_asymmetry_flag": fa_flag,
                "reviewer_b_original_a_to_b": fmt(flow_b["a_to_b"]),
                "reviewer_b_original_b_to_a": fmt(flow_b["b_to_a"]),
                "reviewer_b_original_asymmetry_flag": fb_flag,
                "flag_agreement_status": flag_agreement_status(fa_flag, fb_flag),
                "grade_agreement_status": grade_status,
                "original_grade_minus_one_status": minus_one_status(flow_a, flow_b),
                "direct_replacement_a_to_b": "PENDING",
                "direct_replacement_b_to_a": "PENDING",
                "purchase_alternative_a_to_b": "PENDING",
                "purchase_alternative_b_to_a": "PENDING",
                "evidence_status": EVIDENCE_STATUS_ROWS.get(
                    pair_id, "CATALOG_ONLY_SUFFICIENT"
                ),
                "missing_specifications": MISSING_SPECS_ROWS.get(
                    pair_id, "none identified"
                ),
                "required_verification": REQUIRED_VERIFICATION_ROWS.get(
                    pair_id, "NONE"
                ),
                "technical_evidence_sources": (
                    "catalog_snapshot_v1.json (catalog-only annotation phase; "
                    "no external evidence used yet)"
                ),
                "adjudication_status": "PENDING_TWO_TRACK_ADJUDICATION",
                "adjudicated_by": "",
                "adjudication_rationale": compose_rationale(
                    pair_id, flow_a, flow_b, grade_status
                ),
                "policy_version": POLICY_VERSION,
            }
        )
    return rows


def summarize(rows: list[dict[str, str]]) -> None:
    from collections import Counter

    for column in (
        "flag_agreement_status",
        "grade_agreement_status",
        "original_grade_minus_one_status",
        "evidence_status",
        "required_verification",
    ):
        print(f"{column}: {dict(Counter(r[column] for r in rows))}")


def main() -> None:
    forms_a, forms_b, pairs, snapshot, _paths = load_sources()
    validate(forms_a, forms_b, pairs, snapshot)
    rows = build_rows(forms_a, forms_b, snapshot)
    if len(rows) != 139:
        raise SystemExit(f"expected 139 rows, built {len(rows)}")
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    with OUT_CSV.open("w", encoding="utf-8", newline="") as handle:
        writer = csv.DictWriter(handle, fieldnames=COLUMNS, quoting=csv.QUOTE_MINIMAL)
        writer.writeheader()
        writer.writerows(rows)
    # Post-write verification: strict UTF-8 read-back and column/row integrity.
    with OUT_CSV.open("r", encoding="utf-8", newline="") as handle:
        reader = csv.DictReader(handle)
        read_rows = list(reader)
        assert reader.fieldnames == COLUMNS, "column order changed"
    assert len(read_rows) == 139, f"read-back rows {len(read_rows)}"
    blob = OUT_CSV.read_bytes()
    blob.decode("utf-8")  # strict UTF-8 decoding check
    if blob[:3] == b"\xef\xbb\xbf":
        raise SystemExit("unexpected UTF-8 BOM in CSV")
    assert all(ord(ch) < 128 for ch in blob.decode("utf-8")), "non-ASCII content in CSV"
    print(f"Wrote {OUT_CSV} ({len(read_rows)} rows, strict UTF-8 verified)")
    summarize(rows)


if __name__ == "__main__":
    main()
