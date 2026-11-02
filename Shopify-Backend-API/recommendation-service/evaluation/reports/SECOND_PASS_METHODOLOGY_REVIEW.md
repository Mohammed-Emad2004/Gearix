# Gearix Similar Products — Second-Pass Methodological Audit of Annotation Agreement Calculations

**Dataset Version:** 1.1.3  
**Design Document Version:** Level 1.1 Revision 1.1.3 (`docs/LEVEL_1_1_EVALUATION_DESIGN.md`)  
**Audit Target Report:** `evaluation/reports/ANNOTATION_AUDIT_AND_IRR_REPORT.md`  
**Audit Target Data:** `evaluation/reports/annotation_audit_results.json`  
**Auditor:** Senior Data Quality Auditor & Recommendation Evaluation Methodology Reviewer  
**Audit Date:** 2026-10-31  

---

## 1. Executive Summary & Acceptance Verdict

This second-pass methodological audit performs an independent mathematical and procedural re-examination of the initial annotation audit report (`ANNOTATION_AUDIT_AND_IRR_REPORT.md`) and its accompanying machine-readable JSON dataset (`annotation_audit_results.json`).

### Verdict: ACCEPTED WITH MINOR AMENDMENTS

The foundational calculations, confusion matrices, stratum sample sizes, exact concordance rates, and gate decisions in the original audit report are **mathematically correct, reproducible, and compliant with Revision 1.1.3 protocol**.

Two specific non-numerical issues were identified that require clarification in documentation:
1. **Mathematical Notation Ambiguity:** In Section F, the written weight formula $w_{ij} = \frac{(i - j)^2}{4}$ omitted the explicit definition of $i$ and $j$ as **zero-based ordinal rank indices** ($i, j \in \{0, 1, 2\}$) rather than raw numerical grade values ($g \in \{0, 2, 3\}$). The actual implementation code and the matrix displayed in the report correctly executed rank-based weighting ($W = \begin{pmatrix} 0 & 0.25 & 1 \\ 0.25 & 0 & 0.25 \\ 1 & 0.25 & 0 \end{pmatrix}$), exactly matching Design Doc §4.3.
2. **Overstatement of Cognitive Independence:** The claim that *"Pairwise rationale comparison yielded 0 verbatim matches, confirming independent domain reasoning"* overstates what text analysis can strictly establish. Zero verbatim overlap confirms absence of copy-pasting and demonstrates distinct linguistic framing, but true cognitive/procedural independence remains bounded by physical filesystem colocation and shared environment assumptions.

---

## 2. Deep Dive: Quadratic Weighted Kappa Formulation & Sensitivity Analysis

### 2.1 The Formula vs. Matrix Discrepancy

In `ANNOTATION_AUDIT_AND_IRR_REPORT.md` (lines 129–130), the methodology states:
$$\text{Matrix weights: Quadratic } w_{ij} = \frac{(i - j)^2}{4} \text{ over levels } \{0, 2, 3\}$$
alongside the symmetric penalty matrix:
$$W = \begin{pmatrix} 0.00 & 0.25 & 1.00 \\ 0.25 & 0.00 & 0.25 \\ 1.00 & 0.25 & 0.00 \end{pmatrix}$$

#### Audit Finding
- If $i$ and $j$ represented the **raw numerical grade values** $\{0, 2, 3\}$:
  - Distance between Grade 0 and Grade 2: $|2 - 0| = 2 \implies \frac{(2 - 0)^2}{4} = \frac{4}{4} = 1.00$
  - Distance between Grade 2 and Grade 3: $|3 - 2| = 1 \implies \frac{(3 - 2)^2}{4} = \frac{1}{4} = 0.25$
  - Distance between Grade 0 and Grade 3: $|3 - 0| = 3 \implies \frac{(3 - 0)^2}{4} = \frac{9}{4} = 2.25$ (which exceeds the maximum normalized penalty of $1.0$).
- If $i$ and $j$ represent the **ordinal rank indices** $k \in \{0, 1, 2\}$ corresponding to ordered categories $\text{Level}_0 = \text{Grade } 0$, $\text{Level}_1 = \text{Grade } 2$, $\text{Level}_2 = \text{Grade } 3$:
  - Distance between Level 0 and Level 1: $|1 - 0| = 1 \implies \frac{1^2}{(3 - 1)^2} = \frac{1}{4} = 0.25$
  - Distance between Level 1 and Level 2: $|2 - 1| = 1 \implies \frac{1^2}{4} = 0.25$
  - Distance between Level 0 and Level 2: $|2 - 0| = 2 \implies \frac{2^2}{4} = 1.00$

**Verification:** The script (`scratch/compute_kappa.py` and `generate_audit_json.py`) maps the grade tokens $\{0, 2, 3\}$ to array indices $\{0, 1, 2\}$ and applies the explicit matrix $W$. Thus, the **calculation executes ordinal rank-based quadratic weighting**. The formula presented in text was missing the index mapping definition:
$$w_{k, l} = \frac{(k - l)^2}{(K - 1)^2} \quad \text{where } k, l \in \{0, 1, 2\} \text{ index the sorted valid grades } [0, 2, 3] \text{ and } K = 3$$

### 2.2 Sensitivity Analysis: Ordinal Rank vs. Raw Numeric Distance

To test the methodological robustness of the evaluation framework, Kappa was recomputed under an alternative **raw grade distance** weighting scheme ($g \in \{0, 2, 3\}$, denominator $(3 - 0)^2 = 9$):
$$W_{\text{raw}} = \begin{pmatrix} 0 & 4/9 & 1 \\ 4/9 & 0 & 1/9 \\ 1 & 1/9 & 0 \end{pmatrix} \approx \begin{pmatrix} 0.0000 & 0.4444 & 1.0000 \\ 0.4444 & 0.0000 & 0.1111 \\ 1.0000 & 0.1111 & 0.0000 \end{pmatrix}$$

#### Comparative Results Table

| Stratum | Evaluated $n$ | Design Doc Rank Matrix ($W$) | Raw Numeric Distance ($W_{\text{raw}}$) | Difference ($\Delta$) | Gate Impact ($\ge 0.80$) |
|---|:---:|:---:|:---:|:---:|:---:|
| **$S_{\text{sym}}$** | 64 | **0.8395** | **0.8457** | $+0.0062$ | Both **PASS** |
| **$S_{\text{atb}}$** | 24 | **0.5500** | **0.5970** | $+0.0470$ | Both **FAIL** |
| **$S_{\text{bta}}$** | 24 | **0.7273** | **0.8047** | $+0.0774$ | **FLIPS from FAIL to PASS** |
| *Pooled* | 112 | *0.7885* | *0.8143* | $+0.0258$ | *Informational* |

#### Methodological Implication & Risk
In $S_{\text{bta}}$, the 5 disagreements between reviewers are all between Grade 2 and Grade 3 (Reviewer A assigned 3, Reviewer B assigned 2; Reviewer A assigned 2, Reviewer B assigned 0 on 2 pairs). Under raw numerical distance, the penalty for a Grade 2 vs. Grade 3 discrepancy is heavily attenuated from $0.2500$ down to $1/9 \approx 0.1111$. This attenuation artificially elevates $\kappa_w$ across the 0.80 gate threshold ($0.8047$).

**Audit Determination:** 
The Level 1.1 annotation scale treats Grade 0 (Incompatible), Grade 2 (Alternative), and Grade 3 (Substitute) as an **ordinal hierarchy** of semantic relevance tiers, not an interval scale. Grade 1 was deprecated and retired as ambiguous; the step from Incompatible (0) to Alternative (2) represents a single step in relevance qualification, exactly as the step from Alternative (2) to Substitute (3) represents a single step in functional interchangeability. 
Using raw numeric distances distorts the evaluation by arbitrarily penalizing 0-to-2 four times more heavily than 2-to-3. **The rank-based quadratic weight matrix $W$ mandated in Design Doc §4.3 lines 781–784 is theoretically and methodologically sound.**

---

## 3. Independent Recomputation & Stratification Audit

### 3.1 Verification of Pair Counts and Stratum Allocations

The canonical dataset contains exactly 139 pairs. Both reviewers completed all 139 pairs without any null fields.

```
                         Total Dataset (139 pairs)
                                     │
           ┌─────────────────────────┴─────────────────────────┐
           ▼                                                   ▼
Symmetric Flag Agreement                                Flag Disagreements
   (Both False = 70)                                    (False/True = 45)
           │                                                   │
     ┌─────┴──────────────┐                                    ▼
     ▼                    ▼                         Excluded from Ordinal Kappa;
Grade -1 Present    Grade -1 Absent                 Evaluated in kappa_bin only.
 (6 Cat 8 Laptops)   (n = 64 pairs)                 (Contains 1 Grade -1 on
     │                    │                          CAT4_P024_P028 Reviewer A b_to_a)
     ▼                    ▼
Quarantined         Stratum S_sym
Pending Clarif.     (Evaluated n = 64)
                    kappa_w = 0.8395
```

```
                         Asymmetric Flag Agreement
                             (Both True = 24)
                                     │
           ┌─────────────────────────┴─────────────────────────┐
           ▼                                                   ▼
     Stratum S_atb                                       Stratum S_bta
  (Directed a_to_b, n = 24)                           (Directed b_to_a, n = 24)
    Quarantined: 0                                      Quarantined: 0
    kappa_w = 0.5500 (FAIL)                             kappa_w = 0.7273 (FAIL)
```

### 3.2 Exact Concordance & Discrepancy Accounting

All numbers reported in Section F of `ANNOTATION_AUDIT_AND_IRR_REPORT.md` were independently verified against the raw JSON forms:

1. **Binary Asymmetry Concordance:**
   - Both False: 70
   - Both True: 24
   - Disagreements: 45 (Reviewer 1 False / Reviewer 2 True: 33; Reviewer 1 True / Reviewer 2 False: 12)
   - $P_o = \frac{70 + 24}{139} = \frac{94}{139} \approx 67.6259\% \implies \mathbf{67.63\%}$
   - Marginal R1: False = 103 ($74.10\%$), True = 36 ($25.90\%$)
   - Marginal R2: False = 82 ($58.99\%$), True = 57 ($41.01\%$)
   - $P_e = (0.741007 \times 0.589928) + (0.258993 \times 0.410072) \approx 0.437141 + 0.106206 = 0.543347 \implies \mathbf{54.33\%}$
   - $\kappa_{\text{bin}} = \frac{0.676259 - 0.543347}{1 - 0.543347} = \frac{0.132912}{0.456653} \approx \mathbf{0.2911}$
   - *Status: Exact verification PASS.*

2. **$S_{\text{sym}}$ Ordinal Agreement ($n=64$):**
   - Observed Agreement: $28 + 15 + 9 = 52 / 64 = \mathbf{81.25\%}$
   - $P_o(\text{weighted}) = 1 - \frac{\sum W \odot O}{N} = 1 - \frac{0 + 0.25(6 + 1 + 5) + 1.0(0)}{64} = 1 - \frac{3.0}{64} = 1 - 0.046875 = 0.953125$
   - $P_e(\text{weighted}) = 0.707910$
   - $\kappa_w = \frac{0.953125 - 0.707910}{1 - 0.707910} = \frac{0.245215}{0.292090} \approx \mathbf{0.8395}$
   - *Status: Exact verification PASS.*

3. **$S_{\text{atb}}$ Ordinal Agreement ($n=24$):**
   - Observed Agreement: $5 + 13 + 0 = 18 / 24 = \mathbf{75.00\%}$
   - $P_o(\text{weighted}) = 1 - \frac{0.25(1 + 3 + 2)}{24} = 1 - \frac{1.5}{24} = 1 - 0.0625 = 0.9375$
   - $P_e(\text{weighted}) = 0.861111$
   - $\kappa_w = \frac{0.9375 - 0.861111}{1 - 0.861111} = \frac{0.076389}{0.138889} \approx \mathbf{0.5500}$
   - *Status: Exact verification PASS.*

4. **$S_{\text{bta}}$ Ordinal Agreement ($n=24$):**
   - Observed Agreement: $14 + 5 + 0 = 19 / 24 = \mathbf{79.17\%}$
   - $P_o(\text{weighted}) = 1 - \frac{0.25(2 + 3)}{24} = 1 - \frac{1.25}{24} = 1 - 0.052083 = 0.947917$
   - $P_e(\text{weighted}) = 0.809028$
   - $\kappa_w = \frac{0.947917 - 0.809028}{1 - 0.809028} = \frac{0.138889}{0.190972} \approx \mathbf{0.7273}$
   - *Status: Exact verification PASS.*

---

## 4. Verification of Grade -1 Quarantine and Exclusion Rules

### 4.1 Strict Exclusion from Ordinal Matrices
A zero-tolerance check was executed on all three ordinal confusion matrices ($S_{\text{sym}}$, $S_{\text{atb}}$, $S_{\text{bta}}$).
- **Result:** Exactly 0 instances of Grade `-1` entered the ordinal contingency tables.
- All entries in $S_{\text{sym}}$ are partitioned exclusively into grades $\{0, 2, 3\}$.
- All entries in $S_{\text{atb}}$ and $S_{\text{bta}}$ are partitioned exclusively into grades $\{0, 2, 3\}$.

### 4.2 Proof of Grade -1 Allocation: 7 Total = 6 in $S_{\text{sym}}$ + 1 in Disagreement Pool
A critical question investigated in this second pass is why Section D reports 7 Grade -1 cases while Section F reports only 6 quarantined units in $S_{\text{sym}}$ and 0 quarantined units in $S_{\text{atb}}$ / $S_{\text{bta}}$.

- **Category 8 (6 pairs):**
  - Pairs: `CAT8_P047_P048`, `CAT8_P047_P049`, `CAT8_P047_P050`, `CAT8_P048_P049`, `CAT8_P048_P050`, `CAT8_P049_P050`.
  - Reviewer A: `is_asymmetric = false`, `scalar_grade = 2`.
  - Reviewer B: `is_asymmetric = false`, `scalar_grade = -1`.
  - **Stratum routing:** Both reviewers selected `is_asymmetric = false`, so all 6 pairs routed to the candidate pool of $S_{\text{sym}}$ ($N=70$). Because Reviewer B assigned Grade `-1`, all 6 pairs were properly quarantined under Revision 1.1.3 rules, leaving $70 - 6 = 64$ evaluated units in $S_{\text{sym}}$.

- **Category 4 Motherboard (`CAT4_P024_P028`):**
  - Products: ASUS ROG Strix B650-A Gaming WiFi (`P024`) vs. ASUS ROG Crosshair X670E Hero (`P028`).
  - Reviewer A: `is_asymmetric = true`, `directed_grades`: `a_to_b = 2`, `b_to_a = -1`.
  - Reviewer B: `is_asymmetric = false`, `scalar_grade = 2`.
  - **Stratum routing:** Reviewer A flagged asymmetry (`true`) while Reviewer B did not (`false`). Under Revision 1.1.3 protocol, stratum membership in $S_{\text{atb}}$ or $S_{\text{bta}}$ strictly requires **both** reviewers to agree that the pair is asymmetric. Because the reviewers disagreed on the asymmetry flag, `CAT4_P024_P028` belongs to the **45 flag-disagreement pairs**. Flag disagreement pairs are evaluated exclusively in $\kappa_{\text{bin}}$ and are excluded from all ordinal strata.
  - Consequently, `CAT4_P024_P028` was already excluded prior to directed stratum evaluation. This is why $S_{\text{atb}}$ and $S_{\text{bta}}$ have 0 quarantined units.

**Audit Determination:** The accounting of all 139 pairs is exact, mathematically closed, and procedurally compliant:
$$64\ (\text{evaluated } S_{\text{sym}}) + 6\ (\text{quarantined } S_{\text{sym}}) + 24\ (\text{evaluated } S_{\text{dir}}) + 45\ (\text{flag disagreements}) = 139\ \text{pairs}$$

---

## 5. Critique and Clarification of Reviewer Independence Claims

### 5.1 Analysis of Evidence in the First Report
The initial report concluded:
> *"Package and File Integrity: PASS"*  
> *"Pairwise rationale comparison yielded 0 verbatim matches, confirming independent domain reasoning."*

### 5.2 Methodological Critique
While the audit correctly validated data cleanliness, stating that 0 verbatim matches "confirms independent domain reasoning" exceeds what textual and structural analysis can prove:

1. **What is Proven by the Audit Evidence:**
   - **JSON Isolation:** No reviewer package contained field keys belonging to the other reviewer (no `reviewer_2_*` in Reviewer A; no `reviewer_1_*` in Reviewer B).
   - **Absence of Consensus Contamination:** Neither file contained adjudication fields (`is_asymmetric` final, `adjudicated_grade`, or `adjudication_rationale`).
   - **Absence of Textual Plagiarism:** Pairwise comparison found zero identical sentences or copy-pasted blocks.
   - **Linguistic / Stylistic Divergence:** Reviewer A formulated terse engineering rationales focusing on socket compatibility and power draw (mean length 124 chars), while Reviewer B wrote discursive user-intent assessments (mean length 204 chars).

2. **What is NOT Proven (Procedural Limitations):**
   - **Cognitive / Deliberative Independence:** String comparison cannot prove whether reviewers discussed edge-case criteria (e.g. wattage step-downs) verbally before drafting text.
   - **Physical Isolation:** Both completed JSON forms were placed in adjacent folders on the same Windows development machine. Without cryptographic air-gapping or segregated access controls, procedural isolation relied entirely on reviewer diligence.

**Recommendation:** The report should rephrase Section C to state:
> *"Pairwise rationale comparison confirmed zero text duplication and distinct rhetorical framing, providing strong structural evidence of independent drafting within the constraints of shared local storage."*

---

## 6. Workflow Protocol Audit: Separation of Calibration, Clarification, Agreement, and Adjudication

### 6.1 Strict Order-of-Operations Under Revision 1.1.3
A core mandate of Level 1.1 Revision 1.1.3 is the uncompromising sequence of evaluation phases. Under no circumstances may downstream consensus or guideline calibration corrupt initial independent judgments.

```mermaid
graph TD
    Step1["Step 1: Original Independent Annotations (LOCKED)"] --> Step2["Step 2: Specification Clarification (Phase 2)"]
    Step2 --> Step3["Step 3: Independent Pre-Kappa Reassessment (resolved_pre_kappa)"]
    Step3 --> Step4["Step 4: Inter-Rater Agreement Certification (Full S_sym)"]
    Step4 --> Step5{"All Strata >= 0.80?"}
    Step5 -->|No| Step6["Step 5a: Guideline Realignment & Adjudication"]
    Step5 -->|Yes| Step7["Step 5b: Golden Ground Truth Dataset Compilation"]
```

### 6.2 Protection of Original Annotations
1. **Immutable Historical Record:** The original annotations (`reviewer_1_scalar_grade`, `reviewer_1_scalar_rationale`, `reviewer_1_directed_grades`, and Reviewer 2 equivalents) must **never be modified, overwritten, or imputed**, even after clarification or adjudication.
2. **Clarification Quarantine Closure:** Grade `-1` resolution occurs exclusively via the dedicated `grade_minus_1_clarification` metadata object (storing OEM source, URL, and missing technical attributes) and the `resolved_pre_kappa` fields.
3. **Pre-Adjudication Gate:** Adjudication and consensus discussions must not commence until:
   - All 7 Grade -1 instances have external OEM clarification evidence recorded.
   - Reviewer A and Reviewer B independently reassess the clarified products into `resolved_pre_kappa`.
   - $\kappa_w$ for $S_{\text{sym}}$ is re-evaluated across all 70 symmetric pairs.

---

## 7. Prioritized Action Items for Evaluation Lead

1. **[PRIORITY 1 - MANDATORY BLOCKER] Execute Phase 2 Grade -1 Clarification:**
   - Retrieve manufacturer OEM specifications for Category 8 laptops:
     - `P047`: MSI GF63 Thin (retrieve exact CPU/GPU tier and RAM).
     - `P048`: ASUS TUF Gaming F15 (retrieve exact CPU/GPU tier and RAM).
     - `P049`: Lenovo IdeaPad Gaming 3 (retrieve exact CPU/GPU tier and RAM).
     - `P050`: Acer Nitro 5 (retrieve exact CPU/GPU tier and RAM).
   - Retrieve motherboard form factor for `CAT4_P024_P028`:
     - Verify form factor and dimensions for ASUS ROG Crosshair X670E Hero (`P028`) and ASUS ROG Strix B650-A Gaming WiFi (`P024`).
   - Populate `grade_minus_1_clarification` blocks with verifiable OEM source links.

2. **[PRIORITY 2 - MANDATORY BLOCKER] Collect Independent `resolved_pre_kappa` Reassessments:**
   - Present OEM specifications to Reviewer A and Reviewer B independently.
   - Collect their revised grades into `resolved_pre_kappa` without mutual consultation.

3. **[PRIORITY 3 - REQUIRED] Re-evaluate Stratum $S_{\text{sym}}$ Agreement:**
   - Recompute $\kappa_w$ on the full cohort of 70 symmetric pairs.
   - If $\kappa_w(S_{\text{sym}}) \ge 0.80$, certify Stratum $S_{\text{sym}}$ as passing the reliability threshold.

4. **[PRIORITY 4 - METHODOLOGICAL CORRECTION] Synchronize Companion Progress Trackers:**
   - Update `annotation_progress.json` for Reviewer A and Reviewer B from `completed_pairs: 0` to `completed_pairs: 139` to maintain filesystem state consistency.

5. **[PRIORITY 5 - POST-AGREEMENT ADJUDICATION] Realign Asymmetric Guidelines:**
   - Because $S_{\text{atb}}$ ($\kappa_w = 0.5500$) and $S_{\text{bta}}$ ($\kappa_w = 0.7273$) failed the acceptance gate, and $\kappa_{\text{bin}} = 0.2911$ indicates substantial divergence on asymmetry criteria, conduct a structured adjudication session to calibrate the directional substitute rules (especially across GPU and PSU wattage/tier boundaries) before building the ground truth test set.

---

## 8. Summary of Re-Calculations

| Metric | Target in Initial Report | Second-Pass Independent Recomputation | Discrepancy Found | Compliance Status |
|---|:---:|:---:|:---:|:---:|
| **Total Units** | 139 | 139 | None | **VERIFIED** |
| **Symmetric Flag Agreement** | 70 | 70 | None | **VERIFIED** |
| **Asymmetric Flag Agreement** | 24 | 24 | None | **VERIFIED** |
| **Flag Disagreement** | 45 | 45 | None | **VERIFIED** |
| **$\kappa_{\text{bin}}$** | 0.2911 | 0.2911 ($P_o=67.63\%, P_e=54.33\%$) | None | **VERIFIED** |
| **Grade -1 Inventory** | 7 (6 Cat 8, 1 Cat 4) | 7 (6 Cat 8, 1 Cat 4) | None | **VERIFIED** |
| **$S_{\text{sym}}$ Quarantined** | 6 | 6 | None | **VERIFIED** |
| **$S_{\text{sym}}$ Evaluated $n$** | 64 | 64 | None | **VERIFIED** |
| **$S_{\text{sym}}$ Exact Agreement** | 81.25% (52/64) | 81.25% (52/64) | None | **VERIFIED** |
| **$S_{\text{sym}}$ $\kappa_w$ (Rank)** | 0.8395 | 0.8395 | None | **VERIFIED** |
| **$S_{\text{atb}}$ Evaluated $n$** | 24 | 24 | None | **VERIFIED** |
| **$S_{\text{atb}}$ Exact Agreement** | 75.00% (18/24) | 75.00% (18/24) | None | **VERIFIED** |
| **$S_{\text{atb}}$ $\kappa_w$ (Rank)** | 0.5500 | 0.5500 | None | **VERIFIED** |
| **$S_{\text{bta}}$ Evaluated $n$** | 24 | 24 | None | **VERIFIED** |
| **$S_{\text{bta}}$ Exact Agreement** | 79.17% (19/24) | 79.17% (19/24) | None | **VERIFIED** |
| **$S_{\text{bta}}$ $\kappa_w$ (Rank)** | 0.7273 | 0.7273 | None | **VERIFIED** |
| **Weight Matrix Applied** | Ordinal Rank Matrix $W$ | Ordinal Rank Matrix $W$ | Formula notation clarified | **VERIFIED** |

