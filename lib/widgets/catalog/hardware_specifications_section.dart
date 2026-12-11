import 'package:material_ui/material_ui.dart';

import '../../l10n/l10n.dart';
import '../../models/hardware_specifications.dart';
import '../../theme/app_theme.dart';
import '../../theme/gearix_shapes.dart';
import 'catalog_formatters.dart';

class HardwareSpecificationsSection extends StatelessWidget {
  const HardwareSpecificationsSection({required this.groups, super.key});

  final List<HardwareSpecificationGroup> groups;

  @override
  Widget build(BuildContext context) {
    if (groups.isEmpty) return const SizedBox.shrink();
    final gearix = context.gearix;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          context.l10n.catSpecifications,
          style: TextStyle(
            color: gearix.textPrimary,
            fontSize: 18,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 12),
        for (final group in groups) ...[
          Text(
            _groupTitle(context, group.title),
            style: TextStyle(
              color: gearix.accent,
              fontSize: 13,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
          Container(
            decoration: ShapeDecoration(
              color: gearix.card,
              shape: GearixCutBorder(
                radius: 12,
                cut: 14,
                side: BorderSide(color: gearix.border),
              ),
            ),
            child: Column(
              children: [
                for (var i = 0; i < group.items.length; i++) ...[
                  _SpecificationRow(specification: group.items[i]),
                  if (i != group.items.length - 1)
                    Divider(
                      height: 1,
                      indent: 14,
                      endIndent: 14,
                      color: gearix.border,
                    ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 14),
        ],
      ],
    );
  }

  String _groupTitle(BuildContext context, String key) => switch (key) {
    'processorOverview' => context.l10n.detailsSpecsProcessor,
    'graphicsOverview' => context.l10n.detailsSpecsGraphics,
    'memoryOverview' => context.l10n.detailsSpecsMemory,
    'storageOverview' => context.l10n.detailsSpecsStorage,
    'motherboardOverview' => context.l10n.detailsSpecsMotherboard,
    'powerOverview' => context.l10n.detailsSpecsPower,
    'coolingOverview' => context.l10n.detailsSpecsCooling,
    _ => context.l10n.detailsSpecsGeneric,
  };
}

class _SpecificationRow extends StatelessWidget {
  const _SpecificationRow({required this.specification});
  final HardwareSpecification specification;

  @override
  Widget build(BuildContext context) {
    final gearix = context.gearix;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 5,
            child: Text(
              _label(context, specification.label).toUpperCase(),
              style: TextStyle(
                color: gearix.textSecondary,
                fontSize: 12,
                height: 1.35,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 6,
            child: Text(
              specification.value,
              textDirection: TextDirection.ltr,
              textAlign: TextAlign.end,
              softWrap: true,
              style: TextStyle(
                color: gearix.textPrimary,
                fontSize: 13,
                height: 1.35,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _label(BuildContext context, String key) => switch (key) {
    'cores' => context.l10n.detailsSpecCores,
    'threads' => context.l10n.detailsSpecThreads,
    'architecture' => context.l10n.detailsSpecArchitecture,
    'socket' => context.l10n.detailsSpecSocket,
    'cache' => context.l10n.detailsSpecCache,
    'tdp' => context.l10n.detailsSpecTdp,
    'baseClock' => context.l10n.detailsSpecBaseClock,
    'boostClock' => context.l10n.detailsSpecBoostClock,
    'vramCapacity' => context.l10n.detailsSpecVramCapacity,
    'vramType' => context.l10n.detailsSpecVramType,
    'memoryBus' => context.l10n.detailsSpecMemoryBus,
    'coreClock' => context.l10n.detailsSpecCoreClock,
    'powerConsumption' => context.l10n.detailsSpecPowerConsumption,
    'recommendedPsu' => context.l10n.detailsSpecRecommendedPsu,
    'capacity' => context.l10n.detailsSpecCapacity,
    'memoryGeneration' => context.l10n.detailsSpecMemoryGeneration,
    'memorySpeed' => context.l10n.detailsSpecMemorySpeed,
    'formFactor' => context.l10n.detailsSpecFormFactor,
    'casLatency' => context.l10n.detailsSpecCasLatency,
    'voltage' => context.l10n.detailsSpecVoltage,
    'moduleCount' => context.l10n.detailsSpecModuleCount,
    'storageType' => context.l10n.detailsSpecStorageType,
    'storageInterface' => context.l10n.detailsSpecStorageInterface,
    'pcieGeneration' => context.l10n.detailsSpecPcieGeneration,
    'readSpeed' => context.l10n.detailsSpecReadSpeed,
    'writeSpeed' => context.l10n.detailsSpecWriteSpeed,
    'endurance' => context.l10n.detailsSpecEndurance,
    'chipset' => context.l10n.detailsSpecChipset,
    'wirelessConnectivity' => context.l10n.detailsSpecWirelessConnectivity,
    'ratedWattage' => context.l10n.detailsSpecRatedWattage,
    'efficiency' => context.l10n.detailsSpecEfficiency,
    'modularType' => context.l10n.detailsSpecModularType,
    'coolerType' => context.l10n.detailsSpecCoolerType,
    'radiatorSize' => context.l10n.detailsSpecRadiatorSize,
    'fanSize' => context.l10n.detailsSpecFanSize,
    'fanSpeed' => context.l10n.detailsSpecFanSpeed,
    'noiseLevel' => context.l10n.detailsSpecNoiseLevel,
    'graphics' => context.l10n.detailsSpecGraphics,
    _ => productSpecificationLabel(context, key),
  };
}
