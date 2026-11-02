# Gearix Level 1.1 — Similar Products Annotation Instructions
**Package Version:** 1.1.3
**Reviewer:** Reviewer A (`reviewer_A`, schema slot: `reviewer_1`)
**Task:** Independent Offline Evaluation of Similar Products Candidate Pairs

---

## 1. Objective and Independence Mandate

You are conducting an independent offline evaluation of recommendation quality for the Gearix hardware catalog. You will evaluate **139 intra-category candidate product pairs** to determine whether the recommended candidate is a genuine substitute for the query product.

### Strict Independence Protocol
- **Blind Annotation:** You must evaluate every pair completely independently.
- **Zero Communication:** Do not discuss, compare, or share annotations, rationales, or classifications with any other reviewer until the independent annotation phase and inter-rater agreement analysis are formally complete.
- **Isolated Storage:** Your work is saved exclusively in your dedicated package (`reviewer_A/`). You do not have access to any other reviewer's entries.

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

### When Substitutability is Symmetric (`reviewer_1_is_asymmetric: false`)
- The two products are close peers in price, tier, and capability (e.g. Ryzen 5 5600 vs. Ryzen 5 5600X).
- If A is a valid alternative for B, then B is an equally valid alternative for A.
- **Workflow for symmetric pairs:**
  1. Set `reviewer_1_is_asymmetric` to `false`.
  2. Set `reviewer_1_grade` to your grade (`3`, `2`, `0`, or `-1`).
  3. Set `reviewer_1_rationale` to your concise technical justification.
  4. Leave `reviewer_1_directed_grades` as `null`.

### When Substitutability is Asymmetric (`reviewer_1_is_asymmetric: true`)
Directional asymmetry occurs when:
1. **Upgrade vs. Downgrade:** A budget SATA SSD buyer may gladly consider a faster NVMe SSD as an upgrade alternative (Grade `2`), but an NVMe SSD buyer seeking PCIe speeds will not accept a slower 2.5" SATA drive (Grade `0`).
2. **High-Tier vs. Low-Tier Downgrade:** Recommending a budget CPU to a flagship 16-core workstation buyer is fundamentally unhelpful (Grade `0`), whereas a budget buyer might view an upper-midrange CPU as an aspirational alternative (Grade `2` or `0`).
3. **Generational Step-Up:** AM4 buyer looking at AM5 vs. AM5 buyer looking at obsolete AM4.

- **Workflow for asymmetric pairs:**
  1. Set `reviewer_1_is_asymmetric` to `true`.
  2. Leave `reviewer_1_grade` as `null`.
  3. Leave `reviewer_1_rationale` as `null`.
  4. Populate `reviewer_1_directed_grades` with two independent directional evaluations:
     - `a_to_b`: Product A is the viewed/query product; Product B is the candidate recommendation.
     - `b_to_a`: Product B is the viewed/query product; Product A is the candidate recommendation.

```json
"reviewer_1_directed_grades": {
  "a_to_b": {
    "grade": 2,
    "rationale": "SATA buyer may consider M.2 NVMe as a superior modern upgrade alternative."
  },
  "b_to_a": {
    "grade": 0,
    "rationale": "NVMe buyer seeking fast PCIe storage will not accept slower SATA bus."
  }
}
```

> [!IMPORTANT]
> **Flow Exclusivity:** For any single pair, you must use EITHER the scalar flow OR the directed flow, never both.
> - If `reviewer_1_is_asymmetric` is `false`: fill `reviewer_1_grade` and `reviewer_1_rationale`; `reviewer_1_directed_grades` must be `null`.
> - If `reviewer_1_is_asymmetric` is `true`: fill `reviewer_1_directed_grades`; `reviewer_1_grade` and `reviewer_1_rationale` must be `null`.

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
{
  "pair_id": "CAT1_P001_P002",
  "category_id": 1,
  "product_a": {
    "id": 1,
    "name": "AMD Ryzen 5 5600",
    "price": 4500.0,
    "description": "AMD Ryzen 5 5600 desktop processor, 6 cores, 12 threads...",
    "stockQuantity": 10,
    "categoryId": 1
  },
  "product_b": {
    "id": 2,
    "name": "AMD Ryzen 5 5600X",
    "price": 5200.0,
    "description": "AMD Ryzen 5 5600X processor, 6 cores, 12 threads...",
    "stockQuantity": 8,
    "categoryId": 1
  },
  "reviewer_1_is_asymmetric": null,
  "reviewer_1_grade": null,
  "reviewer_1_rationale": null,
  "reviewer_1_directed_grades": null,
  "grade_minus_1_clarification": null
}
```

---

## 7. Concrete Worked Examples

### Example 1: Symmetric Drop-In Replacement (Grade 3)
- **Product A:** AMD Ryzen 5 5600 ($4,500, AM4, 6c/12t)
- **Product B:** AMD Ryzen 5 5600X ($5,200, AM4, 6c/12t)
- `reviewer_1_is_asymmetric`: `false`
- `reviewer_1_grade`: `3`
- `reviewer_1_rationale`: `"Identical socket AM4, Zen 3 architecture, same 65W TDP. Direct physical and architectural drop-in replacement with zero platform changes required."`
- `reviewer_1_directed_grades`: `null`

### Example 2: Symmetric Cross-Platform Alternative (Grade 2)
- **Product A:** AMD Ryzen 5 5600 ($4,500, AM4, 6c/12t)
- **Product B:** Intel Core i5-12400F ($3,200, LGA1700, 6c/12t)
- `reviewer_1_is_asymmetric`: `false`
- `reviewer_1_grade`: `2`
- `reviewer_1_rationale`: `"Both are 6-core mainstream gaming CPUs in comparable performance tier. Viable purchase alternative, but requires an LGA1700 motherboard rather than AM4."`
- `reviewer_1_directed_grades`: `null`

### Example 3: Asymmetric Upgrade/Downgrade (Directed Grades 2 and 0)
- **Product A:** Crucial MX500 1TB SATA 2.5" SSD ($2,100)
- **Product B:** Samsung 980 1TB NVMe M.2 SSD ($2,800)
- `reviewer_1_is_asymmetric`: `true`
- `reviewer_1_grade`: `null`
- `reviewer_1_rationale`: `null`
- `reviewer_1_directed_grades`:
  - `a_to_b`: `{"grade": 2, "rationale": "SATA buyer may consider M.2 NVMe a high-value speed upgrade alternative."}`
  - `b_to_a`: `{"grade": 0, "rationale": "NVMe buyer seeking 3500MB/s PCIe speeds will not accept 550MB/s SATA bus downgrade."}`

### Example 4: Asymmetric Flagship Tier Mismatch (Directed Grades 0 and 0)
- **Product A:** AMD Ryzen 5 5600 ($4,500, 6c/12t, AM4)
- **Product B:** AMD Ryzen 9 7950X ($24,000, 16c/32t, AM5)
- `reviewer_1_is_asymmetric`: `true`
- `reviewer_1_grade`: `null`
- `reviewer_1_rationale`: `null`
- `reviewer_1_directed_grades`:
  - `a_to_b`: `{"grade": 0, "rationale": "Massive price disparity ($4.5k vs $24k) and requires new AM5 motherboard and DDR5 RAM."}`
  - `b_to_a`: `{"grade": 0, "rationale": "Severe workstation performance downgrade for a flagship 16-core user."}`

### Example 5: Insufficient Information Quarantined (Grade -1)
- **Product A:** OEM Generic M.2 512GB SSD ($1,200, description: "Fast M.2 storage drive")
- **Product B:** Kingston NV2 500GB NVMe SSD ($1,400)
- `reviewer_1_is_asymmetric`: `false`
- `reviewer_1_grade`: `-1`
- `reviewer_1_rationale`: `"Catalog description does not specify whether Product A uses SATA or NVMe protocol over the M.2 interface. Cannot determine bus compatibility without guessing; quarantined for specification clarification."`
- `reviewer_1_directed_grades`: `null`

---

## 8. Quality Checklist for Reviewers

Before submitting your completed `annotation_form.json`:

1. [ ] Every one of the 139 pairs has a non-null `reviewer_1_is_asymmetric` (`true` or `false`).
2. [ ] For every pair with `reviewer_1_is_asymmetric: false`, `reviewer_1_grade` is `3`, `2`, `0`, or `-1`, `reviewer_1_rationale` is non-empty, and `reviewer_1_directed_grades` is `null`.
3. [ ] For every pair with `reviewer_1_is_asymmetric: true`, `reviewer_1_grade` and `reviewer_1_rationale` are `null`, and both `a_to_b` and `b_to_a` in `reviewer_1_directed_grades` have valid grades and rationales.
4. [ ] Every grade has a concise, fact-based rationale referencing socket, platform, architecture, form factor, or performance tier.
5. [ ] No external research was conducted during the initial annotation (catalog-only evidence rule).
6. [ ] `annotation_progress.json` has been updated to reflect final counts.
