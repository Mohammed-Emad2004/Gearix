import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';
import '../../widgets/app_chrome.dart';
import '../../widgets/gearix_account_ui.dart';

class AddressItem {
  AddressItem({
    required this.id,
    required this.label,
    required this.recipientName,
    required this.phone,
    required this.street,
    required this.city,
    this.isDefault = false,
  });

  final String id;
  final String label;
  final String recipientName;
  final String phone;
  final String street;
  final String city;
  bool isDefault;
}

class AddressesScreen extends StatefulWidget {
  const AddressesScreen({super.key});

  @override
  State<AddressesScreen> createState() => _AddressesScreenState();
}

class _AddressesScreenState extends State<AddressesScreen> {
  final List<AddressItem> _addresses = [
    AddressItem(
      id: 'addr-1',
      label: 'Home',
      recipientName: 'Gearix Customer',
      phone: '+20 100 000 0000',
      street: '12 Technology Street, Apt 4B',
      city: 'New Cairo, Cairo',
      isDefault: true,
    ),
    AddressItem(
      id: 'addr-2',
      label: 'Office',
      recipientName: 'Gearix Customer (Work)',
      phone: '+20 102 333 4444',
      street: 'Building 4, Smart Village',
      city: '6th of October, Giza',
    ),
  ];

  void _setDefault(String id) {
    setState(() {
      for (final address in _addresses) {
        address.isDefault = address.id == id;
      }
    });
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text('Default delivery address updated'),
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
    setState(() {
      _addresses.removeAt(index);
      if (deleted.isDefault && _addresses.isNotEmpty) {
        _addresses.first.isDefault = true;
      }
    });
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('${deleted.label} address removed'),
          behavior: SnackBarBehavior.floating,
          action: SnackBarAction(
            label: 'Undo',
            onPressed: () {
              if (!mounted) return;
              setState(() {
                final restoredIndex = index.clamp(0, _addresses.length);
                _addresses.insert(restoredIndex, deleted);
                if (previousDefaultId != null) {
                  for (final address in _addresses) {
                    address.isDefault = address.id == previousDefaultId;
                  }
                }
              });
            },
          ),
        ),
      );
  }

  Future<void> _showAddAddressDialog() async {
    final labelController = TextEditingController(text: 'Home');
    final nameController = TextEditingController(text: 'Gearix Customer');
    final phoneController = TextEditingController(text: '+20 ');
    final streetController = TextEditingController();
    final cityController = TextEditingController(text: 'Cairo');
    final formKey = GlobalKey<FormState>();

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      constraints: const BoxConstraints(maxWidth: 640),
      builder: (sheetContext) {
        final colors = sheetContext.gearix;
        return Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            4,
            20,
            MediaQuery.viewInsetsOf(sheetContext).bottom + 24,
          ),
          child: SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            child: AutofillGroup(
              child: Form(
                key: formKey,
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
                                'Add delivery address',
                                style: Theme.of(sheetContext)
                                    .textTheme
                                    .titleLarge,
                              ),
                              Text(
                                'Used to calculate delivery at checkout',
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
                    TextFormField(
                      controller: labelController,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        labelText: 'Address label',
                        hintText: 'Home, Office, or another label',
                        prefixIcon: Icon(Icons.bookmark_border_rounded),
                      ),
                      validator: _requiredValidator,
                    ),
                    const SizedBox(height: 13),
                    TextFormField(
                      controller: nameController,
                      textInputAction: TextInputAction.next,
                      autofillHints: const [AutofillHints.name],
                      decoration: const InputDecoration(
                        labelText: 'Recipient name',
                        prefixIcon: Icon(Icons.person_outline_rounded),
                      ),
                      validator: _requiredValidator,
                    ),
                    const SizedBox(height: 13),
                    TextFormField(
                      controller: phoneController,
                      keyboardType: TextInputType.phone,
                      textInputAction: TextInputAction.next,
                      autofillHints: const [AutofillHints.telephoneNumber],
                      decoration: const InputDecoration(
                        labelText: 'Phone number',
                        prefixIcon: Icon(Icons.phone_outlined),
                      ),
                      validator: (value) =>
                          (value?.replaceAll(' ', '').length ?? 0) < 8
                          ? 'Enter a valid phone number'
                          : null,
                    ),
                    const SizedBox(height: 13),
                    TextFormField(
                      controller: streetController,
                      textInputAction: TextInputAction.next,
                      autofillHints: const [AutofillHints.streetAddressLine1],
                      decoration: const InputDecoration(
                        labelText: 'Street and building',
                        prefixIcon: Icon(Icons.route_outlined),
                      ),
                      validator: _requiredValidator,
                    ),
                    const SizedBox(height: 13),
                    TextFormField(
                      controller: cityController,
                      textInputAction: TextInputAction.done,
                      autofillHints: const [AutofillHints.addressCity],
                      decoration: const InputDecoration(
                        labelText: 'City / Governorate',
                        prefixIcon: Icon(Icons.location_city_outlined),
                      ),
                      validator: _requiredValidator,
                      onFieldSubmitted: (_) => _saveAddress(
                        sheetContext,
                        formKey,
                        labelController,
                        nameController,
                        phoneController,
                        streetController,
                        cityController,
                      ),
                    ),
                    const SizedBox(height: 22),
                    GradientButton(
                      label: 'Save Address',
                      icon: Icons.check_rounded,
                      onPressed: () => _saveAddress(
                        sheetContext,
                        formKey,
                        labelController,
                        nameController,
                        phoneController,
                        streetController,
                        cityController,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );

    labelController.dispose();
    nameController.dispose();
    phoneController.dispose();
    streetController.dispose();
    cityController.dispose();
  }

  void _saveAddress(
    BuildContext sheetContext,
    GlobalKey<FormState> formKey,
    TextEditingController labelController,
    TextEditingController nameController,
    TextEditingController phoneController,
    TextEditingController streetController,
    TextEditingController cityController,
  ) {
    if (!(formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _addresses.add(
        AddressItem(
          id: 'addr-${DateTime.now().millisecondsSinceEpoch}',
          label: labelController.text.trim(),
          recipientName: nameController.text.trim(),
          phone: phoneController.text.trim(),
          street: streetController.text.trim(),
          city: cityController.text.trim(),
          isDefault: _addresses.isEmpty,
        ),
      );
    });
    Navigator.pop(sheetContext);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.gearix;
    final reduceMotion =
        MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    return Scaffold(
      backgroundColor: colors.background,
      body: Column(
        children: [
          const GradientHeader(title: 'Shipping Addresses', height: 74),
          Expanded(
            child: AnimatedSwitcher(
              duration: reduceMotion
                  ? Duration.zero
                  : const Duration(milliseconds: 260),
              child: _addresses.isEmpty
                  ? EmptyState(
                      key: const ValueKey('empty-addresses'),
                      icon: Icons.location_off_outlined,
                      title: 'No saved addresses',
                      message: 'Add a delivery address now for a faster checkout later.',
                      action: GradientButton(
                        label: 'Add Address',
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
                                const GearixSectionLabel(
                                  title: 'Delivery destinations',
                                  subtitle: 'Your default address is preselected at checkout.',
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
                  label: 'Add New Address',
                  icon: Icons.add_location_alt_outlined,
                  onPressed: _showAddAddressDialog,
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
                  label: 'Default',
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
          _AddressLine(icon: Icons.route_outlined, text: item.street),
          const SizedBox(height: 5),
          _AddressLine(icon: Icons.location_city_outlined, text: item.city),
          const SizedBox(height: 5),
          _AddressLine(icon: Icons.phone_outlined, text: item.phone),
          const SizedBox(height: 10),
          Divider(color: colors.border),
          Row(
            children: [
              if (!item.isDefault)
                TextButton.icon(
                  onPressed: onSetDefault,
                  icon: const Icon(
                    Icons.check_circle_outline_rounded,
                    size: 18,
                  ),
                  label: const Text('Make default'),
                )
              else
                Text(
                  'Selected at checkout',
                  style: TextStyle(color: colors.textSecondary, fontSize: 11.5),
                ),
              const Spacer(),
              IconButton(
                tooltip: 'Delete ${item.label} address',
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
  const _AddressLine({required this.icon, required this.text});

  final IconData icon;
  final String text;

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

String? _requiredValidator(String? value) =>
    (value?.trim().isEmpty ?? true) ? 'This field is required' : null;
