# Gearix Similar Products — Annotation Policy V2 (DRAFT)

**Policy line:** Policy C — *Both Direct Replacement and Purchase Alternative* (two independent
recommendation intents)
**Document version:** 2.0-draft
**Status:** DRAFT for adjudication-phase use. Not yet a locked policy; all track judgments in
`ADJUDICATION_REVIEW_MATRIX_V2.csv` are `PENDING` until this draft is approved and the adjudication
pass is executed under its rules.
**Supersedes for FUTURE work only:** the single-track substitutability semantics of Level 1.1
(Rev 1.1.1 – Rev 1.1.3). It **does not retroactively modify** any historical annotation, audit, or
reliability result (see Section 8).

---

## 0. Historical Protection (binding)

1. **Original reviewer annotations are immutable.** The completed forms
   (`evaluation/annotation/reviewer_A/annotation_form_completed_reviewer_ِ A.json`,
   `evaluation/annotation/reviewer_B/annotation_form_completed_reviewer_B.json`) and the canonical
   dataset `annotation_pairs_v1.json` are historical records. Policy V2 never edits, re-groups, or
   re-codes them; new judgments live only in separate Policy V2 fields.
2. **Historical reliability analysis is frozen.** The historical inter-rater results
   (κ_bin = 0.2911; S_sym κ_w = 0.8395 on n = 64 unflagged units; S_atb κ_w = 0.5500; S_bta
   κ_w = 0.7273; pooled descriptive κ_w = 0.7885 — see
   `evaluation/reports/ANNOTATION_AUDIT_AND_IRR_REPORT.md` and `annotation_audit_results.json`)
   were computed on the original single-track grades. They are **never recalculated** using
   Policy V2 track grades, adjudicated grades, or consensus values.
3. **Consensus/adjudicated values are never agreement inputs.** As under Rev 1.1.3, adjudicated
   grades, directed adjudicated grades, and any consensus value may not be used as κ inputs.
   Agreement statistics are computed from independent per-reviewer values only (original grades,
   or per-reviewer `resolved_pre_kappa` values for pairs that completed a Grade -1 clarification).
4. **Future metrics are computed independently per track.** A Direct Replacement agreement
   analysis and a Purchase Alternative agreement analysis are two separate analyses (Section 9).
   They are never mixed with each other, with the historical single-track values, or with each
   other's adjudication outputs.

---

## 1. Purpose and Scope

Gearix's "Similar Products" recommender surfaces candidate products for the item a customer is
viewing. Historically (Rev 1.1.x) a single substitutability grade answered both "can this replace
it?" and "could I buy this instead?" — two different buyer questions that were blended into one
judgment. The audit trail (flag disagreement 45/139; κ_bin = 0.2911; directional strata failing
the 0.80 gate) shows the blended question is not reliably annotatable.

**Policy C (selected by the team)** therefore splits the evaluation into **two independent
annotation tracks**, each with its own question, evidence rules, and grade scale:

| Track | Recommendation intent | Annotator question |
|---|---|---|
| **A — Direct Replacement** | In-place swap within a working system context | *"If a customer currently owns or is selecting product A, can product B replace it **without requiring replacement of major platform components or additional purchases that fundamentally change the existing system**?"* |
| **B — Purchase Alternative** | Alternative purchase, platform change allowed | *"If the customer is considering buying product A, could product B reasonably serve as an **alternative purchase for the same general hardware role**, even if it requires a different platform or a new build?"* |

Track A and Track B are graded **separately and independently**. The same pair may — and often
should — receive different grades in the two tracks (Section 2.4).

**Evaluation surface (unchanged from the historical design):** 50 products, 8 categories, 139
unique unordered intra-category pairs, 278 directed relationships (2 directions × 139 pairs).
Every Policy V2 judgment is made **per direction**, exactly as before.

---

## 2. What the Two Tracks Mean

### 2.1 Track A — Direct Replacement (in-place substitution)

A candidate B earns a **positive Track A grade** only if B can take A's functional slot **inside A's
own working context** (the build/platform A targets, as described by catalog evidence) **without
forcing the buyer to replace a major platform component or make additional purchases that
fundamentally change the system**.

Direct replacement requires, at minimum:

1. **Physical / electrical interface compatibility** with the platform A targets:
   same CPU socket family (CPU; and for coolers: same socket mounting support),
   same memory generation (RAM), same interface/protocol and form factor (storage),
   same physical size standard (PSU: ATX-class for ATX-class; motherboard: form factor that
   fits the same case), compatible connectors.
2. **No structural re-build requirement:** B must not force a motherboard swap, memory-generation
   swap, PSU replacement, case swap, or a new chipset/I-O infrastructure for the buyer to unlock
   the use A already served.
3. **Same functional role:** B must perform the same job A performed for the buyer (e.g., "gaming
   CPU", "boot drive", "main VRAM for the target resolution", "system memory").
4. **Comparable performance/feature class:** B must serve the buyer's *observed* performance
   needs at least at a level consistent with A's class; a large capability regression pushes the
   grade down (Section 3), but **regression alone does not erase purchase intent** (that is the
   Track B discussion) — for Track A the question is strictly "can it take the slot?".
5. **Performance and product-role considerations:** Track A permits *bounded* deltas — more cache,
   slightly higher clocks, +16 GB RAM, 650 W → 750 W headroom — when the host system does not need
   to change to accept them. Deltas that require new platform components are Track A Grade 0.

**Directional semantics (Track A).** A → B asks whether B can replace A **in A's context**;
B → A asks whether A can replace B **in B's context**. "Whose context" is part of the direction.
Replacement is frequently symmetric because the two products sit in the same ecosystem, but the
two directions are scored independently, and each direction needs its own buyer-oriented rationale.

### 2.2 Track B — Purchase Alternative (alternative in the same hardware role)

A candidate B earns a **positive Track B grade** if a customer who is **shopping for A's role**
(including A's intended use and general budget class, as evidenced by the catalog) could
**reasonably choose B as the purchase instead**, accepting whatever platform or build changes
follow, because B serves **the same general hardware role**.

Purchase-alternative evaluation weighs:

1. **Product role:** do both products exist to satisfy the same job class? (gaming CPU ↔ gaming
   CPU; storage for a build ↔ storage for a build). Cross-role substitutions are not considered:
   the canonical dataset is intra-category, and role drift below the category level (e.g., "bulk
   archive drive" vs "boot SSD") is judged, not assumed.
2. **Performance tier / equivalence:** does the candidate serve the buyer's intended use at a
   comparable tier? A tier step is acceptable (Grade 2, Section 3) when the buyer could
   legitimately accept it; a tier jump that fails the buyer's minimum requirement is not.
3. **Capacity:** for capacity-bounded roles (RAM total, storage TB, PSU wattage), capacity is part
   of the role. Capacity deltas are judged against the buyer use case — never by a universal
   numeric ratio.
4. **Price:** price differences are evaluated **descriptively and qualitatively** (budget-class vs
   premium-class role fit), with catalog prices as evidence. **No universal price-ratio threshold
   exists.** A reviewer may state "≈3× the price, which changes the role class for this buyer" as
   rationale, but a rule such as "ratio > 1.6 ⇒ Grade 0" is prohibited: every price-based argument
   must be anchored to the buyer role and intended use, not to a formula.
5. **Intended use:** the workload the catalog describes (e.g., "budget gaming and general
   computing" vs "professional workloads") defines the role; intended use is never inferred where
   the catalog is silent (→ Grade -1).
6. **Platform differences:** a platform change (different socket, different memory generation,
   different connectivity, air → liquid cooling) does **not** by itself prevent a purchase
   alternative. The buyer is treated as purchasing into a *build context*, and a candidate that
   requires a compatible motherboard/case/cabling can still be the alternative **if it services the
   same role within a system the buyer could reasonably assemble or buy**.

**Directional semantics (Track B).** A → B asks: *would a customer considering A reasonably
consider B?*; B → A asks the mirror question with B's buyer in mind. The two directions use each
side's own role, tier, capacity, price class, and intended use.

### 2.3 The five judgment distinctions (never to be blurred)

Policy V2 judgments must keep the following five notions distinct; every rationale should make
explicit which notions it is applying:

| Notion | Question | Typical evidence |
|---|---|---|
| **Product-to-product technical compatibility** | Can B physically/electrically operate where the schema of A's slot expects it? | Interface standards stated in catalog (socket, DDR generation, NVMe/SATA, ATX, radiator size) |
| **Compatibility with a particular host system** | Can B operate inside *the buyer's actual existing system*? | Only decided when the host context is described by evidence; when the host is unknown, judge against each product's own target platform as described in the catalog and **do not invent a host** |
| **Buyer-role similarity** | Do the two products serve the same *job for their buyers*? | Role wording in product descriptions, target resolution/class of use |
| **Performance equivalence** | Do the two deliver comparable capability for that job? | Cores/threads and architecture generation, VRAM size, capacity/wattage, display/cooling class — as stated |
| **Purchase suitability** | Could the buyer for A's role sensibly buy B — budget class, intended use, platform willingness? | Catalog prices (descriptive), intended-use wording, build-context feasibility |

A product can be **technically incompatible in a system but a valid purchase alternative** (CPU
cross-socket: Track A 0, Track B positive). A product can be **buyable in the same category but
not a role-worthy alternative** (same category, extreme role/tier mismatch: Track B 0). Neither
mapping is automatic — see Section 2.4.

### 2.4 Binding grading rules (both tracks)

1. **No automatic Grade 0 for technical incompatibility.** Incompatibility with A's *existing*
   system caps **Track A** at 0 in that direction, but **Track B** is judged independently on
   purchase suitability. Examples: cross-socket CPUs (CAT1_P003_P008), DDR4 vs DDR5 RAM,
   HDD ↔ SSD when roles still overlap.
2. **No automatic Grade 2 for same-category membership.** Every positive grade must be earned by
   role, tier, capacity, price-class, and (for Track A) platform reasoning recorded in the
   rationale.
3. **No inference of missing specifications, prices, compatibility, or intended use.** The catalog
   snapshot is the evidence base at annotation time. If a decision-critical fact (e.g., a laptop's
   CPU/GPU/RAM/storage/display; a motherboard's form factor; a cooler's socket support and
   clearance; a GPU's power-connector count; a specific buyer's case fit) is absent, the reviewer
   cannot guess: the affected direction is graded **-1** (insufficient information) and enters the
   Grade -1 clarification lifecycle (Section 6).
4. **Grade -1 is the default when evidence is insufficient** — per track and per direction. A pair
   can be decidable in Track B and undecidable in Track A (e.g., CAT4_P024_P028: form-factor
   evidence is missing for the Track A case-fit question).
5. **Per-track independence.** Track A and Track B grades of the same pair/direction are recorded
   separately (`direct_replacement_a_to_b`, `direct_replacement_b_to_a`,
   `purchase_alternative_a_to_b`, `purchase_alternative_b_to_a` in the adjudication matrix), may
   take different values, and both default to `PENDING` until a defensible decision is recorded.
6. **Historical grades are not Policy V2 grades.** The single-track grades reviewers submitted
   under Rev 1.1.x are preserved verbatim as inputs to adjudication; they are never copied into a
   Track column as if they were that track's judgment. Every track grade is re-derived under
   Section 3's definitions during the adjudication pass, using the original annotations as
   evidence about what each reviewer judged.

---

## 3. Grade Scales (per track)

Both tracks use the ordinal scale {3, 2, 0} plus the quarantine value {−1}. The grade meanings
differ by track.

### 3.1 Track A — Direct Replacement

| Grade | Name | Meaning |
|---|---|---|
| **3** | **Drop-In Replacement** | B takes A's slot in A's system context with **no platform change and no additional purchases**: same socket/family (CPU/cooler mount), same memory generation (RAM), same interface/protocol/form factor (storage), same size standard (PSU/PCB class), same functional role, comparable class. Catalog examples: two same-socket same-generation CPUs of the same role class; two 16 GB DDR4 kits for a DDR4 platform; two NVMe M.2 1 TB SSDs (PCIe 4 device into a PCIe host runs, with bounded system context: the host's own described platform). |
| **2** | **Conditional Replacement** | B can take the slot **with bounded, non-structural adjustments** the buyer performs *inside the same system* (software/driver setup, BIOS profile, driver reconfiguration, minor capacity/tier step) or where the change is contained within the product's own slot (e.g., 16 → 32 GB total in the same DDR generation; SATA HDD slot repurposed for a SATA SSD of the required form factor; 650 W → 750 W same ATX standard). The system identity (board/platform/case) is preserved. |
| **0** | **Not Replaceable In-Place** | B cannot serve A's role in A's system context **without replacing a major platform component or fundamentally changing the system**: different CPU socket, different memory generation, different board standard, storage interface the described host cannot accept, cooling mount/clearance incompatibility stated by evidence, PSU capacity insufficient for the described build class, or an extreme role mismatch (a task the product cannot perform at all in that slot). |
| **−1** | **Insufficient Information** | Evidence is insufficient to decide this *direction* of the Track A question (decision-critical spec absent: form factor, socket support, clearance, connectors, protocol support, host capability). Quarantined for clarification; prohibited from agreement metrics until resolved (or as permitted by the Rev 1.1.3 Grade -1 lifecycle). |

### 3.2 Track B — Purchase Alternative

| Grade | Name | Meaning |
|---|---|---|
| **3** | **Essential Purchase Alternative** | The two products serve the **same general hardware role at a comparable tier** for their buyers: same intended-use class, comparable capability, comparable budget class. A customer shopping for A's role would plausibly shortlist B — platform change is immaterial (the buyer is understood to be choosing *a product for a role*, not re-using a specific host). Catalog examples: two same-role 1080p-class GPUs of comparable price; two 16 GB DDR4 kits; two 1 TB NVMe SSDs of the same PCIe class. |
| **2** | **Reasonable Purchase Alternative** | Same general role, **notable but acceptable differences** in tier, capacity, price class, or feature set. The buyer must accept some trade (higher price for more capability, lower tier at lower price, smaller capacity, different platform). The rationale must state *which trade* and why a buyer in that role could still accept it. |
| **0** | **Not a Purchase Alternative** | For that buyer and role, B is **not a realistic alternative**: extreme tier mismatch (e.g., a value 6-core CPU vs a 16-core professional-workload CPU for a buyer who needs the throughput; a 450 W-class PSU's buyer vs a premium 1000 W-unit's buyer whose build class requires the headroom), role drift so large the products answer different jobs, or a platform/build class that the buyer could not reasonably adopt. The judgment must be anchored to the buyer role and stated use — never to price alone. |
| **−1** | **Insufficient Information** | Evidence insufficient to decide this direction (e.g., all six intra-laptop pairs pending CPU/GPU/RAM/storage/display evidence — Section 5.8). Quarantined; no grading without evidence. |

### 3.3 Grade -1 lifecycle (unchanged from Rev 1.1.3, extended to tracks)

Grade −1 is a quarantine flag, not an ordinal score. A −1 direction enters the clarification
lifecycle defined in `docs/LEVEL_1_1_EVALUATION_DESIGN.md` §4.3 item 2 (single controlled
exception; external OEM sources allowed only here; `source_name`, `source_url`,
`checked_specification`, `clarification_outcome` recorded; specifications never invented or
silently added; per-reviewer `resolved_pre_kappa` stored separately; originals preserved).
Policy V2 extension: the clarification record identifies **which track(s)** the missing
specification blocked; resolution is then recorded separately for Track A and Track B where both
were quarantined.

---

## 4. Directional Evaluation and Asymmetry

Every judgment is directional: **relationship(A, B) in direction A → B**, and independently in
direction B → A. Directional asymmetry (a ≠ b) must be **justified by a buyer-oriented rationale**.

**Directional questions**

- **A → B:** would a customer **considering/owning A** reasonably consider **B** (for the track's
  purpose: in-place replacement for Track A; alternative purchase for the same role for Track B)?
- **B → A:** would a customer **considering/owning B** reasonably consider **A**, with symmetric
  framing?

**When directional asymmetry is justified**

Asymmetry is legitimate when the **reverse direction fails the buyer's own needs**, e.g.:

1. **Role/pass — tier fail (downgrade rejection):** the higher-tier product's buyer requires
   capability the lower-tier candidate lacks (e.g., a 16-core professional CPU's buyer rejecting a
   value 6-core; a PCIe-4-speed NVMe buyer rejecting a slower storage class *when the use case
   requires it*; a 1000 W build's buyer rejecting a 550 W PSU that cannot power the build).
2. **Capacity/role fail:** B's buyer needs capacity/wattage/connectivity A cannot supply
   (RAM total, storage TB, PSU wattage for the described build class).
3. **Budget-class fail (both directions equally could fail):** the buyer's budget class excludes
   the much more expensive candidate *for the same role* — this is a purchase-suitability
   argument, and it can produce A → B ≠ B → A when the two price classes differ.

**When asymmetry is NOT justified**

- **Power or price superiority alone.** "B is stronger/more expensive, so B → A is asymmetric"
  without showing that A fails B's buyer's *needs* is invalid. A buyer of a mid-tier product may
  perfectly well consider the stronger product (upgrade) *and* the reverse customer may still
  consider the cheaper peer during downshift — each direction is judged on its own buyer.
- **Platform difference alone** does not create or prevent asymmetry; it must be argued through
  the buyer's build context.
- **Same-category membership** never by itself justifies any grade or symmetry.

An asymmetric judgment must name, in its rationale, the **buyer role, the failed need or accepted
trade, and the direction** in which it fails.

---

## 5. Category-Specific Operational Guidelines

Each block below states: Track A criteria, Track B criteria, illustrative grades (from catalog
evidence only — illustrative, to be confirmed at adjudication, never auto-applied), Grade -1
examples, and required technical evidence. Catalog prices are quoted descriptively (e.g., "2,500
vs 7,800, ≈3×") — no numeric threshold rule is implied.

### 5.1 CPUs (Category 1: P001–P008)

**Track A criteria:**
- Same CPU socket family stated by both products (AM4 ↔ AM4, AM5 ↔ AM5, LGA1700 ↔ LGA1700) is the
  floor for a positive grade; the **host board must also support the candidate's memory
  generation** as described (DDR4 vs DDR5 listing).
- Platform change ⇒ Track A 0 in that direction unless evidence shows the host supports it.
- Performance deltas bounded inside the same socket/board context: cores/threads and architecture
  generation from catalog.
- CPU cooler compatibility and board VRM/TDP support are *not stated* in the catalog; do not
  infer. When the only open question is such an unstated fact, use buyer-role reasoning for that
  step or grade −1 (see below).

**Track B criteria:**
- Role/jobs from the description ("budget gaming", "gaming and productivity", "professional
  workloads"); tier from cores/threads + architecture generation; budget class from catalog price.
- Cross-socket and cross-brand are acceptable **as purchase alternatives** (buying into a
  different platform is a build-context purchase).
- Downgrade acceptance judged from the *higher-tier buyer's* role needs, not from price saving
  alone.

**Illustrative grades (catalog evidence):**
- **3 (A and B):** P001 ↔ P002 (Ryzen 5 5600 ↔ 5600X, both AM4/Zen 3, same role class).
- **Track A 0 but Track B positive candidate:** P003 ↔ P008 (AM4 vs LGA1700): in-place
  replacement requires a new board ⇒ Track A 0 in the direction whose host must change; as
  purchase alternatives for their respective roles the two are judged directionally at
  adjudication (see the CAT1_P003_P008 audit note) — no automatic 0 and no automatic symmetry.
- **2:** P001 ↔ P006 or P006 ↔ P007 within-class step across positions of similar budget class.
- **0 family (with buyer-role rationale):** in the direction of the **P005 (Ryzen 9 7950X,
  16-core professional-workloads) buyer** accepting a value-class budget-gaming peer as an
  equivalent — the buyer's stated role (professional workloads) fails on the value-class
  candidate; the mirror direction is judged from the budget buyer's needs and may be positive.

**Grade -1 example:** any CPU pair where the decision turns on unstated compatibility (e.g.,
whether a specific buyer's board supports a candidate's memory generation or TDP class). Do not
infer; consider buyer-role reasoning only where it stays anchored to catalog-stated roles.

**Required evidence:** socket family; memory generation for the platform; cores/threads and
architecture generation; intended-use wording; catalog prices.

### 5.2 GPUs (Category 2: P009–P016)

**Track A criteria:**
- PCIe slot standard; **power connector requirements and PSU adequacy are NOT stated** in the
  catalog — never infer; when PSU adequacy is the open question for an in-place swap, grade −1 or
  justify via buyer-role reasoning.
- Case clearance not stated ⇒ same caution.
- Same target-resolution class ("1080p gaming" vs "1440p") defines the role class.

**Track B criteria:**
- Role: games/workloads at the stated resolution class; VRAM size and architecture generation;
  feature sets (ray tracing, DLSS stated) as class markers; price class.
- Tier step = Grade 2 with the trade named in the rationale.

**Illustrative grades:**
- **3 (A and B):** P009 ↔ P012 (RX 7600 8 GB ↔ RTX 4060 8 GB, same role: 1080p gaming, comparable
  price, same VRAM class).
- **Track B 2:** P009 ⇀ P011/P014 (1080p buyer considering the 1440p tier as a step-up).
- **Track A/B 0 candidate:** P009 vs P016 (RTX 4080 SUPER 16 GB, 52,000 ≈ 3.5×): role/budget-class
  fail in the direction of the 1080p buyer *if* the rationale argues budget-role mismatch — the
  opposite direction is judged from the 4K-class buyer's needs.
- **Grade -1 example:** an in-place swap whose feasibility depends on the buyer's PSU connectors
  or case clearance (unstated) — quarantine instead of choosing a probable outcome.

**Required evidence:** VRAM size; target-resolution role wording; architecture generation; feature
set; price class; (for Track A) interface standard stated — power/clearance only if OEM-verified.

### 5.3 RAM (Category 3: P017–P022)

**Track A criteria:**
- **Memory generation is a hard Track A gate:** DDR4 kit cannot replace the memory of a DDR5
  platform and vice versa ⇒ Track A 0 for the direction whose host generation differs — *unless
  the buyer's described host supports both*, which is never assumed.
- Capacity step within the same generation and module standard ⇒ bounded delta (Grade 2 family),
  judged against stated use.
- Module height/clearance (low-profile vs tall heat spreader) is partially described ("low profile",
  "RGB", "heat spreader"); when clearance is the open question, do not infer.

**Track B criteria:**
- Role: build/platform memory; generation is a **platform property, not an absolute exclusion**
  (a DDR4-platform buyer buys DDR4; a DDR5-platform buyer buys DDR5 — the alternative is judged
  within the buyer's build context).
- Total capacity matched to use; performance class (RGB/heat spreader marks minor).

**Illustrative grades:**
- **3 (A and B):** P018 ↔ P021 (both 16 GB DDR4 kits, comparable price).
- **Track A 0:** P017 (DDR5) × P018 (DDR4) — cross-generation, in-place replacement impossible in
  a DDR4 host (and in a DDR5 host). **Track B:** judge the *role+capacity+platform* class
  directionally (e.g., a DDR5-platform upgrade buyer does not consider DDR4; a budget DDR4-build
  buyer would not buy DDR5 for a DDR4 board) — history: reviewers graded these pairs with tier
  reasoning; Policy V2 requires the rationale to name platform direction.
- **Grade -1 example:** pairs whose Track A feasibility needs the exact module count/RGB height —
  quarantine if decision-critical.

**Required evidence:** DDR generation; total capacity (GB); module standard; intended-use wording;
prices (descriptive only).

### 5.4 Motherboards (Category 4: P023–P029)

**Track A criteria:**
- Replacing a motherboard **is** a platform event: the Track A question is whether the candidate
  board can host the **same CPU and memory** in the **same case** — socket family, memory
  generation, and **form factor as stated** are the gates.
- Chipset tier difference (B/X-class) is a feature/connectivity delta, not a physical gate —
  judged, not auto-0/auto-2.
- **Do not assume socket equality ⇒ feature/value-tier equality.** (See CAT4_P024_P028: X670E
  flagship-tier vs B650 mid-tier share AM5/DDR5 but differ in feature tier and connectivity misc.)
- Catalog lists form factor for most boards; P024's form factor is **not stated** — a Track A
  case-fit decision involving P024 must not be made without OEM verification (history: this exact
  gap produced Reviewer A's −1 on CAT4_P024_P028 b_to_a; Reviewer B asserted ATX from outside the
  catalog).

**Track B criteria:**
- Role: platform board for the buyer's CPU family; Tier/connectivity class from chipset +
  description ("premium connectivity", "compact").
- Price class differences (2,200–4,800 budget through 22,000 flagship) judged against the buyer's
  build role.

**Illustrative grades:**
- **Track A 2:** P026 ↔ P027 (B550 ATX ↔ B550m mATX, same socket/memory family — the case fit is
  host-dependent; Grade 2 only where the bounded-adjustment argument is anchored to described
  evidence, else −1).
- **Track A 0:** P023/P026/P027 (AM4/DDR4) × P024/P028/P029 (AM5/DDR5 or LGA1700) — socket or
  memory generation change ⇒ new-processor requirement.
- **Track B 3 candidate:** P028 ↔ P029-class comparisons within the mid-tier board role
  (platform differences accepted ⇒ judged from roles); **Track B 2** examples: P026 (value ATX)
  ⇀ P025/P028 (mid ATX step-up within comparable role).

**Grade -1 example:** CAT4_P024_P028 Track A fit question (form factor unstated) — remains
quarantined pending OEM verification; do not resolve by assertion.

**Required evidence:** chipset; socket; memory generation; form factor as stated; intended tier
wording; price class. External verification required for: P024 form factor (OEM spec sheet).

### 5.5 Storage (Category 5: P030–P036)

**Track A criteria:**
- Interface/protocol and physical standard gates: 2.5″ SATA ↔ SATA replaces; M.2 NVMe requires the
  described host's slot to take the candidate's protocol — a SATA-only M.2 slot cannot run NVMe ⇒
  Track A 0/−1 depending on evidence; PCIe 4 NVMe in a PCIe-3 host runs, at the host's speed
  (acceptable bounded operating point, typically Grade positive) — the *described host's* slot is
  decisive and, when unstated, the pair is graded with the bounds explicitly recorded or
  quarantined.
- Capacity regression may break the buyer's storage role ⇒ graded per described use.

**Track B criteria:**
- Role spectrum: bulk capacity storage (HDD) vs fast storage (SSD) vs fast+large (NVMe 1–2 TB):
  **HDD vs SSD is NOT automatically irrelevant** (History: Reviewer A graded HDD/SSD pairs by
  role). Judge: does the candidate serve the buyer's storage need (media/backups vs OS/games)?
  Capacity class and price class decide.
- Tier/capacity steps (500 GB → 1 TB; PCIe 3 → 4 class) = Grade 2 with the trade named.

**Illustrative grades:**
- **3 (A and B):** P031 ↔ P032/P036 (1 TB NVMe class, comparable price).
- **Track A 2:** P030 (SATA SSD) into a HDD-buyer's SATA storage slot (capacity 1 vs 2 TB trade
  named) — or −1 if the described host's capacity need is unknown.
- **Track B 2 / 0 examples:** P034 (990 PRO 1 TB premium) vs P033 (980 500 GB entry): capacity AND
  use class both differ — judged directionally from each buyer's role.
- **Track A 0:** P031/P032/P034/P036 (M.2 NVMe) × P030/P035 (2.5″/SATA-only contexts) in the
  direction whose host cannot accept the interface.
- **Grade -1 example:** capacity-driven role fit with unknown buyer storage need — quarantine.

**Required evidence:** interface/protocol; form factor; capacity; PCIe class as stated; use
wording; prices.

### 5.6 Power Supplies (Category 6: P037–P041)

**Track A criteria:**
- All five are ATX-class desktop PSUs ⇒ physical standard shared; the Track A gate is **wattage
  adequacy for the build class the product is described for** and **connector requirements**
  (stated only as "modular cables" where present).
- A wattage or price **difference alone never forces Grade 0** — History: CAT6_P038_P041
  (Corsair CV550 550 W, 2,500 vs XPG Core Reactor 850 W, 7,800, ≈3×): Reviewer A graded 0
  symmetric, Reviewer B graded 2 (A→B) / 0 (B→A). Policy V2 requires a **buyer-role rationale**
  in both directions: what build class does each product's description target, and can the
  candidate power the *other* side's build without replacement parts?

**Track B criteria:**
- Same general role = "power a desktop build". Distinguish build classes: budget/modest builds vs
  high-performance builds (stated in descriptions, e.g., "compatible desktop PC builds" vs
  "demanding desktop PC builds").
- A premium/wattage step is a Grade-2-class trade only where the buyer could accept the cost for
  the role; else role-class mismatch ⇒ graded from buyer reasoning.

**Illustrative grades:**
- **3 (A and B) candidates:** P039 ↔ P040/P041 (premium Gold modular class, comparable build
  class) or P037 ↔ P038 (Bronze-class 550–650 W value builds) — adjudication confirms.
- **2:** P038 ⇀ P037 (a modest-wattage buyer stepping up one class for headroom).
- **Track A 0 example:** B→A in CAT6_P038_P041, *if* adjudication records that a demanding-build
  buyer's requirement excludes 550 W **with rationale referencing the described role**, not the
  raw numbers alone.
- **Grade -1 example:** connector/compatibility-driven feasibility with unstated cabling —
  quarantine rather than assume.

**Required evidence:** wattage (stated in names); efficiency tier; modularity wording; build-class
wording; prices (descriptive only).

### 5.7 CPU Coolers (Category 7: P042–P046)

**Track A criteria:**
- Mounting compatibility with the CPU socket, TDP-headroom pairing with the cooled CPU class,
  radiator space for AIOs, and case/RAM clearance — **none of these are stated in the catalog**.
  Track A cooler judgments therefore generally **cannot be completed on catalog evidence alone**;
  where decision-critical, grade −1 (with OEM verification) rather than guess.
- Where the described role implies feasibility ("for compatible desktop processors"), bounded
  positive grades may be justified ONLY with the unstated-facts risk recorded in the rationale.

**Track B criteria:**
- Cooling performance class (single-tower value, dual-tower air premium, 240 mm liquid, 360 mm
  liquid), acoustic/aesthetic features (RGB stated), price class; air vs liquid is a **willingness
  trade**, not an auto-exclusion.

**Illustrative grades:**
- **Track B 2:** P044 (DeepCool AG400, 1,200) ⇀ P045/P046 (dual-tower premium/value step) and
  air → AIO steps (P044 ⇀ P042/P043) with the trade named.
- **Track B 3:** P045 ↔ P046 (both dual-tower air, same role — price tier differs ⇒ often 2;
  adjudication decides which of 2/3 fits each direction).
- **Grade -1 example:** Track A socket-mount/clearance case (e.g., CAT7_P045_P046:
  "fit/clearance not stated in catalog" — Reviewer A's note; OEM verification recommended). Do not
  resolve to a concrete Track A grade without evidence.

**Required evidence:** cooler type (tower air, AIO), radiator size (stated for AIOs), intended
compatibility wording, acoustic/RGB features, price class; external verification required for
socket support and case/RAM clearance before any Track A concrete grade.

### 5.8 Laptops (Category 8: P047–P050)

**Track A criteria:**
- A laptop replaces a laptop only in **exact-buyer-context** terms (platform role: portable gaming
  machine). For an in-place hardware replacement the relevant internal specs — CPU, exact GPU
  model, RAM capacity/type, storage, display, ports — are **all absent from the catalog**: the
  descriptions state only "dedicated NVIDIA graphics" / "dedicated graphics" and generic wording.
- **No CPU/GPU/RAM/display/exact-SKU specification may be invented.** All six intra-laptop pairs
  are therefore **Track A quarantined (−1)** pending evidence, unless adjudication records a
  buyer-role-only argument that does not require the missing specs.

**Track B criteria:**
- Purchase-alternative reasoning also needs performance tier and price-class anchoring. The role
  ("gaming notebook") and prices (28,000–45,000) are the only available evidence.
- History: Reviewer A graded all six pairs Grade 2 (role + price tier only, explicitly flagged
  "no CPU/GPU/RAM models"); Reviewer B quarantined all six (−1). Policy V2 verdict: **both tracks
  remain PENDING** for the six pairs until OEM/product-page evidence supplies CPU, GPU model,
  RAM, storage, and display for each of the four units. A Grade 2 must NOT be confirmed merely
  because one reviewer recorded it; likewise −1 must not be confirmed because the other
  quarantined — both are original values, not Policy V2 decisions.

**Grade -1 example (all six pairs):** CAT8_P047_P048, CAT8_P047_P049, CAT8_P047_P050,
CAT8_P048_P049, CAT8_P048_P050, CAT8_P049_P050 — pending OEM verification; decisions stay
PENDING if the available data cannot support a defensible grade.

**Required evidence:** CPU model; exact GPU model; RAM capacity/type; storage type and capacity;
display resolution/refresh; ports and SKU identifiers — from official product pages (record
source URL + exact spec checked), **never invented or inferred**.

---

## 6. Evidence Policy (catalog-only baseline; controlled exceptions)

1. **Baseline:** the frozen catalog snapshot (`catalog_snapshot_v1.json`) is the sole evidence
   base for annotation and for Track A/B adjudication argumentation. Products, prices,
   descriptions, and category assignments are copied from it; no external price/vendor data is
   substituted.
2. **Prohibited evidence during ordinary grading:** general web research, vendor price indexes,
   benchmark lists, community knowledge, or unverified AI-generated research summaries. **The
   "Gemini Hardware Substitutability Research" and "Gemini Critical Review" documents are NOT
   ground truth** and may never override catalog or OEM evidence; indeed, no such documents are
   currently available in the workspace (see `POLICY_V2_VALIDATION_REPORT.md` §Sources), so any
   future circulation of them must be treated as advisory reading only, subject to the same
   provenance rules as any other external source.
3. **Controlled exception (Grade −1 clarification only):** external manufacturer/OEM sources may
   be consulted **solely** to resolve a quarantined −1, with the full provenance record
   (`source_name`, `source_url`, `checked_specification`, `clarification_outcome`) and per-reviewer
   independent reassessment exactly as specified in Rev 1.1.3 §4.3 item 2.
4. **Evidence recording in the matrix:** whenever external evidence is used during adjudication,
   the matrix row's `technical_evidence_sources` records the source name and URL, and
   `missing_specifications` / `adjudication_rationale` records **the exact specification that was
   verified** (e.g., "P024 form factor: ATX, verified at <OEM URL>"). Evidence without URL +
   verified spec is inadmissible.
5. **No specification invention, ever.** Missing CPU/GPU/RAM/display/SKU (laptops), form factor
   (P024), socket support/clearance (coolers), connectors (PSUs/GPUs) cannot be supplied from
   memory, analogy, or other products in the catalog.
6. **Missing information ≠ disagreement.** Where reviewers diverge because a needed fact is
   absent (e.g., CAT4_P024_P028), the matrix must record the *evidence gap*, and resolution
   waits for verification — disagreement about *role/relevance interpretation* is handled by
   adjudication instead.

---

## 7. Adjudication Workflow Under Policy V2

Order of operations (extends Rev 1.1.3 §4.3; nothing below may contradict it):

1. **Originals preserved** — reviewer forms untouched; the matrix copies originals verbatim into
   the `*_original_*` columns.
2. **Grade −1 clarification (per direction, per track where relevant)** — executed under the
   lifecycle above; results in per-reviewer `resolved_pre_kappa` values.
3. **Two-track grading** — for every pair/direction, Track A and Track B grades are derived
   independently under Sections 3–5, recorded in the four `direct_*` / `purchase_*` columns using
   values from {3, 2, 0, −1 (only if still quarantined), PENDING (no defensible decision)}.
4. **Per-track agreement analysis** — separate from, and after, the grading of both tracks
   (Section 9): κ_w per track & stratum (strata still assigned from the ORIGINAL reviewer
   asymmetry flags), κ_bin on flags — never recalculated onto historical numbers.
5. **Adjudication of disagreements** — remaining grade/flag disagreements per track are resolved
   by an adjudicator; `adjudicated_by`, `adjudication_status`, and `adjudication_rationale` are
   completed. Consensus values are for ground-truth compilation only, never agreement inputs.
6. **Ground-truth compilation** — compiled per track (two independent ground truths), enabling
   per-track recommender evaluation (e.g., precision@K thresholds τ = 2 per track).

Matrix field semantics:

| Field | Semantics |
|---|---|
| `direct_replacement_*` / `purchase_alternative_*` | Track judgments; `PENDING` until a defensible, evidence-backed decision is recorded. **Empty is not allowed for a decided field** — a decision must carry the grade. |
| `evidence_status` / `missing_specifications` / `required_verification` | Audit trail of evidence availability per pair. |
| `adjudication_status` | `PENDING_TWO_TRACK_ADJUDICATION` until the track pass completes for that pair. |
| `adjudicated_by` | Adjudicator identity; empty until adjudication. |
| `adjudication_rationale` | Current audit-state note; gains the decision rationale at adjudication. |

---

## 8. Relationship to Historical Rev 1.1.x Results

- Historical single-track κ values (Section 0) remain the official record for the blended question.
- Policy V2 adds structure; it does not revise, re-run, or reinterpret historical statistics.
- The historical "BUY-direct vs tier-asymmetry" controversies (GPU/PSU flag disagreements,
  κ_bin = 0.2911) are understood as a *symptom of blending two intents* — the cure is the two-track
  split, not a rewrite of history.
- Should Policy V2 be approved, a fresh annotation cycle (or a documented re-derivation session
  reusing the preserved originals as evidence, with per-reviewer independent track grading) is the
  only legitimate source of Policy V2 grades.

## 9. Future Evaluation Metrics (independent per track)

Both tracks produce **separate directed grade matrices**: `TrackA[a][b]` and `TrackB[a][b]` over
the 278 directed relationships.

1. **Separate agreement analyses.** For each track independently: κ_w (quadratic weights on the
   ordinal scale {0, 2, 3}) per stratum, strata from ORIGINAL reviewer flags; κ_bin on
   asymmetry flags; the 0.80 acceptance gate and n ≥ 15 per-stratum gate apply to each track on
   its own; n < 15 strata are labeled exploratory ("insufficient evidence"), never silently
   pooled.
2. **Separate ground truths.** Two compiled ground-truth tables (one per track) with each
   direction's grade; cross-track agreement of grades may be *described*, but remains a
   descriptive statistic, not an agreement input.
3. **Separated recommender evaluation.** Precision@K / Recall@K computed per track with the
   per-track binary threshold τ = 2, i.e., "similar products" can be reported as
   Direct-Replacement-relevant, Purchase-Alternative-relevant, or both, with the blended variants
   (`max` of the two tracks) allowed only as an explicitly labeled aggregate.
4. **Product-cluster dependence.** As in Rev 1.1.3: confidence intervals/bootstraps are deferred
   (future work); no cluster-aware variance is claimed.
5. **No retro-compatibility claims.** Differences between per-track κ and historical κ must be
   reported as methodological change, not as an "improvement" over Rev 1.1.3.

## 10. Vocabulary Locks (matrix ↔ policy)

- `PENDING` — the field currently has no defensible, evidence-backed value.
- `SPECIAL-CASE NOTE` — a recorded audit note from the task orders on CPU cross-socket pairs,
  CAT4_P024_P028, CAT6_P038_P041, CAT7 (coolers evidence note), and the six laptop pairs; these
  constrain adjudication as described in Section 5.
- `policy_version: 2.0-draft` — all rows of this draft cycle; becomes `2.0` when the draft is
  approved and the adjudication pass executed under it.
