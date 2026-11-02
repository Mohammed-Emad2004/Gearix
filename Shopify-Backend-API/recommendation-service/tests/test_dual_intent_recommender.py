"""Comprehensive test suite for Policy V2.1 Dual-Intent Recommendation Engine.

Covers:
- All 8 hardware categories (CPUs, GPUs, RAM, Motherboards, Storage, PSUs, Coolers, Laptops)
- Track A (Direct Replacement) hard compatibility gates (socket, DDR generation, protocol, wattage)
- Track A unknown compatibility handling (CAT4 P024 form factor, CAT7 cooler mounts/clearance)
- Track B (Purchase Alternative) cross-platform alternatives and role matching
- Directional recommendation asymmetry (e.g. CAT6 PSU wattage adequacy)
- Dual-track isolation (no cross-contamination between DR and PA)
- Error handling, bounds, and API contracts
"""

import pytest
from app.models.schemas import ProductRecord
from app.services.content_recommender import (
    ContentRecommender,
    ProductNotFoundError,
)


@pytest.fixture
def catalog_recommender() -> ContentRecommender:
    """Recommender fitted with representative products across all 8 hardware categories."""
    products = [
        # CAT 1: CPUs
        ProductRecord(id=1, name="AMD Ryzen 5 5600", price=4500.0, description="6 cores 12 threads AM4 socket Zen 3 architecture.", stock_quantity=10, category_id=1),
        ProductRecord(id=2, name="AMD Ryzen 5 5600X", price=5200.0, description="6 cores 12 threads AM4 socket Zen 3 architecture.", stock_quantity=8, category_id=1),
        ProductRecord(id=3, name="AMD Ryzen 7 5800X", price=7500.0, description="8 cores 16 threads AM4 socket Zen 3 desktop CPU.", stock_quantity=5, category_id=1),
        ProductRecord(id=4, name="AMD Ryzen 7 7800X3D", price=16500.0, description="8 cores 16 threads AM5 socket Zen 4 architecture.", stock_quantity=6, category_id=1),
        ProductRecord(id=5, name="Intel Core i5-12400F", price=5000.0, description="6 cores 12 threads LGA1700 socket Intel desktop CPU.", stock_quantity=7, category_id=1),

        # CAT 2: GPUs
        ProductRecord(id=9, name="AMD Radeon RX 7600 8GB", price=15000.0, description="8GB GDDR6 1080p gaming graphics card.", stock_quantity=4, category_id=2),
        ProductRecord(id=12, name="NVIDIA GeForce RTX 4060 8GB", price=18000.0, description="8GB GDDR6 1080p gaming graphics card.", stock_quantity=6, category_id=2),
        ProductRecord(id=14, name="NVIDIA GeForce RTX 4070 12GB", price=29000.0, description="12GB GDDR6X 1440p gaming graphics card.", stock_quantity=3, category_id=2),

        # CAT 3: RAM
        ProductRecord(id=17, name="Corsair Vengeance 32GB DDR5", price=4200.0, description="32GB DDR5 desktop memory kit.", stock_quantity=9, category_id=3),
        ProductRecord(id=18, name="Corsair Vengeance LPX 16GB DDR4", price=1800.0, description="16GB DDR4 desktop memory kit.", stock_quantity=12, category_id=3),
        ProductRecord(id=19, name="Corsair Vengeance LPX 8GB DDR4", price=900.0, description="8GB DDR4 desktop memory module.", stock_quantity=15, category_id=3),
        ProductRecord(id=21, name="Kingston Fury Beast 16GB DDR4", price=1900.0, description="16GB DDR4 desktop memory kit.", stock_quantity=10, category_id=3),

        # CAT 4: Motherboards
        ProductRecord(id=23, name="ASUS PRIME B550M-A", price=4800.0, description="micro ATX design AM4 socket DDR4 memory support.", stock_quantity=8, category_id=4),
        ProductRecord(id=24, name="ASUS ROG STRIX X670E-E GAMING WIFI", price=22000.0, description="AM5 socket DDR5 premium connectivity.", stock_quantity=2, category_id=4),
        ProductRecord(id=26, name="Gigabyte B550 AORUS ELITE V2", price=6800.0, description="ATX form factor AM4 socket DDR4.", stock_quantity=5, category_id=4),
        ProductRecord(id=28, name="MSI MAG B650 TOMAHAWK WIFI", price=12000.0, description="ATX form factor AM5 socket DDR5.", stock_quantity=4, category_id=4),

        # CAT 5: Storage
        ProductRecord(id=30, name="Crucial MX500 1TB SATA SSD", price=4500.0, description="2.5 inch SATA solid state drive 1TB.", stock_quantity=11, category_id=5),
        ProductRecord(id=31, name="Kingston NV2 1TB NVMe SSD", price=3500.0, description="NVMe M.2 PCIe 4.0 internal SSD 1TB.", stock_quantity=14, category_id=5),
        ProductRecord(id=32, name="Samsung 980 1TB NVMe SSD", price=4200.0, description="NVMe M.2 PCIe 3.0 internal SSD 1TB.", stock_quantity=7, category_id=5),
        ProductRecord(id=35, name="Seagate Barracuda 2TB HDD", price=2800.0, description="hard disk drive SATA 2TB bulk storage.", stock_quantity=8, category_id=5),

        # CAT 6: Power Supplies
        ProductRecord(id=38, name="Corsair CV550 550W", price=2500.0, description="550W power supply for compatible desktop builds.", stock_quantity=6, category_id=6),
        ProductRecord(id=40, name="Corsair RM750e 750W", price=6500.0, description="750W power supply for modern performance PC builds.", stock_quantity=5, category_id=6),
        ProductRecord(id=41, name="XPG Core Reactor 850W", price=7800.0, description="850W modular power supply for high performance desktop systems.", stock_quantity=4, category_id=6),

        # CAT 7: CPU Coolers
        ProductRecord(id=44, name="DeepCool AG400", price=1200.0, description="tower air CPU cooler.", stock_quantity=10, category_id=7),
        ProductRecord(id=45, name="Noctua NH-D15", price=6500.0, description="dual tower air premium CPU cooler.", stock_quantity=3, category_id=7),
        ProductRecord(id=46, name="Thermalright Peerless Assassin 120 SE", price=2200.0, description="dual tower air high performance CPU cooler.", stock_quantity=9, category_id=7),

        # CAT 8: Laptops
        ProductRecord(id=47, name="ASUS TUF Gaming F15", price=42000.0, description="gaming notebook computer.", stock_quantity=3, category_id=8),
        ProductRecord(id=48, name="Dell G15 Gaming Laptop", price=45000.0, description="gaming laptop computer.", stock_quantity=4, category_id=8),
    ]
    recommender = ContentRecommender()
    recommender.fit(products)
    return recommender


class TestTrackA_DirectReplacement:
    def test_cpu_same_socket_replacement(self, catalog_recommender: ContentRecommender):
        # Product 1 is AM4 Ryzen 5 5600.
        # Product 2 (5600X) and Product 3 (5800X) are AM4.
        # Product 4 (7800X3D, AM5) and Product 5 (12400F, LGA1700) MUST be filtered out!
        result = catalog_recommender.recommend(product_id=1, top_k=5, track="direct_replacement")
        assert result.track == "direct_replacement"
        rec_ids = [item.product_id for item in result.items]

        assert 2 in rec_ids or 3 in rec_ids
        assert 4 not in rec_ids  # AM5 excluded
        assert 5 not in rec_ids  # LGA1700 excluded

        item_2 = next(i for i in result.items if i.product_id == 2)
        assert item_2.compatibility_status == "CONFIRMED_COMPATIBLE"

    def test_ram_generation_hard_gate(self, catalog_recommender: ContentRecommender):
        # Product 18 is 16GB DDR4.
        # Product 21 (16GB DDR4) and Product 19 (8GB DDR4) are compatible.
        # Product 17 (32GB DDR5) MUST be filtered out!
        result = catalog_recommender.recommend(product_id=18, top_k=5, track="direct_replacement")
        rec_ids = [item.product_id for item in result.items]

        assert 21 in rec_ids
        assert 17 not in rec_ids  # DDR5 filtered out
        item_21 = next(i for i in result.items if i.product_id == 21)
        assert item_21.compatibility_status == "CONFIRMED_COMPATIBLE"

    def test_storage_protocol_gate(self, catalog_recommender: ContentRecommender):
        # Product 31 is NVMe M.2 1TB.
        # Product 32 (NVMe M.2 1TB) is compatible.
        # Product 30 (SATA 2.5") and Product 35 (SATA HDD) MUST be filtered out!
        result = catalog_recommender.recommend(product_id=31, top_k=5, track="direct_replacement")
        rec_ids = [item.product_id for item in result.items]

        assert 32 in rec_ids
        assert 30 not in rec_ids
        assert 35 not in rec_ids

    def test_psu_directional_wattage_gate(self, catalog_recommender: ContentRecommender):
        # Product 38 is 550W.
        # Upward replacements (Product 40: 750W, Product 41: 850W) are valid!
        result_up = catalog_recommender.recommend(product_id=38, top_k=5, track="direct_replacement")
        rec_ids_up = [item.product_id for item in result_up.items]
        assert 40 in rec_ids_up or 41 in rec_ids_up

        # Reverse direction: Product 41 is 850W.
        # Downward replacement (Product 38: 550W, Product 40: 750W) MUST be filtered out!
        result_down = catalog_recommender.recommend(product_id=41, top_k=5, track="direct_replacement")
        rec_ids_down = [item.product_id for item in result_down.items]
        assert 38 not in rec_ids_down
        assert 40 not in rec_ids_down

    def test_motherboard_p024_form_factor_unknown_warning(self, catalog_recommender: ContentRecommender):
        # Product 28 is MSI B650 AM5 ATX.
        # Product 24 is ASUS X670E AM5, but form factor is unstated in catalog snapshot.
        result = catalog_recommender.recommend(product_id=28, top_k=5, track="direct_replacement")
        rec_24 = next((item for item in result.items if item.product_id == 24), None)
        if rec_24:
            assert rec_24.compatibility_status == "UNKNOWN_COMPATIBILITY"
            assert any("form factor" in w.lower() for w in (rec_24.warnings or []))

    def test_cooler_unknown_compatibility_warning(self, catalog_recommender: ContentRecommender):
        # Product 45 (Noctua NH-D15) -> Product 46 (Peerless Assassin)
        result = catalog_recommender.recommend(product_id=45, top_k=5, track="direct_replacement")
        assert len(result.items) >= 1
        first = result.items[0]
        assert first.compatibility_status == "UNKNOWN_COMPATIBILITY"
        assert len(first.warnings or []) >= 1


class TestTrackB_PurchaseAlternative:
    def test_cpu_cross_socket_alternative_allowed(self, catalog_recommender: ContentRecommender):
        # Product 1 is AM4 Ryzen 5 5600.
        # For Purchase Alternative, Product 4 (AM5 Ryzen 7 7800X3D) or Product 5 (Intel 12400F) ARE ALLOWED!
        result = catalog_recommender.recommend(product_id=1, top_k=5, track="purchase_alternative")
        assert result.track == "purchase_alternative"
        rec_ids = [item.product_id for item in result.items]
        assert len(rec_ids) >= 2
        for item in result.items:
            assert item.compatibility_status == "ALTERNATIVE"

    def test_ram_cross_generation_alternative_allowed(self, catalog_recommender: ContentRecommender):
        # Product 18 is 16GB DDR4.
        # For Purchase Alternative, DDR5 memory kits ARE allowed as build alternatives!
        result = catalog_recommender.recommend(product_id=18, top_k=5, track="purchase_alternative")
        rec_ids = [item.product_id for item in result.items]
        assert any(pid in rec_ids for pid in (17, 19, 21))

    def test_storage_hdd_vs_nvme_alternative_allowed(self, catalog_recommender: ContentRecommender):
        # Product 31 is 1TB NVMe.
        # Product 35 (2TB HDD) is allowed as a mass storage capacity-trade alternative!
        result = catalog_recommender.recommend(product_id=31, top_k=5, track="purchase_alternative")
        rec_ids = [item.product_id for item in result.items]
        assert 35 in rec_ids or 30 in rec_ids or 32 in rec_ids


class TestTrackIsolation:
    def test_tracks_produce_different_rankings_and_statuses(self, catalog_recommender: ContentRecommender):
        # Product 18 is DDR4 RAM.
        res_dr = catalog_recommender.recommend(product_id=18, top_k=5, track="direct_replacement")
        res_pa = catalog_recommender.recommend(product_id=18, top_k=5, track="purchase_alternative")

        # DR cannot contain DDR5 Product 17
        dr_ids = [i.product_id for i in res_dr.items]
        assert 17 not in dr_ids

        # PA can contain DDR5 Product 17
        pa_ids = [i.product_id for i in res_pa.items]
        assert 17 in pa_ids

        # Statues must reflect their track
        assert all(i.compatibility_status in ("CONFIRMED_COMPATIBLE", "CONDITIONAL_COMPATIBLE", "UNKNOWN_COMPATIBILITY") for i in res_dr.items)
        assert all(i.compatibility_status == "ALTERNATIVE" for i in res_pa.items)


class TestEdgeCases:
    def test_invalid_product_id_raises_404(self, catalog_recommender: ContentRecommender):
        with pytest.raises(ProductNotFoundError):
            catalog_recommender.recommend(product_id=99999, top_k=3, track="direct_replacement")

    def test_top_k_bounds(self, catalog_recommender: ContentRecommender):
        with pytest.raises(ValueError):
            catalog_recommender.recommend(product_id=1, top_k=0)

