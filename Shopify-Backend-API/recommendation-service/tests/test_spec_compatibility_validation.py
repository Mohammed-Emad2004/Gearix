"""Specification Compatibility Validation Tests (Policy V2.1 Hardening).

Tests:
1. Missing specifications in every category yield UNKNOWN_COMPATIBILITY, never confirmed.
2. Contradictory / incompatible specifications yield INCOMPATIBLE.
3. Form factor and delta specifications yield CONDITIONAL_COMPATIBLE.
4. Identical drop-in specifications yield CONFIRMED_COMPATIBLE.
"""

from __future__ import annotations

from evaluation.evaluation_framework import evaluate_hardware_compatibility


class TestMissingSpecificationsAllCategories:
    """Every category must yield UNKNOWN_COMPATIBILITY when critical specs are missing."""

    def test_cat1_cpu_missing_socket(self):
        src = {"category_id": 1, "socket": "Unknown", "arch": "Zen 3", "cores": 6}
        cand = {"category_id": 1, "socket": "AM4", "arch": "Zen 3", "cores": 6}
        outcome, warnings = evaluate_hardware_compatibility(src, cand)
        assert outcome == "UNKNOWN_COMPATIBILITY"
        assert len(warnings) > 0

    def test_cat2_gpu_missing_tier(self):
        src = {"category_id": 2, "tier": None, "vram_gb": 8}
        cand = {"category_id": 2, "tier": "A", "vram_gb": 8}
        outcome, warnings = evaluate_hardware_compatibility(src, cand)
        assert outcome == "UNKNOWN_COMPATIBILITY"
        assert len(warnings) > 0

    def test_cat3_ram_missing_ddr(self):
        src = {"category_id": 3, "ddr": None, "capacity_gb": 16}
        cand = {"category_id": 3, "ddr": "DDR4", "capacity_gb": 16}
        outcome, warnings = evaluate_hardware_compatibility(src, cand)
        assert outcome == "UNKNOWN_COMPATIBILITY"
        assert len(warnings) > 0

    def test_cat4_motherboard_missing_form_factor_p024(self):
        src = {"category_id": 4, "socket": "AM5", "ddr": "DDR5", "form_factor": None}
        cand = {"category_id": 4, "socket": "AM5", "ddr": "DDR5", "form_factor": "ATX"}
        outcome, warnings = evaluate_hardware_compatibility(src, cand)
        assert outcome == "UNKNOWN_COMPATIBILITY"
        assert any("form factor" in w.lower() for w in warnings)

    def test_cat4_motherboard_missing_socket(self):
        src = {"category_id": 4, "socket": None, "ddr": "DDR5", "form_factor": "ATX"}
        cand = {"category_id": 4, "socket": "AM5", "ddr": "DDR5", "form_factor": "ATX"}
        outcome, _ = evaluate_hardware_compatibility(src, cand)
        assert outcome == "UNKNOWN_COMPATIBILITY"

    def test_cat5_storage_missing_protocol(self):
        src = {"category_id": 5, "protocol": "Unknown", "capacity_gb": 1000}
        cand = {"category_id": 5, "protocol": "NVMe M.2", "capacity_gb": 1000}
        outcome, _ = evaluate_hardware_compatibility(src, cand)
        assert outcome == "UNKNOWN_COMPATIBILITY"

    def test_cat6_psu_missing_wattage(self):
        src = {"category_id": 6, "wattage": 650}
        cand = {"category_id": 6, "wattage": None}
        outcome, _ = evaluate_hardware_compatibility(src, cand)
        assert outcome == "UNKNOWN_COMPATIBILITY"

    def test_cat7_cooler_missing_mounting_specs(self):
        src = {"category_id": 7, "cooler_type": "dual-tower air"}
        cand = {"category_id": 7, "cooler_type": "single-tower air"}
        outcome, warnings = evaluate_hardware_compatibility(src, cand)
        assert outcome == "UNKNOWN_COMPATIBILITY"
        assert any("socket mounting" in w.lower() or "clearance" in w.lower() for w in warnings)

    def test_cat8_laptop_missing_internal_specs(self):
        src = {"category_id": 8, "laptop_type": "gaming"}
        cand = {"category_id": 8, "laptop_type": "gaming"}
        outcome, _ = evaluate_hardware_compatibility(src, cand)
        assert outcome == "UNKNOWN_COMPATIBILITY"


class TestContradictoryAndIncompatibleSpecifications:
    """Hard physical or electrical constraints must result in INCOMPATIBLE."""

    def test_cross_category_violation(self):
        src = {"category_id": 1, "socket": "AM4"}
        cand = {"category_id": 4, "socket": "AM4"}
        outcome, _ = evaluate_hardware_compatibility(src, cand)
        assert outcome == "INCOMPATIBLE"

    def test_cpu_socket_mismatch(self):
        src = {"category_id": 1, "socket": "AM4", "arch": "Zen 3", "cores": 6}
        cand = {"category_id": 1, "socket": "AM5", "arch": "Zen 4", "cores": 8}
        outcome, warnings = evaluate_hardware_compatibility(src, cand)
        assert outcome == "INCOMPATIBLE"
        assert any("socket mismatch" in w.lower() for w in warnings)

    def test_ram_ddr_mismatch(self):
        src = {"category_id": 3, "ddr": "DDR4", "capacity_gb": 16}
        cand = {"category_id": 3, "ddr": "DDR5", "capacity_gb": 16}
        outcome, warnings = evaluate_hardware_compatibility(src, cand)
        assert outcome == "INCOMPATIBLE"
        assert any("mismatch" in w.lower() for w in warnings)

    def test_motherboard_socket_mismatch(self):
        src = {"category_id": 4, "socket": "AM4", "ddr": "DDR4", "form_factor": "ATX"}
        cand = {"category_id": 4, "socket": "LGA1700", "ddr": "DDR4", "form_factor": "ATX"}
        outcome, _ = evaluate_hardware_compatibility(src, cand)
        assert outcome == "INCOMPATIBLE"

    def test_motherboard_ddr_mismatch(self):
        src = {"category_id": 4, "socket": "AM5", "ddr": "DDR5", "form_factor": "ATX"}
        cand = {"category_id": 4, "socket": "AM5", "ddr": "DDR4", "form_factor": "ATX"}
        outcome, _ = evaluate_hardware_compatibility(src, cand)
        assert outcome == "INCOMPATIBLE"

    def test_storage_protocol_nvme_vs_sata(self):
        src = {"category_id": 5, "protocol": "NVMe M.2", "capacity_gb": 1000}
        cand = {"category_id": 5, "protocol": "SATA SSD", "capacity_gb": 1000}
        outcome, _ = evaluate_hardware_compatibility(src, cand)
        assert outcome == "INCOMPATIBLE"

    def test_psu_downward_wattage_violation(self):
        src = {"category_id": 6, "wattage": 750}
        cand = {"category_id": 6, "wattage": 550}
        outcome, warnings = evaluate_hardware_compatibility(src, cand)
        assert outcome == "INCOMPATIBLE"
        assert any("insufficient wattage" in w.lower() for w in warnings)


class TestConditionalAndConfirmedCompatibility:
    """Valid replacements with conditional caveats vs drop-in confirmed."""

    def test_cpu_same_socket_core_delta_conditional(self):
        src = {"category_id": 1, "socket": "AM4", "arch": "Zen 3", "cores": 6}
        cand = {"category_id": 1, "socket": "AM4", "arch": "Zen 3", "cores": 8}
        outcome, warnings = evaluate_hardware_compatibility(src, cand)
        assert outcome == "CONDITIONAL_COMPATIBLE"
        assert any("core/tdp delta" in w.lower() for w in warnings)

    def test_cpu_identical_confirmed(self):
        src = {"category_id": 1, "socket": "AM4", "arch": "Zen 3", "cores": 6}
        cand = {"category_id": 1, "socket": "AM4", "arch": "Zen 3", "cores": 6}
        outcome, _ = evaluate_hardware_compatibility(src, cand)
        assert outcome == "CONFIRMED_COMPATIBLE"

    def test_motherboard_form_factor_delta_conditional(self):
        src = {"category_id": 4, "socket": "AM4", "ddr": "DDR4", "form_factor": "ATX"}
        cand = {"category_id": 4, "socket": "AM4", "ddr": "DDR4", "form_factor": "micro ATX"}
        outcome, warnings = evaluate_hardware_compatibility(src, cand)
        assert outcome == "CONDITIONAL_COMPATIBLE"
        assert any("standoff" in w.lower() or "form factor" in w.lower() for w in warnings)

    def test_storage_sata_ssd_vs_hdd_conditional(self):
        src = {"category_id": 5, "protocol": "SATA SSD", "capacity_gb": 1000}
        cand = {"category_id": 5, "protocol": "HDD SATA", "capacity_gb": 2000}
        outcome, warnings = evaluate_hardware_compatibility(src, cand)
        assert outcome == "CONDITIONAL_COMPATIBLE"
        assert any("drive bay" in w.lower() for w in warnings)

    def test_psu_upward_wattage_conditional(self):
        src = {"category_id": 6, "wattage": 650}
        cand = {"category_id": 6, "wattage": 850}
        outcome, _ = evaluate_hardware_compatibility(src, cand)
        assert outcome == "CONDITIONAL_COMPATIBLE"

    def test_psu_exact_wattage_conditional(self):
        # Host load and modular cables unmeasured in snapshot; wattage match is necessary but conditional
        src = {"category_id": 6, "wattage": 650}
        cand = {"category_id": 6, "wattage": 650}
        outcome, warnings = evaluate_hardware_compatibility(src, cand)
        assert outcome == "CONDITIONAL_COMPATIBLE"
        assert any("host system load" in w.lower() or "modular" in w.lower() for w in warnings)
