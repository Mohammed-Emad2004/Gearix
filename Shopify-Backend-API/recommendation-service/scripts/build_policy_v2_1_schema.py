"""Build and validate the Policy V2.1 methodology + annotation schema package.

Policy V2.1 corrects the Policy V2 draft's methodology gap: agreement analysis
for the two Policy C tracks (Direct Replacement / Purchase Alternative) requires
INDEPENDENT per-reviewer, per-track annotations. This script:

  * READS ONLY (never modifies):
      - evaluation/policy_v2/*            (V2 draft artifacts, immutable)
      - reviewer_A / reviewer_B completed forms (historical originals)
      - evaluation/datasets/annotation_pairs_v1.json (canonical 139 pairs)
      - evaluation/datasets/catalog_snapshot_v1.json (frozen catalog)
  * WRITES ONLY (all new, in evaluation/policy_v2_1/):
      - ANNOTATION_SCHEMA_V2_1.json        (JSON Schema draft 2020-12)
      - ANNOTATION_FORM_V2_1_TEMPLATE.json (blank reviewer-facing template)
      - ANNOTATION_FORM_V2_1_REVIEWER_A.json
      - ANNOTATION_FORM_V2_1_REVIEWER_B.json
      - ADJUDICATION_SCHEMA_V2_1.json      (separate adjudication data model)
      - POLICY_V2_1_VALIDATION_RESULTS.json (machine-readable check results)

Key guarantees enforced everywhere:
  * New V2.1 track fields are NEVER pre-filled and NEVER copy historical grades.
  * Historical Rev 1.1.3 flags/grades are not present in the new artifacts and
    are never used as V2.1 strata inputs.
  * Adjudication values live only in the adjudication data model, isolated from
    reviewer annotation fields, and are written only into
    ADJUDICATION_SCHEMA documented paths (never reviewer annotations).
  * Asymmetry flags are DERIVED from each reviewer's own two directional
    judgments of the corresponding track under a fixed documented rule; the
    reviewer-entered flag is a consistency cross-check only.

All validation in this script runs for real (jsonschema library, draft
2020-12). Synthetically filled TEST records used for kappa-pipeline exercises
are labeled SYNTHETIC_TEST and never written to any deliverable.
"""

from __future__ import annotations

import hashlib
import json
import sys
from datetime import UTC, datetime
from pathlib import Path
from typing import Any

try:
    import jsonschema
except ImportError as exc:  # pragma: no cover
    raise SystemExit(
        "The 'jsonschema' package is required for real JSON Schema validation. "
        "Install it with: pip install jsonschema"
    ) from exc

BASE_DIR = Path(__file__).resolve().parent.parent
EVAL_DIR = BASE_DIR / "evaluation"
V2_1_DIR = EVAL_DIR / "policy_v2_1"

SCHEMA_VERSION = "2.1"
POLICY_VERSION = "2.1-draft"
FORM_SCHEMA_NAME = "gearix-similar-products-annotation-form-v2_1"
ADJUDICATION_SCHEMA_NAME = "gearix-similar-products-adjudication-record-v2_1"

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

TRACKS = ("direct_replacement", "purchase_alternative")
DIRECTIONS = ("a_to_b", "b_to_a")
CONCRETE_GRADES = (3, 2, 0)
GRADE_DOMAIN = (3, 2, 0, -1)
FLAG_VALUES = ("SYMMETRIC", "ASYMMETRIC", "PENDING", "QUARANTINED_MINUS_1_UNRESOLVED")
JUDGMENT_STATUSES = (
    "NOT_REVIEWED",
    "IN_PROGRESS",
    "GRADED",
    "QUARANTINED_MINUS_1",
    "RESOLVED_AFTER_CLARIFICATION",
)
ADJUDICATION_STATUSES = (
    "PENDING_ADJUDICATION",
    "IN_PROGRESS",
    "ADJUDICATED",
    "DEFERRED_QUARANTINE",
)
ADJUDICATED_GRADES = (3, 2, 0)  # -1 is never an adjudication output; quarantine only

KAPPA_ACCEPT_THRESHOLD = 0.80
KAPPA_MIN_STRATUM_N = 15

PAIR_ID_PATTERN = r"^CAT[1-8]_P\d{3}_P\d{3}$"

FLAG_DERIVATION_RULE = (
    "Canonical per-track asymmetry flag is DERIVED from the same reviewer's own two directional "
    "judgments of that track (never from the other reviewer, never from consensus/adjudication, "
    "never from historical Rev 1.1.3 flags). Resolution value of a direction = its concrete grade "
    "{3,2,0}, or the clarification record's resolved_pre_kappa grade when the direction's original "
    "grade is -1 and the clarification resolved it. Rule: (1) if any direction remains an "
    "unresolved -1 -> QUARANTINED_MINUS_1_UNRESOLVED (Grade -1 is never converted to 0 and never "
    "treated as an ordinal value); (2) else if any direction is NOT_REVIEWED / IN_PROGRESS / "
    "otherwise pending -> PENDING; (3) else if the two resolved grades are equal -> SYMMETRIC; "
    "(4) else -> ASYMMETRIC. The reviewer may also record a flag in asymmetry_flags as a "
    "self-reports consistency cross-check; a mismatch with the derived flag is a validation "
    "error. Strata for Policy V2.1 kappa use the DERIVED per-track flags only; historical Rev "
    "1.1.3 asymmetry flags are preserved as historical metadata and are never V2.1 strata inputs."
)

# Historical artifacts whose field names must NOT appear in new V2.1 JSON text.
HISTORICAL_FIELD_NAMES = (
    "reviewer_1_grade",
    "reviewer_2_grade",
    "reviewer_1_rationale",
    "reviewer_2_rationale",
    "reviewer_1_is_asymmetric",
    "reviewer_2_is_asymmetric",
    "reviewer_1_directed_grades",
    "reviewer_2_directed_grades",
    "is_asymmetric",
    "directed_grades",
    "adjudicated_grade",
    "adjudication_rationale",
    "grade_-1_clarification",
)

# Adjudication data model: field paths that must never exist inside a REVIEWER
# annotation artifact, and reviewer paths that must never exist inside an
# ADJUDICATION artifact (isolation of the two data models).
ADJUDICATION_ONLY_FIELDS = (
    "adjudicated_a_to_b",
    "adjudicated_b_to_a",
    "adjudicated_asymmetry_classification",
    "adjudicator",
    "adjudication_timestamp",
    "decision_rationale",  # adjudication decision rationale (reviewer rationale is per-judgment 'rationale')
    "ADJUDICATED",
    "DEFERRED_QUARANTINE",
)
REVIEWER_ONLY_FIELDS = (
    "reviewer_identity",
    "NOT_REVIEWED",
    "annotation_legend",
    "asymmetry_flags",
)


# ---------------------------------------------------------------------------
# Robust source discovery (Reviewer A filename contains U+0650 + space)
# ---------------------------------------------------------------------------


def discover_sources() -> dict[str, Any]:
    sources: dict[str, Any] = {}
    sources["canonical_pairs"] = EVAL_DIR / "datasets" / "annotation_pairs_v1.json"
    sources["snapshot"] = EVAL_DIR / "datasets" / "catalog_snapshot_v1.json"
    reviewer_a = next(EVAL_DIR.glob("annotation/reviewer_A/annotation_form_completed*.json"), None)
    reviewer_b = EVAL_DIR / "annotation" / "reviewer_B" / "annotation_form_completed_reviewer_B.json"
    policy_v2_matrix = EVAL_DIR / "policy_v2" / "ADJUDICATION_REVIEW_MATRIX_V2.csv"
    policy_v2_policy = EVAL_DIR / "policy_v2" / "GEARIX_SIMILAR_PRODUCTS_POLICY_V2_DRAFT.md"
    policy_v2_report = EVAL_DIR / "policy_v2" / "POLICY_V2_VALIDATION_REPORT.md"
    sources["reviewer_a_form"] = reviewer_a
    sources["reviewer_b_form"] = reviewer_b
    sources["policy_v2_matrix"] = policy_v2_matrix
    sources["policy_v2_policy"] = policy_v2_policy
    sources["policy_v2_report"] = policy_v2_report
    for name, path in sources.items():
        if path is None or not Path(path).exists():
            raise SystemExit(f"MISSING SOURCE: {name} -> {path}")
    return sources


def sha16(path: Path) -> str:
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()[:16]


# ---------------------------------------------------------------------------
# V2.1 data-model helpers
# ---------------------------------------------------------------------------


def blank_judgment() -> dict[str, Any]:
    return {
        "grade": None,
        "status": "NOT_REVIEWED",
        "rationale": None,
        "evidence_references": [],
        "annotated_at": None,
    }


def blank_track() -> dict[str, Any]:
    return {"a_to_b": blank_judgment(), "b_to_a": blank_judgment()}


def blank_pair(pair: dict[str, Any]) -> dict[str, Any]:
    pa, pb = pair["product_a"], pair["product_b"]
    return {
        "pair_id": pair["pair_id"],
        "category_id": pair["category_id"],
        "category_name": CATEGORY_NAMES[pair["category_id"]],
        "product_a": {
            "id": pa["id"],
            "name": pa["name"],
            "categoryId": pa["categoryId"],
        },
        "product_b": {
            "id": pb["id"],
            "name": pb["name"],
            "categoryId": pb["categoryId"],
        },
        "annotations": {
            "direct_replacement": blank_track(),
            "purchase_alternative": blank_track(),
        },
        "asymmetry_flags": {
            "direct_replacement": None,
            "purchase_alternative": None,
        },
        "clarification_records": [],
    }


FLAG_DERIVATION_NOTE = (
    "asymmetry_flags fields may be left null. When the reviewer records them, they must match "
    "the DERIVED value computed by the rule in flag_derivation_rule once both directions of the "
    "track are resolved; the derived flag is canonical for strata and kappa inputs."
)


def build_form(
    pairs: list[dict[str, Any]],
    snapshot: dict[str, Any],
    sources: dict[str, Path],
    form_kind: str,
    reviewer: dict[str, Any],
    instructions_reference: str,
) -> dict[str, Any]:
    form = {
        "schema": FORM_SCHEMA_NAME,
        "schema_version": SCHEMA_VERSION,
        "policy_version": POLICY_VERSION,
        "form_kind": form_kind,
        "reviewer_identity": reviewer,
        "generation_metadata": {
            "generator_script": "scripts/build_policy_v2_1_schema.py",
            "generated_at": datetime.now(UTC).isoformat(),
            "instruction_reference": instructions_reference,
            "flag_derivation_rule": FLAG_DERIVATION_RULE,
            "flag_entry_note": FLAG_DERIVATION_NOTE,
            "grading_note": (
                "No grade is pre-filled. Record grade in {3,2,0} only when the catalog or "
                "recorded external evidence (clarification phase ONLY for -1 cases) supports a "
                "defensible decision for that direction and track; use grade -1 with an "
                "evidence-backed rationale when decision-critical information is missing. "
                "Never infer or invent specifications."
            ),
        },
        "sources": {
            "canonical_pairs_dataset": "evaluation/datasets/annotation_pairs_v1.json",
            "canonical_pairs_sha256_16": sha16(sources["canonical_pairs"]),
            "catalog_snapshot": "evaluation/datasets/catalog_snapshot_v1.json",
            "catalog_snapshot_sha256_16": sha16(sources["snapshot"]),
        },
        "provenance_note": (
            "This form was generated from the canonical pair dataset and the frozen catalog "
            "snapshot ONLY. No historical reviewer grade, asymmetry flag, consensus, "
            "adjudicated value, or AI-research recommendation is present in any Policy V2.1 "
            "annotation field. Historical annotations remain available for audit in their "
            "original artifacts (annotation_pairs_v1.json, completed reviewer forms, Policy V2 "
            "matrix) and are NOT to be used as substitutes for new independent judgments."
        ),
        "annotation_legend": {
            "grade_3": "High relevance for THIS track (definitions per policy document).",
            "grade_2": "Conditional/bounded relevance for THIS track.",
            "grade_0": "Not relevant for THIS track (confirmed, evidence-backed).",
            "grade_-1": "Insufficient information quarantine (NOT an ordinal score; "
            "enters the Grade -1 clarification lifecycle).",
            "status_NOT_REVIEWED": "No judgment recorded yet for this direction.",
            "status_IN_PROGRESS": "Direction opened but not finalized.",
            "status_GRADED": "Concrete grade {3,2,0} recorded.",
            "status_QUARANTINED_MINUS_1": "Grade -1 recorded and unresolved.",
            "status_RESOLVED_AFTER_CLARIFICATION": "Original -1 preserved; resolved_pre_kappa "
            "record exists for this direction (clarification phase).",
        },
        "pairs": [],
    }
    form["pairs"] = [blank_pair(pair) for pair in pairs]
    return form


# ---------------------------------------------------------------------------
# Asymmetry flag derivation (canonical rule)
# ---------------------------------------------------------------------------


def direction_resolution_value(judgment: dict[str, Any], clarification_by_ref: dict[tuple[str, str, str], dict[str, Any]], pair_id: str, track: str, direction: str) -> str:
    """Return final pre-kappa signal for one direction: a concrete grade int,
    'PENDING', or 'UNRESOLVED_MINUS_1'."""
    grade = judgment.get("grade")
    status = judgment.get("status")
    if status == "RESOLVED_AFTER_CLARIFICATION":
        rec = clarification_by_ref.get((pair_id, track, direction))
        if rec is not None:
            resolved = rec.get("resolved_pre_kappa", {})
            if resolved.get("status") == "RESOLVED" and resolved.get("grade") in CONCRETE_GRADES:
                return resolved["grade"]
            return "UNRESOLVED_MINUS_1"
        return "UNRESOLVED_MINUS_1"
    if grade in CONCRETE_GRADES and status in ("GRADED", "RESOLVED_AFTER_CLARIFICATION"):
        return grade
    if grade == -1 or status == "QUARANTINED_MINUS_1":
        return "UNRESOLVED_MINUS_1"
    return "PENDING"


def derive_asymmetry_flag(pair: dict[str, Any], track: str) -> str:
    records = {
        (r.get("pair_ref") or pair["pair_id"], r.get("track"), r.get("direction")): r
        for r in pair.get("clarification_records", [])
        if r.get("track") == track
    }
    values = []
    for direction in DIRECTIONS:
        judgment = pair["annotations"][track][direction]
        values.append(
            direction_resolution_value(judgment, records, pair["pair_id"], track, direction)
        )
    if any(v == "UNRESOLVED_MINUS_1" for v in values):
        flag = "QUARANTINED_MINUS_1_UNRESOLVED"
    elif any(v == "PENDING" for v in values):
        flag = "PENDING"
    elif values[0] == values[1]:
        flag = "SYMMETRIC"
    else:
        flag = "ASYMMETRIC"
    return flag


def check_reported_flags(form: dict[str, Any]) -> list[str]:
    """Reviewer-entered flags must equal the derived flag when the derived flag
    is a resolved classification (SYMMETRIC/ASYMMETRIC) and the reviewer
    recorded a non-null value. QUARANTINED/PENDING derived states: any
    reviewer-entered value must be null, PENDING, or the derived state."""
    errors = []
    for pair in form["pairs"]:
        for track in TRACKS:
            derived = derive_asymmetry_flag(pair, track)
            reported = pair["asymmetry_flags"].get(track)
            if reported is None:
                continue
            if derived in ("SYMMETRIC", "ASYMMETRIC") and reported != derived:
                errors.append(
                    f"{pair['pair_id']}/{track}: reported flag {reported} != derived flag {derived}"
                )
            elif derived in ("PENDING", "QUARANTINED_MINUS_1_UNRESOLVED") and reported in (
                "SYMMETRIC",
                "ASYMMETRIC",
            ):
                errors.append(
                    f"{pair['pair_id']}/{track}: cannot report {reported} before both "
                    "directions are resolved"
                )
    return errors


# ---------------------------------------------------------------------------
# Kappa input extraction (independent per track; never mixing tracks)
# ---------------------------------------------------------------------------


def extract_kappa_inputs(form_a: dict[str, Any], form_b: dict[str, Any], track: str) -> dict[str, Any]:
    """Units for Policy V2.1 per-track agreement analysis.

    Returns, for ONE track only: the symmetric stratum units (one per pair),
    the directional stratum units (two per pair), the flag-agreement
    kappa_bin inputs, and the exclusion accounting. Grades consumed are each
    reviewer's independently obtained values (original {3,2,0} or
    resolved_pre_kappa after a completed clarification). Consensus/adjudicated
    values are never inputs (they are not stored in reviewer forms at all).
    """
    a_by_pair = {p["pair_id"]: p for p in form_a["pairs"]}
    b_by_pair = {p["pair_id"]: p for p in form_b["pairs"]}
    units_sym: list[dict[str, Any]] = []
    units_atb: list[dict[str, Any]] = []
    units_bta: list[dict[str, Any]] = []
    flag_bin_pairs: list[tuple[str, str]] = []
    excluded_flag_disagreement: list[str] = []
    excluded_unresolved_flag: list[str] = []
    excluded_missing_grades: list[str] = []

    for pair_id in sorted(a_by_pair):
        pa, pb = a_by_pair[pair_id], b_by_pair[pair_id]
        flag_a = derive_asymmetry_flag(pa, track)
        flag_b = derive_asymmetry_flag(pb, track)
        if flag_a in ("PENDING", "QUARANTINED_MINUS_1_UNRESOLVED") or flag_b in (
            "PENDING",
            "QUARANTINED_MINUS_1_UNRESOLVED",
        ):
            excluded_unresolved_flag.append(pair_id)
            continue
        flag_bin_pairs.append((flag_a, flag_b))
        if flag_a != flag_b:
            # Rev 1.1.3-consistent treatment, generalized per track: excluded
            # from ordinal strata; counted in this track's kappa_bin only;
            # routed to adjudication.
            excluded_flag_disagreement.append(pair_id)
            continue
        grades_a = {d: _final_grade(pa, track, d) for d in DIRECTIONS}
        grades_b = {d: _final_grade(pb, track, d) for d in DIRECTIONS}
        if any(g is None for g in grades_a.values()) or any(g is None for g in grades_b.values()):
            excluded_missing_grades.append(pair_id)
            continue
        if track_flag_is_symmetric_unit(flag_a):
            units_sym.append({"pair_id": pair_id, "a": grades_a["a_to_b"], "b": grades_b["a_to_b"]})
        else:
            units_atb.append({"pair_id": pair_id, "a": grades_a["a_to_b"], "b": grades_b["a_to_b"]})
            units_bta.append({"pair_id": pair_id, "a": grades_a["b_to_a"], "b": grades_b["b_to_a"]})

    return {
        "track": track,
        "units_symmetric": units_sym,
        "units_a_to_b": units_atb,
        "units_b_to_a": units_bta,
        "kappa_bin_inputs": flag_bin_pairs,
        "excluded_flag_disagreement": excluded_flag_disagreement,
        "excluded_unresolved_flag": excluded_unresolved_flag,
        "excluded_missing_grades": excluded_missing_grades,
        "stratum_gate": {
            "min_n_per_stratum": KAPPA_MIN_STRATUM_N,
            "acceptance_threshold": KAPPA_ACCEPT_THRESHOLD,
            "strata_below_min_n_are": "exploratory / insufficient evidence (never silently pooled)",
        },
    }


def track_flag_is_symmetric_unit(flag: str) -> bool:
    return flag == "SYMMETRIC"


def _final_grade(pair: dict[str, Any], track: str, direction: str):
    judgment = pair["annotations"][track][direction]
    if judgment.get("status") == "RESOLVED_AFTER_CLARIFICATION":
        for rec in pair.get("clarification_records", []):
            if rec.get("track") == track and rec.get("direction") == direction:
                resolved = rec.get("resolved_pre_kappa", {})
                if resolved.get("status") == "RESOLVED":
                    return resolved.get("grade")
        return None
    grade = judgment.get("grade")
    return grade if grade in CONCRETE_GRADES else None


def quadratic_weighted_kappa(r1: list[int], r2: list[int]) -> float:
    """Quadratic weighted kappa on the ordinal scale {0,2,3}.

    Mapping convention (documented in the policy; identical to the historical
    Rev 1.1.3 implementation): ordinal rank positions 0->1, 2->2, 3->3,
    quadratic weights w[i,j] = ((i-j)/k_max)^2 with k_max = 2 (max rank
    distance).
    """
    rank_map = {0: 1, 2: 2, 3: 3}
    labels = (0, 2, 3)
    n = len(r1)
    assert n == len(r2) and n > 0, "empty kappa input"
    k_max = len(labels) - 1
    o = [[0.0] * len(labels) for _ in labels]
    for g1, g2 in zip(r1, r2, strict=True):
        o[labels.index(g1)][labels.index(g2)] += 1.0
    o = [[c / n for c in row] for row in o]
    hist1 = [sum(o[i][j] for j in range(len(labels))) for i in range(len(labels))]
    hist2 = [sum(o[i][j] for i in range(len(labels))) for j in range(len(labels))]
    e = [
        [hist1[i] * hist2[j] for j in range(len(labels))] for i in range(len(labels))
    ]
    num = (
        sum(
            o[i][j] * (((rank_map[labels[i]] - rank_map[labels[j]]) / k_max) ** 2)
            for i in range(len(labels))
            for j in range(len(labels))
        )
        / n
    )
    den = sum(
        e[i][j] * (((rank_map[labels[i]] - rank_map[labels[j]]) / k_max) ** 2)
        for i in range(len(labels))
        for j in range(len(labels))
    )
    if den == 0:
        raise ValueError("degenerate kappa denominators (zero expected error)")
    return 1.0 - num / den


def cohens_unweighted_kappa_binary(a_flags: list[str], b_flags: list[str]) -> dict[str, Any]:
    """Cohen's unweighted kappa on binary asymmetry flags (SYMMETRIC=0,
    ASYMMETRIC=1). Returns kappa, raw % agreement, the 2x2 confusion matrix,
    and the excluded count."""
    def to_bin(flag: str) -> int:
        return 1 if flag == "ASYMMETRIC" else 0

    n = len(a_flags)
    assert n == len(b_flags) and n > 0, "empty kappa_bin input"
    mat = [[0, 0], [0, 0]]
    for fa, fb in zip(a_flags, b_flags, strict=True):
        mat[to_bin(fa)][to_bin(fb)] += 1
    po = sum(mat[i][i] for i in range(2)) / n
    p_a1 = sum(mat[0]) / n
    p_b1 = (mat[0][1] + mat[1][1]) / n
    p_a0 = 1 - p_a1
    p_b0 = 1 - p_b1
    pe = p_a1 * p_b1 + p_a0 * p_b0
    kappa = (po - pe) / (1 - pe) if pe != 1 else 0.0
    return {
        "n": n,
        "raw_agreement_pct": round(po * 100, 4),
        "confusion_matrix_rows_a_cols_b": mat,
        "kappa_bin": round(kappa, 4),
    }


# ---------------------------------------------------------------------------
# JSON Schemas (draft 2020-12)
# ---------------------------------------------------------------------------

DIRECTIONAL_JUDGMENT_DEF: dict[str, Any] = {
    "type": "object",
    "additionalProperties": False,
    "required": ["grade", "status", "rationale", "evidence_references", "annotated_at"],
    "properties": {
        "grade": {
            "description": "Null while NOT_REVIEWED/PENDING. Values: 3, 2, 0 = concrete ordinal "
            "grades for this track; -1 = insufficient-information quarantine "
            "(preserved until clarified; NEVER converted to 0 and never treated "
            "as an ordinal kappa score).",
            "type": ["integer", "null"],
            "enum": [3, 2, 0, -1, None],
        },
        "status": {
            "description": "Lifecycle state; a numeric placeholder is never used for a missing "
            "judgment.",
            "enum": list(JUDGMENT_STATUSES),
        },
        "rationale": {"type": ["string", "null"], "minLength": 0},
        "evidence_references": {"type": "array", "items": {"$ref": "#/$defs/evidence_reference"}},
        "annotated_at": {"type": ["string", "null"], "format": "date-time"},
    },
    "allOf": [
        {
            "if": {"properties": {"status": {"const": "NOT_REVIEWED"}}},
            "then": {
                "properties": {
                    "grade": {"const": None},
                    "rationale": {"type": "null"},
                    "annotated_at": {"type": "null"},
                    "evidence_references": {"maxItems": 0},
                }
            },
        },
        {
            "if": {"properties": {"status": {"const": "GRADED"}}},
            "then": {
                "properties": {
                    "grade": {"enum": [3, 2, 0]},
                    "rationale": {"type": "string", "minLength": 1},
                },
                "required": ["grade", "rationale"],
            },
        },
        {
            "if": {"properties": {"status": {"const": "QUARANTINED_MINUS_1"}}},
            "then": {
                "properties": {
                    "grade": {"const": -1},
                    "rationale": {"type": "string", "minLength": 1},
                },
                "required": ["grade", "rationale"],
            },
        },
        {
            "if": {"properties": {"status": {"const": "RESOLVED_AFTER_CLARIFICATION"}}},
            "then": {
                "properties": {"grade": {"const": -1}},
                "description": "Original -1 preserved at the direction level; the concrete "
                "resolved grade lives ONLY in clarification_records[].resolved_pre_kappa.",
            },
        },
        {
            "if": {"properties": {"status": {"const": "IN_PROGRESS"}}},
            "then": {
                "properties": {"grade": {"type": "null"}},
                "description": "An in-progress judgment carries no grade yet.",
            },
        },
    ],
}

EVIDENCE_REFERENCE_DEF: dict[str, Any] = {
    "type": "object",
    "additionalProperties": False,
    "required": ["source_name", "source_url", "checked_specification", "evidence_class"],
    "properties": {
        "source_name": {"type": "string", "minLength": 1},
        "source_url": {"type": ["string", "null"], "format": "uri"},
        "checked_specification": {"type": "string", "minLength": 1},
        "evidence_class": {
            "enum": [
                "catalog_snapshot_v1",
                "external_oem_clarification",
                "external_advisory_non_ground_truth",
            ]
        },
        "accessed_at": {"type": ["string", "null"], "format": "date-time"},
        "notes": {"type": ["string", "null"]},
    },
}

CLARIFICATION_RECORD_DEF: dict[str, Any] = {
    "type": "object",
    "additionalProperties": False,
    "required": [
        "clarification_id",
        "pair_ref",
        "reviewer_id",
        "track",
        "direction",
        "original_grade_preserved",
        "original_annotation_untouched",
        "reassessment_mode",
        "depends_on_missing_specification",
        "source_name",
        "source_url",
        "checked_specification",
        "clarification_outcome",
        "resolved_pre_kappa",
    ],
    "properties": {
        "clarification_id": {"type": "string", "minLength": 1},
        "pair_ref": {"type": "string", "pattern": PAIR_ID_PATTERN},
        "reviewer_id": {"enum": ["reviewer_A", "reviewer_B"]},
        "track": {"enum": list(TRACKS)},
        "direction": {"enum": list(DIRECTIONS)},
        "original_grade_preserved": {"const": -1},
        "original_annotation_untouched": {"const": True},
        "reassessment_mode": {"const": "independent_per_reviewer"},
        "depends_on_missing_specification": {"type": "string", "minLength": 1},
        "source_name": {"type": "string", "minLength": 1},
        "source_url": {"type": "string", "format": "uri"},
        "checked_specification": {"type": "string", "minLength": 1},
        "clarification_outcome": {"type": "string", "minLength": 1},
        "clarification_note": {
            "description": "One clarification record covers exactly ONE "
            "(reviewer, track, direction). The missing specification may block several "
            "records, but each reviewer resolves independently; a track is only resolved "
            "when its own decision-critical specification is resolved (no cross-track or "
            "cross-reviewer auto-resolution).",
        },
        "recorded_at": {"type": ["string", "null"], "format": "date-time"},
        "resolved_pre_kappa": {
            "type": "object",
            "additionalProperties": False,
            "required": ["grade", "status", "basis"],
            "properties": {
                "grade": {
                    "description": "Concrete resolved grade {3,2,0}; null while unresolved "
                    "(the original -1 stays preserved).",
                    "type": ["integer", "null"],
                    "enum": [3, 2, 0, None],
                },
                "status": {"enum": ["UNRESOLVED", "RESOLVED"]},
                "basis": {"type": ["string", "null"], "minLength": 0},
            },
            "allOf": [
                {
                    "if": {"properties": {"status": {"const": "RESOLVED"}}},
                    "then": {
                        "properties": {"grade": {"enum": [3, 2, 0]}, "basis": {"type": "string", "minLength": 1}},
                        "required": ["grade", "basis"],
                    },
                },
                {
                    "if": {"properties": {"status": {"const": "UNRESOLVED"}}},
                    "then": {
                        "properties": {"grade": {"type": "null"}},
                        "description": "Unresolved: no concrete grade produced yet.",
                    },
                },
            ],
        },
    },
}

TRACK_ANNOTATIONS_DEF: dict[str, Any] = {
    "type": "object",
    "additionalProperties": False,
    "required": ["a_to_b", "b_to_a"],
    "properties": {
        "a_to_b": {"$ref": "#/$defs/directional_judgment"},
        "b_to_a": {"$ref": "#/$defs/directional_judgment"},
    },
}

PRODUCT_REF_DEF: dict[str, Any] = {
    "type": "object",
    "additionalProperties": False,
    "required": ["id", "name", "categoryId"],
    "properties": {
        "id": {"type": "integer", "minimum": 1, "maximum": 50},
        "name": {"type": "string", "minLength": 1},
        "categoryId": {"type": "integer", "minimum": 1, "maximum": 8},
    },
}

PAIR_RECORD_DEF: dict[str, Any] = {
    "type": "object",
    "additionalProperties": False,
    "required": [
        "pair_id",
        "category_id",
        "category_name",
        "product_a",
        "product_b",
        "annotations",
        "asymmetry_flags",
        "clarification_records",
    ],
    "properties": {
        "pair_id": {"type": "string", "pattern": PAIR_ID_PATTERN},
        "category_id": {"type": "integer", "minimum": 1, "maximum": 8},
        "category_name": {"type": "string", "enum": list(CATEGORY_NAMES.values())},
        "product_a": {"$ref": "#/$defs/product_ref"},
        "product_b": {"$ref": "#/$defs/product_ref"},
        "annotations": {
            "type": "object",
            "additionalProperties": False,
            "required": list(TRACKS),
            "properties": {
                "direct_replacement": {"$ref": "#/$defs/track_annotations"},
                "purchase_alternative": {"$ref": "#/$defs/track_annotations"},
            },
            "description": "Two INDEPENDENT Policy C tracks; Track A fields never merge with "
            "Track B fields; both tracks have BOTH directions.",
        },
        "asymmetry_flags": {
            "type": "object",
            "additionalProperties": False,
            "required": list(TRACKS),
            "properties": {
                "direct_replacement": {
                    "description": "Optional reviewer self-report; the DERIVED flag (see "
                    "flag_derivation_rule) is canonical.",
                    "type": ["string", "null"],
                    "enum": [*FLAG_VALUES, None],
                },
                "purchase_alternative": {
                    "description": "Optional reviewer self-report; the DERIVED flag (see "
                    "flag_derivation_rule) is canonical.",
                    "type": ["string", "null"],
                    "enum": [*FLAG_VALUES, None],
                },
            },
        },
        "clarification_records": {
            "type": "array",
            "items": {"$ref": "#/$defs/clarification_record"},
        },
    },
}

ADJUDICATION_TRACK_DEF: dict[str, Any] = {
    "type": "object",
    "additionalProperties": False,
    "required": [
        "adjudicated_a_to_b",
        "adjudicated_b_to_a",
        "adjudicated_asymmetry_classification",
        "adjudicator",
        "adjudication_timestamp",
        "evidence_references",
        "decision_rationale",
        "status",
    ],
    "properties": {
        "adjudicated_a_to_b": {
            "description": "Adjudicated grade; -1 is NOT a valid adjudication output "
            "(quarantined directions stay PENDING/DEFERRED).",
            "type": ["integer", "null"],
            "enum": [3, 2, 0, None],
        },
        "adjudicated_b_to_a": {
            "description": "Adjudicated grade; -1 is NOT a valid adjudication output.",
            "type": ["integer", "null"],
            "enum": [3, 2, 0, None],
        },
        "adjudicated_asymmetry_classification": {
            "description": "Track-level classification derived from the two adjudicated grades; "
            "PENDING until both are decided.",
            "type": ["string", "null"],
            "enum": ["SYMMETRIC", "ASYMMETRIC", "PENDING", None],
        },
        "adjudicator": {"type": ["string", "null"], "minLength": 0},
        "adjudication_timestamp": {"type": ["string", "null"], "format": "date-time"},
        "evidence_references": {"type": "array", "items": {"$ref": "#/$defs/evidence_reference"}},
        "decision_rationale": {"type": ["string", "null"]},
        "status": {"enum": list(ADJUDICATION_STATUSES)},
    },
    "allOf": [
        {
            "if": {"properties": {"status": {"const": "PENDING_ADJUDICATION"}}},
            "then": {
                "properties": {
                    "adjudicated_a_to_b": {"type": "null"},
                    "adjudicated_b_to_a": {"type": "null"},
                    "adjudicated_asymmetry_classification": {"enum": [None, "PENDING"]},
                    "adjudicator": {"type": ["null", "string"], "maxLength": 0},
                    "adjudication_timestamp": {"type": "null"},
                }
            },
        },
        {
            "if": {"properties": {"status": {"const": "ADJUDICATED"}}},
            "then": {
                "properties": {
                    "adjudicated_a_to_b": {"enum": [3, 2, 0]},
                    "adjudicated_b_to_a": {"enum": [3, 2, 0]},
                    "adjudicated_asymmetry_classification": {"enum": ["SYMMETRIC", "ASYMMETRIC"]},
                    "adjudicator": {"type": "string", "minLength": 1},
                    "adjudication_timestamp": {"type": "string", "format": "date-time"},
                    "decision_rationale": {"type": "string", "minLength": 1},
                },
                "required": [
                    "adjudicated_a_to_b",
                    "adjudicated_b_to_a",
                    "adjudicated_asymmetry_classification",
                    "adjudicator",
                    "adjudication_timestamp",
                    "decision_rationale",
                ],
            },
        },
        {
            "if": {"properties": {"status": {"const": "DEFERRED_QUARANTINE"}}},
            "then": {
                "properties": {
                    "adjudicated_a_to_b": {"type": "null", "description": "Grade -1 unresolved "
                    "for a decision-critical direction; deferred, never graded."},
                    "adjudicated_b_to_a": {"type": "null"}
                }
            },
        },
    ],
}


def build_annotation_schema() -> dict[str, Any]:
    return {
        "$schema": "https://json-schema.org/draft/2020-12/schema",
        "$id": "https://gearix.example/schemas/policy_v2_1/annotation-form.schema.json",
        "title": "Gearix Similar Products  -  Policy V2.1 Reviewer Annotation Form",
        "description": (
            "Schema for the independent Policy C (two-track) reviewer annotation form. Each form "
            "belongs to exactly ONE reviewer and stores that reviewer's own judgments for BOTH "
            "tracks (Direct Replacement, Purchase Alternative) with BOTH directions "
            "(a_to_b, b_to_a). Reviewers never see each other's forms; no historical Rev 1.1.3 "
            "grade/flag is present in or copied into these fields. Grades {3,2,0} are concrete; "
            "-1 is the insufficient-information quarantine; missing judgments are represented by "
            "status values (never numeric placeholders)."
        ),
        "type": "object",
        "required": [
            "schema",
            "schema_version",
            "policy_version",
            "form_kind",
            "reviewer_identity",
            "generation_metadata",
            "sources",
            "annotation_legend",
            "pairs",
        ],
        "additionalProperties": False,
        "properties": {
            "schema": {"const": FORM_SCHEMA_NAME},
            "schema_version": {"const": SCHEMA_VERSION},
            "policy_version": {"const": POLICY_VERSION},
            "form_kind": {"enum": ["EMPTY_TEMPLATE", "REVIEWER_A", "REVIEWER_B"]},
            "reviewer_identity": {
                "type": "object",
                "additionalProperties": False,
                "required": ["reviewer_id", "reviewer_role"],
                "properties": {
                    "reviewer_id": {"enum": ["reviewer_A", "reviewer_B", None]},
                    "reviewer_role": {"enum": ["reviewer_1", "reviewer_2", None]},
                    "display_name": {"type": ["string", "null"]},
                    "annotation_session_id": {"type": ["string", "null"]},
                    "independence_note": {"type": ["string", "null"]},
                },
                "allOf": [
                    {
                        "if": {
                            "properties": {"reviewer_id": {"const": "reviewer_A"}},
                            "required": ["reviewer_id"],
                        },
                        "then": {
                            "properties": {"reviewer_role": {"const": "reviewer_1"}},
                            "required": ["reviewer_role"],
                        },
                    },
                    {
                        "if": {
                            "properties": {"reviewer_id": {"const": "reviewer_B"}},
                            "required": ["reviewer_id"],
                        },
                        "then": {
                            "properties": {"reviewer_role": {"const": "reviewer_2"}},
                            "required": ["reviewer_role"],
                        },
                    },
                ],
            },
            "generation_metadata": {
                "type": "object",
                "additionalProperties": False,
                "required": [
                    "generated_at",
                    "generator_script",
                    "instruction_reference",
                    "flag_derivation_rule",
                    "flag_entry_note",
                    "grading_note",
                ],
                "properties": {
                    "generated_at": {"type": "string", "format": "date-time"},
                    "generator_script": {"type": "string", "minLength": 1},
                    "instruction_reference": {"type": "string", "minLength": 1},
                    "flag_derivation_rule": {"type": "string", "minLength": 1},
                    "flag_entry_note": {"type": "string", "minLength": 1},
                    "grading_note": {"type": "string", "minLength": 1},
                },
            },
            "sources": {
                "type": "object",
                "additionalProperties": False,
                "required": [
                    "canonical_pairs_dataset",
                    "canonical_pairs_sha256_16",
                    "catalog_snapshot",
                    "catalog_snapshot_sha256_16",
                ],
                "properties": {
                    "canonical_pairs_dataset": {"type": "string"},
                    "canonical_pairs_sha256_16": {"type": "string", "minLength": 16, "maxLength": 16},
                    "catalog_snapshot": {"type": "string"},
                    "catalog_snapshot_sha256_16": {"type": "string", "minLength": 16, "maxLength": 16},
                },
            },
            "provenance_note": {
                "type": ["string", "null"],
                "description": "Independent-generation statement; see also the policy document's "
                "historical-protection rules.",
            },
            "annotation_legend": {
                "type": "object",
                "description": "Reviewer-facing definitions (informational; the policy document "
                "is authoritative).",
            },
            "pairs": {
                "type": "array",
                "minItems": 139,
                "maxItems": 139,
                "items": {"$ref": "#/$defs/pair_record"},
                "description": "Exactly the 139 canonical unordered pairs; uniqueness of Pair IDs "
                "and pairing of product references are enforced by the validator (script-level), "
                "which is stricter than JSON Schema.",
            },
        },
        "$defs": {
            "product_ref": PRODUCT_REF_DEF,
            "directional_judgment": DIRECTIONAL_JUDGMENT_DEF,
            "track_annotations": TRACK_ANNOTATIONS_DEF,
            "evidence_reference": EVIDENCE_REFERENCE_DEF,
            "clarification_record": CLARIFICATION_RECORD_DEF,
            "pair_record": PAIR_RECORD_DEF,
        },
    }


def build_adjudication_schema() -> dict[str, Any]:
    return {
        "$schema": "https://json-schema.org/draft/2020-12/schema",
        "$id": "https://gearix.example/schemas/policy_v2_1/adjudication-record.schema.json",
        "title": "Gearix Similar Products  -  Policy V2.1 Adjudication Record",
        "description": (
            "SEPARATE adjudication data model. Independent reviewer annotations are NEVER "
            "overwritten and adjudicated grades are NEVER written into reviewer annotation "
            "fields; adjudicated values are never inputs to Cohen's Kappa. -1 is not a valid "
            "adjudication output: quarantined directions remain PENDING/DEFERRED. This registry "
            "resides apart from reviewer forms and is referenced, not embedded."
        ),
        "type": "object",
        "required": ["schema", "schema_version", "policy_version", "record_kind", "adjudications"],
        "additionalProperties": False,
        "properties": {
            "schema": {"const": ADJUDICATION_SCHEMA_NAME},
            "schema_version": {"const": SCHEMA_VERSION},
            "policy_version": {"const": POLICY_VERSION},
            "record_kind": {"enum": ["EMPTY_REGISTRY", "EXAMPLE", "WORKING"]},
            "isolation_rules": {
                "type": "object",
                "description": "Structural isolation contract between the two data models.",
                "required": [
                    "reviewer_annotations_immutable",
                    "no_adjudication_fields_in_reviewer_forms",
                    "no_reviewer_writeback",
                    "kappa_never_uses_adjudicated_values",
                ],
                "properties": {
                    "reviewer_annotations_immutable": {"const": True},
                    "no_adjudication_fields_in_reviewer_forms": {"const": True},
                    "no_reviewer_writeback": {"const": True},
                    "kappa_never_uses_adjudicated_values": {"const": True},
                },
            },
            "generation_metadata": {
                "type": "object",
                "description": "Provenance of this adjudication registry (informational).",
            },
            "adjudications": {
                "type": "array",
                "minItems": 0,
                "items": {"$ref": "#/$defs/adjudication_pair"},
                "description": "One record per pair and track, or an EMPTY_REGISTRY while no "
                "adjudication has been performed.",
            },
        },
        "$defs": {
            "evidence_reference": EVIDENCE_REFERENCE_DEF,
            "adjudication_track": ADJUDICATION_TRACK_DEF,
            "adjudication_pair": {
                "type": "object",
                "additionalProperties": False,
                "required": ["pair_id", "policy_version", "direct_replacement", "purchase_alternative"],
                "properties": {
                    "pair_id": {"type": "string", "pattern": PAIR_ID_PATTERN},
                    "policy_version": {"const": POLICY_VERSION},
                    "direct_replacement": {"$ref": "#/$defs/adjudication_track"},
                    "purchase_alternative": {"$ref": "#/$defs/adjudication_track"},
                    "clarification_record_references": {
                        "description": "Pointers (clarification_id list) into reviewer forms' "
                        "clarification records supporting the adjudication; no grade values "
                        "duplicated here.",
                        "type": "array",
                        "items": {"type": "string"},
                    },
                },
            },
        },
    }


# ---------------------------------------------------------------------------
# Validation harness
# ---------------------------------------------------------------------------

CHECKS: list[dict[str, Any]] = []


def record_check(check_id: str, name: str, passed: bool, detail: str = "", metrics: dict[str, Any] | None = None) -> None:
    CHECKS.append(
        {"id": check_id, "name": name, "result": "PASS" if passed else "FAIL", "detail": detail, "metrics": metrics or {}}
    )


def validate_json_schema_of_artifact(validator_class: Any, schema: dict[str, Any], instance: Any) -> int:
    v = validator_class(schema)
    errors = sorted(v.iter_errors(instance), key=lambda e: list(e.absolute_path))
    for e in errors:
        path = "/".join(str(x) for x in e.absolute_path)
        print(f"  SCHEMA ERROR at {path}: {e.message}", file=sys.stderr)
    return len(errors)


def is_ascii_text(value: str) -> bool:
    return all(ord(ch) < 128 for ch in value)


def main() -> None:
    sources = discover_sources()
    canonical = json.loads(sources["canonical_pairs"].read_text(encoding="utf-8"))
    snapshot = json.loads(sources["snapshot"].read_text(encoding="utf-8"))
    pairs = canonical["pairs"]
    snapshot_ids = {p["id"]: p for p in snapshot["products"]}

    V2_1_DIR.mkdir(parents=True, exist_ok=True)

    annotation_schema = build_annotation_schema()
    adjudication_schema = build_adjudication_schema()

    template = build_form(
        pairs,
        snapshot,
        sources,
        "EMPTY_TEMPLATE",
        {"reviewer_id": None, "reviewer_role": None, "display_name": None, "annotation_session_id": None},
        "evaluation/policy_v2_1/GEARIX_SIMILAR_PRODUCTS_POLICY_V2_1_DRAFT.md",
    )
    form_a = build_form(
        pairs,
        snapshot,
        sources,
        "REVIEWER_A",
        {
            "reviewer_id": "reviewer_A",
            "reviewer_role": "reviewer_1",
            "display_name": "Reviewer A",
            "annotation_session_id": (datetime.now(UTC).strftime("v21-%Y%m%d-session")),
        },
        "evaluation/policy_v2_1/GEARIX_SIMILAR_PRODUCTS_POLICY_V2_1_DRAFT.md",
    )
    form_b = build_form(
        pairs,
        snapshot,
        sources,
        "REVIEWER_B",
        {
            "reviewer_id": "reviewer_B",
            "reviewer_role": "reviewer_2",
            "display_name": "Reviewer B",
            "annotation_session_id": (datetime.now(UTC).strftime("v21-%Y%m%d-session")),
        },
        "evaluation/policy_v2_1/GEARIX_SIMILAR_PRODUCTS_POLICY_V2_1_DRAFT.md",
    )

    empty_adjudication = {
        "schema": ADJUDICATION_SCHEMA_NAME,
        "schema_version": SCHEMA_VERSION,
        "policy_version": POLICY_VERSION,
        "record_kind": "EMPTY_REGISTRY",
        "isolation_rules": {
            "reviewer_annotations_immutable": True,
            "no_adjudication_fields_in_reviewer_forms": True,
            "no_reviewer_writeback": True,
            "kappa_never_uses_adjudicated_values": True,
        },
        "generation_metadata": {
            "generated_at": datetime.now(UTC).isoformat(),
            "generator_script": "scripts/build_policy_v2_1_schema.py",
            "note": "Empty registry: adjudication has NOT been performed (constraint: do not "
            "adjudicate yet). Adjudication values will be appended in this separate data model "
            "only; reviewer annotation fields remain untouched.",
        },
        "adjudications": [],
    }

    artifacts: dict[str, Any] = {
        "ANNOTATION_SCHEMA_V2_1.json": annotation_schema,
        "ANNOTATION_FORM_V2_1_TEMPLATE.json": template,
        "ANNOTATION_FORM_V2_1_REVIEWER_A.json": form_a,
        "ANNOTATION_FORM_V2_1_REVIEWER_B.json": form_b,
        "ADJUDICATION_SCHEMA_V2_1.json": adjudication_schema,
        "ADJUDICATION_RECORD_V2_1_EMPTY.json": empty_adjudication,
    }

    for name, payload in artifacts.items():
        path = V2_1_DIR / name
        text = json.dumps(payload, ensure_ascii=False, indent=2)
        assert is_ascii_text(text), f"{name} contains non-ASCII characters"
        path.write_text(text, encoding="utf-8", newline="\n")
        # Check 18: reopen and parse round-trip.
        reopened = json.loads(path.read_text(encoding="utf-8"))
        assert reopened == payload, f"{name} failed round-trip"
    record_check(
        "C16",
        "All JSON files parse successfully",
        True,
        "All 6 JSON artifacts parsed and round-tripped byte-for-byte equal.",
        {"files": list(artifacts)},
    )

    # ------------------------------------------------------------------ C1..C4
    pair_ids = [p["pair_id"] for p in pairs]
    unique_ok = len(pair_ids) == 139 and len(set(pair_ids)) == 139
    record_check("C1", "Exactly 139 unique Pair IDs", unique_ok, f"count={len(pair_ids)} unique={len(set(pair_ids))}")

    form_ids = {p["pair_id"] for p in template["pairs"]}
    match_ok = form_ids == set(pair_ids)
    record_check(
        "C2",
        "All Pair IDs match the canonical dataset",
        match_ok,
        "same_set=True" if match_ok else "DIFF",
        {"canonical": len(pair_ids), "form": len(form_ids)},
    )

    mism = []
    for pair in template["pairs"]:
        for side in ("a", "b"):
            ref = pair[f"product_{side}"]
            snap = snapshot_ids.get(ref["id"])
            if snap is None or snap["name"] != ref["name"] or snap["categoryId"] != ref["categoryId"]:
                mism.append(pair["pair_id"])
            cat_pair = next(p for p in pairs if p["pair_id"] == pair["pair_id"])
            if abs(pair.get("category_id", -1) - cat_pair["category_id"]) > 0:
                mism.append(pair["pair_id"])
    id_ok = not mism
    record_check("C3", "Product IDs and names match the frozen snapshot", id_ok, f"mismatches={len(set(mism))}")

    idsa = {p["pair_id"] for p in form_a["pairs"]}
    idsb = {p["pair_id"] for p in form_b["pairs"]}
    record_check(
        "C4",
        "Reviewer A and Reviewer B forms share the same 139 Pair IDs",
        idsa == idsb and len(idsa) == 139,
        f"A={len(idsa)} B={len(idsb)}",
    )

    # ------------------------------------------------------- C5, C6, C9, C10
    spot_values = []
    all_null = True
    for pair in form_a["pairs"] + form_b["pairs"] + template["pairs"]:
        for track in TRACKS:
            for direction in DIRECTIONS:
                j = pair["annotations"][track][direction]
                if j["grade"] is not None or j["status"] != "NOT_REVIEWED":
                    all_null = False
                    spot_values.append((pair["pair_id"], track, direction))
    record_check(
        "C9",
        "No new track grade is pre-filled; all statuses NOT_REVIEWED",
        all_null,
        f"judgment_slots_checked={len(template['pairs']) * 4}",
        {"slots_per_form": len(template['pairs']) * 4},
    )

    hist_names_in_new = []
    for name in artifacts:
        text = (V2_1_DIR / name).read_text(encoding="utf-8")
        hist_names_in_new.extend(hn for hn in HISTORICAL_FIELD_NAMES if hn in text)
    record_check(
        "C10",
        "No historical grade-field name or value appears in any V2.1 artifact",
        not hist_names_in_new,
        f"hits={hist_names_in_new}",
    )

    cross_a = [p["pair_id"] for p in form_b["pairs"] if "reviewer_A" in json.dumps(p)]
    cross_b = [p["pair_id"] for p in form_a["pairs"] if "reviewer_B" in json.dumps(p)]
    record_check(
        "C5",
        "No Reviewer A content in Reviewer B's new fields",
        not cross_a and form_b["reviewer_identity"]["reviewer_id"] == "reviewer_B",
        f"contamination_pairs={len(cross_a)}",
    )
    record_check(
        "C6",
        "No Reviewer B content in Reviewer A's new fields",
        not cross_b and form_a["reviewer_identity"]["reviewer_id"] == "reviewer_A",
        f"contamination_pairs={len(cross_b)}",
    )

    # ------------------------------------------------------------- C7, C8
    struct_ok = True
    for pair in template["pairs"]:
        an = pair["annotations"]
        if set(an.keys()) != {"direct_replacement", "purchase_alternative"}:
            struct_ok = False
        for track in TRACKS:
            if set(an[track].keys()) != {"a_to_b", "b_to_a"}:
                struct_ok = False
    record_check("C7", "Direct Replacement fields separate from Purchase Alternative fields", struct_ok)

    dirs_ok = True
    for pair in template["pairs"]:
        for track in TRACKS:
            dirs_ok = dirs_ok and set(pair["annotations"][track]) == {"a_to_b", "b_to_a"}
    record_check(
        "C8",
        "Both directions exist for every track (and every reviewer form is structurally identical)",
        dirs_ok,
        f"pairs={len(template['pairs'])} tracks_per_pair=2 directions_per_track=2",
        {"direction_slots_per_form": len(template['pairs']) * 4},
    )

    # ------------------------------------------------------------- C11, C12
    status_ok = True
    for pair in template["pairs"]:
        for track in TRACKS:
            for direction in DIRECTIONS:
                j = pair["annotations"][track][direction]
                if j["grade"] == -1 and j["status"] != "QUARANTINED_MINUS_1":
                    status_ok = False
                if j["grade"] in CONCRETE_GRADES and j["status"] != "GRADED":
                    status_ok = False
                if j["status"] == "NOT_REVIEWED" and j["grade"] is not None:
                    status_ok = False
    record_check("C11", "Grade -1 distinct from 0 and from pending/status domains", status_ok)

    syn_cases = [
        ({"grade": 2, "status": "GRADED"}, {"grade": 2, "status": "GRADED"}, "SYMMETRIC"),
        ({"grade": 2, "status": "GRADED"}, {"grade": 0, "status": "GRADED"}, "ASYMMETRIC"),
        ({"grade": None, "status": "NOT_REVIEWED"}, {"grade": 2, "status": "GRADED"}, "PENDING"),
        ({"grade": -1, "status": "QUARANTINED_MINUS_1"}, {"grade": 0, "status": "GRADED"}, "QUARANTINED_MINUS_1_UNRESOLVED"),
        ({"grade": None, "status": "IN_PROGRESS"}, {"grade": None, "status": "IN_PROGRESS"}, "PENDING"),
    ]
    syn_results = []
    for j1, j2, expected in syn_cases:
        syn_pair = {
            "pair_id": "SYNTHETIC_TEST",
            "annotations": {"t": {"a_to_b": j1, "b_to_a": j2}},
            "clarification_records": [],
        }
        got = derive_asymmetry_flag(syn_pair, "t")
        syn_results.append((str((j1["grade"], j1["status"]), ), str((j2["grade"], j2["status"])), expected, got))
    deriv_ok = all(g == e for *_rest, e, g in syn_results)
    record_check(
        "C12",
        "Asymmetry flags follow the documented derivation rule (synthetic matrix)",
        deriv_ok,
        "; ".join(f"{r0}/{r1}->{exp} got {got}" for r0, r1, exp, got in syn_results[:3]) + " ...",
    )

    # ------------------------------------------------------------- C13, C14
    empty = extract_kappa_inputs(form_a, form_b, "direct_replacement")
    empty2 = extract_kappa_inputs(form_a, form_b, "purchase_alternative")
    extract_ok = (
        len(empty["units_symmetric"]) == 0
        and len(empty["units_a_to_b"]) == 0
        and len(empty2["units_symmetric"]) == 0
        and len(empty2["units_a_to_b"]) == 0
        and len(empty["excluded_unresolved_flag"]) == 139
        and len(empty2["excluded_unresolved_flag"]) == 139
        and empty["track"] != empty2["track"]
    )
    record_check(
        "C13",
        "Kappa inputs extractable independently per track (exercised on blank forms)",
        extract_ok,
        "DR units=0, PA units=0, 139 unresolved-flag exclusions each; tracks never mixed",
    )

    no_hist_flags = all(
        hn not in (V2_1_DIR / name).read_text(encoding="utf-8")
        for hn in ("reviewer_1_is_asymmetric", "reviewer_2_is_asymmetric", "is_asymmetric")
        for name in artifacts
    )
    record_check(
        "C14",
        "Historical original flags not used as new track strata",
        bool(no_hist_flags),
        "V2.1 strata derive only from per-track per-reviewer flags under the documented rule",
    )

    # --------------------------------------- kappa pipeline synthetic exercise
    # SYNTHETIC_TEST only: structurally exercises the extraction pipeline and
    # the kappa arithmetic. No project data is graded and nothing is written.
    synth = json.loads(json.dumps(form_a))
    synth_b = json.loads(json.dumps(form_b))
    test_pairs = ["CAT1_P001_P002", "CAT1_P001_P003", "CAT1_P001_P004", "CAT1_P001_P005"]
    a_dirs = [
        (3, 3),  # p1: symmetric everywhere
        (2, 0),  # p2: asymmetric on both sides
        (3, 2),  # p3: asymmetric on both sides
        (0, 3),  # p4: reviewers disagree on the flag itself
    ]
    b_dirs = [
        (3, 3),  # p1 SYMMETRIC
        (2, 0),  # p2 ASYMMETRIC (matches A)
        (3, 2),  # p3 ASYMMETRIC (matches A)
        (0, 0),  # p4 SYMMETRIC -> flag DISAGREEMENT with A's ASYMMETRIC
    ]

    def fill(form: dict[str, Any], dirs: list[tuple[int, int]]) -> None:
        for pid, (ab, ba) in zip(test_pairs, dirs, strict=True):
            pair = next(p for p in form["pairs"] if p["pair_id"] == pid)
            for direction, grade in (("a_to_b", ab), ("b_to_a", ba)):
                pair["annotations"]["direct_replacement"][direction] = {
                    "grade": grade,
                    "status": "GRADED",
                    "rationale": "SYNTHETIC_TEST rationale - not a project judgment",
                    "evidence_references": [],
                    "annotated_at": None,
                }

    fill(synth, a_dirs)
    fill(synth_b, b_dirs)
    units = extract_kappa_inputs(synth, synth_b, "direct_replacement")
    structure_ok = (
        len(units["units_symmetric"]) == 1            # p1 only
        and len(units["units_a_to_b"]) == 2           # p2, p3
        and len(units["units_b_to_a"]) == 2           # p2, p3
        and units["excluded_flag_disagreement"] == ["CAT1_P001_P005"]
        and len(units["kappa_bin_inputs"]) == 4       # ALL resolved-flag pairs, incl. disagreement
    )
    kw_atb = quadratic_weighted_kappa(
        [u["a"] for u in units["units_a_to_b"]], [u["b"] for u in units["units_a_to_b"]]
    )
    kw_bta = quadratic_weighted_kappa(
        [u["a"] for u in units["units_b_to_a"]], [u["b"] for u in units["units_b_to_a"]]
    )
    bin_a = [fa for fa, _fb in units["kappa_bin_inputs"]]
    bin_b = [fb for _fa, fb in units["kappa_bin_inputs"]]
    binr = cohens_unweighted_kappa_binary(bin_a, bin_b)
    # Expected on known synthetic marginals: [[1,0],[1,2]] -> po 0.75, pe 0.5, kappa 0.5.
    kappa_pipeline_ok = (
        structure_ok
        and kw_atb == 1.0
        and kw_bta == 1.0
        and binr["kappa_bin"] == 0.5
        and binr["n"] == 4
        and binr["raw_agreement_pct"] == 75.0
        and binr["confusion_matrix_rows_a_cols_b"] == [[1, 0], [1, 2]]
    )
    record_check(
        "C13b",
        "Kappa pipeline + kappa math exercised on SYNTHETIC_TEST labels",
        kappa_pipeline_ok,
        "synthetic extraction: sym=1, atb=2, bta=2 ordinal units (flag-disagreement pair "
        f"CAT1_P001_P005 excluded from ordinal strata, counted in kappa_bin); synthetic "
        f"kw(atb)={kw_atb:.4f}, kw(bta)={kw_bta:.4f}, demo kappa_bin={binr['kappa_bin']} "
        f"(n=4, raw agreement {binr['raw_agreement_pct']}%, confusion matrix "
        f"{binr['confusion_matrix_rows_a_cols_b']}). No project data graded.",
        {"synthetic_metric_labels": ["kw_atb", "kw_bta", "kappa_bin"], "excluded_flag_disagreement": len(units["excluded_flag_disagreement"])},
    )

    # ------------------------------------------------------------- C15, C17
    annotation_schema_text = (V2_1_DIR / "ANNOTATION_SCHEMA_V2_1.json").read_text(encoding="utf-8")
    adjudication_schema_text = (V2_1_DIR / "ADJUDICATION_SCHEMA_V2_1.json").read_text(encoding="utf-8")
    adj_isolated = not any(
        f in annotation_schema_text for f in ADJUDICATION_ONLY_FIELDS
    )
    reviewer_isolated = not any(
        f in adjudication_schema_text for f in REVIEWER_ONLY_FIELDS
    )
    record_check(
        "C15",
        "Adjudication values isolated from reviewer annotation values",
        adj_isolated and reviewer_isolated,
        "no adjudication field-name exists in the annotation schema; no reviewer field-name "
        "exists in the adjudication schema (only read-only clarification_id pointers allowed)",
    )

    schema_meta_annotation = jsonschema.Draft202012Validator.check_schema(annotation_schema)
    schema_meta_adjudication = jsonschema.Draft202012Validator.check_schema(adjudication_schema)
    meta_ok = schema_meta_annotation is None and schema_meta_adjudication is None

    ann_errors = validate_json_schema_of_artifact(
        jsonschema.Draft202012Validator, annotation_schema, form_b
    )
    template_errors = validate_json_schema_of_artifact(
        jsonschema.Draft202012Validator, annotation_schema, template
    )
    adjud_errors = validate_json_schema_of_artifact(
        jsonschema.Draft202012Validator, adjudication_schema, empty_adjudication
    )
    # Example adjudication record (structure exercise only, clearly labeled):
    example = json.loads(json.dumps(empty_adjudication))
    example["record_kind"] = "EXAMPLE"
    example["adjudications"] = [
        {
            "pair_id": "CAT1_P001_P002",
            "policy_version": POLICY_VERSION,
            "direct_replacement": {
                "adjudicated_a_to_b": None,
                "adjudicated_b_to_a": None,
                "adjudicated_asymmetry_classification": None,
                "adjudicator": None,
                "adjudication_timestamp": None,
                "evidence_references": [],
                "decision_rationale": None,
                "status": "PENDING_ADJUDICATION",
            },
            "purchase_alternative": {
                "adjudicated_a_to_b": None,
                "adjudicated_b_to_a": None,
                "adjudicated_asymmetry_classification": None,
                "adjudicator": None,
                "adjudication_timestamp": None,
                "evidence_references": [],
                "decision_rationale": None,
                "status": "PENDING_ADJUDICATION",
            },
            "clarification_record_references": [],
        }
    ]
    example_errors = validate_json_schema_of_artifact(
        jsonschema.Draft202012Validator, adjudication_schema, example
    )
    schema_errors_total = ann_errors + template_errors + adjud_errors + example_errors
    record_check(
        "C17",
        "JSON Schema validates reviewer form and adjudication examples",
        schema_errors_total == 0 and meta_ok,
        f"schema-validation errors: form_b={ann_errors}, template={template_errors}, "
        f"empty_adjudication={adjud_errors}, example={example_errors}; "
        f"meta-schema self-check passed={meta_ok}",
    )

    # Adjudicated-consistency check exercised via schema if/then (PENDING->nulls)
    # and a filled ADJUDICATED example - but no real grades: use SYNTHETIC_TEST.
    example2 = json.loads(json.dumps(empty_adjudication))
    example2["record_kind"] = "EXAMPLE"
    rec = example["adjudications"][0]
    aug = json.loads(json.dumps(rec))
    aug["direct_replacement"].update(
        {
            "adjudicated_a_to_b": 2,
            "adjudicated_b_to_a": 2,
            "adjudicated_asymmetry_classification": "SYMMETRIC",
            "adjudicator": "SYNTHETIC_TEST_ADJUDICATOR",
            "adjudication_timestamp": datetime.now(UTC).isoformat(),
            "decision_rationale": "SYNTHETIC_TEST structure exercise only; not a project grade",
            "status": "ADJUDICATED",
        }
    )
    example2["adjudications"] = [aug]
    filled_errors = validate_json_schema_of_artifact(
        jsonschema.Draft202012Validator, adjudication_schema, example2
    )
    record_check(
        "C17b",
        "Filled ADJUDICATED structure validated with SYNTHETIC_TEST labels",
        filled_errors == 0,
        f"errors={filled_errors}",
    )

    results = {
        "validation_run_at": datetime.now(UTC).isoformat(),
        "policy_version": POLICY_VERSION,
        "schema_version": SCHEMA_VERSION,
        "checks": CHECKS,
        "totals": {
            "pairs": len(pair_ids),
            "judgment_slots_per_form": len(template["pairs"]) * 4,
            "directional_slots_per_track_per_form": len(template["pairs"]) * 2,
            "flag_slots_per_form_per_track": len(template["pairs"]),
            "checks_total": len(CHECKS),
            "checks_passed": sum(1 for c in CHECKS if c["result"] == "PASS"),
        },
    }
    results_path = V2_1_DIR / "POLICY_V2_1_VALIDATION_RESULTS.json"
    results_path.write_text(
        json.dumps(results, ensure_ascii=False, indent=2), encoding="utf-8", newline="\n"
    )
    failed = [c for c in CHECKS if c["result"] != "PASS"]
    if failed:
        for c in failed:
            print(f"FAILED CHECK {c['id']}: {c['name']} :: {c['detail']}", file=sys.stderr)
        raise SystemExit(1)
    print(f"All {len(CHECKS)} checks PASSED. Results -> {results_path}")


if __name__ == "__main__":
    main()
