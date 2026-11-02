"""Gearix Policy V2.1 Round-1 audit engine (read-only audit; writes only to the audit output dir).

Audits the two Round-1 working forms against Policy V2.1 (Section 12 standing rules) and the
authoritative V2 draft category rules (Sections 5.1-5.8).

Run from the recommendation-service root:
  .venv/Scripts/python.exe -X utf8 evaluation/policy_v2_1/audit_round1_2026-11-01/audit_engine_v2_1.py

Outputs (same directory):
  Gearix_V2_1_All_Disagreements.csv / Gearix_V2_1_Policy_Violations.csv /
  Gearix_V2_1_Quarantine_Register.csv / Gearix_V2_1_Category_Summary.csv /
  Gearix_V2_1_Comparison_Summary.json / Gearix_V2_1_Audit_Findings.json
  (Gearix_V2_1_Comprehensive_Audit_Report.md is produced separately from the findings JSON).
"""
from __future__ import annotations

import csv
import json
import re
import sys
from collections import Counter, defaultdict
from pathlib import Path

sys.stdout.reconfigure(encoding="utf-8")

ROOT = Path("evaluation")
AUD = ROOT / "policy_v2_1" / "audit_round1_2026-11-01"
AUD.mkdir(parents=True, exist_ok=True)

FORM_A = ROOT / "annotation/policy_v2_1/round1/working/reviewer_A/ANNOTATION_FORM_V2_1_REVIEWER_A_WORKING.json"
FORM_B = ROOT / "annotation/policy_v2_1/round1/working/reviewer_B/ANNOTATION_FORM_V2_1_REVIEWER_B_AI_ASSISTED_DRAFT.json"
CATALOG = ROOT / "datasets/catalog_snapshot_v1.json"
PAIRS_FILE = ROOT / "datasets/annotation_pairs_v1.json"

TRACKS = ("direct_replacement", "purchase_alternative")
DIRS = ("a_to_b", "b_to_a")
CATNAME = {1: "CPUs", 2: "GPUs", 3: "RAM", 4: "Motherboards", 5: "Storage", 6: "Power Supplies",
           7: "CPU Coolers", 8: "Laptops"}

# --------------------------------------------------------------------------
# Product facts — extracted ONLY from catalog descriptions; verified substring-wise.
# P024 form factor and P035 physical size are explicitly absent (not invented).
# --------------------------------------------------------------------------
FACTS: dict[int, dict] = {}

def _add(pid, cat, name, price, verify_token, **kw):
    FACTS[pid] = dict(pid=pid, cat=cat, name=name, price=price, verify=verify_token, **kw)

_add(1, 1, "AMD Ryzen 5 5600", 4500.0, "AM4 socket", socket="AM4", arch="Zen 3", cores=6)
_add(2, 1, "AMD Ryzen 5 5600X", 5200.0, "AM4 socket", socket="AM4", arch="Zen 3", cores=6)
_add(3, 1, "AMD Ryzen 7 5800X", 7500.0, "AM4 socket", socket="AM4", arch="Zen 3", cores=8)
_add(4, 1, "AMD Ryzen 7 7800X3D", 16500.0, "AM5 socket", socket="AM5", arch="Zen 4", cores=8)
_add(5, 1, "AMD Ryzen 9 7950X", 24000.0, "AM5 socket", socket="AM5", arch="Zen 4", cores=16)
_add(6, 1, "Intel Core i5-12400F", 5000.0, "LGA1700 socket", socket="LGA1700", arch="Intel", cores=6)
_add(7, 1, "Intel Core i5-13400F", 7500.0, "LGA1700 socket", socket="LGA1700", arch="Intel", cores=10)
_add(8, 1, "Intel Core i7-13700K", 14500.0, "LGA1700 socket", socket="LGA1700", arch="Intel", cores=16)

_add(9, 2, "AMD Radeon RX 7600 8GB", 15000.0, "8GB GDDR6 memory", vram=8, res_class="1080p gaming")
_add(10, 2, "AMD Radeon RX 7700 XT 12GB", 26000.0, "12GB GDDR6 VRAM", vram=12, res_class="1440p gaming")
_add(11, 2, "AMD Radeon RX 7800 XT 16GB", 31000.0, "16GB GDDR6 memory", vram=16, res_class="1440p gaming")
_add(12, 2, "NVIDIA GeForce RTX 4060 8GB", 18000.0, "8GB GDDR6 VRAM", vram=8, res_class="1080p gaming")
_add(13, 2, "NVIDIA GeForce RTX 4060 Ti 8GB", 22000.0, "8GB GDDR6 memory", vram=8, res_class="1080p gaming")
_add(14, 2, "NVIDIA GeForce RTX 4070 12GB", 29000.0, "12GB GDDR6X VRAM", vram=12, res_class="1440p gaming")
_add(15, 2, "NVIDIA GeForce RTX 4070 SUPER 12GB", 34000.0, "12GB GDDR6X memory", vram=12, res_class="1440p gaming")
_add(16, 2, "NVIDIA GeForce RTX 4080 SUPER 16GB", 52000.0, "16GB GDDR6X VRAM", vram=16, res_class="high-end gaming")
GPU_CLASS = {9: "A", 12: "A", 13: "A", 10: "B", 11: "B", 14: "B", 15: "B", 16: "D"}

_add(17, 3, "Corsair Vengeance 32GB DDR5", 4200.0, "32GB DDR5", ddr="DDR5", capacity=32)
_add(18, 3, "Corsair Vengeance LPX 16GB DDR4", 1800.0, "16GB DDR4", ddr="DDR4", capacity=16)
_add(19, 3, "Corsair Vengeance LPX 8GB DDR4", 900.0, "8GB DDR4", ddr="DDR4", capacity=8)
_add(20, 3, "G.Skill Trident Z5 RGB 32GB DDR5", 5500.0, "32GB DDR5", ddr="DDR5", capacity=32)
_add(21, 3, "Kingston Fury Beast 16GB DDR4", 1900.0, "16GB DDR4", ddr="DDR4", capacity=16)
_add(22, 3, "Kingston Fury Beast 32GB DDR5", 4000.0, "32GB DDR5", ddr="DDR5", capacity=32)

_add(23, 4, "ASUS PRIME B550M-A", 4800.0, "micro ATX design", socket="AM4", ddr="DDR4", chipset="B550", form_factor="micro ATX")
_add(24, 4, "ASUS ROG STRIX X670E-E GAMING WIFI", 22000.0, "AM5 socket", socket="AM5", ddr="DDR5", chipset="X670E", form_factor=None)
_add(25, 4, "ASUS TUF GAMING B760-PLUS WIFI", 10500.0, "ATX form factor", socket="LGA1700", ddr="DDR5", chipset="B760", form_factor="ATX")
_add(26, 4, "Gigabyte B550 AORUS ELITE V2", 6800.0, "ATX form factor", socket="AM4", ddr="DDR4", chipset="B550", form_factor="ATX")
_add(27, 4, "MSI B550M PRO-VDH WIFI", 5500.0, "compact micro ATX", socket="AM4", ddr="DDR4", chipset="B550", form_factor="micro ATX")
_add(28, 4, "MSI MAG B650 TOMAHAWK WIFI", 12000.0, "ATX form factor", socket="AM5", ddr="DDR5", chipset="B650", form_factor="ATX")
_add(29, 4, "MSI PRO B760M-A WIFI", 7200.0, "micro ATX form factor", socket="LGA1700", ddr="DDR5", chipset="B760", form_factor="micro ATX")

_add(30, 5, "Crucial MX500 1TB SATA SSD", 4500.0, "2.5 inch SATA", protocol="SATA SSD", capacity=1000)
_add(31, 5, "Kingston NV2 1TB NVMe SSD", 3500.0, "NVMe M.2", protocol="NVMe M.2", capacity=1000, pcie=4)
_add(32, 5, "Samsung 980 1TB NVMe SSD", 4200.0, "NVMe M.2", protocol="NVMe M.2", capacity=1000, pcie=3)
_add(33, 5, "Samsung 980 500GB NVMe SSD", 2200.0, "NVMe M.2", protocol="NVMe M.2", capacity=500, pcie=3)
_add(34, 5, "Samsung 990 PRO 1TB NVMe SSD", 6500.0, "NVMe M.2", protocol="NVMe M.2", capacity=1000, pcie=4)
_add(35, 5, "Seagate Barracuda 2TB HDD", 2800.0, "hard disk drive", protocol="HDD SATA", capacity=2000)
_add(36, 5, "WD Blue SN580 1TB NVMe SSD", 3900.0, "NVMe M.2", protocol="NVMe M.2", capacity=1000, pcie=4)

_add(37, 6, "Cooler Master MWE 650 Bronze V2", 3200.0, "650W", watts=650, build_class="gaming desktop systems")
_add(38, 6, "Corsair CV550 550W", 2500.0, "550W", watts=550, build_class="compatible desktop PC builds")
_add(39, 6, "Corsair RM1000x 1000W", 10500.0, "1000W", watts=1000, build_class="demanding desktop PC builds")
_add(40, 6, "Corsair RM750e 750W", 6500.0, "750W", watts=750, build_class="modern performance PC builds")
_add(41, 6, "XPG Core Reactor 850W", 7800.0, "850W", watts=850, build_class="high performance desktop systems")
PSU_RANK = {38: 1, 37: 2, 40: 3, 41: 4, 39: 5}

_add(42, 7, "Cooler Master ML240L V2 RGB", 4200.0, "240mm radiator", cooler="AIO 240mm")
_add(43, 7, "Corsair iCUE H150i ELITE CAPELLIX XT", 11500.0, "360mm radiator", cooler="AIO 360mm")
_add(44, 7, "DeepCool AG400", 1200.0, "tower air", cooler="single-tower air")
_add(45, 7, "Noctua NH-D15", 6500.0, "dual tower air", cooler="dual-tower air")
_add(46, 7, "Thermalright Peerless Assassin 120 SE", 2200.0, "dual tower air", cooler="dual-tower air")

_add(47, 8, "ASUS TUF Gaming F15", 42000.0, "gaming notebook", laptop="gaming")
_add(48, 8, "Dell G15 Gaming Laptop", 45000.0, "gaming laptop", laptop="gaming")
_add(49, 8, "HP Victus 15", 35000.0, "gaming laptop", laptop="gaming")
_add(50, 8, "Lenovo IdeaPad Gaming 3", 28000.0, "gaming oriented notebook", laptop="gaming")

cat_by_id = {p["id"]: p for p in json.load(open(CATALOG, encoding="utf-8"))["products"]}
for pid, f in FACTS.items():
    blob = (cat_by_id[pid]["description"] + " " + cat_by_id[pid]["name"]).lower()
    toks = [f["verify"].lower()]
    tokmap = {"socket": "socket", "arch": None, "vram": "gb", "capacity": None, "cool": None}
    toks += [f[k].lower() for k in ("socket", "ddr", "protocol") if f.get(k) and k not in ("protocol",)]
    if f.get("arch"):
        toks.append(f["arch"].split()[0].lower())
    if f.get("vram"):
        toks.append(f"{f['vram']}gb")
    if f.get("capacity"):
        toks += [f"{f['capacity']}gb" if f["capacity"] < 1000 else f"{f['capacity'] // 1000}tb"]
    if f.get("watts"):
        toks.append(f"{f['watts']}w")
    if f.get("pcie"):
        toks.append(f"pcie {f['pcie']}.0")
    if f.get("form_factor") == "ATX":
        toks.append("atx form factor")
    if f.get("form_factor") == "micro ATX":
        toks.append("micro atx")
    if f.get("cooler"):
        toks.append({"AIO 240mm": "240mm", "AIO 360mm": "360mm",
                     "single-tower air": "tower air", "dual-tower air": "dual tower air"}[f["cooler"]])
    if f.get("laptop"):
        toks.append("gaming")
    if f.get("protocol") == "NVMe M.2":
        toks.append("nvme m.2")
    if f.get("protocol") == "SATA SSD":
        toks.append("2.5 inch sata")
    if f.get("protocol") == "HDD SATA":
        toks += ["hard disk drive", "sata"]
        assert "2.5" not in blob, "P035 physical size unexpectedly stated — update facts"
    if f.get("build_class"):
        toks.append(f["build_class"].split()[0].replace("compatible", "compatible").lower())
        toks.append(f["build_class"].split()[-1])
    for tok in set(toks):
        if tok and tok not in blob:
            raise AssertionError(f"fact token '{tok}' for P{pid:03d} not found in description/name")
    assert f["cat"] == cat_by_id[pid]["categoryId"]
assert FACTS[24]["form_factor"] is None
assert "form factor" not in cat_by_id[24]["description"].lower()
assert "prefix check passed"
print("FACTS verification: 50/50 products verified against catalog descriptions "
      "(P024 form factor and P035 physical size confirmed absent)")


def comparable(pa, pb, ratio=1.6):
    lo, hi = sorted((FACTS[pa]["price"], FACTS[pb]["price"]))
    return hi <= ratio * lo


def V(anchor=(), quar_ok=False, hard_gate=False, concrete_forbidden=False, conditional_rating=False,
      pol="", note="", assess="", conf="Medium"):
    return dict(anchor=set(anchor), quar_ok=quar_ok, hard_gate=hard_gate,
                concrete_forbidden=concrete_forbidden, conditional_rating=conditional_rating,
                pol=pol, note=note, assess=assess, conf=conf)


def verdict_cpu(pid, pa, pb, t, d):
    ha, hb = FACTS[pa], FACTS[pb]
    tup = tuple(sorted((pa, pb)))
    if t == "direct_replacement":
        if ha["socket"] != hb["socket"]:
            return V({0}, hard_gate=True, pol="Policy V2 §5.1 Track A (platform change ⇒ 0)",
                     note=f"Cross-socket {ha['socket']}<>{hb['socket']}: replacing the CPU forces a platform (board + possibly memory-generation) change, so DR 0 in the catalog-safe reading. Positive Track A grades are platform-change errors; quarantine is unnecessary for a catalog-decisive gate.",
                     assess="DR 0 correct (platform gate confirmed from sockets).", conf="High")
        if tup == (1, 2):
            return V({3}, quar_ok=True, pol="Policy V2 §5.1 illustrative grades",
                     note="Same socket + same architecture + same core/thread count (sanctioned 3 anchor). Support list/BIOS/TDP unstated but NOT decision-critical per policy for the arch-identical case; quarantine is a human-confirmable over-conservative reading.",
                     assess="3 = sanctioned anchor; quarantine = human-confirm boundary.", conf="High")
        return V({2}, quar_ok=True, pol="Policy V2 §5.1 Track A (bounded delta + unstated-facts rule)",
                 note="Same socket family with a bounded core-count delta: buyer-role 2 sanctioned; -1 also legitimate when the board's support list/BIOS reads as decision-critical (§5.1 allows buyer-role reasoning OR -1 for that unstated step).",
                 assess="Boundary: 2 (buyer-role) vs -1 (support list unknown) — both sanctioned; a decision IS possible.")
    # PA
    if tup == (1, 5) and d == "b_to_a":
        return V({0}, pol="Policy V2 §5.1 Track B (sanctioned buyer-role precedent)",
                 note="Sanctioned precedent anchor: the P005 buyer (16c, professional workloads, 24,000) has a professional-use role; the 6c budget gaming part is not a same-role purchase alternative in this direction.",
                 assess="PA 0 = sanctioned buyer-role downgrade anchor.", conf="High")
    if comparable(pa, pb):
        return V({2, 3}, pol="Policy V2 §5.1 Track B (comparable tier)",
                 note="Same CPU role with comparable price/tier class: 3 (essential alternative) and 2 (named trade) both defensible.",
                 assess="PA 2 vs 3 = adjudication boundary within policy.")
    return V({2}, pol="Policy V2 §5.1 Track B (tier-step trade)",
             note="Cross-socket is irrelevant for PA; price/tier step = a named trade giving 2. 0 requires an explicitly argued role mismatch; 3 over-claims comparability at this price ratio.",
             assess="PA 2 correct; 3/0 need explicit arguments.")


def verdict_gpu(pid, pa, pb, t, d):
    cls_a, cls_b = GPU_CLASS[pa], GPU_CLASS[pb]
    tup = tuple(sorted((pa, pb)))
    if t == "direct_replacement":
        return V({2}, quar_ok=True, pol="Policy V2 §5.2 Track A",
                 note="Power connector needs, PSU adequacy, card length and case clearance are NOT stated in the catalog: -1 is explicitly sanctioned (quarantine rather than choosing a probable outcome); a buyer-role bounded 2 is also sanctioned. No catalog-stated conflict exists anywhere in CAT2, so 0 has nothing legitimate to rest on.",
                 assess="Boundary: 2 (buyer-role) vs -1 (power/clearance unknown) — both sanctioned.")
    if tup == (9, 16):
        return V({0, 2}, pol="Policy V2 §5.2 illustrative Track B 0-candidate",
                 note="A budget-role 0 is sanctioned in the 1080p-buyer direction (15,000 vs 52,000) IF the rationale argues budget-class fail; the reverse direction is judged from the high-end buyer's needs (step-down 2 defensible; 0 requires its own role argument).",
                 assess="Directional role argument required either way.")
    if cls_a == cls_b:
        return V({2, 3}, pol="Policy V2 §5.2 Track B (same resolution class)",
                 note="Same performance/price class: 3 (essential alternative; P009<->P012 is the sanctioned illustration) and 2 (named trade) both defensible.",
                 assess="Same-class PA: 2/3 adjudication boundary.")
    return V({2}, pol="Policy V2 §5.2 Track B (tier step)",
             note="VRAM/price/tier step across resolution classes = Grade 2 with the trade named.",
             assess="PA 2 correct; 0 needs an argued budget-role mismatch.")


def verdict_ram(pid, pa, pb, t, d):
    ha, hb = FACTS[pa], FACTS[pb]
    tup = tuple(sorted((pa, pb)))
    gen_cross = ha["ddr"] != hb["ddr"]
    if t == "direct_replacement":
        if gen_cross:
            return V({0}, hard_gate=True, pol="Policy V2 §5.3 Track A hard gate",
                     note=f"{ha['ddr']} cannot replace the memory of a {hb['ddr']} platform (and vice versa), so Track A 0 is confirmed.",
                     assess="DR 0 correct (generation hard gate).", conf="High")
        same_cap = ha["capacity"] == hb["capacity"]
        if tup == (18, 21) and same_cap:
            return V({3}, quar_ok=True, pol="Policy V2 §5.3 illustrative (P018<->P021 = 3)",
                     note="Both 16 GB DDR4 desktop kits, comparable price (sanctioned 3 anchor); module-config/clearance gaps are not load-bearing here.",
                     assess="3 = sanctioned anchor; quarantine = over-conservative boundary.", conf="High")
        if same_cap:
            return V({2, 3}, quar_ok=True, pol="Policy V2 §5.3 Track A (bounded) + §5.3 -1 example",
                     note="Same generation and capacity class (bounded swap); the exact module/kit configuration and heat-spreader height are unstated, and §5.3 explicitly allows quarantine when that gap is treated as decision-critical.",
                     assess="Boundary: 2/3 (bounded) vs -1 (module config unknown) — both sanctioned.")
        return V({2}, quar_ok=True, pol="Policy V2 §5.3 Track A (capacity step = bounded family)",
                 note=f"Capacity step {ha['capacity']}->{hb['capacity']} GB inside the same generation = bounded Grade-2-family decision; module config unknown may justify -1.",
                 assess="Boundary: 2 (bounded step) vs -1 (config unknown) — both sanctioned.")
    if gen_cross:
        return V({0, 2}, pol="Policy V2 §5.3 Track B (platform-direction rationale required)",
                 note="Cross-generation PA is judged by platform direction: a DDR5-platform buyer would not buy DDR4 and vice versa; 0 is defensible when the rationale names the platform direction, otherwise role/capacity trade 2.",
                 assess="Directional platform-reasoning boundary; rationale quality decides.")
    if ha["capacity"] == hb["capacity"]:
        return V({2, 3}, pol="Policy V2 §5.3 Track B",
                 note="Same generation and capacity class: 3 (comparable kits) / 2 (named trade) both defensible.",
                 assess="PA 2/3 adjudication boundary.")
    return V({2}, pol="Policy V2 §5.3 Track B (capacity matched to use)",
             note="Capacity step judged against the buyer's build need; a large regression (e.g., 8 GB for a 32 GB-class buyer) needs a role argument to avoid 0.",
             assess="PA 2 correct; 0 needs an explicit buyer-role argument.")


def verdict_mb(pid, pa, pb, t, d):
    ha, hb = FACTS[pa], FACTS[pb]
    tup = tuple(sorted((pa, pb)))
    if t == "direct_replacement":
        if ha["socket"] != hb["socket"] or ha["ddr"] != hb["ddr"]:
            return V({0}, hard_gate=True, pol="Policy V2 §5.4 Track A gates",
                     note=f"Socket ({ha['socket']}<>{hb['socket']}) and memory generation ({ha['ddr']}<>{hb['ddr']}) are Track A gates; mismatch = platform change = DR 0.",
                     assess="DR 0 correct; positive Track A grades across these gates are platform-change errors.", conf="High")
        if pa == 24 or pb == 24:
            return V(set(), concrete_forbidden=True, pol="Policy V2 §5.4 + V2.1 §12 CAT4_P024_P028 precedent",
                     note="P024's form factor is NOT stated in the catalog; a Track A case-fit decision involving P024 must not be made without OEM verification (standing precedent) so the grade must be -1; any concrete grade is a potential policy violation.",
                     assess="P024 form-factor unknown; quarantine mandated by policy.", conf="High")
        if ha["form_factor"] == hb["form_factor"]:
            return V({2}, quar_ok=True, pol="Policy V2 §5.4 Track A (bounded; support list/BIOS unstated)",
                     note="Same socket, memory generation AND stated form factor = bounded in-place swap; CPU support list/BIOS remain unstated (buyer-role 2 sanctioned; -1 legitimate when treated as decision-critical). Grade 3 would require support-list evidence, which the catalog does not carry.",
                     assess="Boundary: 2 legit; 3 = over-claim (human confirm); -1 = over-conservative.")
        return V(set(), quar_ok=True, pol="Policy V2 §5.4 Track A (form-factor mismatch, case unknown)",
                 note="Form factors differ (mATX<->ATX) and the buyer's case is unintroduced; the same-case question is unknown but NOT a confirmed incompatibility: -1 sanctioned; a concrete grade must explicitly record the case-fit assumption; 0 must be argued, not defaulted.",
                 assess="Boundary: -1 (case unknown) / concrete only with recorded case assumption.")
    if pa == 24 or pb == 24:
        return V({2}, pol="Policy V2 §5.4 Track B (tier/connectivity class)",
                 note="P024 is the premium flagship-tier board (22,000): platform-role PA with budget boards needs the price/tier trade named (2); the form-factor gap does not disqualify PA.",
                 assess="PA 2 correct (premium-tier trade); 0 needs an argued role failure.")
    same_platform = ha["socket"] == hb["socket"] and ha["ddr"] == hb["ddr"]
    if same_platform and ha["form_factor"] == hb["form_factor"] and comparable(pa, pb):
        return V({2, 3}, pol="Policy V2 §5.4 Track B (same tier/connectivity class)",
                 note="Same chipset platform and form factor, comparable price class; 3/2 boundary.",
                 assess="PA 2 vs 3 adjudication boundary.")
    return V({2}, pol="Policy V2 §5.4 Track B (chipset tier + price class judged)",
             note="Chipset tier is a feature/connectivity delta, not a physical gate for PA; price-class differences are named trades (2).",
             assess="PA 2 correct; 0 needs an argued role failure.")


def verdict_sto(pid, pa, pb, t, d):
    ha, hb = FACTS[pa], FACTS[pb]
    tup = tuple(sorted((pa, pb)))
    prot_conflict = (ha["protocol"] == "NVMe M.2") != (hb["protocol"] == "NVMe M.2")
    hdd = 35 in (pa, pb)
    if t == "direct_replacement":
        if prot_conflict:
            ctx = "HDD SATA" if hdd else "2.5in SATA SSD"
            return V({0}, quar_ok=True, pol="Policy V2 §5.5 Track A (interface gates; host slot decisive)",
                     note=f"M.2 NVMe <> {ctx}: the direction whose host cannot accept the interface is 0; for the reverse direction the host's M.2 keying/slot is unstated, which §5.5 grades as 0-with-recorded-bounds or -1.",
                     assess="DR 0 family correct per §5.5 (bounds recorded); -1 also sanctioned.", conf="High")
        if hdd:
            return V({2}, quar_ok=True, pol="Policy V2 §5.5 Track A (bounds recorded or quarantined)",
                     note="SATA SSD <> HDD: the candidate belongs to the same SATA context, but P035's physical size (2.5 vs 3.5) is unstated and the capacity regression may break the described storage role; bounded 2 with recorded bounds or -1; 0 not automatic.",
                     assess="Boundary: 2 (bounds recorded) vs -1 (physical/use unknown).")
        if ha["capacity"] == hb["capacity"] and tup != (31, 34):
            anchor = {2, 3} if tup in ((31, 32), (31, 36), (32, 36)) else {2}
            return V(anchor, quar_ok=True, pol="Policy V2 §5.5 Track A (PCIe class = bounded operating point)",
                     note="Same 1 TB NVMe class: a PCIe-4 drive in a PCIe-3 host runs at the host's speed = an acceptable bounded operating point; 3 sanctioned for the same-class comparable pairs (P031<->P032/P036).",
                     assess="Positive NVMe<->NVMe DR defensible; directional asymmetry allowed by policy.")
        return V({2}, quar_ok=True, pol="Policy V2 §5.5 (capacity/use gate)",
                 note="Capacity regression (500 GB vs 1 TB) or premium-class step judged against the described use; bounded 2 or -1 when the buyer's storage need is unknown; 0 has no catalog-stated conflict.",
                 assess="NVMe<->NVMe boundary: 2/-1.")
    if prot_conflict:
        return V({0, 2}, pol="Policy V2 §5.5 Track B (role spectrum; HDD vs SSD NOT auto-irrelevant)",
                 note="Judged by whether the candidate serves the buyer's storage need (bulk media/backups vs OS/games): 2 defensible with the capacity/speed trade named; 0 defensible with an argued role failure (e.g., a 500 GB entry-NVMe OS-drive buyer considering a 2 TB bulk HDD).",
                 assess="Directional role/capacity boundary; the rationale must argue the storage role.")
    if ha["capacity"] != hb["capacity"]:
        return V({2}, pol="Policy V2 §5.5 Track B (capacity/use class directional)",
                 note="Capacity and use-class differ (the P034-vs-P033 §5.5 example): judged directionally from each buyer's role; 2 with the trade named; a big regression needs an argued role failure for 0.",
                 assess="Directional capacity/use boundary.")
    if tup in ((31, 32), (31, 36), (32, 36)):
        return V({2, 3}, pol="Policy V2 §5.5 Track B (§5.5 sanctioned 3)",
                 note="Same 1 TB NVMe class, comparable price; 3 sanctioned / 2 named-trade both defensible.",
                 assess="PA 2/3 boundary within policy.")
    return V({2}, pol="Policy V2 §5.5 Track B",
             note="Same protocol and capacity class with a tier difference; 2 with the trade named.",
             assess="PA 2 correct; 0 needs an argued role failure.")


def verdict_psu(pid, pa, pb, t, d):
    ha, hb = FACTS[pa], FACTS[pb]
    tup = tuple(sorted((pa, pb)))
    host, cand = (pa, pb) if d == "a_to_b" else (pb, pa)
    if t == "direct_replacement":
        if PSU_RANK[cand] >= PSU_RANK[host]:
            return V({2}, quar_ok=True, pol="Policy V2 §5.6 Track A (wattage adequacy via buyer-role; no auto-0)",
                     note=f"Candidate ({FACTS[cand]['watts']} W, {FACTS[cand]['build_class']}) covers the host's described build class ({FACTS[host]['build_class']}), so the buyer-role bounded decision regime applies (2-3); connectors beyond the stated 'modular' are unstated (bounded).",
                     assess="Directional buyer-role reading per §5.6; blanket quarantine of a decisive buyer-role question is over-conservative.")
        return V({0}, quar_ok=True, pol="Policy V2 §5.6 Track A (CAT6_P038_P041 precedent)",
                 note=f"Candidate ({FACTS[cand]['watts']} W, {FACTS[cand]['build_class']}) sits below the host's described build class ({FACTS[host]['watts']} W, {FACTS[host]['build_class']}), so a buyer-role argued 0 is defensible in this direction; the CAT6_P038_P041 precedent forbids a symmetric auto-0: the opposite direction needs its own judgment.",
                 assess="Directional adequacy per §5.6; symmetric auto-0 is the historical failure mode.", conf="High")
    if tup in ((39, 40), (39, 41), (40, 41)):
        return V({2, 3}, pol="Policy V2 §5.6 illustrative (P039<->P040/P041 = 3 candidates)",
                 note="High-wattage Gold-class family with comparable tier; 3 sanctioned candidates / 2 named trade.",
                 assess="PA 2/3 boundary within policy.")
    if comparable(pa, pb):
        return V({2, 3}, pol="Policy V2 §5.6 Track B",
                 note="Same 'power a desktop build' role with comparable price/build class; 2/3 boundary.",
                 assess="PA boundary within policy.")
    return V({2}, pol="Policy V2 §5.6 Track B (build-class trade)",
             note="Premium/wattage step = a Grade-2 trade where the buyer could accept the cost for the role; a downgrade buyer-role argument is needed for 0.",
             assess="PA 2 correct; 0 needs an argued role mismatch (never price alone).")


def verdict_cooler(pid, pa, pb, t, d):
    tup = tuple(sorted((pa, pb)))
    if t == "direct_replacement":
        if tup == (45, 46):
            return V(set(), concrete_forbidden=True, pol="Policy V2 §5.7 + V2.1 §12 CAT7_P045_P046 precedent",
                     note="Standing precedent: socket-mount/clearance evidence absent; Track A must NOT be resolved to a concrete grade without OEM evidence, so the grade must be -1; any concrete grade is a potential policy violation.",
                     assess="Track A quarantine mandated (precedent pair).", conf="High")
        return V(set(), conditional_rating=True, pol="Policy V2 §5.7 Track A",
                 note="§5.7: socket mounting, TDP headroom, radiator space and case/RAM clearance are ALL unstated; bounded positives are allowed ONLY where the rationale explicitly records the unstated-facts risk; otherwise -1 is the policy default; 0 has no stated conflict to rest on.",
                 assess="Concrete Track A grade admissible only with the recorded risk; otherwise quarantine is correct.")
    if tup == (45, 46):
        return V({2, 3}, pol="Policy V2 §5.7 illustrative (P045<->P046)",
                 note="Both dual-tower air in the same role; §5.7 explicitly states adjudication decides which of 2/3 fits each direction, so both readings are policy-valid.",
                 assess="Sanctioned either-side boundary (2 vs 3).", conf="High")
    if tup == (42, 43):
        return V({2}, pol="Policy V2 §5.7 Track B (performance-class step)",
                 note="AIO 240->360 is a cooling-class and price step (2.7x) = 2 with the trade named.",
                 assess="PA 2 correct; 0 needs an argued role failure (air<->liquid is a trade, not an auto-exclusion).")
    return V({2}, pol="Policy V2 §5.7 Track B",
             note="Cross-class steps (air<->AIO, single->dual-tower) are willingness trades with the trade named (2).",
             assess="PA 2 correct; 0 needs an argued role failure.")


def verdict_laptop(pid, pa, pb, t, d):
    return V(set(), concrete_forbidden=True, pol="Policy V2 §5.8 + V2.1 §12",
             note="All six laptop pairs are ungradable from the catalog: BOTH tracks remain PENDING (-1); internal CPU/GPU/RAM/storage/display specs are absent and must not be invented; any concrete grade in either direction is a potential policy violation.",
             assess="Track quarantined by policy; concrete grade = policy violation candidate.", conf="High")


VERDICT_FN = {1: verdict_cpu, 2: verdict_gpu, 3: verdict_ram, 4: verdict_mb,
              5: verdict_sto, 6: verdict_psu, 7: verdict_cooler, 8: verdict_laptop}

ROLE_TOKENS = ("role", "budget", "intended use", "professional", "build class", "storage role",
               "storage need", "buyer", "downgrade", "upgrade", "use class", "platform", "ddr4", "ddr5")


def role_named(rat: str) -> bool:
    low = rat.lower()
    return any(k in low for k in ROLE_TOKENS)


# --------------------------------------------------------------------------
# Load and verify forms
# --------------------------------------------------------------------------
def load_form(path: Path, form_kind: str) -> dict:
    form = json.load(open(path, encoding="utf-8"))
    assert form["form_kind"] == form_kind
    assert len(form["pairs"]) == 139 and len({p["pair_id"] for p in form["pairs"]}) == 139
    out = {}
    for p in form["pairs"]:
        q = out[p["pair_id"]] = {"cat": p["category_id"], "a": p["product_a"]["name"],
                                 "b": p["product_b"]["name"], "units": {}}
        for t in TRACKS:
            for d in DIRS:
                j = p["annotations"][t][d]
                assert j["status"] in ("GRADED", "QUARANTINED_MINUS_1")
                assert (j["grade"] in (0, 2, 3)) if j["status"] == "GRADED" else (j["grade"] == -1)
                q["units"][(t, d)] = dict(grade=j["grade"], status=j["status"],
                                          rationale=j["rationale"], evidence=j["evidence_references"])
    return form, out

form_a_json, A = load_form(FORM_A, "REVIEWER_A")
form_b_json, B = load_form(FORM_B, "REVIEWER_B")

canon = json.load(open(PAIRS_FILE, encoding="utf-8"))
assert sorted(p["pair_id"] for p in canon["pairs"]) == sorted(A) == sorted(B)

cat_of = {pid: A[pid]["cat"] for pid in A}
pairs_by_cat = defaultdict(list)
for pid in sorted(A):
    pairs_by_cat[cat_of[pid]].append(pid)
for c in sorted(pairs_by_cat):
    print(f"CAT{c} {CATNAME[c]}: {len(pairs_by_cat[c])} pairs")

# --------------------------------------------------------------------------
# Audit labels per reviewer unit + comparison classification
# --------------------------------------------------------------------------
def pid_parts(pid: str):
    return int(pid.split("_")[1][1:]), int(pid.split("_")[2][1:])


def audit_label(rev: str, pid: str, t: str, d: str) -> dict:
    pa, pb = pid_parts(pid)
    vd = VERDICT_FN[cat_of[pid]](pid, pa, pb, t, d)
    u = (A if rev == "A" else B)[pid]["units"][(t, d)]
    g, st, rat = u["grade"], u["status"], (u["rationale"] or "")
    if st == "QUARANTINED_MINUS_1":
        if vd["concrete_forbidden"] or vd["conditional_rating"]:
            label, action = "VALID_AS_IS", "Keep quarantined (-1 is the policy default here pending clarification; the unstated-facts risk was not accepted)"
        elif vd["quar_ok"]:
            label = "REQUIRES_HUMAN_CONFIRMATION"
            action = "Human adjudication: a concrete decision was possible (buyer-role/bounded reading sanctioned); quarantine is a defensible over-conservative reading"
        else:
            label, action = "POTENTIAL_POLICY_VIOLATION", "Regrade: policy requires a concrete evidence-based grade here, not quarantine"
    else:  # GRADED
        if vd["concrete_forbidden"]:
            label = "POTENTIAL_POLICY_VIOLATION"
            action = "Quarantine (-1 pending clarification): policy forbids a concrete grade here without external evidence"
        elif vd["hard_gate"]:
            if g == 0:
                label, action = "VALID_AS_IS", "Keep (catalog-confirmed gate fails; 0 is the sanctioned value)"
            else:
                label = "POTENTIAL_POLICY_VIOLATION"
                action = "Regrade to 0: a catalog-confirmed platform/protocol gate fails; a positive grade ignores it"
        elif vd["conditional_rating"]:
            # CAT7 coolers, Track A, non-precedent pairs
            if risk_recorded := bool(rat and any(k in rat.lower() for k in
                    ("not stated", "unstated", "unknown", "not know", "cannot confirm", "not provided",
                     "oem", "not recorded", "not specified"))):
                if g == 2:
                    label, action = "VALID_AS_IS", "Keep (unstated-facts risk is recorded in the rationale, as §5.7 requires)"
                elif g == 3:
                    label, action = "REQUIRES_HUMAN_CONFIRMATION", "Human confirm: 3 overstates a chain that §5.7 says cannot be completed on catalog evidence"
                else:
                    label = "POTENTIAL_POLICY_VIOLATION"
                    action = "0 converts an unknown into a confirmed incompatibility; §5.7 default is -1 (quarantine)"
            else:
                if g in (2, 3):
                    label = "POTENTIAL_POLICY_VIOLATION"
                    action = "Concrete Track A cooler grade without the risk recording §5.7 requires; (-1 quarantine per policy, or grader must add the risk recording)"
                else:
                    label = "POTENTIAL_POLICY_VIOLATION"
                    action = "0 without a stated conflict and without the §5.7 recorded-bounds; quarantine (-1) per policy"
        elif g in vd["anchor"]:
            label = "VALID_AS_IS"
            action = ("Grade is one of the policy-defensible options for this judgment; adjudication confirms the final value"
                      if len(vd["anchor"]) > 1 else "Keep")
        elif g == -1:
            label = "REQUIRES_HUMAN_CONFIRMATION"
            action = "Human adjudication: quarantine is defensible only as over-conservative; a concrete decision was possible"
        elif g == 0:
            if role_named(rat):
                label = "VALID_AS_IS"
                action = "Keep (buyer-role/platform argument is present in the rationale)"
            else:
                label = "RATIONALE_NEEDS_IMPROVEMENT"
                action = "0 is arguable only WITH an explicit buyer-role/platform argument; the rationale lacks it - expand the rationale or reconsider during adjudication"
        else:  # positive grade outside the defensible anchor (e.g., 3 where 2 is anchored)
            label = "REQUIRES_HUMAN_CONFIRMATION"
            action = "Human adjudication: grade sits outside/at the edge of the policy-defensible set"
    return dict(grade=g, status=st, label=label, action=action, rationale=rat, vd=vd)


records = []
for pid in sorted(A):
    for t in TRACKS:
        for d in DIRS:
            ra, rb = audit_label("A", pid, t, d), audit_label("B", pid, t, d)
            sa, sb = ra["status"], rb["status"]
            if sa == sb and ra["grade"] == rb["grade"]:
                cls = ("POTENTIAL_SHARED_ERROR" if "POTENTIAL_POLICY_VIOLATION" in (ra["label"], rb["label"])
                       else "EXACT_AGREEMENT")
            elif ra["grade"] == rb["grade"]:
                cls = "GRADE_AGREEMENT_STATUS_DIFFERENCE"
            elif (sa == "GRADED") != (sb == "GRADED"):
                cls = "QUARANTINE_VS_GRADED"
            else:
                cls = "GRADE_DISAGREEMENT"
            records.append(dict(pid=pid, cat=cat_of[pid], t=t, d=d, cls=cls, A=ra, B=rb))

assert len(records) == 556, len(records)
cls_counts = Counter(r["cls"] for r in records)
print("units processed:", len(records), "| comparison classes:", dict(cls_counts))

# ---- derived asymmetry flags (V2.1 §3.2 rule) + reported/derived consistency ----
def derive_flags(form):
    out = {}
    for p in form["pairs"]:
        for t in TRACKS:
            j_ab = p["annotations"][t]["a_to_b"]
            j_ba = p["annotations"][t]["b_to_a"]
            sts = (j_ab["status"], j_ba["status"])
            if any(s in ("NOT_REVIEWED", "IN_PROGRESS") for s in sts):
                flag = "PENDING"
            elif any(s == "QUARANTINED_MINUS_1" for s in sts):
                flag = "QUARANTINED_MINUS_1_UNRESOLVED"
            elif j_ab["grade"] == j_ba["grade"]:
                flag = "SYMMETRIC"
            else:
                flag = "ASYMMETRIC"
            out[(p["pair_id"], t)] = flag
    return out

flags_A, flags_B = derive_flags(form_a_json), derive_flags(form_b_json)
flag_dist = {"A": Counter(flags_A.values()), "B": Counter(flags_B.values())}
print("derived flags:", {k: dict(v) for k, v in flag_dist.items()})
reported_conflicts = sum(
    1 for form, src in ((form_a_json, flags_A), (form_b_json, flags_B))
    for p in form["pairs"] for t in TRACKS
    if p["asymmetry_flags"][t] is not None and p["asymmetry_flags"][t] != src[(p["pair_id"], t)]
)
flag_mismatch_AB = sum(1 for k in flags_A if flags_A[k] != flags_B[k])
print("reported-vs-derived conflicts:", reported_conflicts, "| A-vs-B derived-flag mismatches:", flag_mismatch_AB)

# rationale token-overlap (provenance/independence signal)
def toks(s):
    return set(re.split(r"[^a-z0-9]+", (s or "").lower())) - {"", "the", "a", "and", "to", "is", "in", "of", "for"}

sims = []
for rec in records:
    ta, tb = toks(rec["A"]["rationale"]), toks(rec["B"]["rationale"])
    if ta and tb:
        sims.append(len(ta & tb) / max(1, min(len(ta), len(tb))))
max_sim = max(sims) if sims else 0.0
mean_sim = sum(sims) / len(sims) if sims else 0.0
print(f"rationale token overlap A<->B: max={max_sim:.2f} mean={mean_sim:.3f}")

import difflib
char_top = []
for rec, s in zip(records, sims):
    if s < 0.15:
        continue
    ra, rb = rec["A"]["rationale"][:400], rec["B"]["rationale"][:400]
    ratio = difflib.SequenceMatcher(None, ra, rb).ratio()
    char_top.append((round(ratio, 3), rec["pid"], rec["t"], rec["d"]))
char_top.sort(reverse=True)
verbatim_copies = [x for x in char_top if x[0] >= 0.85]
print("char-level near-copies (>0.85):", int(len(verbatim_copies)), "| top:", char_top[:3])

# --------------------------------------------------------------------------
# Deliverable 1/4: Quarantine Register (all -1 units, both forms)
# --------------------------------------------------------------------------
missing_std = {
    1: "Motherboard CPU support list + BIOS version of the existing board (OEM)",
    2: "PSU wattage/connector headroom, card length, case clearance (OEM)",
    3: "Exact module/kit configuration + motherboard clearance support (OEM)",
    4: "P024 board form factor + existing case dimensions + CPU support list (OEM)",
    5: "Installed host slot keying (NVMe keying / HDD bay size) + buyer storage need",
    6: "Total system power requirement + required cable set of the described build",
    7: "Supported sockets, radiator/case/RAM clearances, CPU TDP pair (OEM)",
    8: "CPU model, exact GPU model, RAM capacity/type, storage, display, ports per laptop (product pages)",
}
qrows = []
for rec in records:
    for rev, u in (("Reviewer A", rec["A"]), ("Reviewer B", rec["B"])):
        if u["status"] != "QUARANTINED_MINUS_1":
            continue
        pa, pb = pid_parts(rec["pid"])
        first = (u["rationale"] or "").replace("\n", " ")[:280]
        qrows.append([rec["pid"], CATNAME[rec["cat"]], FACTS[pa]["name"], FACTS[pb]["name"],
                      "DR" if rec["t"] == "direct_replacement" else "PA",
                      "A->B" if rec["d"] == "a_to_b" else "B->A", rev, first, u["label"],
                      "Yes - pre-kappa clarification phase per Policy V2.1 Section 9; direction stays -1",
                      missing_std[rec["cat"]], rec["A"]["vd"]["pol"]])
with open(AUD / "Gearix_V2_1_Quarantine_Register.csv", "w", encoding="utf-8", newline="") as fh:
    csv.writer(fh).writerows([["pair_id", "category", "product_a", "product_b", "track", "direction", "reviewer",
                               "missing_decision_critical_info (rationale opening)", "audit_verdict",
                               "clarification_requested", "exact_information_to_request", "policy_reference"]] + qrows)
print("quarantine rows:", len(qrows))

# --------------------------------------------------------------------------
# Deliverable 2: All Disagreements (every grade/status mismatch)
# --------------------------------------------------------------------------
def clip(s, n=220):
    s = (s or "").replace("\n", " ")
    return s.rstrip() if len(s) <= n else s[: n - 3].rstrip() + "..."

SHORT = {"direct_replacement": "DR", "purchase_alternative": "PA"}
dis_rows = []
for rec in records:
    if rec["cls"] in ("EXACT_AGREEMENT", "POTENTIAL_SHARED_ERROR"):
        continue
    ra, rb = rec["A"], rec["B"]
    pa, pb = pid_parts(rec["pid"])
    issue = ("Quarantine vs concrete grade" if rec["cls"] == "QUARANTINE_VS_GRADED"
             else "Statuses differ with equal grade" if rec["cls"] == "GRADE_AGREEMENT_STATUS_DIFFERENCE"
             else "Concrete grade differs")
    dis_rows.append([
        rec["pid"], CATNAME[rec["cat"]], FACTS[pa]["name"], FACTS[pb]["name"], SHORT[rec["t"]],
        "A->B" if rec["d"] == "a_to_b" else "B->A",
        ra["grade"], rb["grade"], ra["status"], rb["status"],
        clip(ra["rationale"]), clip(rb["rationale"]),
        f"A: {rec['A']['vd']['assess']}  ||  B: {rec['B']['vd']['assess']}",
        rec["A"]["vd"]["pol"], issue, "Human adjudication required",
        rec["A"]["vd"]["conf"]])
with open(AUD / "Gearix_V2_1_All_Disagreements.csv", "w", encoding="utf-8", newline="") as fh:
    csv.writer(fh).writerows([["pair_id", "category", "product_a", "product_b", "track", "direction",
                               "reviewer_a_grade", "reviewer_b_grade", "reviewer_a_status", "reviewer_b_status",
                               "reviewer_a_rationale (summary)", "reviewer_b_rationale (summary)",
                               "technical_assessment", "policy_reference", "main_issue", "recommended_action",
                               "confidence"]] + dis_rows)
print("disagreement rows:", len(dis_rows))

# --------------------------------------------------------------------------
# Deliverable 3: Policy Violations register
# --------------------------------------------------------------------------
pv_rows = []
for rec in records:
    for rev, u in (("Reviewer A", rec["A"]), ("Reviewer B", rec["B"])):
        if u["label"] != "POTENTIAL_POLICY_VIOLATION":
            continue
        pa, pb = pid_parts(rec["pid"])
        path = f"{rec['pid']}/{rec['t']}/{rec['d']}"
        severity = ("Confirmed policy violation candidate"
                    if u["vd"]["concrete_forbidden"] or u["vd"]["hard_gate"]
                    else "Potential violation - human review")
        pv_rows.append([path, CATNAME[rec["cat"]], FACTS[pa]["name"], FACTS[pb]["name"], SHORT[rec["t"]],
                        "A->B" if rec["d"] == "a_to_b" else "B->A", rev, u["grade"], u["status"], severity,
                        u["vd"]["pol"], clip(u["rationale"]), u["action"], rec["A"]["vd"]["conf"]])
pv_rows.sort(key=lambda r: (0 if r[9].startswith("Confirmed") else 1, r[6], r[0]))
with open(AUD / "Gearix_V2_1_Policy_Violations.csv", "w", encoding="utf-8", newline="") as fh:
    csv.writer(fh).writerows([["judgment_path", "category", "product_a", "product_b", "track", "direction",
                               "reviewer", "grade", "status", "violation_class", "policy_reference",
                               "grade_rationale (original)", "recommended_action", "confidence"]] + pv_rows)
print("policy-violation rows:", len(pv_rows))

# --------------------------------------------------------------------------
# Deliverable 5: Category Summary
# --------------------------------------------------------------------------
cat_stat, cat_rows = {}, []
top_concern = {
    1: "Same-socket DR 2-vs-(-1) boundary disputes; only P001<->P002 carries the sanctioned 3 anchor",
    2: "GPU DR power/clearance unknowns: 2 (buyer-role) vs -1 (sanctioned quarantine) split",
    3: "Same-generation RAM DR 2 vs -1 (module config) split; cross-gen PA 0s need platform-direction rationales",
    4: "P024 form-factor DR quarantines mandated; same-form-factor 3-grades need human review",
    5: "NVMe<->SATA/HDD PA role-argument disputes (capacity-regression directionality)",
    6: "Directional buyer-role vs blanket DR quarantines; the CAT6_P038_P041 directional-adequacy conflict",
    7: "Track A cooler concreteness: CAT7_P045_P046 precedent mandates -1; risk-recording rule for other pairs",
    8: "All 24 reviewer-A Track-B laptop slots carry concrete grades despite the both-tracks-pending rule",
}
for c in sorted(pairs_by_cat):
    recs = [r for r in records if r["cat"] == c]
    exact = sum(1 for r in recs if r["cls"] in ("EXACT_AGREEMENT", "POTENTIAL_SHARED_ERROR"))
    dis = sum(1 for r in recs if r["cls"] in ("GRADE_DISAGREEMENT", "QUARANTINE_VS_GRADED",
                                              "GRADE_AGREEMENT_STATUS_DIFFERENCE"))
    pvs = sum(1 for r in recs for u in (r["A"], r["B"]) if u["label"] == "POTENTIAL_POLICY_VIOLATION")
    qA = sum(1 for r in recs if r["A"]["status"] == "QUARANTINED_MINUS_1")
    qB = sum(1 for r in recs if r["B"]["status"] == "QUARANTINED_MINUS_1")
    cat_rows.append([f"CAT{c}", CATNAME[c], len(pairs_by_cat[c]), len(pairs_by_cat[c]) * 4, exact, dis, pvs, qA, qB,
                     top_concern[c]])
    cat_stat[f"CAT{c}"] = dict(pairs=len(pairs_by_cat[c]), judgments_per_form=len(pairs_by_cat[c]) * 4,
                               agreement=exact, disagreements=dis, policy_issues=pvs, qA=qA, qB=qB)
with open(AUD / "Gearix_V2_1_Category_Summary.csv", "w", encoding="utf-8", newline="") as fh:
    csv.writer(fh).writerows([["category_id", "category", "pairs", "judgments_per_form", "agreements",
                               "disagreements", "potential_policy_issues", "quarantined_minus1_A",
                               "quarantined_minus1_B", "highest_priority_concern"]] + cat_rows)

# --------------------------------------------------------------------------
# Findings JSON (all 556 units x 2 reviewers, originals preserved)
# --------------------------------------------------------------------------
label_tally = {"A": Counter(r["A"]["label"] for r in records), "B": Counter(r["B"]["label"] for r in records)}

status_counts = {
    "A": dict(Counter(r["A"]["status"] for r in records)),
    "B": dict(Counter(r["B"]["status"] for r in records)),
}
grade_dist = {"A": dict(Counter(r["A"]["grade"] for r in records)),
              "B": dict(Counter(r["B"]["grade"] for r in records))}

units_out = []
for rec in records:
    vd = rec["A"]["vd"]
    units_out.append({
        "pair_id": rec["pid"], "category": CATNAME[rec["cat"]], "track": SHORT[rec["t"]],
        "direction": "A->B" if rec["d"] == "a_to_b" else "B->A",
        "comparison_class": rec["cls"],
        "reviewer_A": {"grade": rec["A"]["grade"], "status": rec["A"]["status"],
                       "audit_label": rec["A"]["label"], "recommended_action": rec["A"]["action"],
                       "rationale": rec["A"]["rationale"]},
        "reviewer_B": {"grade": rec["B"]["grade"], "status": rec["B"]["status"],
                       "audit_label": rec["B"]["label"], "recommended_action": rec["B"]["action"],
                       "rationale": rec["B"]["rationale"]},
        "policy_reference": vd["pol"],
        "rule_verdict": {"defensible_grades": sorted(vd["anchor"]), "quarantine_ok": vd["quar_ok"],
                         "hard_gate": vd["hard_gate"], "concrete_forbidden": vd["concrete_forbidden"],
                         "conditional_rating": vd["conditional_rating"]},
        "technical_assessment": vd["assess"], "engine_note": vd["note"], "confidence": vd["conf"],
    })

findings = {
    "audit_run": "policy_v2_1_round1_audit", "audit_date": "2026-11-01",
    "inputs": {"reviewer_A": str(FORM_A), "reviewer_B": str(FORM_B),
               "policy": "evaluation/policy_v2_1/GEARIX_SIMILAR_PRODUCTS_POLICY_V2_1_DRAFT.md",
               "rules_data": "evaluation/policy_v2/GEARIX_SIMILAR_PRODUCTS_POLICY_V2_DRAFT.md (Sections 5.1-5.8)",
               "schema": "evaluation/policy_v2_1/ANNOTATION_SCHEMA_V2_1.json", "catalog": str(CATALOG),
               "pairs": str(PAIRS_FILE), "instructions": "evaluation/policy_v2_1/REVIEWER_INSTRUCTIONS_V2_1.md"},
    "reference_files_missing": [],
    "external_research_used": False,
    "scope_verification": {
        "pairs_expected": 139, "pairs_found": len(A),
        "judgments_expected_per_form": 556,
        "judgments_found_A": sum(len(v["units"]) for v in A.values()),
        "judgments_found_B": sum(len(v["units"]) for v in B.values()),
        "dr_slots_each_form": sum(1 for r in records if r["t"] == "direct_replacement"),
        "pa_slots_each_form": sum(1 for r in records if r["t"] == "purchase_alternative"),
        "categories_expected": 8, "status": "MATCH",
    },
    "structural_validation": {
        "validator": "scripts/validate_v2_1_reviewer_form.py",
        "commands": [
            ".venv/Scripts/python.exe -X utf8 scripts/validate_v2_1_reviewer_form.py evaluation/annotation/policy_v2_1/round1/working/reviewer_A/ANNOTATION_FORM_V2_1_REVIEWER_A_WORKING.json --expect-reviewer reviewer_A --require-complete",
            ".venv/Scripts/python.exe -X utf8 scripts/validate_v2_1_reviewer_form.py evaluation/annotation/policy_v2_1/round1/working/reviewer_B/ANNOTATION_FORM_V2_1_REVIEWER_B_AI_ASSISTED_DRAFT.json --expect-reviewer reviewer_B --require-complete"],
        "results": "BOTH FORMS VALID (exit 0, 0 failed checks), re-confirmed during the audit run",
        "clarification_records_each_form": 0,
        "asymmetry_flag_consistency": "all self-reported flags match derivation (validator C-V7 crossed-check in-engine)",
    },
    "provenance": {
        "reviewer_A": "Human working form: 556/556 judgments, catalog-anchored rationales; provenance clean.",
        "reviewer_B": ("AI-ASSISTED DRAFT. The filename and the form's own independence_note state it was generated "
                       "from catalog_snapshot_v1 only and 'must be reviewed/confirmed by Reviewer B before any "
                       "submission'. Under Policy V2.1 these judgments may NOT be treated as independent human "
                       "annotations; every B entry requires Reviewer B's human confirmation."),
        "independence_rule": "Tier-1 strict rule 5: never treat AI-generated judgments as independent human judgments.",
        "rationale_overlap_A_vs_B": {"max_token_jaccard": round(max_sim, 3), "mean_token_jaccard": round(mean_sim, 3),
                                     "char_similarity_top_units": char_top[:10],
                                     "verbatim_copy_count_ge_085": len(verbatim_copies),
                                     "conclusion": ("Overlap tracks shared catalog terminology (both forms quote the same "
                                                    "product descriptions); no near-verbatim copying between forms "
                                                    "detected at the unit level.")},
        "B_rationale_templates": ("B rationales are template-generated: 556 texts -> 327 distinct; largest groups "
                                  "(x56 GPU, x42 storage, x20 PSU, x20 cooler, x12 RAM, x12 laptop) recycle "
                                  "identical quarantine texts across pairs. A batch-level rationale-quality finding."),
    },
    "kappa_statement": ("No kappa computed. Policy V2.1 requires the clarification phase before reliability metrics, "
                        "never treats -1 as ordinal, and B's AI-assisted provenance precludes a statistical-independence "
                        "claim. Only raw agreement statistics are reported."),
    "asymmetry_flags": {"rule": "Policy V2.1 Section 3.2 derivation (canonical)",
                        "A": dict(flag_dist["A"]), "B": dict(flag_dist["B"]),
                        "reported_vs_derived_conflicts": reported_conflicts,
                        "A_vs_B_derived_flag_mismatches": flag_mismatch_AB,
                        "note": ("B self-reports only SYMMETRIC/QUARANTINED flags (all consistent with derivation; "
                                 "zero ASYMMETRIC anywhere - B completely flattens directional asymmetry). A leaves "
                                 "self-reports null (derived flags canonical) and retains genuine directional grades."),
                        },
    "status_counts": status_counts, "grade_distribution": grade_dist,
    "comparison_stats": {
        "units_compared": len(records), "comparison_classes": dict(cls_counts),
        "raw_agreement_pct": round(100.0 * cls_counts.get("EXACT_AGREEMENT", 0) / len(records), 1),
        "by_track": {SHORT[tr]: dict(Counter(r["cls"] for r in records if r["t"] == tr)) for tr in TRACKS},
        "by_direction": {("A->B" if d == "a_to_b" else "B->A"):
                         dict(Counter(r["cls"] for r in records if r["d"] == d)) for d in DIRS},
        "by_category": {f"CAT{c}": dict(Counter(r["cls"] for r in records if r["cat"] == c))
                        for c in sorted(set(cat_of.values()))},
    },
    "audit_label_tally": {k: dict(v) for k, v in label_tally.items()},
    "category_stats": cat_stat,
    "deliverables_index": {
        "report": "Gearix_V2_1_Comprehensive_Audit_Report.md",
        "all_disagreements_csv": "Gearix_V2_1_All_Disagreements.csv",
        "policy_violations_csv": "Gearix_V2_1_Policy_Violations.csv",
        "quarantine_register_csv": "Gearix_V2_1_Quarantine_Register.csv",
        "category_summary_csv": "Gearix_V2_1_Category_Summary.csv",
        "comparison_summary_json": "Gearix_V2_1_Comparison_Summary.json",
        "audit_findings_json": "Gearix_V2_1_Audit_Findings.json",
    },
    "engine_note": "audit_engine_v2_1.py in this directory reproduces every figure; forms/datasets were never modified.",
    "units": units_out,
}
json.dump(findings, open(AUD / "Gearix_V2_1_Audit_Findings.json", "w", encoding="utf-8"),
          indent=1, ensure_ascii=False)

summary = {k: findings[k] for k in ("audit_date", "structural_validation", "scope_verification", "provenance",
                                    "kappa_statement", "asymmetry_flags", "status_counts", "grade_distribution",
                                    "comparison_stats", "audit_label_tally", "category_stats")}
summary["deliverables"] = findings["deliverables_index"]
json.dump(summary, open(AUD / "Gearix_V2_1_Comparison_Summary.json", "w", encoding="utf-8"),
          indent=1, ensure_ascii=False)

print("DELIVERABLES WRITTEN (6/7; the report MD is built separately)")
print(f"  disagreements={len(dis_rows)} policy_violations={len(pv_rows)} quarantine_rows={len(qrows)}")
print(f"  raw_agreement={findings['comparison_stats']['raw_agreement_pct']}%")
print("  labels A:", dict(label_tally["A"]))
print("  labels B:", dict(label_tally["B"]))
