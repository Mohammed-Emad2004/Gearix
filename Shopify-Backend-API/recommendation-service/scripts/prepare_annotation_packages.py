"""Prepare independent human annotation packages for Level 1.1 evaluation.

Generates two independent, isolated reviewer packages:
- Reviewer A (mapped to schema role reviewer_1)
- Reviewer B (mapped to schema role reviewer_2)

Each package contains:
1. annotation_form.json — structured annotation data with identical product pairs
   and only that reviewer's unpopulated annotation fields.
2. annotation_instructions.md — complete, authoritative reviewer instructions
   implementing the Rev 1.1.3 protocol.
3. annotation_progress.json — structured completion tracker.

Protocol guarantees:
- Both reviewers evaluate the identical 139 canonical intra-category pairs.
- Zero cross-exposure: neither package contains the other reviewer's fields or responses.
- Master dataset (annotation_pairs_v1.json) and catalog snapshot (catalog_snapshot_v1.json)
  are strictly read-only and never modified.
"""

import argparse
import json
import logging
import sys
from collections import defaultdict
from datetime import UTC, datetime
from pathlib import Path
from typing import Any

logger = logging.getLogger(__name__)

PACKAGE_VERSION = "1.1.3"
EXPECTED_TOTAL_PAIRS = 139
EXPECTED_CATEGORY_PAIRS: dict[int, int] = {
    1: 28,  # CPUs (8 products) -> 8*7/2 = 28
    2: 28,  # GPUs (8 products) -> 8*7/2 = 28
    3: 15,  # RAM (6 products) -> 6*5/2 = 15
    4: 21,  # Motherboards (7 products) -> 7*6/2 = 21
    5: 21,  # Storage (7 products) -> 7*6/2 = 21
    6: 10,  # PSUs (5 products) -> 5*4/2 = 10
    7: 10,  # Coolers (5 products) -> 5*4/2 = 10
    8: 6,   # Laptops (4 products) -> 4*3/2 = 6
}

REVIEWER_CONFIGS = [
    {
        "reviewer_id": "reviewer_A",
        "reviewer_role": "reviewer_1",
        "dir_name": "reviewer_A",
        "display_name": "Reviewer A",
    },
    {
        "reviewer_id": "reviewer_B",
        "reviewer_role": "reviewer_2",
        "dir_name": "reviewer_B",
        "display_name": "Reviewer B",
    },
]


def generate_instructions(reviewer_id: str, reviewer_role: str, display_name: str) -> str:
    """Generate comprehensive, standalone reviewer instructions for a specific reviewer."""
    flag_field = f"{reviewer_role}_is_asymmetric"
    grade_field = f"{reviewer_role}_grade"
    rationale_field = f"{reviewer_role}_rationale"
    directed_field = f"{reviewer_role}_directed_grades"

    return f"""# Gearix Level 1.1 — Similar Products Annotation Instructions
**Package Version:** {PACKAGE_VERSION}
**Reviewer:** {display_name} (`{reviewer_id}`, schema slot: `{reviewer_role}`)
**Task:** Independent Offline Evaluation of Similar Products Candidate Pairs

---

## 1. Objective and Independence Mandate

You are conducting an independent offline evaluation of recommendation quality for the Gearix hardware catalog. You will evaluate **139 intra-category candidate product pairs** to determine whether the recommended candidate is a genuine substitute for the query product.

### Strict Independence Protocol
- **Blind Annotation:** You must evaluate every pair completely independently.
- **Zero Communication:** Do not discuss, compare, or share annotations, rationales, or classifications with any other reviewer until the independent annotation phase and inter-rater agreement analysis are formally complete.
- **Isolated Storage:** Your work is saved exclusively in your dedicated package (`{reviewer_id}/`). You do not have access to any other reviewer's entries.

---

## 2. Core Concepts: Substitutability vs. Complementarity

### Genuine Substitutes (Target)
Evaluate whether Product B is a viable **substitute** for Product A.
- Ask: *"If a customer is considering Product A (or if Product A is out of stock / unavailable), is Product B a suitable alternative that satisfies the same primary computing need?"*
- All pairs in this dataset are strictly **intra-category** (CPUs with CPUs, GPUs with GPUs, etc.).

### Complementary Products (Not Relevant)
Do not reward complementary or bundled relationships. For example, a motherboard is not a substitute for a CPU. Within intra-category pairs, parts that serve radically different sub-roles or form-factors that cannot replace each other must receive Grade `0`.

---

## 3. The 4-Level Relevance Rating Scale

Assign exactly one of the following grades according to the criteria below:

| Grade | Label | Technical Criteria | Example |
|:---:|:---|:---|:---|
| **`3`** | **Highly Relevant**<br>*(Drop-In Replacement)* | **Physically and architecturally interchangeable.** Identical platform, interface, and socket. Requires **zero additional compatible-parts purchase**. Direct drop-in substitute. | AMD Ryzen 5 5600 ↔ AMD Ryzen 5 5600X (both AM4, Zen 3, 65W TDP). |
| **`2`** | **Relevant**<br>*(Purchase Alternative)* | **Viable functional alternative** in the same hardware role, but may require a platform/socket/family move, or represents an upgrade/downgrade alternative. | AMD Ryzen 5 5600 (AM4) vs. Intel Core i5-12400F (LGA1700) — both 6-core mainstream gaming CPUs, but require different motherboards. |
| **`0`** | **Not Relevant**<br>*(Incompatible / Extreme Mismatch)* | **Incompatible platform, extreme tier mismatch, or functionally useless alternative.** A recommendation a buyer would reject immediately. | AMD Ryzen 5 5600 ($4,500 budget CPU) vs. AMD Ryzen 9 7950X ($24,000 flagship workstation CPU requiring AM5 + DDR5). |
| **`-1`** | **Insufficient Information**<br>*(Quarantine Flag)* | **Critical technical specification missing from the catalog** that prevents confident classification without guessing. **NOT an ordinal grade.** Quarantines the pair for specification clarification. | M.2 SSD where the catalog description omits whether the drive uses NVMe (PCIe) or SATA protocol, and the distinction materially affects compatibility. |

> [!CAUTION]
> **Do not invent grades** such as `1`. Only `3`, `2`, `0`, and `-1` are valid inputs.

---

## 4. Symmetry vs. Directional Asymmetry Protocol

Hardware substitutability is often symmetric, but buyer intent frequently introduces **directional asymmetries**:

### When Substitutability is Symmetric (`{flag_field}: false`)
- The two products are close peers in price, tier, and capability (e.g. Ryzen 5 5600 vs. Ryzen 5 5600X).
- If A is a valid alternative for B, then B is an equally valid alternative for A.
- **Workflow for symmetric pairs:**
  1. Set `{flag_field}` to `false`.
  2. Set `{grade_field}` to your grade (`3`, `2`, `0`, or `-1`).
  3. Set `{rationale_field}` to your concise technical justification.
  4. Leave `{directed_field}` as `null`.

### When Substitutability is Asymmetric (`{flag_field}: true`)
Directional asymmetry occurs when:
1. **Upgrade vs. Downgrade:** A budget SATA SSD buyer may gladly consider a faster NVMe SSD as an upgrade alternative (Grade `2`), but an NVMe SSD buyer seeking PCIe speeds will not accept a slower 2.5\" SATA drive (Grade `0`).
2. **High-Tier vs. Low-Tier Downgrade:** Recommending a budget CPU to a flagship 16-core workstation buyer is fundamentally unhelpful (Grade `0`), whereas a budget buyer might view an upper-midrange CPU as an aspirational alternative (Grade `2` or `0`).
3. **Generational Step-Up:** AM4 buyer looking at AM5 vs. AM5 buyer looking at obsolete AM4.

- **Workflow for asymmetric pairs:**
  1. Set `{flag_field}` to `true`.
  2. Leave `{grade_field}` as `null`.
  3. Leave `{rationale_field}` as `null`.
  4. Populate `{directed_field}` with two independent directional evaluations:
     - `a_to_b`: Product A is the viewed/query product; Product B is the candidate recommendation.
     - `b_to_a`: Product B is the viewed/query product; Product A is the candidate recommendation.

```json
"{directed_field}": {{
  "a_to_b": {{
    "grade": 2,
    "rationale": "SATA buyer may consider M.2 NVMe as a superior modern upgrade alternative."
  }},
  "b_to_a": {{
    "grade": 0,
    "rationale": "NVMe buyer seeking fast PCIe storage will not accept slower SATA bus."
  }}
}}
```

> [!IMPORTANT]
> **Flow Exclusivity:** For any single pair, you must use EITHER the scalar flow OR the directed flow, never both.
> - If `{flag_field}` is `false`: fill `{grade_field}` and `{rationale_field}`; `{directed_field}` must be `null`.
> - If `{flag_field}` is `true`: fill `{directed_field}`; `{grade_field}` and `{rationale_field}` must be `null`.

---

## 5. Critical Grade -1 Handling (Quarantine & Clarification Protocol)

Grade `-1` is a **quarantine flag**, not an evaluative score. It protects evaluation integrity against guesswork.

### Rules for Assigning Grade `-1`
1. **Never guess:** If the catalog description lacks critical technical details (socket type, PCIe generation, memory type, physical dimensions) required to judge compatibility, mark `-1`.
2. **Catalog-only evidence rule during initial review:** During your initial pass, you must rely **strictly on the information in the provided catalog snapshot**. Do NOT look up external specs online during initial annotation.
3. If using directed evaluation, Grade `-1` can be assigned to one or both directions (e.g. `a_to_b: -1`, `b_to_a: 0`).

### Clarification Process (Post-Annotation Stage)
Pairs flagged with Grade `-1` enter a formal, controlled clarification process:
- **Controlled Exception:** External manufacturer / OEM technical documentation may be consulted **only during this stage**, never during initial annotation.
- **Original Annotations Preserved:** Your initial `-1` grade is **never overwritten or deleted**.
- **Provenance Record:** The clarification requires recording:
  - `source_name`: Official manufacturer or OEM document name.
  - `source_url`: Verifiable URL or manual reference.
  - `checked_specification`: The specific missing attribute verified.
  - `clarification_outcome`: Technical finding resolving the ambiguity.
- **Independent Reassessment (`resolved_pre_kappa`):**
  - You will independently review the recorded evidence and assign a resolved grade (`0`, `2`, or `3`).
  - Stored separately in `grade_minus_1_clarification.resolved_pre_kappa`.
  - For directed pairs, the **affected-direction policy** applies: only the direction flagged with `-1` is reassessed by default unless the evidence materially alters the opposite direction.

---

## 6. Schema Reference for `annotation_form.json`

Every pair in your form has the following structure:

```json
{{
  "pair_id": "CAT1_P001_P002",
  "category_id": 1,
  "product_a": {{
    "id": 1,
    "name": "AMD Ryzen 5 5600",
    "price": 4500.0,
    "description": "AMD Ryzen 5 5600 desktop processor, 6 cores, 12 threads...",
    "stockQuantity": 10,
    "categoryId": 1
  }},
  "product_b": {{
    "id": 2,
    "name": "AMD Ryzen 5 5600X",
    "price": 5200.0,
    "description": "AMD Ryzen 5 5600X processor, 6 cores, 12 threads...",
    "stockQuantity": 8,
    "categoryId": 1
  }},
  "{flag_field}": null,
  "{grade_field}": null,
  "{rationale_field}": null,
  "{directed_field}": null,
  "grade_minus_1_clarification": null
}}
```

---

## 7. Concrete Worked Examples

### Example 1: Symmetric Drop-In Replacement (Grade 3)
- **Product A:** AMD Ryzen 5 5600 ($4,500, AM4, 6c/12t)
- **Product B:** AMD Ryzen 5 5600X ($5,200, AM4, 6c/12t)
- `{flag_field}`: `false`
- `{grade_field}`: `3`
- `{rationale_field}`: `"Identical socket AM4, Zen 3 architecture, same 65W TDP. Direct physical and architectural drop-in replacement with zero platform changes required."`
- `{directed_field}`: `null`

### Example 2: Symmetric Cross-Platform Alternative (Grade 2)
- **Product A:** AMD Ryzen 5 5600 ($4,500, AM4, 6c/12t)
- **Product B:** Intel Core i5-12400F ($3,200, LGA1700, 6c/12t)
- `{flag_field}`: `false`
- `{grade_field}`: `2`
- `{rationale_field}`: `"Both are 6-core mainstream gaming CPUs in comparable performance tier. Viable purchase alternative, but requires an LGA1700 motherboard rather than AM4."`
- `{directed_field}`: `null`

### Example 3: Asymmetric Upgrade/Downgrade (Directed Grades 2 and 0)
- **Product A:** Crucial MX500 1TB SATA 2.5\" SSD ($2,100)
- **Product B:** Samsung 980 1TB NVMe M.2 SSD ($2,800)
- `{flag_field}`: `true`
- `{grade_field}`: `null`
- `{rationale_field}`: `null`
- `{directed_field}`:
  - `a_to_b`: `{{"grade": 2, "rationale": "SATA buyer may consider M.2 NVMe a high-value speed upgrade alternative."}}`
  - `b_to_a`: `{{"grade": 0, "rationale": "NVMe buyer seeking 3500MB/s PCIe speeds will not accept 550MB/s SATA bus downgrade."}}`

### Example 4: Asymmetric Flagship Tier Mismatch (Directed Grades 0 and 0)
- **Product A:** AMD Ryzen 5 5600 ($4,500, 6c/12t, AM4)
- **Product B:** AMD Ryzen 9 7950X ($24,000, 16c/32t, AM5)
- `{flag_field}`: `true`
- `{grade_field}`: `null`
- `{rationale_field}`: `null`
- `{directed_field}`:
  - `a_to_b`: `{{"grade": 0, "rationale": "Massive price disparity ($4.5k vs $24k) and requires new AM5 motherboard and DDR5 RAM."}}`
  - `b_to_a`: `{{"grade": 0, "rationale": "Severe workstation performance downgrade for a flagship 16-core user."}}`

### Example 5: Insufficient Information Quarantined (Grade -1)
- **Product A:** OEM Generic M.2 512GB SSD ($1,200, description: \"Fast M.2 storage drive\")
- **Product B:** Kingston NV2 500GB NVMe SSD ($1,400)
- `{flag_field}`: `false`
- `{grade_field}`: `-1`
- `{rationale_field}`: `"Catalog description does not specify whether Product A uses SATA or NVMe protocol over the M.2 interface. Cannot determine bus compatibility without guessing; quarantined for specification clarification."`
- `{directed_field}`: `null`

---

## 8. Quality Checklist for Reviewers

Before submitting your completed `annotation_form.json`:

1. [ ] Every one of the 139 pairs has a non-null `{flag_field}` (`true` or `false`).
2. [ ] For every pair with `{flag_field}: false`, `{grade_field}` is `3`, `2`, `0`, or `-1`, `{rationale_field}` is non-empty, and `{directed_field}` is `null`.
3. [ ] For every pair with `{flag_field}: true`, `{grade_field}` and `{rationale_field}` are `null`, and both `a_to_b` and `b_to_a` in `{directed_field}` have valid grades and rationales.
4. [ ] Every grade has a concise, fact-based rationale referencing socket, platform, architecture, form factor, or performance tier.
5. [ ] No external research was conducted during the initial annotation (catalog-only evidence rule).
6. [ ] `annotation_progress.json` has been updated to reflect final counts.
"""


def generate_reviewer_form(
    master_dataset: dict[str, Any],
    reviewer_id: str,
    reviewer_role: str,
    display_name: str,
) -> dict[str, Any]:
    """Generate structured annotation form for a specific reviewer.

    Contains all 139 pairs with full product data and unpopulated fields
    belonging exclusively to this reviewer.
    """
    flag_field = f"{reviewer_role}_is_asymmetric"
    grade_field = f"{reviewer_role}_grade"
    rationale_field = f"{reviewer_role}_rationale"
    directed_field = f"{reviewer_role}_directed_grades"

    reviewer_pairs = []
    for pair in master_dataset["pairs"]:
        reviewer_pair = {
            "pair_id": pair["pair_id"],
            "category_id": pair["category_id"],
            "product_a": dict(pair["product_a"]),
            "product_b": dict(pair["product_b"]),
            flag_field: None,
            grade_field: None,
            rationale_field: None,
            directed_field: None,
            "grade_minus_1_clarification": None,
        }
        reviewer_pairs.append(reviewer_pair)

    form = {
        "package_version": PACKAGE_VERSION,
        "dataset_version": master_dataset.get("dataset_version", PACKAGE_VERSION),
        "reviewer_id": reviewer_id,
        "reviewer_role": reviewer_role,
        "display_name": display_name,
        "generated_at": datetime.now(UTC).isoformat(),
        "source_dataset": "annotation_pairs_v1.json",
        "catalog_snapshot_source": master_dataset.get("catalog_snapshot_source", "catalog_snapshot_v1.json"),
        "total_pairs": len(reviewer_pairs),
        "pairs_by_category": dict(master_dataset.get("pairs_by_category", {})),
        "annotation_legend": {
            "grade_3": "Highly Relevant (Drop-In Replacement: same platform/interface, physically interchangeable)",
            "grade_2": "Relevant (Purchase Alternative: same hardware role, may require a platform/family move)",
            "grade_0": "Not Relevant (Incompatible platform / extreme tier mismatch)",
            "grade_-1": "Insufficient Information (Requires specification clarification before adjudication)",
            "asymmetry_flag": f"Set {flag_field} to false if substitutability is symmetric; true if directional",
            "flow_exclusivity": f"If {flag_field} is false: fill {grade_field} and {rationale_field}; leave {directed_field} null. If true: leave scalar fields null; fill {directed_field} with a_to_b and b_to_a.",
            "grade_-1_policy": "Quarantine flag; use only when catalog evidence is insufficient to evaluate without guessing; external evidence allowed ONLY during post-annotation clarification.",
        },
        "pairs": reviewer_pairs,
    }
    return form


def generate_progress_tracker(
    master_dataset: dict[str, Any],
    reviewer_id: str,
    reviewer_role: str,
    display_name: str,
) -> dict[str, Any]:
    """Generate initial unstarted progress tracker for a reviewer."""
    total_pairs = len(master_dataset["pairs"])
    by_category: dict[str, dict[str, int]] = {}

    for cat_id, count in master_dataset.get("pairs_by_category", {}).items():
        by_category[str(cat_id)] = {
            "total": count,
            "completed": 0,
            "remaining": count,
        }

    pair_status = {pair["pair_id"]: "pending" for pair in master_dataset["pairs"]}

    progress = {
        "package_version": PACKAGE_VERSION,
        "dataset_version": master_dataset.get("dataset_version", PACKAGE_VERSION),
        "reviewer_id": reviewer_id,
        "reviewer_role": reviewer_role,
        "display_name": display_name,
        "status": "not_started",
        "total_pairs": total_pairs,
        "completed_pairs": 0,
        "remaining_pairs": total_pairs,
        "completion_percentage": 0.0,
        "counts": {
            "symmetric_scalar": 0,
            "asymmetric_directed": 0,
            "quarantined_grade_minus_1": 0,
        },
        "by_category": by_category,
        "pair_status": pair_status,
        "last_updated": datetime.now(UTC).isoformat(),
    }
    return progress


def validate_annotation_package(
    package_dir: Path,
    expected_reviewer_id: str,
    expected_role: str,
    master_pairs: list[dict[str, Any]],
) -> list[str]:
    """Validate completeness, integrity, and isolation of a reviewer annotation package."""
    errors: list[str] = []

    form_file = package_dir / "annotation_form.json"
    instructions_file = package_dir / "annotation_instructions.md"
    progress_file = package_dir / "annotation_progress.json"

    if not form_file.exists():
        errors.append(f"Missing {form_file}")
        return errors
    if not instructions_file.exists():
        errors.append(f"Missing {instructions_file}")
    if not progress_file.exists():
        errors.append(f"Missing {progress_file}")

    # Validate form
    try:
        with open(form_file, encoding="utf-8") as f:
            form = json.load(f)
    except Exception as exc:
        errors.append(f"Invalid JSON in {form_file}: {exc}")
        return errors

    if form.get("package_version") != PACKAGE_VERSION:
        errors.append(f"Package version {form.get('package_version')} != {PACKAGE_VERSION}")
    if form.get("reviewer_id") != expected_reviewer_id:
        errors.append(f"Reviewer ID {form.get('reviewer_id')} != {expected_reviewer_id}")
    if form.get("reviewer_role") != expected_role:
        errors.append(f"Reviewer role {form.get('reviewer_role')} != {expected_role}")

    pairs = form.get("pairs", [])
    if len(pairs) != EXPECTED_TOTAL_PAIRS:
        errors.append(f"Expected {EXPECTED_TOTAL_PAIRS} pairs in form, got {len(pairs)}")

    # Check pair matching and isolation
    expected_flag = f"{expected_role}_is_asymmetric"
    expected_grade = f"{expected_role}_grade"
    expected_rationale = f"{expected_role}_rationale"
    expected_directed = f"{expected_role}_directed_grades"

    # The other reviewer's fields that must NOT appear
    other_role = "reviewer_2" if expected_role == "reviewer_1" else "reviewer_1"
    forbidden_prefixes = [other_role, "is_asymmetric", "directed_grades", "adjudicated_grade", "adjudication_rationale"]

    seen_pair_ids = set()
    category_counts: dict[int, int] = defaultdict(int)

    for i, pair in enumerate(pairs):
        pair_id = pair.get("pair_id")
        if not pair_id:
            errors.append(f"Pair index {i} missing pair_id")
            continue
        if pair_id in seen_pair_ids:
            errors.append(f"Duplicate pair_id {pair_id} in {expected_reviewer_id}")
        seen_pair_ids.add(pair_id)

        # Match with master pair
        if i < len(master_pairs):
            m_pair = master_pairs[i]
            if pair_id != m_pair["pair_id"]:
                errors.append(f"Pair ID mismatch at index {i}: {pair_id} vs {m_pair['pair_id']}")
            if pair.get("category_id") != m_pair.get("category_id"):
                errors.append(f"Category ID mismatch on {pair_id}")
            if pair.get("product_a") != m_pair.get("product_a"):
                errors.append(f"product_a mismatch on {pair_id}")
            if pair.get("product_b") != m_pair.get("product_b"):
                errors.append(f"product_b mismatch on {pair_id}")

        category_counts[pair.get("category_id", 0)] += 1

        # Check required fields present and null
        for field in [expected_flag, expected_grade, expected_rationale, expected_directed, "grade_minus_1_clarification"]:
            if field not in pair:
                errors.append(f"Pair {pair_id} missing expected field '{field}'")
            elif pair[field] is not None:
                errors.append(f"Pair {pair_id} field '{field}' must be null, got {pair[field]}")

        # Check isolation: forbidden fields from other reviewer or adjudication must NOT be present
        for key in pair:
            for forbidden in forbidden_prefixes:
                if key.startswith(forbidden) or key == forbidden:
                    errors.append(f"LEAK: Pair {pair_id} in {expected_reviewer_id} contains forbidden key '{key}'")

    # Verify category counts
    for cat_id, expected_cnt in EXPECTED_CATEGORY_PAIRS.items():
        actual_cnt = category_counts.get(cat_id, 0)
        if actual_cnt != expected_cnt:
            errors.append(f"Category {cat_id} count {actual_cnt} != {expected_cnt}")

    # Validate progress
    try:
        with open(progress_file, encoding="utf-8") as f:
            prog = json.load(f)
        if prog.get("reviewer_id") != expected_reviewer_id:
            errors.append(f"Progress reviewer_id {prog.get('reviewer_id')} != {expected_reviewer_id}")
        if prog.get("total_pairs") != EXPECTED_TOTAL_PAIRS:
            errors.append(f"Progress total_pairs {prog.get('total_pairs')} != {EXPECTED_TOTAL_PAIRS}")
        if prog.get("completed_pairs") != 0:
            errors.append(f"Progress completed_pairs must be 0, got {prog.get('completed_pairs')}")
        if prog.get("remaining_pairs") != EXPECTED_TOTAL_PAIRS:
            errors.append(f"Progress remaining_pairs must be {EXPECTED_TOTAL_PAIRS}")
        if len(prog.get("pair_status", {})) != EXPECTED_TOTAL_PAIRS:
            errors.append(f"Progress pair_status count != {EXPECTED_TOTAL_PAIRS}")
    except Exception as exc:
        errors.append(f"Invalid progress file {progress_file}: {exc}")

    # Validate instructions
    try:
        with open(instructions_file, encoding="utf-8") as f:
            inst_text = f.read()
        if len(inst_text) < 500:
            errors.append(f"Instructions file {instructions_file} suspiciously short ({len(inst_text)} chars)")
        if expected_reviewer_id not in inst_text:
            errors.append(f"Instructions file does not mention {expected_reviewer_id}")
        if expected_flag not in inst_text:
            errors.append(f"Instructions file does not mention {expected_flag}")
        expected_labels = ["Highly Relevant", "Relevant", "Not Relevant", "Insufficient Information"]
        if not all(label in inst_text for label in expected_labels):
            errors.append("Instructions missing explicit grade definitions")
    except Exception as exc:
        errors.append(f"Could not read {instructions_file}: {exc}")

    return errors


def prepare_packages(
    dataset_path: Path,
    snapshot_path: Path,
    output_base_dir: Path,
    overwrite: bool = False,
) -> dict[str, Any]:
    """Generate independent annotation packages for Reviewer A and Reviewer B."""
    if not dataset_path.exists():
        raise FileNotFoundError(f"Master annotation dataset not found: {dataset_path}")
    if not snapshot_path.exists():
        raise FileNotFoundError(f"Catalog snapshot not found: {snapshot_path}")

    # Load and validate master dataset
    with open(dataset_path, encoding="utf-8") as f:
        master_dataset = json.load(f)

    actual_version = master_dataset.get("dataset_version")
    if actual_version != PACKAGE_VERSION:
        raise ValueError(
            f"Master dataset version is '{actual_version}', expected '{PACKAGE_VERSION}'"
        )

    pairs = master_dataset.get("pairs", [])
    if len(pairs) != EXPECTED_TOTAL_PAIRS:
        raise ValueError(
            f"Master dataset contains {len(pairs)} pairs, expected {EXPECTED_TOTAL_PAIRS}"
        )

    # Validate category distribution
    cat_counts: dict[int, int] = defaultdict(int)
    for p in pairs:
        cat_counts[p["category_id"]] += 1
    for cat_id, expected_cnt in EXPECTED_CATEGORY_PAIRS.items():
        if cat_counts[cat_id] != expected_cnt:
            raise ValueError(
                f"Master dataset category {cat_id} has {cat_counts[cat_id]} pairs, expected {expected_cnt}"
            )

    results: dict[str, Any] = {
        "generated_at": datetime.now(UTC).isoformat(),
        "packages": {},
    }

    output_base_dir.mkdir(parents=True, exist_ok=True)

    for cfg in REVIEWER_CONFIGS:
        rev_id = cfg["reviewer_id"]
        rev_role = cfg["reviewer_role"]
        disp_name = cfg["display_name"]
        pkg_dir = output_base_dir / cfg["dir_name"]

        if pkg_dir.exists() and not overwrite:
            raise FileExistsError(
                f"Package directory already exists: {pkg_dir}. Use --overwrite to replace."
            )

        pkg_dir.mkdir(parents=True, exist_ok=True)

        form_data = generate_reviewer_form(master_dataset, rev_id, rev_role, disp_name)
        form_path = pkg_dir / "annotation_form.json"
        with open(form_path, "w", encoding="utf-8") as f:
            json.dump(form_data, f, indent=2, ensure_ascii=False)
            f.write("\n")

        progress_data = generate_progress_tracker(master_dataset, rev_id, rev_role, disp_name)
        progress_path = pkg_dir / "annotation_progress.json"
        with open(progress_path, "w", encoding="utf-8") as f:
            json.dump(progress_data, f, indent=2, ensure_ascii=False)
            f.write("\n")

        instructions_text = generate_instructions(rev_id, rev_role, disp_name)
        instructions_path = pkg_dir / "annotation_instructions.md"
        with open(instructions_path, "w", encoding="utf-8") as f:
            f.write(instructions_text)

        # Validate immediately
        errors = validate_annotation_package(pkg_dir, rev_id, rev_role, pairs)
        if errors:
            raise RuntimeError(f"Package validation failed for {rev_id}:\n" + "\n".join(errors))

        results["packages"][rev_id] = {
            "directory": str(pkg_dir),
            "reviewer_role": rev_role,
            "total_pairs": len(form_data["pairs"]),
            "files": [str(form_path), str(progress_path), str(instructions_path)],
        }
        logger.info("Successfully generated and validated package for %s at %s", rev_id, pkg_dir)

    return results


def main() -> None:
    logging.basicConfig(level=logging.INFO, format="%(asctime)s | %(levelname)s | %(message)s")

    parser = argparse.ArgumentParser(
        description="Prepare independent human annotation packages for Level 1.1 evaluation."
    )
    parser.add_argument(
        "--dataset",
        type=Path,
        default=Path("evaluation/datasets/annotation_pairs_v1.json"),
        help="Path to master annotation dataset",
    )
    parser.add_argument(
        "--snapshot",
        type=Path,
        default=Path("evaluation/datasets/catalog_snapshot_v1.json"),
        help="Path to catalog snapshot",
    )
    parser.add_argument(
        "--output-dir",
        type=Path,
        default=Path("evaluation/annotation"),
        help="Directory where reviewer packages will be generated",
    )
    parser.add_argument(
        "--overwrite",
        action="store_true",
        help="Explicitly allow overwriting existing annotation package files.",
    )

    args = parser.parse_args()

    try:
        results = prepare_packages(
            dataset_path=args.dataset,
            snapshot_path=args.snapshot,
            output_base_dir=args.output_dir,
            overwrite=args.overwrite,
        )
        print("Successfully prepared independent annotation packages:")
        for rev_id, info in results["packages"].items():
            print(f"  - {rev_id} ({info['reviewer_role']}): {info['total_pairs']} pairs at {info['directory']}")
    except Exception as exc:
        logger.error("Failed to prepare annotation packages: %s", exc)
        sys.exit(1)


if __name__ == "__main__":
    main()
