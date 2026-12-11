import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';

import '../../l10n/l10n.dart';
import '../../models/product.dart';

String formatEgp(num value, {bool decimals = false, BuildContext? context}) {
  final locale = context == null
      ? 'en'
      : Localizations.localeOf(context).languageCode;
  final formatter = NumberFormat.decimalPattern(locale)
    ..minimumFractionDigits = decimals ? 2 : 0
    ..maximumFractionDigits = decimals ? 2 : 0;
  final amount = formatter.format(value);
  return context == null
      ? 'EGP $amount'
      : context.l10n.catCurrencyAmount(amount);
}

String formatRating(BuildContext context, num value) =>
    NumberFormat('0.0', context.l10n.localeName).format(value);

String productCategoryLabel(BuildContext context, ProductCategory category) =>
    switch (category) {
      ProductCategory.laptops => context.l10n.catLaptops,
      ProductCategory.desktops => context.l10n.catDesktops,
      ProductCategory.components => context.l10n.catComponents,
      ProductCategory.accessories => context.l10n.catAccessories,
      ProductCategory.unclassified => context.l10n.catUnclassified,
    };

String productSortLabel(BuildContext context, ProductSort sort) =>
    switch (sort) {
      ProductSort.featured => context.l10n.catFeatured,
      ProductSort.priceLowToHigh => context.l10n.catPriceLowToHigh,
      ProductSort.priceHighToLow => context.l10n.catPriceHighToLow,
      ProductSort.rating => context.l10n.catSortRating,
    };

String productSpecificationLabel(BuildContext context, String label) =>
    switch (label) {
      'Processor' => context.l10n.catSpecProcessor,
      'Graphics' => context.l10n.catSpecGraphics,
      'Graphics Card' => context.l10n.catSpecGraphicsCard,
      'RAM' => context.l10n.catSpecRam,
      'Memory' => context.l10n.catSpecMemory,
      'Storage' => context.l10n.catSpecStorage,
      'Display' => context.l10n.catSpecDisplay,
      'Refresh Rate' => context.l10n.catSpecRefreshRate,
      'Warranty' => context.l10n.catSpecWarranty,
      'Connectivity' => context.l10n.catSpecConnectivity,
      'Ports' => context.l10n.catSpecPorts,
      'Cooling' => context.l10n.catSpecCooling,
      'Cooling information' => context.l10n.catSpecCoolingInformation,
      'Motherboard' => context.l10n.catSpecMotherboard,
      'Power Supply' => context.l10n.catSpecPowerSupply,
      'Case' => context.l10n.catSpecCase,
      'Chipset' => context.l10n.catSpecChipset,
      'VRAM' => context.l10n.catSpecVram,
      'Boost Clock' => context.l10n.catSpecBoostClock,
      'Interface' => context.l10n.catSpecInterface,
      'CUDA Cores' => context.l10n.catSpecCudaCores,
      'Power' => context.l10n.catSpecPower,
      'Cores / Threads' => context.l10n.catSpecCoresThreads,
      'Base / Boost' => context.l10n.catSpecBaseBoost,
      'Socket' => context.l10n.catSpecSocket,
      'Cache' => context.l10n.catSpecCache,
      'TDP' => context.l10n.catSpecTdp,
      'Switches' => context.l10n.catSpecSwitches,
      'Layout' => context.l10n.catSpecLayout,
      'Lighting' => context.l10n.catSpecLighting,
      'Connection' => context.l10n.catSpecConnection,
      'Sensor' => context.l10n.catSpecSensor,
      'DPI' => context.l10n.catSpecDpi,
      'Weight' => context.l10n.catSpecWeight,
      'Battery' => context.l10n.catSpecBattery,
      'Drivers' => context.l10n.catSpecDrivers,
      'Frequency' => context.l10n.catSpecFrequency,
      'Microphone' => context.l10n.catSpecMicrophone,
      'Compatibility' => context.l10n.catSpecCompatibility,
      'Operating System' => context.l10n.catSpecOperatingSystem,
      _ => label,
    };

String formatReviewDate(BuildContext context, String rawDate) {
  final date = DateTime.tryParse(rawDate) ?? _parseLegacyReviewDate(rawDate);
  return date == null
      ? rawDate
      : MaterialLocalizations.of(context).formatMediumDate(date);
}

DateTime? _parseLegacyReviewDate(String rawDate) {
  final match = RegExp(r'^(?:Today, )?([A-Za-z]{3}) (\d{1,2}), (\d{4})$')
      .firstMatch(rawDate);
  if (match == null) return null;
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  final month = months.indexOf(match[1]!) + 1;
  if (month == 0) return null;
  return DateTime(int.parse(match[3]!), month, int.parse(match[2]!));
}
