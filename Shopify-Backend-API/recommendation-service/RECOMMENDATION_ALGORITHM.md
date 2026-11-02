# Gearix Similar Products — Recommendation Algorithm & Scoring Methodology

## 1. Dual-Track Intent Formulation

Under **Policy V2.1 (Policy C: Dual Intent)**, recommendations are divided into two non-overlapping intents:
- **Track A (Direct Replacement):** Recommends products that can substitute the selected component *inside the same user system context*. Hard compatibility gates are enforced. Missing specs are classified as `UNKNOWN_COMPATIBILITY` and never assumed compatible.
- **Track B (Purchase Alternative):** Recommends products that satisfy the *same purchasing role*, even if a platform migration is required (e.g., AM4 to AM5, DDR4 to DDR5).

---

## 2. Track A: Direct Replacement Algorithm

### 2.1 Deterministic Hardware Specification Extraction
Specs are extracted deterministically from catalog names and descriptions across all 8 hardware categories:
1. **CPUs (Category 1):** Socket (`AM4`, `AM5`, `LGA1700`), Architecture (`Zen 3`, `Zen 4`, `Intel`), Core count (6, 8, 10, 16).
2. **GPUs (Category 2):** VRAM (8GB, 12GB, 16GB), Performance tier (Tier A, Tier B, Tier D).
3. **RAM (Category 3):** Memory generation (`DDR4`, `DDR5`), Capacity (8GB, 16GB, 32GB).
4. **Motherboards (Category 4):** Socket (`AM4`, `AM5`, `LGA1700`), Memory generation (`DDR4`, `DDR5`), Form factor (`ATX`, `micro ATX`, or `None` if unstated like P024).
5. **Storage (Category 5):** Protocol/interface (`NVMe M.2`, `SATA SSD`, `HDD SATA`), Capacity (500GB, 1000GB, 2000GB), PCIe generation (3.0, 4.0).
6. **PSUs (Category 6):** Rated wattage (550W, 650W, 750W, 850W, 1000W).
7. **CPU Coolers (Category 7):** Cooler design type (`AIO 240mm`, `AIO 360mm`, `dual-tower air`, `single-tower air`). Socket bracket compatibility and physical clearance are unstated in the catalog snapshot.
8. **Laptops (Category 8):** Role (`gaming`). Internal CPU, GPU, and display specifications are unstated in the catalog snapshot.

### 2.2 Hard Compatibility Gates (Incompatibility Detection)
Candidates that fail physical or electrical compatibility are strictly excluded (`INCOMPATIBLE`):
- **Cross-Category:** Candidates outside the source product's category are excluded.
- **CPUs (Category 1):** Socket mismatch (`source.socket != candidate.socket`).
- **RAM (Category 3):** Memory generation mismatch (`source.ddr != candidate.ddr`).
- **Motherboards (Category 4):** Platform mismatch (`source.socket != candidate.socket` or `source.ddr != candidate.ddr`).
- **Storage (Category 5):** Protocol mismatch (`NVMe M.2` vs `SATA`).
- **PSUs (Category 6):** Directional wattage adequacy violation ($\text{Wattage}_{\text{candidate}} < \text{Wattage}_{\text{host}}$).

### 2.3 Discrete 4-State Compatibility Classification
Every candidate that passes hard gates is classified into one of three valid replacement states:
1. `CONFIRMED_COMPATIBLE`:
   - CPUs: Same socket, same architecture, and same core count.
   - GPUs: Same performance tier (with standard PCIe x16 interface).
   - RAM: Same DDR generation and matching capacity.
   - Motherboards: Matching socket, matching DDR generation, and matching form factor.
   - Storage: NVMe M.2 with matching capacity, or identical SATA type.
   - PSUs: Matching wattage rating.
2. `CONDITIONAL_COMPATIBLE`:
   - CPUs: Same socket, but different core count or architecture (requires BIOS update and thermal headroom check).
   - GPUs: GPU tier delta (requires PSU wattage and PCIe power cable verification).
   - RAM: Same DDR generation, but capacity step-up or step-down.
   - Motherboards: Matching socket and DDR, but form factor delta (ATX vs micro ATX; requires standoff verification).
   - Storage: NVMe M.2 with capacity delta, or SATA SSD 2.5" vs SATA HDD 3.5" (requires drive bay mounting check).
   - PSUs: Higher wattage rating ($\text{Wattage}_{\text{candidate}} > \text{Wattage}_{\text{host}}$).
3. `UNKNOWN_COMPATIBILITY`:
   - Triggered whenever critical physical dimensions, mounting brackets, or internal specs are unevidenced in the catalog snapshot.
   - Motherboard P024 (ASUS ROG STRIX X670E-E): Form factor unstated in catalog snapshot.
   - CPU Coolers (Category 7): Socket mounting bracket support, RAM clearance, and radiator clearance are unstated.
   - Laptops (Category 8): Internal CPU, GPU, and screen specs are unstated.
   - *Rule:* Missing specifications are **always** classified as `UNKNOWN_COMPATIBILITY`, never as confirmed compatibility.

### 2.4 Composite Direct Replacement Ranking
$$\text{Score}_{\text{DR}} = \min\left(1.0, 0.70 \times \text{Sim}_{\text{TF-IDF}} + \text{Bonus}_{\text{compat}}\right)$$
Where:
- $\text{Bonus}_{\text{compat}} = 0.20$ for `CONFIRMED_COMPATIBLE`.
- $\text{Bonus}_{\text{compat}} = 0.10$ for `CONDITIONAL_COMPATIBLE`.
- $\text{Bonus}_{\text{compat}} = 0.00$ for `UNKNOWN_COMPATIBILITY`.

Candidates are deterministically sorted by:
`(-score, candidate_id)` (highest score first, tie-break by ascending product ID).

---

## 3. Track B: Purchase Alternative Algorithm

### 3.1 Role & Tier Matching
Platform change is permissible for prospective purchase alternatives. The algorithm assesses market substitutability:
1. **Category Membership:** Candidates must belong to the identical hardware category (100% intra-category isolation).
2. **Price Proximity Factor:**
   $$R = \frac{\max(P_{\text{src}}, P_{\text{cand}})}{\min(P_{\text{src}}, P_{\text{cand}})}$$
   $$\text{Factor}_{\text{price}} = \max\left(0.50, 1.0 - (R - 1.0) \times 0.15\right)$$
3. **Composite Purchase Alternative Scoring:**
   $$\text{Score}_{\text{PA}} = \min\left(1.0, 0.60 \times \text{Sim}_{\text{TF-IDF}} + 0.40 \times \text{Factor}_{\text{price}}\right)$$

### 3.2 Actionable Trade-Off Explanations
Every recommendation includes a human-readable explanation explicitly naming the purchasing trade-off (e.g. platform generation move, core count step, resolution tier alignment, or capacity delta).
