import 'package:flutter_test/flutter_test.dart';
import 'package:hardware_app/data/dto/product_dto.dart';
import 'package:hardware_app/models/hardware_specifications.dart';
import 'package:hardware_app/models/product.dart';

Product _apiProduct({
  required int categoryId,
  String name = 'Example Hardware',
  String description = '',
}) => ProductDto.fromJson({
  'id': 1,
  'name': name,
  'price': 1.0,
  'description': description,
  'stockQuantity': 1,
  'categoryId': categoryId,
}).toProduct();

Map<String, String> _specs(Product product) => {
  for (final group in HardwareSpecificationExtractor.extract(product))
    for (final item in group.items) item.label: item.value,
};

void main() {
  group('verified product family classification', () {
    test('resolves each backend taxonomy category', () {
      const expected = {
        1: HardwareType.processor,
        2: HardwareType.graphicsCard,
        3: HardwareType.memory,
        4: HardwareType.motherboard,
        5: HardwareType.storage,
        6: HardwareType.powerSupply,
        7: HardwareType.cooling,
        8: HardwareType.laptop,
        99: HardwareType.other,
      };
      for (final entry in expected.entries) {
        expect(
          HardwareTypeResolver.resolve(_apiProduct(categoryId: entry.key)),
          entry.value,
        );
      }
    });

    test(
      'unknown backend category does not get reclassified from its name',
      () {
        final product = _apiProduct(
          categoryId: 99,
          name: 'AMD Ryzen 5 CPU',
          description: '8 cores, AM4 socket',
        );
        expect(HardwareTypeResolver.resolve(product), HardwareType.other);
        expect(HardwareSpecificationExtractor.extract(product), isEmpty);
      },
    );
  });

  group('explicit catalog description extraction', () {
    test('extracts CPU cores, threads, architecture and socket', () {
      final specs = _specs(
        _apiProduct(
          categoryId: 1,
          name: 'AMD Ryzen 5 5600',
          description: '6 cores, 12 threads, Zen 3 architecture, AM4 socket.',
        ),
      );
      expect(specs, {
        'cores': '6',
        'threads': '12',
        'architecture': 'Zen 3',
        'socket': 'AM4',
      });
    });

    test('extracts GPU capacity, memory type, and architecture', () {
      final specs = _specs(
        _apiProduct(
          categoryId: 2,
          name: 'NVIDIA GeForce RTX 4060 8GB',
          description: '8GB GDDR6 VRAM, Ada Lovelace architecture.',
        ),
      );
      expect(specs['vramCapacity'], '8GB');
      expect(specs['vramType'], 'GDDR6');
      expect(specs['architecture'], 'Ada Lovelace');
    });

    test('extracts RAM capacity and DDR generation only', () {
      final specs = _specs(
        _apiProduct(
          categoryId: 3,
          name: 'Corsair Vengeance 32GB DDR5',
          description: '32GB DDR5 desktop memory kit.',
        ),
      );
      expect(specs, {'capacity': '32GB', 'memoryGeneration': 'DDR5'});
      expect(specs, isNot(contains('memorySpeed')));
    });

    test('distinguishes SATA SSD, NVMe, and hard drive data', () {
      final sata = _specs(
        _apiProduct(
          categoryId: 5,
          name: 'Crucial MX500 1TB SATA SSD',
          description: '1TB 2.5 inch SATA solid state drive.',
        ),
      );
      final nvme = _specs(
        _apiProduct(
          categoryId: 5,
          name: 'Kingston NV2 1TB NVMe SSD',
          description: '1TB NVMe M.2 solid state drive, PCIe 4.0 interface.',
        ),
      );
      final hdd = _specs(
        _apiProduct(
          categoryId: 5,
          name: 'Seagate Barracuda 2TB HDD',
          description: '2TB internal hard disk drive, SATA interface.',
        ),
      );
      expect(sata['storageType'], 'SATA SSD');
      expect(sata['storageInterface'], 'SATA');
      expect(nvme['storageType'], 'NVMe SSD');
      expect(nvme['storageInterface'], 'PCIe 4.0');
      expect(nvme, isNot(contains('pcieGeneration')));
      expect(hdd['storageType'], 'HDD');
    });

    test('extracts motherboard, PSU, and cooler facts explicitly stated', () {
      final board = _specs(
        _apiProduct(
          categoryId: 4,
          name: 'ASUS PRIME B550M-A',
          description:
              'AMD B550 chipset, AM4 socket, DDR4 support, micro ATX design.',
        ),
      );
      final psu = _specs(
        _apiProduct(
          categoryId: 6,
          name: 'Cooler Master MWE 650 Bronze V2',
          description: '650W power supply, 80 PLUS Bronze efficiency.',
        ),
      );
      final cooler = _specs(
        _apiProduct(
          categoryId: 7,
          name: 'Cooler Master ML240L V2 RGB',
          description: 'Liquid CPU cooler, 240mm radiator and RGB fans.',
        ),
      );
      expect(board['socket'], 'AM4');
      expect(board['chipset'], 'AMD B550');
      expect(board['memoryGeneration'], 'DDR4');
      expect(board['formFactor'], 'micro ATX');
      expect(psu['ratedWattage'], '650W');
      expect(psu['efficiency'], '80 PLUS Bronze');
      expect(cooler['radiatorSize'], '240mm');
      expect(cooler['coolerType'], contains('Liquid'));
      expect(cooler, isNot(contains('fanSpeed')));
    });

    test(
      'laptop fallback shows only stated graphics and omits unknown fields',
      () {
        final laptop = _apiProduct(
          categoryId: 8,
          name: 'ASUS TUF Gaming F15',
          description: 'Gaming laptop with dedicated NVIDIA graphics and high refresh rate display.',
        );
        expect(HardwareTypeResolver.resolve(laptop), HardwareType.laptop);
        expect(_specs(laptop), {'graphics': 'dedicated NVIDIA graphics'});
      },
    );

    test('omits fabricated and invalid/unmatched values', () {
      final product = _apiProduct(
        categoryId: 1,
        name: 'Processor 999 cores',
        description: 'High performance hardware, AM4 socket.',
      );
      expect(_specs(product), {'socket': 'AM4'});
    });
  });
}
