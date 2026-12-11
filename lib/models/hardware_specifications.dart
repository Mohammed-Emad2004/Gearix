import 'product.dart';

enum HardwareType {
  processor,
  graphicsCard,
  laptop,
  memory,
  storage,
  motherboard,
  powerSupply,
  cooling,
  other,
}

/// Category IDs are grounded in Shopify-Backend-API/SQLQuery1.sql and the
/// current Categories table/catalog contract. Unknown IDs remain generic.
class HardwareTypeResolver {
  static HardwareType resolve(Product product) {
    final fromBackend = switch (product.backendCategoryId) {
      1 => HardwareType.processor,
      2 => HardwareType.graphicsCard,
      3 => HardwareType.memory,
      4 => HardwareType.motherboard,
      5 => HardwareType.storage,
      6 => HardwareType.powerSupply,
      7 => HardwareType.cooling,
      8 => HardwareType.laptop,
      _ => null,
    };
    if (product.backendCategoryId != null) {
      return fromBackend ?? HardwareType.other;
    }

    // Legacy/local products have no backend category ID; use their explicit
    // visual/category taxonomy only where it identifies a family.
    return switch (product.visual) {
      ProductVisual.processor => HardwareType.processor,
      ProductVisual.graphicsCard => HardwareType.graphicsCard,
      ProductVisual.gamingLaptop ||
      ProductVisual.slimLaptop => HardwareType.laptop,
      ProductVisual.memory => HardwareType.memory,
      ProductVisual.storage => HardwareType.storage,
      ProductVisual.motherboard => HardwareType.motherboard,
      ProductVisual.powerSupply => HardwareType.powerSupply,
      ProductVisual.cooling => HardwareType.cooling,
      _ => switch (product.category) {
        ProductCategory.laptops => HardwareType.laptop,
        _ => HardwareType.other,
      },
    };
  }
}

class HardwareSpecification {
  const HardwareSpecification(this.label, this.value);
  final String label;
  final String value;
}

class HardwareSpecificationGroup {
  const HardwareSpecificationGroup(this.title, this.items);
  final String title;
  final List<HardwareSpecification> items;
}

/// Extracts only text explicitly present in the API's name/description. This
/// parser deliberately omits values without a specific, unambiguous pattern.
class HardwareSpecificationExtractor {
  static List<HardwareSpecificationGroup> extract(Product product) {
    final type = HardwareTypeResolver.resolve(product);
    final text = '${product.name}. ${product.description}';
    final groups = <HardwareSpecificationGroup>[];
    void add(String title, List<HardwareSpecification?> fields) {
      final present = fields.whereType<HardwareSpecification>().toList(
        growable: false,
      );
      if (present.isNotEmpty) {
        groups.add(HardwareSpecificationGroup(title, present));
      }
    }

    switch (type) {
      case HardwareType.processor:
        add('processorOverview', [
          _capture(text, 'cores', r'\b(\d+)\s+cores?\b'),
          _capture(text, 'threads', r'\b(\d+)\s+threads?\b'),
          _capture(text, 'architecture', r'\b(Zen\s*[0-9]+)\s+architecture\b'),
          _capture(text, 'socket', r'\b(AM[0-9]+|LGA[0-9]+)\s+socket\b'),
          _capture(text, 'cache', r'\b([0-9]+\s*MB)\s+(?:L[0-9]\s+)?cache\b'),
          _capture(text, 'tdp', r'\b([0-9]+\s*W)\s+TDP\b'),
          _capture(
            text,
            'baseClock',
            r'\bbase\s+clock\s+(?:of\s+)?([0-9.]+\s*GHz)\b',
          ),
          _capture(
            text,
            'boostClock',
            r'\bboost\s+clock\s+(?:of\s+)?([0-9.]+\s*GHz)\b',
          ),
        ]);
      case HardwareType.graphicsCard:
        add('graphicsOverview', [
          _capture(
                text,
                'vramCapacity',
                r'\b([0-9]+\s*GB)\s+(?:GDDR[0-9]+X?\s+)?(?:VRAM|memory)\b',
              ) ??
              _capture(text, 'vramCapacity', r'\b([0-9]+\s*GB)\b'),
          _capture(text, 'vramType', r'\b(GDDR[0-9]+X?)\s+(?:VRAM|memory)\b'),
          _capture(
                text,
                'architecture',
                r'\b(Ada Lovelace|RDNA\s*[0-9]+)\s+architecture\b',
              ) ??
              _capture(
                text,
                'architecture',
                r'\b(Ada Lovelace|RDNA\s*[0-9]+)\b',
              ),
          _capture(text, 'memoryBus', r'\b([0-9]+-bit)\s+(?:memory\s+)?bus\b'),
          _capture(text, 'coreClock', r'\bcore\s+clock\s+([0-9.]+\s*MHz)\b'),
          _capture(text, 'boostClock', r'\bboost\s+clock\s+([0-9.]+\s*MHz)\b'),
          _capture(
            text,
            'powerConsumption',
            r'\b([0-9]+\s*W)\s+(?:TDP|power consumption)\b',
          ),
          _capture(
            text,
            'recommendedPsu',
            r'\brecommended\s+PSU\s+(?:of\s+)?([0-9]+\s*W)\b',
          ),
        ]);
      case HardwareType.memory:
        add('memoryOverview', [
          _capture(text, 'capacity', r'\b([0-9]+\s*GB)\b'),
          _capture(text, 'memoryGeneration', r'\b(DDR[0-9])\b'),
          _capture(text, 'memorySpeed', r'\b([0-9]{4,5}\s*MT/s)\b'),
          _capture(text, 'formFactor', r'\b(DIMM|SO-DIMM)\b'),
          _capture(text, 'casLatency', r'\b(CL[0-9]+)\b'),
          _capture(text, 'voltage', r'\b([0-9.]+\s*V)\b'),
          _capture(text, 'moduleCount', r'\b([0-9]+)\s*[x×]\s*[0-9]+\s*GB\b'),
        ]);
      case HardwareType.storage:
        add('storageOverview', [
          _capture(text, 'capacity', r'\b([0-9]+\s*(?:GB|TB))\b'),
          _storageType(text),
          _storageInterface(text),
          _capture(text, 'formFactor', r'\b(2\.5 inch|M\.2)\b'),
          _capture(
            text,
            'pcieGeneration',
            r'\b(NVMe\s+Gen(?:eration)?\s*[0-9]+)\b',
          ),
          _capture(
            text,
            'readSpeed',
            r'\bread\s+speed\s+(?:up\s+to\s+)?([0-9]+\s*MB/s)\b',
          ),
          _capture(
            text,
            'writeSpeed',
            r'\bwrite\s+speed\s+(?:up\s+to\s+)?([0-9]+\s*MB/s)\b',
          ),
          _capture(text, 'endurance', r'\b([0-9]+\s*TBW)\b'),
        ]);
      case HardwareType.motherboard:
        add('motherboardOverview', [
          _capture(text, 'socket', r'\b(AM[0-9]+|LGA[0-9]+)\s+socket\b'),
          _capture(
            text,
            'chipset',
            r'\b((?:AMD|Intel)\s+[A-Z][0-9]{3}[A-Z]?)\s+chipset\b',
          ),
          _capture(
            text,
            'formFactor',
            r'\b(micro\s+ATX|mini\s+ITX|E-ATX|ATX)\s+(?:form\s+factor|design|motherboard)\b',
          ),
          _capture(
                text,
                'memoryGeneration',
                r'\b(DDR[0-9])\s+(?:memory\s+)?support\b',
              ) ??
              _capture(text, 'memoryGeneration', r'\b(DDR[0-9])\s+support\b'),
          _contains(text, 'wirelessConnectivity', r'\bWi-?Fi\b|\bWiFi\b'),
        ]);
      case HardwareType.powerSupply:
        add('powerOverview', [
          _capture(
                text,
                'ratedWattage',
                r'\b([0-9]+\s*W)\s+(?:power supply|PSU|power supply unit)\b',
              ) ??
              _capture(text, 'ratedWattage', r'\b([0-9]+\s*W)\b'),
          _capture(
            text,
            'efficiency',
            r'\b(80\s*PLUS\s+(?:Bronze|Silver|Gold|Platinum|Titanium))\b',
          ),
          _contains(text, 'modularType', r'\bfully modular\b'),
        ]);
      case HardwareType.cooling:
        add('coolingOverview', [
          _contains(text, 'coolerType', r'\bliquid\s+CPU\s+cooler\b'),
          _contains(text, 'coolerType', r'\bair\s+CPU\s+cooler\b'),
          _capture(text, 'radiatorSize', r'\b([0-9]+\s*mm)\s+radiator\b'),
          _capture(text, 'fanSize', r'\b([0-9]+\s*mm)\s+fan\b'),
          _capture(text, 'fanSpeed', r'\b([0-9]+\s*RPM)\b'),
          _capture(text, 'noiseLevel', r'\b([0-9.]+\s*dBA)\b'),
        ]);
      case HardwareType.laptop:
        add('graphicsOverview', [
          _contains(
            text,
            'graphics',
            r'\bdedicated\s+(?:NVIDIA\s+)?graphics\b',
          ),
        ]);
      case HardwareType.other:
        final existing = product.specifications.entries
            .where(
              (entry) =>
                  entry.key.trim().isNotEmpty && entry.value.trim().isNotEmpty,
            )
            .map((entry) => HardwareSpecification(entry.key, entry.value))
            .toList(growable: false);
        add('genericSpecifications', existing);
    }
    if (product.specifications.isNotEmpty &&
        !groups.any((group) => group.title == 'genericSpecifications')) {
      final available = product.specifications.entries
          .where(
            (entry) =>
                entry.key.trim().isNotEmpty && entry.value.trim().isNotEmpty,
          )
          .map((entry) => HardwareSpecification(entry.key, entry.value))
          .toList(growable: false);
      add('genericSpecifications', available);
    }
    return groups;
  }

  static HardwareSpecification? _capture(
    String text,
    String label,
    String pattern,
  ) {
    final match = RegExp(pattern, caseSensitive: false).firstMatch(text);
    if (match == null) return null;
    final value = match.group(1)?.trim();
    if (value == null || value.isEmpty) return null;
    if (label == 'cores' || label == 'threads') {
      final count = int.tryParse(value);
      final maximum = label == 'cores' ? 256 : 512;
      if (count == null || count < 1 || count > maximum) return null;
    }
    return HardwareSpecification(label, value);
  }

  static HardwareSpecification? _contains(
    String text,
    String label,
    String pattern,
  ) => RegExp(pattern, caseSensitive: false).hasMatch(text)
      ? HardwareSpecification(
          label,
          RegExp(
            pattern,
            caseSensitive: false,
          ).firstMatch(text)!.group(0)!.trim(),
        )
      : null;

  static HardwareSpecification? _storageType(String text) {
    if (RegExp(r'\bNVMe\b', caseSensitive: false).hasMatch(text)) {
      return const HardwareSpecification('storageType', 'NVMe SSD');
    }
    if (RegExp(r'\bhard disk drive\b', caseSensitive: false).hasMatch(text)) {
      return const HardwareSpecification('storageType', 'HDD');
    }
    if (RegExp(r'\bSATA\b', caseSensitive: false).hasMatch(text)) {
      return HardwareSpecification(
        'storageType',
        RegExp(r'\bsolid state drive\b', caseSensitive: false).hasMatch(text)
            ? 'SATA SSD'
            : 'SATA',
      );
    }
    return null;
  }

  static HardwareSpecification? _storageInterface(String text) {
    if (RegExp(r'\bPCIe\s*[0-9.]+\b', caseSensitive: false).hasMatch(text)) {
      return _capture(text, 'storageInterface', r'\b(PCIe\s*[0-9.]+)\b');
    }
    if (RegExp(r'\bSATA\b', caseSensitive: false).hasMatch(text)) {
      return const HardwareSpecification('storageInterface', 'SATA');
    }
    return null;
  }
}
