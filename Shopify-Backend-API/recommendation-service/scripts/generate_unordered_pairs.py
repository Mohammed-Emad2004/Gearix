"""Generate unique unordered intra-category pairs for human relevance annotation.

Reads the frozen catalog snapshot, extracts all intra-category product pairs
in deterministic order (p_a.id < p_b.id), and outputs a structured annotation
dataset with unpopulated reviewer fields.

Schema notes (Level 1.1.3 protocol-consistency audit):
- Symmetry classification has TWO levels:
    * Per-reviewer flags (agreement inputs): ``reviewer_1_is_asymmetric`` /
      ``reviewer_2_is_asymmetric`` — each reviewer's INDEPENDENT binary
      decision (null at generation; false = symmetric; true = asymmetric),
      recorded before choosing that reviewer's grading flow. Reviewers never
      see or copy each other's decisions.
    * ``is_asymmetric`` — the FINAL RESOLVED pair classification. null while
      unresolved (pre-review, or flags disagree and adjudication pending);
      once reviewer flags agree it takes that value; after adjudication it
      takes the adjudicated value. It alone determines which grading flow is
      authoritative and the compiled ground-truth structure.
- Reviewer grading flows are mutually exclusive **per reviewer** (keyed by
  that reviewer's own flag, not globally by the pair):
    * Scalar flow (reviewer's own flag ``false``): that reviewer fills their
      ``reviewer_N_grade`` / ``reviewer_N_rationale`` ORIGINAL scalars — their
      kappa_w input when both flags are false; their ``*_directed_grades``
      must then stay null.
    * Directed flow (reviewer's own flag ``true``): that reviewer fills their
      ``reviewer_N_directed_grades`` with INDEPENDENT
      ``{"a_to_b": {grade, rationale}, "b_to_a": {grade, rationale}}`` entries;
      their scalar ``*_grade`` fields must then stay null.
    * MIXED DISAGREEMENT case (valid): R1 flag false + filled scalar grade
      alongside R2 flag true + filled directed grades. Exclusivity binds each
      reviewer's own fields; it never forces the two reviewers onto the same
      flow. Grades are never duplicated or copied across directions or
      reviewers.
- ``directed_grades`` (adjudicated, post-agreement-analysis) is left null by
  the generator and must NEVER be used as a kappa input.
- Dataset versioning: ``dataset_version`` always equals the design document's
  ``Document Version`` at dataset generation time (see design doc §5.3). The
  generator DEFAULT is the CURRENT design version, "1.1.3", for a new
  generation. The existing on-disk ``annotation_pairs_v1.json`` remains at
  "1.1.2" until a deliberate regeneration with explicit ``--overwrite`` — it
  is never replaced automatically. The frozen catalog's separate
  ``snapshot_version`` (currently "1.0.0") versions the catalog data itself,
  independently of the design.
"""

import argparse
import json
import logging
import sys
from collections import defaultdict
from datetime import UTC, datetime
from pathlib import Path
from typing import Any

# Ensure recommendation-service root is on sys.path
BASE_DIR = Path(__file__).resolve().parent.parent
if str(BASE_DIR) not in sys.path:
    sys.path.insert(0, str(BASE_DIR))

from scripts.create_catalog_snapshot import verify_snapshot_integrity  # noqa: E402

logging.basicConfig(level=logging.INFO, format="%(asctime)s | %(levelname)s | %(message)s")
logger = logging.getLogger(__name__)

DEFAULT_SNAPSHOT_PATH = BASE_DIR / "evaluation" / "datasets" / "catalog_snapshot_v1.json"
DEFAULT_OUTPUT_PATH = BASE_DIR / "evaluation" / "datasets" / "annotation_pairs_v1.json"


def load_catalog_snapshot(snapshot_path: Path) -> dict[str, Any]:
    """Load and validate the frozen catalog snapshot."""
    if not snapshot_path.exists():
        raise FileNotFoundError(f"Catalog snapshot file not found: {snapshot_path}")

    with open(snapshot_path, encoding="utf-8") as f:
        data = json.load(f)

    if "products" not in data or not isinstance(data["products"], list):
        raise ValueError(f"Invalid catalog snapshot structure in {snapshot_path}")

    # Full metadata integrity check (counts and category counts recomputed
    # from the products array) before any pairs are generated from it.
    verify_snapshot_integrity(data)

    return data


def generate_unordered_pairs(products: list[dict[str, Any]]) -> list[dict[str, Any]]:
    """Generate deterministic, unique unordered intra-category pairs with empty annotation fields.

    Requirements:
    1. Only pairs within the same category.
    2. Exactly 139 unique unordered pairs for the 50-product catalog.
    3. Never generate self-pairs (p_a == p_b) or duplicate pairs.
    4. Deterministic ordering: category_id ASC, product_a.id ASC, product_b.id ASC (p_a.id < p_b.id).
    5. Stable pair ID: CAT{cat_id}_P{p_a.id:03d}_P{p_b.id:03d}.
    6. Include both products' actual catalog information.
    7. All human annotation fields left unpopulated (None / null), including
       the reviewer-specific flags ``reviewer_1_is_asymmetric`` /
       ``reviewer_2_is_asymmetric``, the resolved ``is_asymmetric`` (all null
       = no human review yet), and ``directed_grades`` (null = review has not
       branched the pair into directions).
    """
    # Group products by category ID
    by_category: dict[int, list[dict[str, Any]]] = defaultdict(list)
    for prod in products:
        cat_id = int(prod.get("categoryId", prod.get("category_id")))
        by_category[cat_id].append(prod)

    pairs: list[dict[str, Any]] = []

    # Sort categories deterministically
    for cat_id in sorted(by_category.keys()):
        cat_products = by_category[cat_id]
        # Sort products within category deterministically by ID ascending
        cat_products.sort(key=lambda p: int(p["id"]))

        n = len(cat_products)
        for i in range(n):
            for j in range(i + 1, n):
                p_a = cat_products[i]
                p_b = cat_products[j]

                id_a = int(p_a["id"])
                id_b = int(p_b["id"])
                assert id_a < id_b, f"Pair ordering violated: {id_a} >= {id_b}"

                pair_id = f"CAT{cat_id}_P{id_a:03d}_P{id_b:03d}"

                pair_entry = {
                    "pair_id": pair_id,
                    "category_id": cat_id,
                    "product_a": p_a,
                    "product_b": p_b,
                    # Annotation fields (unpopulated, awaiting human review)
                    "reviewer_1_grade": None,
                    "reviewer_2_grade": None,
                    "reviewer_1_rationale": None,
                    "reviewer_2_rationale": None,
                    # Per-reviewer INDEPENDENT asymmetry classifications
                    # (inputs to the binary kappa; recorded before the flow
                    # choice; reviewers never see or copy each other).
                    "reviewer_1_is_asymmetric": None,
                    "reviewer_2_is_asymmetric": None,
                    # is_asymmetric: FINAL RESOLVED pair classification —
                    # null while unresolved; set only after reviewer
                    # agreement or adjudication; determines flow authority
                    # and the compiled ground-truth structure.
                    "is_asymmetric": None,
                    # Reviewer-level directed grades for that reviewer's
                    # DIRECTED flow (owner's own flag = true). Each reviewer
                    # records INDEPENDENT {a_to_b, b_to_a} grades. A
                    # reviewer's scalar and directed fields are mutually
                    # exclusive by THAT REVIEWER'S OWN flag — reviewers may
                    # use different flows on the same pair (mixed
                    # disagreement cases are valid); no cross-reviewer copies.
                    "reviewer_1_directed_grades": None,
                    "reviewer_2_directed_grades": None,
                    # directed_grades: adjudicated (post-agreement-analysis)
                    # a_to_b and b_to_a entries; never pre-duplicated and
                    # NEVER used as a kappa input.
                    "directed_grades": None,
                    "adjudicated_grade": None,
                    "adjudication_rationale": None,
                }
                pairs.append(pair_entry)

    return pairs


def build_annotation_dataset(
    snapshot_path: Path,
    pairs: list[dict[str, Any]],
    version: str = "1.1.3",
) -> dict[str, Any]:
    """Assemble the top-level annotation pairs dataset with summary metadata.

    The default version ("1.1.3") equals the CURRENT design document version
    (design doc §5.3): a new generation under the current design carries
    dataset_version "1.1.3". The existing on-disk
    ``evaluation/datasets/annotation_pairs_v1.json`` stays at "1.1.2" until a
    deliberate regeneration — ``save_annotation_pairs`` refuses to replace an
    existing file unless overwrite=True is passed explicitly.
    """
    pairs_by_cat: dict[str, int] = defaultdict(int)
    for p in pairs:
        pairs_by_cat[str(p["category_id"])] += 1

    return {
        "dataset_version": version,
        "generated_at": datetime.now(UTC).isoformat(),
        "catalog_snapshot_source": str(snapshot_path.name),
        "total_pairs": len(pairs),
        "pairs_by_category": dict(sorted(pairs_by_cat.items(), key=lambda x: int(x[0]))),
        "annotation_legend": {
            "grade_3": "Highly Relevant (Drop-In Replacement: same platform/interface, physically interchangeable)",
            "grade_2": "Relevant (Purchase Alternative: same hardware role, may require a platform/family move)",
            "grade_0": "Not Relevant (Incompatible platform / extreme tier mismatch)",
            "grade_-1": "Insufficient Information (Requires specification clarification before adjudication)",
            "reviewer_is_asymmetric": (
                "reviewer_1_is_asymmetric / reviewer_2_is_asymmetric: each "
                "reviewer's INDEPENDENT binary classification (null = no review "
                "yet; false = reviewer classifies pair as symmetric; true = "
                "reviewer identifies directional asymmetry); recorded before "
                "choosing that reviewer's grading flow; never copied between "
                "reviewers; the only inputs to the binary kappa"
            ),
            "is_asymmetric": (
                "FINAL RESOLVED pair classification: null while unresolved; "
                "false = symmetry confirmed (both reviewer flags false or "
                "adjudication resolves symmetric); true = directional "
                "asymmetry (reviewer agreement on true, or adjudication). "
                "Determines the grading flow and compiled ground-truth structure."
            ),
            "reviewer_flow": (
                "Flow exclusivity is PER REVIEWER: each reviewer's scalar "
                "(reviewer_N_grade) and directed (reviewer_N_directed_grades) "
                "fields are mutually exclusive by THAT REVIEWER'S OWN flag, "
                "and only ORIGINAL (pre-adjudication) grades are agreement "
                "inputs. Mixed disagreement cases are valid (e.g. R1 flag "
                "false + ORIGINAL scalar grade alongside R2 flag true + "
                "ORIGINAL directed grades). Flags both false -> scalar "
                "stratum (original scalars as kappa_w inputs); both true -> "
                "directional strata (matching directions); disagree -> "
                "excluded from ordinal kappa until adjudication (kappa_bin "
                "only). Final resolved is_asymmetric determines only the "
                "authoritative ground-truth structure. Consensus/adjudicated "
                "fields are never kappa inputs."
            ),
        },
        "pairs": pairs,
    }


def save_annotation_pairs(
    dataset: dict[str, Any], output_path: Path, *, overwrite: bool = False
) -> None:
    """Save annotation dataset to target JSON path.

    Protection lives here (not only in the CLI): the default refuses to
    replace an existing file, so existing human review data can never be
    destroyed accidentally — including from direct function calls.
    Replacement is allowed only with the explicit ``overwrite=True`` argument.
    """
    if output_path.exists() and not overwrite:
        raise FileExistsError(
            f"Refusing to overwrite existing annotation dataset: {output_path}. "
            "Regeneration would destroy any existing human annotation data. "
            "Pass overwrite=True explicitly in order to replace it."
        )
    output_path.parent.mkdir(parents=True, exist_ok=True)
    with open(output_path, "w", encoding="utf-8") as f:
        json.dump(dataset, f, indent=2, ensure_ascii=False)
    logger.info("Saved %d annotation pairs to %s", dataset["total_pairs"], output_path)


def main() -> None:
    parser = argparse.ArgumentParser(
        description="Generate unique unordered intra-category pairs for recommendation evaluation."
    )
    parser.add_argument(
        "--snapshot",
        type=Path,
        default=DEFAULT_SNAPSHOT_PATH,
        help="Path to catalog_snapshot_v1.json",
    )
    parser.add_argument(
        "--output",
        type=Path,
        default=DEFAULT_OUTPUT_PATH,
        help="Path to output annotation_pairs_v1.json",
    )
    parser.add_argument(
        "--overwrite",
        action="store_true",
        help=(
            "Explicitly allow replacing an existing annotation dataset. Only do "
            "this BEFORE human annotation starts; regeneration would destroy "
            "existing reviewer data."
        ),
    )
    args = parser.parse_args()

    snapshot_data = load_catalog_snapshot(args.snapshot)
    products = snapshot_data["products"]

    logger.info("Loaded %d products from %s", len(products), args.snapshot)
    pairs = generate_unordered_pairs(products)

    if len(pairs) != 139:
        raise ValueError(
            f"Expected exactly 139 unique unordered pairs, but generated {len(pairs)}."
        )

    dataset = build_annotation_dataset(args.snapshot, pairs)
    save_annotation_pairs(dataset, args.output, overwrite=args.overwrite)

    print(f"Successfully generated {dataset['total_pairs']} unique unordered pairs.")
    print(f"Pairs by category: {dataset['pairs_by_category']}")


if __name__ == "__main__":
    main()
