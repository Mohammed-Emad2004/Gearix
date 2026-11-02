"""Validate a Policy V2.1 reviewer annotation form (READ-ONLY tool).

This script NEVER writes or modifies anything. It is the operational validator
that Reviewer A / Reviewer B run against their working copy of the V2.1 form
before submission. It reuses the canonical logic (pair/track/direction model,
flag-derivation rule, status pairing) from scripts/build_policy_v2_1_schema.py
so reviewer-facing validation can never diverge from the methodology.

Usage (run from the recommendation-service root):

    .venv/Scripts/python.exe scripts/validate_v2_1_reviewer_form.py \
        <path-to-form.json> \
        --expect-reviewer reviewer_A \
        --require-complete

Options:
    --expect-reviewer {reviewer_A, reviewer_B}
        Enforce that the form's reviewer_identity matches. Reviewer A must use
        "reviewer_A", Reviewer B must use "reviewer_B" (prevents submitting the
        wrong reviewer's form).
    --require-complete
        Submission gate: every directional judgment must have reached a final
        annotation-phase status (GRADED, QUARANTINED_MINUS_1, or
        RESOLVED_AFTER_CLARIFICATION). NOT_REVIEWED / IN_PROGRESS remaining
        means the form is NOT ready.

Exit codes: 0 = valid; 1 = invalid (see printed failures); 2 = usage error.

Checks performed (all actually executed on the given file):
  C-V1  File parses as JSON.
  C-V2  Valid against evaluation/policy_v2_1/ANNOTATION_SCHEMA_V2_1.json
        (JSON Schema draft 2020-12, format checks for date-time/URI).
  C-V3  Reviewer identity matches --expect-reviewer (when given).
  C-V4  Exactly 139 unique Pair IDs, set-equal to the canonical dataset
        (evaluation/datasets/annotation_pairs_v1.json).
  C-V5  Product IDs/names/categories match the frozen catalog snapshot
        (evaluation/datasets/catalog_snapshot_v1.json).
  C-V6  All 556 directional judgment slots (4 per pair) exist with valid
        status/grade/rationale pairing (schema-asserted; double-checked here).
  C-V7  Reviewer-entered asymmetry_flags (when non-null) match the DERIVED
        per-track flags and never assert SYMMETRIC/ASYMMETRIC before both
        directions of the track are resolved (Policy V2.1 Section 3.2).
  C-V8  No historical Rev 1.1.3 field names; no adjudication-only fields
        inside the reviewer form (data-model isolation).
  C-V9  (with --require-complete) Completion gate reached.

The tool ends with a PROGRESS summary the reviewers can use for tracking:
counts per status and per track, plus completion percentage.
"""
from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path
from typing import Any

sys.path.insert(0, str(Path(__file__).resolve().parent))

# Import the canonical methodology implementation (same directory).
import build_policy_v2_1_schema as v21

BASE_DIR = Path(__file__).resolve().parent.parent
SCHEMA_PATH = BASE_DIR / "evaluation" / "policy_v2_1" / "ANNOTATION_SCHEMA_V2_1.json"
CANONICAL_PATH = BASE_DIR / "evaluation" / "datasets" / "annotation_pairs_v1.json"
SNAPSHOT_PATH = BASE_DIR / "evaluation" / "datasets" / "catalog_snapshot_v1.json"

FINAL_ANNOTATION_STATUSES = {"GRADED", "QUARANTINED_MINUS_1", "RESOLVED_AFTER_CLARIFICATION"}
OPEN_STATUSES = {"NOT_REVIEWED", "IN_PROGRESS"}


class Report:
    def __init__(self) -> None:
        self.failures: list[str] = []

    def fail(self, msg: str) -> None:
        self.failures.append(msg)

    def print_and_exit(self) -> int:
        for f in self.failures:
            print(f"FAIL {f}")
        print(f"RESULT: {'VALID' if not self.failures else 'INVALID'} "
              f"({len(self.failures)} failed check(s))")
        return 1 if self.failures else 0


def check_form(form: dict[str, Any], args: argparse.Namespace, rep: Report) -> dict[str, Any]:
    # C-V3: reviewer identity
    rid = form.get("reviewer_identity", {}).get("reviewer_id")
    if args.expect_reviewer and rid != args.expect_reviewer:
        rep.fail(
            f"C-V3 reviewer_identity.reviewer_id is {rid!r}, expected {args.expect_reviewer!r} "
            "- this appears to be the WRONG reviewer's form"
        )

    # Standard pair-level / judgment-level checks.
    errors = check_pairs_and_flags(form, rep.fail)

    # C-V9: completion gate
    open_slots: list[str] = []
    for pair in form["pairs"]:
        for track in v21.TRACKS:
            for direction in v21.DIRECTIONS:
                j = pair["annotations"][track][direction]
                if j["status"] in OPEN_STATUSES:
                    open_slots.append(f"{pair['pair_id']}/{track}/{direction}")
    if args.require_complete and open_slots:
        rep.fail(
            f"C-V9 --require-complete: {len(open_slots)} judgment slot(s) still open "
            f"(NOT_REVIEWED / IN_PROGRESS), e.g. {open_slots[:5]}"
        )

    # Progress summary (both in failure and success runs).
    counts: dict[str, int] = {}
    per_track = {t: dict.fromkeys(v21.JUDGMENT_STATUSES, 0) for t in v21.TRACKS}
    graded = {t: {"a_to_b": 0, "b_to_a": 0} for t in v21.TRACKS}
    quarantined = {t: {"a_to_b": 0, "b_to_a": 0} for t in v21.TRACKS}
    resolved = {t: {"a_to_b": 0, "b_to_a": 0} for t in v21.TRACKS}
    for pair in form["pairs"]:
        for track in v21.TRACKS:
            for direction in v21.DIRECTIONS:
                st = pair["annotations"][track][direction]["status"]
                counts[st] = counts.get(st, 0) + 1
                per_track[track][st] += 1
                if st == "GRADED":
                    graded[track][direction] += 1
                elif st == "QUARANTINED_MINUS_1":
                    quarantined[track][direction] += 1
                elif st == "RESOLVED_AFTER_CLARIFICATION":
                    resolved[track][direction] += 1
    total = sum(counts.values())

    summary: dict[str, Any] = {
        "form_kind": form.get("form_kind"),
        "reviewer_id": rid,
        "counts_by_status": counts,
        "graded_per_track_per_direction": graded,
        "quarantined_minus_1_per_track_per_direction": quarantined,
        "resolved_after_clarification_per_track_per_direction": resolved,
        "open_slots_examples": open_slots[:10],
        "open_slots_count": len(open_slots),
        "pct_final_status": round(100 * (total - counts.get("NOT_REVIEWED", 0)
                                 - counts.get("IN_PROGRESS", 0)) / total, 1),
    }
    print("PROGRESS summary:")
    for st, n in sorted(counts.items()):
        print(f"  {st}: {n}")
    for track in v21.TRACKS:
        print(f"  track {track}: graded={tuple(graded[track].values())} "
              f"quarantined-1={tuple(quarantined[track].values())} "
              f"resolved={tuple(resolved[track].values())} "
              f"(direction order: a_to_b, b_to_a)")
    print(f"  pct of slots at a final annotation-phase status: {summary['pct_final_status']}%")
    print(f"  open slots: {len(open_slots)}")
    if errors:
        print(f"  (pair-level cross-check errors: {len(errors)})")
    return summary


def check_pairs_and_flags(form: dict[str, Any], fail: Any) -> list[str]:
    """C-V4..C-V8. Returns the list of pair-level cross-check errors (already recorded)."""
    canonical = json.loads(CANONICAL_PATH.read_text(encoding="utf-8"))
    snapshot = {p["id"]: p for p in json.loads(SNAPSHOT_PATH.read_text(encoding="utf-8"))["products"]}
    canon_ids = {p["pair_id"] for p in canonical["pairs"]}
    form_ids = [p["pair_id"] for p in form["pairs"]]
    # C-V4
    if len(form_ids) != 139 or len(set(form_ids)) != 139:
        fail(f"C-V4 pair count/unique: {len(form_ids)} entries, "
             f"{len(set(form_ids))} unique (need 139 unique)")
    if set(form_ids) != canon_ids:
        fail("C-V4 Pair-ID set differs from the canonical dataset "
             f"(missing={sorted(canon_ids - set(form_ids))[:5]} "
             f"extra={sorted(set(form_ids) - canon_ids)[:5]})")
    by_canon = {p["pair_id"]: p for p in canonical["pairs"]}
    # C-V5
    bad_refs: list[str] = []
    for pair in form["pairs"]:
        cp = by_canon.get(pair["pair_id"])
        for side in ("a", "b"):
            ref = pair[f"product_{side}"]
            snap = snapshot.get(ref["id"])
            if (snap is None or snap["name"] != ref["name"]
                    or snap["categoryId"] != ref["categoryId"]
                    or cp is None or ref["id"] != cp[f"product_{side}"]["id"]):
                bad_refs.append(pair["pair_id"])
        if cp is not None and pair["category_id"] != cp["category_id"]:
            bad_refs.append(pair["pair_id"])
    if bad_refs:
        fail(f"C-V5 product/snapshot reference mismatches in {sorted(set(bad_refs))[:5]} "
             f"({len(set(bad_refs))} pairs affected)")
    # C-V6: status/grade pairing + evidence rules (double-checked; schema also asserts)
    pairing_bad: list[str] = []
    for pair in form["pairs"]:
        for track in v21.TRACKS:
            for direction in v21.DIRECTIONS:
                j = pair["annotations"][track][direction]
                st, gr = j["status"], j["grade"]
                where = f"{pair['pair_id']}/{track}/{direction}"
                if st in OPEN_STATUSES and gr is not None:
                    pairing_bad.append(f"{where} (open status with grade {gr})")
                if st == "GRADED" and gr not in v21.CONCRETE_GRADES:
                    pairing_bad.append(where)
                if st in ("GRADED", "QUARANTINED_MINUS_1") and not (
                    isinstance(j["rationale"], str) and j["rationale"].strip()
                ):
                    pairing_bad.append(f"{where} ({st} needs a non-empty rationale)")
                if st == "QUARANTINED_MINUS_1" and gr != -1:
                    pairing_bad.append(where)
                if st == "RESOLVED_AFTER_CLARIFICATION":
                    has_resolved = any(
                        r.get("track") == track
                        and r.get("direction") == direction
                        and r.get("resolved_pre_kappa", {}).get("status") == "RESOLVED"
                        and r.get("resolved_pre_kappa", {}).get("grade") in v21.CONCRETE_GRADES
                        and r.get("reviewer_id") == form["reviewer_identity"]["reviewer_id"]
                        for r in pair.get("clarification_records", [])
                    )
                    if gr != -1 or not has_resolved:
                        pairing_bad.append(f"{where} (RESOLVED_AFTER_CLARIFICATION needs "
                                           "original grade -1 preserved plus a resolved "
                                           "clarification record for THIS reviewer/track/direction)")
    if pairing_bad:
        fail(f"C-V6 invalid status/grade/rationale pairings in {len(pairing_bad)} slot(s), "
             f"e.g. {pairing_bad[:5]}")
    # C-V7: derived-vs-reported asymmetry flags (cross-check errors = failures)
    flag_errors = []
    for pair in form["pairs"]:
        for track in v21.TRACKS:
            derived = v21.derive_asymmetry_flag(pair, track)
            reported = pair["asymmetry_flags"][track]
            if reported is None:
                continue
            if derived in ("SYMMETRIC", "ASYMMETRIC") and reported != derived:
                flag_errors.append(f"{pair['pair_id']}/{track}: reported={reported} "
                                   f"derived={derived}")
            elif derived in ("PENDING", "QUARANTINED_MINUS_1_UNRESOLVED") and reported in (
                "SYMMETRIC", "ASYMMETRIC"):
                flag_errors.append(f"{pair['pair_id']}/{track}: cannot report "
                                   f"{reported} before both directions are resolved")
    if flag_errors:
        fail(f"C-V7 asymmetry flag cross-check failures in {len(flag_errors)} "
             f"place(s), e.g. {flag_errors[:5]}")
    # C-V8: historical field names / adjudication fields must not exist here
    text = json.dumps(form)
    hist_hits = [h for h in v21.HISTORICAL_FIELD_NAMES if h in text]
    if hist_hits:
        fail(f"C-V8 historical field names present: {hist_hits}")
    adj_hits = [h for h in v21.ADJUDICATION_ONLY_FIELDS if h in text]
    if adj_hits:
        fail(f"C-V8 adjudication-only fields present inside a reviewer form: {adj_hits}")
    return flag_errors


def main() -> int:
    ap = argparse.ArgumentParser(description="Policy V2.1 reviewer form validator (read-only)")
    ap.add_argument("form_path", type=str)
    ap.add_argument("--expect-reviewer", choices=["reviewer_A", "reviewer_B"], default=None)
    ap.add_argument("--require-complete", action="store_true")
    args = ap.parse_args()

    rep = Report()
    path = Path(args.form_path)
    if not SCHEMA_PATH.exists() or not CANONICAL_PATH.exists() or not SNAPSHOT_PATH.exists():
        print("Usage error: canonical/schema sources missing "
              f"({SCHEMA_PATH}, {CANONICAL_PATH}, {SNAPSHOT_PATH})")
        return 2

    if not path.exists():
        rep.fail(f"C-V0 form file not found: {path}")
        return rep.print_and_exit()
    try:
        form = json.loads(path.read_text(encoding="utf-8"))
    except Exception as exc:
        rep.fail(f"C-V1 file does not parse as JSON: {exc}")
        return rep.print_and_exit()

    # C-V2: real JSON Schema validation with format checks.
    import jsonschema
    schema = json.loads(SCHEMA_PATH.read_text(encoding="utf-8"))
    fmt = jsonschema.FormatChecker()
    validator = jsonschema.Draft202012Validator(schema, format_checker=fmt)
    errs = sorted(validator.iter_errors(form), key=lambda e: list(e.absolute_path))
    for e in errs[:15]:
        p = "/".join(str(x) for x in e.absolute_path)
        rep.fail(f"C-V2 schema error at '{p or '<root>'}': {e.message}")
    if len(errs) > 15:
        rep.fail(f"C-V2 ... and {len(errs) - 15} more schema error(s)")

    summary = check_form(form, args, rep)
    code = rep.print_and_exit()
    print(f"  summary: kind={summary['form_kind']} reviewer={summary['reviewer_id']} "
          f"final-status={summary['pct_final_status']}%")
    return code


if __name__ == "__main__":
    sys.exit(main())
