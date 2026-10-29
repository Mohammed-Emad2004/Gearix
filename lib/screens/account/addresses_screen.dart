import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';

import '../../models/address.dart';
import '../../state/app_store.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_chrome.dart';
import '../../widgets/gearix_account_ui.dart';
import '../checkout/checkout_models.dart';

class AddressesScreen extends StatefulWidget {
  const AddressesScreen({super.key, required this.store});

  final AppStore store;

  @override
  State<AddressesScreen> createState() => _AddressesScreenState();
}

class _AddressesScreenState extends State<AddressesScreen> {
  List<AddressItem> get _addresses => widget.store.addresses;

  void _setDefault(String id) {
    widget.store.setDefaultAddress(id);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(context.l10n.acctDefaultAddressUpdated),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  void _deleteAddress(int index) {
    final deleted = _addresses[index];
    final previousDefaultId = _addresses
        .where((address) => address.isDefault)
        .map((address) => address.id)
        .firstOrNull;
    widget.store.removeAddress(deleted.id);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(context.l10n.acctAddressRemoved(deleted.label)),
          behavior: SnackBarBehavior.floating,
          action: SnackBarAction(
            label: context.l10n.acctUndo,
            onPressed: () {
              if (!mounted) return;
              widget.store.restoreAddress(
                deleted,
                index,
                defaultAddressId: previousDefaultId,
              );
            },
          ),
        ),
      );
  }

  Future<void> _showAddAddressDialog() async {
    final address = await showModalBottomSheet<AddressItem>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      constraints: const BoxConstraints(maxWidth: 640),
      builder: (_) => const _AddressFormSheet(),
    );
    if (!mounted || address == null) return;
    widget.store.saveAddress(address);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.gearix;
    final reduceMotion =
        MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    return AnimatedBuilder(
      animation: widget.store,
      builder: (context, _) => Scaffold(
        backgroundColor: colors.background,
        body: Column(
          children: [
            GradientHeader(
              title: context.l10n.acctShippingAddresses,
              height: 74,
            ),
            Expanded(
              child: AnimatedSwitcher(
                duration: reduceMotion
                    ? Duration.zero
                    : const Duration(milliseconds: 260),
                layoutBuilder: (currentChild, previousChildren) => Stack(
                  fit: StackFit.expand,
                  children: [...previousChildren, ?currentChild],
                ),
                child: _addresses.isEmpty
                    ? EmptyState(
                        key: const ValueKey('empty-addresses'),
                        icon: Icons.location_off_outlined,
                        title: context.l10n.acctNoAddresses,
                        message: context.l10n.acctNoAddressesHint,
                        action: GradientButton(
                          label: context.l10n.acctAddAddress,
                          icon: Icons.add_location_alt_outlined,
                          expanded: false,
                          onPressed: _showAddAddressDialog,
                        ),
                      )
                    : LayoutBuilder(
                        key: ValueKey('addresses-${_addresses.length}'),
                        builder: (context, constraints) {
                          final horizontal = constraints.maxWidth >= 700
                              ? 24.0
                              : 16.0;
                          return SingleChildScrollView(
                            padding: EdgeInsets.fromLTRB(
                              horizontal,
                              18,
                              horizontal,
                              24,
                            ),
                            child: GearixContentWidth(
                              maxWidth: 920,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  GearixSectionLabel(
                                    title:
                                        context.l10n.acctDeliveryDestinations,
                                    subtitle:
                                        context.l10n.acctDefaultCheckoutHint,
                                    icon: Icons.near_me_outlined,
                                  ),
                                  LayoutBuilder(
                                    builder: (context, innerConstraints) {
                                      final twoColumns =
                                          innerConstraints.maxWidth >= 680;
                                      final width = twoColumns
                                          ? (innerConstraints.maxWidth - 14) / 2
                                          : innerConstraints.maxWidth;
                                      return Wrap(
                                        spacing: 14,
                                        runSpacing: 14,
                                        children: List.generate(
                                          _addresses.length,
                                          (index) => SizedBox(
                                            width: width,
                                            child: GearixEntrance(
                                              delay: Duration(
                                                milliseconds: index * 55,
                                              ),
                                              child: _AddressCard(
                                                item: _addresses[index],
                                                onSetDefault: () => _setDefault(
                                                  _addresses[index].id,
                                                ),
                                                onDelete: () =>
                                                    _deleteAddress(index),
                                              ),
                                            ),
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ),
          ],
        ),
        bottomNavigationBar: _addresses.isEmpty
            ? null
            : SafeArea(
                top: false,
                minimum: const EdgeInsets.fromLTRB(16, 8, 16, 14),
                child: GearixContentWidth(
                  maxWidth: 920,
                  child: GradientButton(
                    label: context.l10n.acctAddNewAddress,
                    icon: Icons.add_location_alt_outlined,
                    onPressed: _showAddAddressDialog,
                  ),
                ),
              ),
      ),
    );
  }
}

class _AddressFormSheet extends StatefulWidget {
  const _AddressFormSheet();

  @override
  State<_AddressFormSheet> createState() => _AddressFormSheetState();
}

class _AddressFormSheetState extends State<_AddressFormSheet> {
  final _formKey = GlobalKey<FormState>();
  final _label = TextEditingController();
  final _name = TextEditingController(text: 'Gearix Customer');
  final _phone = TextEditingController(text: '+20 ');
  final _street = TextEditingController();
  final _building = TextEditingController();
  String _governorate = 'Cairo';
  String _city = 'New Cairo';
  bool _labelInitialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_labelInitialized) {
      _label.text = context.l10n.acctHomeLabel;
      _labelInitialized = true;
    }
  }

  @override
  void dispose() {
    _label.dispose();
    _name.dispose();
    _phone.dispose();
    _street.dispose();
    _building.dispose();
    super.dispose();
  }

  void _save() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    FocusManager.instance.primaryFocus?.unfocus();
    Navigator.pop(
      context,
      AddressItem(
        id: 'addr-${DateTime.now().microsecondsSinceEpoch}',
        label: _label.text.trim(),
        recipientName: _name.text.trim(),
        phone: _phone.text.trim(),
        street: _street.text.trim(),
        building: _building.text.trim(),
        city: _city,
        governorate: _governorate,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.gearix;
    final cities = egyptianGovernoratesAndCities[_governorate]!;
    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          4,
          20,
          MediaQuery.viewInsetsOf(context).bottom + 24,
        ),
        child: SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          child: AutofillGroup(
            child: Form(
              key: _formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const GearixIconPanel(
                        icon: Icons.add_location_alt_outlined,
                        size: 46,
                        iconSize: 23,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              context.l10n.acctAddDeliveryAddress,
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                            Text(
                              context.l10n.acctDeliveryCalculationHint,
                              style: TextStyle(
                                color: colors.textSecondary,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  DirectionalInput(
                    controller: _label,
                    builder: (direction) => TextFormField(
                      controller: _label,
                      textDirection: direction,
                      textInputAction: TextInputAction.next,
                      decoration: InputDecoration(
                        labelText: context.l10n.acctAddressLabel,
                        hintText: context.l10n.acctAddressLabelHint,
                        prefixIcon: Icon(Icons.bookmark_border_rounded),
                      ),
                      validator: (value) => _requiredValidator(context, value),
                    ),
                  ),
                  const SizedBox(height: 13),
                  DirectionalInput(
                    controller: _name,
                    builder: (direction) => TextFormField(
                      controller: _name,
                      textDirection: direction,
                      textInputAction: TextInputAction.next,
                      autofillHints: const [AutofillHints.name],
                      decoration: InputDecoration(
                        labelText: context.l10n.acctRecipientName,
                        prefixIcon: Icon(Icons.person_outline_rounded),
                      ),
                      validator: (value) => _requiredValidator(context, value),
                    ),
                  ),
                  const SizedBox(height: 13),
                  TextFormField(
                    controller: _phone,
                    textDirection: TextDirection.ltr,
                    keyboardType: TextInputType.phone,
                    textInputAction: TextInputAction.next,
                    autofillHints: const [AutofillHints.telephoneNumber],
                    decoration: InputDecoration(
                      labelText: context.l10n.acctPhoneNumber,
                      prefixIcon: Icon(Icons.phone_outlined),
                    ),
                    validator: (value) {
                      final clean = (value ?? '').replaceAll(
                        RegExp(r'[\s\-\(\)]'),
                        '',
                      );
                      return RegExp(r'^(\+20|0020|0)?1[0125][0-9]{8}$')
                              .hasMatch(clean)
                          ? null
                          : context.l10n.acctEgyptPhoneError;
                    },
                  ),
                  const SizedBox(height: 13),
                  DropdownButtonFormField<String>(
                    initialValue: _governorate,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: context.l10n.acctGovernorate,
                      prefixIcon: Icon(Icons.map_outlined),
                    ),
                    items: egyptianGovernoratesAndCities.keys
                        .map(
                          (value) => DropdownMenuItem(
                            value: value,
                            child: Text(
                              localizedPlaceName(context, value),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: (value) {
                      if (value == null) return;
                      setState(() {
                        _governorate = value;
                        _city = egyptianGovernoratesAndCities[value]!.first;
                      });
                    },
                  ),
                  const SizedBox(height: 13),
                  DropdownButtonFormField<String>(
                    key: ValueKey(_governorate),
                    initialValue: _city,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: context.l10n.acctCityDistrict,
                      prefixIcon: Icon(Icons.location_city_outlined),
                    ),
                    items: cities
                        .map(
                          (value) => DropdownMenuItem(
                            value: value,
                            child: Text(
                              localizedPlaceName(context, value),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: (value) {
                      if (value != null) setState(() => _city = value);
                    },
                  ),
                  const SizedBox(height: 13),
                  DirectionalInput(
                    controller: _street,
                    builder: (direction) => TextFormField(
                      controller: _street,
                      textDirection: direction,
                      textInputAction: TextInputAction.next,
                      autofillHints: const [AutofillHints.streetAddressLine1],
                      decoration: InputDecoration(
                        labelText: context.l10n.acctStreetBuilding,
                        prefixIcon: Icon(Icons.route_outlined),
                      ),
                      validator: (value) => _requiredValidator(context, value),
                    ),
                  ),
                  const SizedBox(height: 13),
                  DirectionalInput(
                    controller: _building,
                    builder: (direction) => TextFormField(
                      controller: _building,
                      textDirection: direction,
                      textInputAction: TextInputAction.done,
                      autofillHints: const [AutofillHints.streetAddressLine2],
                      decoration: InputDecoration(
                        labelText: context.l10n.acctFloorApartment,
                        prefixIcon: Icon(Icons.apartment_outlined),
                      ),
                      onFieldSubmitted: (_) => _save(),
                    ),
                  ),
                  const SizedBox(height: 22),
                  GradientButton(
                    label: context.l10n.acctSaveAddress,
                    icon: Icons.check_rounded,
                    onPressed: _save,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AddressCard extends StatelessWidget {
  const _AddressCard({
    required this.item,
    required this.onSetDefault,
    required this.onDelete,
  });

  final AddressItem item;
  final VoidCallback onSetDefault;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final colors = context.gearix;
    final isOffice = item.label.toLowerCase().contains('office');
    return GearixSectionCard(
      highlighted: item.isDefault,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              GearixIconPanel(
                icon: isOffice ? Icons.business_rounded : Icons.home_outlined,
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Text(
                  item.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              if (item.isDefault)
                GearixStatusChip(
                  label: context.l10n.acctDefault,
                  color: colors.success,
                  icon: Icons.check_rounded,
                ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            item.recipientName,
            style: TextStyle(
              color: colors.textPrimary,
              fontWeight: FontWeight.w700,
              fontSize: 13.5,
            ),
          ),
          const SizedBox(height: 7),
          _AddressLine(
            icon: Icons.route_outlined,
            text: [
              item.street,
              item.building,
            ].where((part) => part.isNotEmpty).join(', '),
          ),
          const SizedBox(height: 5),
          _AddressLine(
            icon: Icons.location_city_outlined,
            text:
                '${localizedPlaceName(context, item.city)}, ${localizedPlaceName(context, item.governorate)}',
          ),
          const SizedBox(height: 5),
          _AddressLine(
            icon: Icons.phone_outlined,
            text: item.phone,
            textDirection: TextDirection.ltr,
          ),
          const SizedBox(height: 10),
          Divider(color: colors.border),
          Row(
            children: [
              Expanded(
                child: !item.isDefault
                    ? TextButton.icon(
                        onPressed: onSetDefault,
                        icon: const Icon(
                          Icons.check_circle_outline_rounded,
                          size: 18,
                        ),
                        label: Text(context.l10n.acctMakeDefault),
                      )
                    : Text(
                        context.l10n.acctSelectedAtCheckout,
                        style: TextStyle(
                          color: colors.textSecondary,
                          fontSize: 11.5,
                        ),
                      ),
              ),
              IconButton(
                tooltip: context.l10n.acctDeleteAddress(item.label),
                onPressed: onDelete,
                color: colors.error,
                icon: const Icon(Icons.delete_outline_rounded, size: 21),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _AddressLine extends StatelessWidget {
  const _AddressLine({
    required this.icon,
    required this.text,
    this.textDirection,
  });

  final IconData icon;
  final String text;
  final TextDirection? textDirection;

  @override
  Widget build(BuildContext context) {
    final colors = context.gearix;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: colors.textSecondary, size: 16),
        const SizedBox(width: 7),
        Expanded(
          child: Text(
            text,
            textDirection: textDirection ?? contentDirection(context, text),
            style: TextStyle(
              color: colors.textSecondary,
              fontSize: 12.5,
              height: 1.3,
            ),
          ),
        ),
      ],
    );
  }
}

String? _requiredValidator(BuildContext context, String? value) =>
    (value?.trim().isEmpty ?? true) ? context.l10n.acctRequired : null;
