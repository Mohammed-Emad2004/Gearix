import 'package:material_ui/material_ui.dart';

import '../../l10n/l10n.dart';

import '../../models/address.dart';
import '../../navigation/app_routes.dart';
import '../../state/app_store.dart';
import '../../theme/app_theme.dart';
import '../../theme/design_tokens.dart';
import '../../theme/gearix_shapes.dart';
import '../../widgets/app_chrome.dart';
import '../../widgets/gearix_account_ui.dart';
import '../../widgets/catalog/catalog_formatters.dart';
import '../../widgets/catalog/product_artwork.dart';
import '../orders/orders_screen.dart';
import 'checkout_models.dart';

Duration _checkoutMotion(BuildContext context, int milliseconds) {
  return GearixMotion.adaptive(context, Duration(milliseconds: milliseconds));
}

class CheckoutScreen extends StatefulWidget {
  const CheckoutScreen({super.key, required this.store});

  final AppStore store;

  @override
  State<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends State<CheckoutScreen> {
  int _currentStep = 0; // 0: Shipping, 1: Payment, 2: Review
  int _stepDirection = 1;
  bool _isSubmitting = false;
  bool _shippingValidated = false;
  bool _paymentValidated = false;
  String? _lastLocale;

  // Step 1 Form Controllers & State
  final _shippingFormKey = GlobalKey<FormState>();
  final _firstNameController = TextEditingController(text: 'Gearix');
  final _lastNameController = TextEditingController(text: 'Customer');
  final _phoneController = TextEditingController(text: '+20 100 123 4567');
  final _emailController = TextEditingController(text: 'customer@gearix.app');
  final _streetController = TextEditingController(
    text: '12 Technology St, 4th Floor',
  );
  final _buildingController = TextEditingController(text: 'Tower B, Apt 14');
  String _selectedGovernorate = 'Cairo';
  String _selectedCity = 'New Cairo';
  bool _saveAddress = true;
  CheckoutDeliverySpeed _deliverySpeed = CheckoutDeliverySpeed.standard;
  String? _savedAddressId;
  String _savedAddressLabel = 'Home';

  // Step 2 Form Controllers & State
  final _paymentFormKey = GlobalKey<FormState>();
  CheckoutPaymentMethod _selectedPayment = CheckoutPaymentMethod.cashOnDelivery;

  // Card fields
  final _cardNumberController = TextEditingController(
    text: '4000 1234 5678 9010',
  );
  final _cardHolderController = TextEditingController(text: 'GEARIX CUSTOMER');
  final _cardExpiryController = TextEditingController(text: '10/28');
  final _cardCvvController = TextEditingController(text: '345');

  // Phone Wallet fields
  String _walletProvider = 'Vodafone Cash';
  final _walletPhoneController = TextEditingController(
    text: '+20 100 123 4567',
  );

  // InstaPay fields
  final _instapayHandleController = TextEditingController(
    text: 'gearix.customer@instapay',
  );

  // NBE Installments
  int _nbeTenureMonths = 12;

  // Divide by Days
  int _dividePlan = 3; // 3 installments

  String get _localizedWalletProvider => switch (_walletProvider) {
    'Vodafone Cash' => context.l10n.shopVodafoneCash,
    'Orange Money' => context.l10n.shopOrangeMoney,
    'Etisalat Cash' => context.l10n.shopEtisalatCash,
    'WE Pay' => context.l10n.shopWePay,
    _ => _walletProvider,
  };

  @override
  void initState() {
    super.initState();
    final address = widget.store.defaultAddress;
    if (address == null) return;
    _savedAddressId = address.id;
    _savedAddressLabel = address.label;
    final names = address.recipientName.trim().split(RegExp(r'\s+'));
    _firstNameController.text = names.first;
    _lastNameController.text = names.skip(1).join(' ');
    _phoneController.text = address.phone;
    _streetController.text = address.street;
    _buildingController.text = address.building;
    final cities = egyptianGovernoratesAndCities[address.governorate];
    if (cities != null && cities.contains(address.city)) {
      _selectedGovernorate = address.governorate;
      _selectedCity = address.city;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final locale = context.l10n.localeName;
    if (_lastLocale != null && _lastLocale != locale) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (_shippingValidated) _shippingFormKey.currentState?.validate();
        if (_paymentValidated) _paymentFormKey.currentState?.validate();
      });
    }
    _lastLocale = locale;
  }

  @override
  void dispose() {
    _firstNameController.dispose();
    _lastNameController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    _streetController.dispose();
    _buildingController.dispose();
    _cardNumberController.dispose();
    _cardHolderController.dispose();
    _cardExpiryController.dispose();
    _cardCvvController.dispose();
    _walletPhoneController.dispose();
    _instapayHandleController.dispose();
    super.dispose();
  }

  double get _shippingFee => _deliverySpeed.fee;
  double get _subtotal => widget.store.cartSubtotal;
  double get _discount => widget.store.promoDiscountAmount;
  double get _grandTotal =>
      (_subtotal + _shippingFee - _discount).clamp(0.0, double.infinity);
  String get _streetAndBuilding => [
    _streetController.text.trim(),
    _buildingController.text.trim(),
  ].where((part) => part.isNotEmpty).join(', ');

  void _onGovernorateChanged(String? newGov) {
    if (newGov == null || newGov == _selectedGovernorate) return;
    setState(() {
      _selectedGovernorate = newGov;
      final availableCities =
          egyptianGovernoratesAndCities[newGov] ?? ['Center'];
      _selectedCity = availableCities.first;
    });
  }

  void _nextStep() {
    if (_currentStep == 0) {
      setState(() => _shippingValidated = true);
      if (!validateGearixForm(_shippingFormKey)) return;
      if (_saveAddress) {
        final id =
            _savedAddressId ?? 'addr-${DateTime.now().microsecondsSinceEpoch}';
        widget.store.saveAddress(
          AddressItem(
            id: id,
            label: _savedAddressLabel,
            recipientName:
                '${_firstNameController.text.trim()} ${_lastNameController.text.trim()}',
            phone: _phoneController.text.trim(),
            street: _streetController.text.trim(),
            building: _buildingController.text.trim(),
            city: _selectedCity,
            governorate: _selectedGovernorate,
            isDefault: widget.store.defaultAddress?.id == id,
          ),
        );
        _savedAddressId = id;
      }
      FocusManager.instance.primaryFocus?.unfocus();
      setState(() {
        _stepDirection = 1;
        _currentStep = 1;
      });
    } else if (_currentStep == 1) {
      setState(() => _paymentValidated = true);
      if (!validateGearixForm(_paymentFormKey)) return;
      FocusManager.instance.primaryFocus?.unfocus();
      setState(() {
        _stepDirection = 1;
        _currentStep = 2;
      });
    }
  }

  void _prevStep() {
    FocusManager.instance.primaryFocus?.unfocus();
    if (_currentStep > 0) {
      setState(() {
        _stepDirection = -1;
        _currentStep -= 1;
      });
    } else {
      Navigator.maybePop(context);
    }
  }

  Future<void> _submitOrder() async {
    if (_isSubmitting) return;
    if (widget.store.cartItems.isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(context.l10n.shopCartEmpty)));
      Navigator.pop(context);
      return;
    }

    setState(() => _isSubmitting = true);

    // Simulate fast reliable network request
    await Future<void>.delayed(const Duration(milliseconds: 900));

    if (!mounted) return;

    final orderNum =
        '#GRX-2026-${(1000 + (DateTime.now().millisecondsSinceEpoch % 8999))}';
    final fullAddress =
        '$_streetAndBuilding, $_selectedCity, $_selectedGovernorate, Egypt';

    // Build items copy
    final purchasedItems = widget.store.cartItems
        .map((line) => (product: line.product, quantity: line.quantity))
        .toList(growable: false);

    // Add order to orders repository
    final newOrder = OrderModel(
      id: 'ord-${DateTime.now().millisecondsSinceEpoch}',
      orderNumber: orderNum,
      date: DateTime.now().toIso8601String(),
      status: OrderStatus.processing,
      items: purchasedItems,
      total: _grandTotal,
      shippingAddress: fullAddress,
      shippingCity: _selectedCity,
      shippingGovernorate: _selectedGovernorate,
      paymentMethod: _selectedPayment.title,
    );
    mockOrders.insert(0, newOrder);

    // Clear cart upon successful checkout
    widget.store.clearCart();

    setState(() => _isSubmitting = false);

    Navigator.pushNamedAndRemoveUntil(
      context,
      AppRoutes.orderSuccess,
      (route) => route.settings.name == AppRoutes.home,
      arguments: newOrder,
    );
  }

  @override
  Widget build(BuildContext context) {
    final gearix = context.gearix;
    if (widget.store.cartItems.isEmpty && !_isSubmitting) {
      return Scaffold(
        body: Column(
          children: [
            GradientHeader(title: context.l10n.shopCheckout, height: 74),
            Expanded(
              child: EmptyState(
                icon: Icons.remove_shopping_cart_outlined,
                title: context.l10n.shopEmptyCheckoutTitle,
                message: context.l10n.shopEmptyCheckoutBody,
                action: GradientButton(
                  expanded: false,
                  label: context.l10n.shopBrowseCatalog,
                  onPressed: () => Navigator.pushReplacementNamed(
                    context,
                    AppRoutes.products,
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    final direction = Directionality.of(context) == TextDirection.rtl ? -1 : 1;
    final enterOffset = Offset(
      (_stepDirection > 0 ? .045 : -.045) * direction,
      0,
    );
    return Scaffold(
      backgroundColor: gearix.background,
      body: Column(
        children: [
          GradientHeader(
            title: context.l10n.shopCheckout,
            height: 74,
            leading: IconButton(
              tooltip: context.l10n.shopBack,
              onPressed: _prevStep,
              icon: const Icon(
                Icons.arrow_back_ios_new_rounded,
                color: Colors.white,
              ),
            ),
          ),
          _CheckoutStepper(currentStep: _currentStep),
          Expanded(
            child: AnimatedSwitcher(
              duration: GearixMotion.adaptive(context, GearixMotion.reveal),
              switchInCurve: GearixMotion.entrance,
              switchOutCurve: GearixMotion.exit,
              // Retire outgoing forms immediately: rapid back/forward must not
              // duplicate GlobalKeys or retain invisible controls in tab order.
              layoutBuilder: (currentChild, previousChildren) =>
                  Stack(fit: StackFit.expand, children: [?currentChild]),
              transitionBuilder: (child, animation) => FadeTransition(
                opacity: animation,
                child: SlideTransition(
                  position: Tween<Offset>(
                    begin: enterOffset,
                    end: Offset.zero,
                  ).animate(animation),
                  child: child,
                ),
              ),
              child: switch (_currentStep) {
                0 => _buildShippingStep(),
                1 => _buildPaymentStep(),
                _ => _buildReviewStep(),
              },
            ),
          ),
        ],
      ),
    );
  }

  // --- STEP 1: SHIPPING & CONTACT ---
  Widget _buildShippingStep() {
    final gearix = context.gearix;
    final cities =
        egyptianGovernoratesAndCities[_selectedGovernorate] ?? ['Center'];

    return Form(
      key: _shippingFormKey,
      autovalidateMode: _shippingValidated
          ? AutovalidateMode.onUserInteraction
          : AutovalidateMode.disabled,
      child: _CheckoutStepScroll(
        stepKey: const ValueKey('step_0_shipping'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _StepHeaderCard(
              stepNumber: '1',
              title: context.l10n.shopContactDelivery,
              subtitle: context.l10n.shopContactDeliveryBody,
            ),
            const SizedBox(height: 16),
            Card(
              elevation: 0,
              shape: GearixCutBorder(
                radius: 12,
                cut: 14,
                side: BorderSide(color: gearix.border),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.l10n.shopPersonalInformation,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: gearix.primary,
                      ),
                    ),
                    const SizedBox(height: 12),
                    _AdaptivePair(
                      first: DirectionalInput(
                        controller: _firstNameController,
                        builder: (direction) => TextFormField(
                          controller: _firstNameController,
                          textDirection: direction,
                          textInputAction: TextInputAction.next,
                          decoration: InputDecoration(
                            labelText: context.l10n.shopFirstName,
                            prefixIcon: Icon(Icons.person_outline),
                          ),
                          validator: _validateNotEmpty,
                        ),
                      ),
                      second: DirectionalInput(
                        controller: _lastNameController,
                        builder: (direction) => TextFormField(
                          controller: _lastNameController,
                          textDirection: direction,
                          textInputAction: TextInputAction.next,
                          decoration: InputDecoration(
                            labelText: context.l10n.shopLastName,
                            prefixIcon: Icon(Icons.badge_outlined),
                          ),
                          validator: _validateNotEmpty,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _phoneController,
                      textDirection: TextDirection.ltr,
                      keyboardType: TextInputType.phone,
                      textInputAction: TextInputAction.next,
                      autofillHints: const [AutofillHints.telephoneNumber],
                      decoration: InputDecoration(
                        labelText: context.l10n.shopPhoneNumber,
                        prefixIcon: Icon(Icons.phone_outlined),
                        hintText: '+20 100 000 0000',
                      ),
                      validator: _validateEgyptianPhone,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _emailController,
                      textDirection: TextDirection.ltr,
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: TextInputAction.next,
                      autofillHints: const [AutofillHints.email],
                      decoration: InputDecoration(
                        labelText: context.l10n.shopEmailAddress,
                        prefixIcon: Icon(Icons.mail_outline),
                      ),
                      validator: _validateEmail,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            Card(
              elevation: 0,
              shape: GearixCutBorder(
                radius: 12,
                cut: 14,
                side: BorderSide(color: gearix.border),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.l10n.shopDeliveryLocation,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: gearix.primary,
                      ),
                    ),
                    const SizedBox(height: 12),
                    _AdaptivePair(
                      first: DropdownButtonFormField<String>(
                        initialValue: _selectedGovernorate,
                        isExpanded: true,
                        decoration: InputDecoration(
                          labelText: context.l10n.shopGovernorate,
                          prefixIcon: Icon(Icons.map_outlined),
                        ),
                        items: egyptianGovernoratesAndCities.keys
                            .map(
                              (gov) => DropdownMenuItem(
                                value: gov,
                                child: Text(localizedPlaceName(context, gov)),
                              ),
                            )
                            .toList(),
                        onChanged: _onGovernorateChanged,
                      ),
                      second: DropdownButtonFormField<String>(
                        key: ValueKey(_selectedGovernorate),
                        initialValue: _selectedCity,
                        isExpanded: true,
                        decoration: InputDecoration(
                          labelText: context.l10n.shopCityDistrict,
                          prefixIcon: Icon(Icons.location_city_outlined),
                        ),
                        items: cities
                            .map(
                              (c) => DropdownMenuItem(
                                value: c,
                                child: Text(
                                  localizedPlaceName(context, c),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            )
                            .toList(),
                        onChanged: (newCity) {
                          if (newCity != null) {
                            setState(() => _selectedCity = newCity);
                          }
                        },
                      ),
                    ),
                    const SizedBox(height: 12),
                    DirectionalInput(
                      controller: _streetController,
                      builder: (direction) => TextFormField(
                        controller: _streetController,
                        textDirection: direction,
                        textInputAction: TextInputAction.next,
                        autofillHints: const [AutofillHints.streetAddressLine1],
                        decoration: InputDecoration(
                          labelText: context.l10n.shopStreetAddress,
                          prefixIcon: Icon(Icons.home_outlined),
                          hintText: context.l10n.shopStreetHint,
                        ),
                        validator: _validateNotEmpty,
                      ),
                    ),
                    const SizedBox(height: 12),
                    DirectionalInput(
                      controller: _buildingController,
                      builder: (direction) => TextFormField(
                        controller: _buildingController,
                        textDirection: direction,
                        textInputAction: TextInputAction.done,
                        onFieldSubmitted: (_) => _nextStep(),
                        decoration: InputDecoration(
                          labelText: context.l10n.shopBuilding,
                          prefixIcon: Icon(Icons.apartment_outlined),
                          hintText: context.l10n.shopBuildingHint,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        context.l10n.shopSaveAddress,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      value: _saveAddress,
                      activeThumbColor: gearix.accent,
                      activeTrackColor: gearix.accent.withValues(alpha: .4),
                      onChanged: (val) => setState(() => _saveAddress = val),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            Card(
              elevation: 0,
              shape: GearixCutBorder(
                radius: 12,
                cut: 14,
                side: BorderSide(color: gearix.border),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.l10n.shopShippingMethod,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: gearix.primary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    for (final speed in CheckoutDeliverySpeed.values) ...[
                      _DeliverySpeedTile(
                        speed: speed,
                        selected: _deliverySpeed == speed,
                        onTap: () => setState(() => _deliverySpeed = speed),
                      ),
                      if (speed != CheckoutDeliverySpeed.values.last)
                        const SizedBox(height: 10),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),
            GradientButton(
              label: context.l10n.shopContinuePayment,
              icon: Icons.arrow_forward_rounded,
              onPressed: _nextStep,
            ),
          ],
        ),
      ),
    );
  }

  // --- STEP 2: PAYMENT METHODS ---
  Widget _buildPaymentStep() {
    final gearix = context.gearix;
    return Form(
      key: _paymentFormKey,
      autovalidateMode: _paymentValidated
          ? AutovalidateMode.onUserInteraction
          : AutovalidateMode.disabled,
      child: _CheckoutStepScroll(
        stepKey: const ValueKey('step_1_payment'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _StepHeaderCard(
              stepNumber: '2',
              title: context.l10n.shopPaymentMethod,
              subtitle: context.l10n.shopPaymentMethodBody,
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: ShapeDecoration(
                color: gearix.accent.withValues(alpha: .12),
                shape: GearixCutBorder(
                  radius: 12,
                  cut: 14,
                  side: BorderSide(color: gearix.accent.withValues(alpha: .3)),
                ),
              ),
              child: Row(
                children: [
                  Icon(Icons.shield_outlined, color: gearix.accent, size: 22),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      context.l10n.shopDemoMode,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: gearix.primary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            for (final method in CheckoutPaymentMethod.values) ...[
              _PaymentMethodTile(
                method: method,
                isSelected: _selectedPayment == method,
                onTap: () => setState(() => _selectedPayment = method),
              ),
              const SizedBox(height: 10),
            ],
            const SizedBox(height: 8),
            AnimatedSwitcher(
              duration: GearixMotion.adaptive(context, GearixMotion.standard),
              switchInCurve: GearixMotion.entrance,
              // The selected method alone participates in form validation and
              // keyboard traversal, including while its new fields enter.
              layoutBuilder: (currentChild, previousChildren) =>
                  currentChild ?? const SizedBox.shrink(),
              transitionBuilder: (child, animation) => SizeTransition(
                sizeFactor: animation,
                alignment: Alignment.topCenter,
                child: FadeTransition(opacity: animation, child: child),
              ),
              child: KeyedSubtree(
                key: ValueKey(_selectedPayment),
                child: _buildConditionalPaymentFields(),
              ),
            ),
            const SizedBox(height: 24),
            _AdaptiveActions(
              secondary: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(50),
                ),
                onPressed: _prevStep,
                icon: const Icon(Icons.arrow_back_rounded, size: 18),
                label: Text(context.l10n.shopBack),
              ),
              primary: GradientButton(
                label: context.l10n.shopReviewOrder,
                icon: Icons.check_circle_outline_rounded,
                onPressed: _nextStep,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildConditionalPaymentFields() {
    final gearix = context.gearix;
    switch (_selectedPayment) {
      case CheckoutPaymentMethod.creditDebitCard:
        return Card(
          elevation: 0,
          shape: GearixCutBorder(
            radius: 12,
            cut: 14,
            side: BorderSide(
              color: gearix.accent.withValues(alpha: .3),
              width: 1.5,
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.credit_card_rounded, color: gearix.accent),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        context.l10n.shopCardDetails,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                          color: gearix.primary,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _cardNumberController,
                  textDirection: TextDirection.ltr,
                  keyboardType: TextInputType.number,
                  textInputAction: TextInputAction.next,
                  autofillHints: const [AutofillHints.creditCardNumber],
                  decoration: InputDecoration(
                    labelText: context.l10n.shopCardNumber,
                    hintText: '4000 1234 5678 9010',
                    prefixIcon: Icon(Icons.payment_rounded),
                  ),
                  validator: _validateNotEmpty,
                ),
                const SizedBox(height: 12),
                DirectionalInput(
                  controller: _cardHolderController,
                  builder: (direction) => TextFormField(
                    controller: _cardHolderController,
                    textDirection: direction,
                    textInputAction: TextInputAction.next,
                    autofillHints: const [AutofillHints.creditCardName],
                    decoration: InputDecoration(
                      labelText: context.l10n.shopCardholderName,
                      prefixIcon: Icon(Icons.person_outline),
                    ),
                    validator: _validateNotEmpty,
                  ),
                ),
                const SizedBox(height: 12),
                _AdaptivePair(
                  first: TextFormField(
                    controller: _cardExpiryController,
                    textDirection: TextDirection.ltr,
                    keyboardType: TextInputType.datetime,
                    textInputAction: TextInputAction.next,
                    autofillHints: const [
                      AutofillHints.creditCardExpirationDate,
                    ],
                    decoration: InputDecoration(
                      labelText: context.l10n.shopCardExpiry,
                      hintText: '12/28',
                      prefixIcon: Icon(Icons.date_range_outlined),
                    ),
                    validator: _validateNotEmpty,
                  ),
                  second: TextFormField(
                    controller: _cardCvvController,
                    textDirection: TextDirection.ltr,
                    obscureText: true,
                    keyboardType: TextInputType.number,
                    textInputAction: TextInputAction.done,
                    onFieldSubmitted: (_) => _nextStep(),
                    decoration: InputDecoration(
                      labelText: context.l10n.shopCardCvv,
                      hintText: '123',
                      prefixIcon: Icon(Icons.lock_outline),
                    ),
                    validator: _validateNotEmpty,
                  ),
                ),
              ],
            ),
          ),
        );

      case CheckoutPaymentMethod.phoneWallet:
        return Card(
          elevation: 0,
          shape: GearixCutBorder(
            radius: 12,
            cut: 14,
            side: BorderSide(
              color: gearix.accent.withValues(alpha: .3),
              width: 1.5,
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.l10n.shopSelectWallet,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                    color: gearix.primary,
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: _walletProvider,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: context.l10n.shopWalletProvider,
                    prefixIcon: Icon(Icons.account_balance_wallet_outlined),
                  ),
                  items: [
                    DropdownMenuItem(
                      value: 'Vodafone Cash',
                      child: Text(context.l10n.shopVodafoneCash),
                    ),
                    DropdownMenuItem(
                      value: 'Orange Money',
                      child: Text(context.l10n.shopOrangeMoney),
                    ),
                    DropdownMenuItem(
                      value: 'Etisalat Cash',
                      child: Text(context.l10n.shopEtisalatCash),
                    ),
                    DropdownMenuItem(
                      value: 'WE Pay',
                      child: Text(context.l10n.shopWePay),
                    ),
                  ],
                  onChanged: (val) {
                    if (val != null) setState(() => _walletProvider = val);
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _walletPhoneController,
                  textDirection: TextDirection.ltr,
                  keyboardType: TextInputType.phone,
                  textInputAction: TextInputAction.done,
                  onFieldSubmitted: (_) => _nextStep(),
                  decoration: InputDecoration(
                    labelText: context.l10n.shopWalletMobile(
                      _localizedWalletProvider,
                    ),
                    prefixIcon: const Icon(Icons.phone_iphone_rounded),
                    hintText: '+20 100 000 0000',
                  ),
                  validator: _validateEgyptianPhone,
                ),
                const SizedBox(height: 10),
                Text(
                  context.l10n.shopWalletOtp,
                  style: TextStyle(fontSize: 12, color: gearix.textSecondary),
                ),
              ],
            ),
          ),
        );

      case CheckoutPaymentMethod.instaPay:
        return Card(
          elevation: 0,
          shape: GearixCutBorder(
            radius: 12,
            cut: 14,
            side: BorderSide(
              color: gearix.accent.withValues(alpha: .3),
              width: 1.5,
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.bolt_rounded, color: gearix.accent),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        context.l10n.shopInstapayTransfer,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                          color: gearix.primary,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _instapayHandleController,
                  textDirection: TextDirection.ltr,
                  textInputAction: TextInputAction.done,
                  onFieldSubmitted: (_) => _nextStep(),
                  decoration: InputDecoration(
                    labelText: context.l10n.shopInstapayHandle,
                    hintText: context.l10n.shopInstapayHint,
                    prefixIcon: Icon(Icons.alternate_email_rounded),
                  ),
                  validator: _validateNotEmpty,
                ),
                const SizedBox(height: 8),
                Text(
                  context.l10n.shopInstapayBody,
                  style: TextStyle(fontSize: 12, color: gearix.textSecondary),
                ),
              ],
            ),
          ),
        );

      case CheckoutPaymentMethod.nbeInstallments:
        final monthlyPayment = (_grandTotal / _nbeTenureMonths).round();
        return Card(
          elevation: 0,
          shape: GearixCutBorder(
            radius: 12,
            cut: 14,
            side: BorderSide(
              color: gearix.accent.withValues(alpha: .3),
              width: 1.5,
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.account_balance_rounded, color: gearix.accent),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        context.l10n.shopNbeInstallments,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                          color: gearix.primary,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Text(
                  context.l10n.shopInstallmentDuration,
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [6, 12, 18, 24].map((months) {
                    final isSel = _nbeTenureMonths == months;
                    return Expanded(
                      child: GestureDetector(
                        onTap: () => setState(() => _nbeTenureMonths = months),
                        child: Container(
                          margin: const EdgeInsets.symmetric(horizontal: 4),
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          decoration: ShapeDecoration(
                            color: isSel ? gearix.accent : gearix.subtleFill,
                            shape: GearixCutBorder(
                              radius: 12,
                              cut: 14,
                              side: BorderSide(color: gearix.border, width: 1),
                            ),
                          ),
                          child: Column(
                            children: [
                              Text(
                                context.l10n.shopMonths(months),
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: isSel ? Colors.white : gearix.primary,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                months == 6
                                    ? context.l10n.shopZeroInterest
                                    : context.l10n.shopLowInterest,
                                style: TextStyle(
                                  fontSize: 10,
                                  color: isSel
                                      ? Colors.white70
                                      : gearix.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: ShapeDecoration(
                    color: gearix.subtleFill,
                    shape: GearixCutBorder(
                      radius: 12,
                      cut: 14,
                      side: BorderSide(color: gearix.border, width: 1),
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          context.l10n.shopEstimatedMonthly,
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          context.l10n.shopMonthlyAmount(
                            formatEgp(
                              monthlyPayment.toDouble(),
                              context: context,
                            ),
                          ),
                          textAlign: TextAlign.end,
                          style: TextStyle(
                            color: gearix.accent,
                            fontWeight: FontWeight.w800,
                            fontSize: 15,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );

      case CheckoutPaymentMethod.divideByDays:
        final splitAmount = (_grandTotal / _dividePlan).round();
        return Card(
          elevation: 0,
          shape: GearixCutBorder(
            radius: 12,
            cut: 14,
            side: BorderSide(
              color: gearix.accent.withValues(alpha: .3),
              width: 1.5,
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.calendar_month_rounded, color: gearix.accent),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        context.l10n.shopFlexiblePayments,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                          color: gearix.primary,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                _AdaptivePair(
                  breakpoint: 620,
                  first: SizedBox(
                    width: double.infinity,
                    child: ChoiceChip(
                      label: Text(context.l10n.shopThreePayments),
                      selected: _dividePlan == 3,
                      selectedColor: gearix.accent,
                      labelStyle: TextStyle(
                        color: _dividePlan == 3 ? Colors.white : gearix.primary,
                        fontWeight: FontWeight.w600,
                      ),
                      onSelected: (_) => setState(() => _dividePlan = 3),
                    ),
                  ),
                  second: SizedBox(
                    width: double.infinity,
                    child: ChoiceChip(
                      label: Text(context.l10n.shopFourPayments),
                      selected: _dividePlan == 4,
                      selectedColor: gearix.accent,
                      labelStyle: TextStyle(
                        color: _dividePlan == 4 ? Colors.white : gearix.primary,
                        fontWeight: FontWeight.w600,
                      ),
                      onSelected: (_) => setState(() => _dividePlan = 4),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  context.l10n.shopSplitPayment(
                    formatEgp(splitAmount.toDouble(), context: context),
                    _dividePlan,
                  ),
                  style: TextStyle(fontSize: 12, color: gearix.textSecondary),
                ),
              ],
            ),
          ),
        );

      case CheckoutPaymentMethod.cashOnDelivery:
        return Card(
          elevation: 0,
          shape: GearixCutBorder(
            radius: 12,
            cut: 14,
            side: BorderSide(
              color: gearix.accent.withValues(alpha: .3),
              width: 1.5,
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Icon(Icons.handshake_outlined, color: gearix.accent),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    context.l10n.shopCashReminder,
                    style: TextStyle(fontSize: 13, color: gearix.primary),
                  ),
                ),
              ],
            ),
          ),
        );
    }
  }

  // --- STEP 3: ORDER REVIEW ---
  Widget _buildReviewStep() {
    final gearix = context.gearix;
    return _CheckoutStepScroll(
      stepKey: const ValueKey('step_2_review'),
      bottomPadding: 34,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _StepHeaderCard(
            stepNumber: '3',
            title: context.l10n.shopOrderReview,
            subtitle: context.l10n.shopOrderReviewBody,
          ),
          const SizedBox(height: 16),

          // Shipping Address Summary Card
          Card(
            elevation: 0,
            shape: GearixCutBorder(
              radius: 12,
              cut: 14,
              side: BorderSide(color: gearix.border),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Row(
                          children: [
                            Icon(
                              Icons.location_on_outlined,
                              color: gearix.accent,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                context.l10n.shopShippingAddress,
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  color: gearix.primary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      TextButton(
                        onPressed: () => setState(() {
                          _stepDirection = -1;
                          _currentStep = 0;
                        }),
                        child: Text(context.l10n.shopEdit),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${_firstNameController.text.trim()} ${_lastNameController.text.trim()}',
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _streetAndBuilding,
                    style: TextStyle(color: gearix.textSecondary, fontSize: 13),
                  ),
                  Text(
                    context.l10n.shopLocationEgypt(
                      localizedPlaceName(context, _selectedCity),
                      localizedPlaceName(context, _selectedGovernorate),
                    ),
                    style: TextStyle(color: gearix.textSecondary, fontSize: 13),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    context.l10n.shopPhoneDelivery(
                      _phoneController.text.trim(),
                      _deliverySpeed.localizedTitle(context),
                    ),
                    style: TextStyle(
                      color: gearix.accent,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),

          // Payment Method Summary Card
          Card(
            elevation: 0,
            shape: GearixCutBorder(
              radius: 12,
              cut: 14,
              side: BorderSide(color: gearix.border),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Row(
                          children: [
                            Icon(Icons.payment_rounded, color: gearix.accent),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                context.l10n.shopPaymentMethod,
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  color: gearix.primary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      TextButton(
                        onPressed: () => setState(() {
                          _stepDirection = -1;
                          _currentStep = 1;
                        }),
                        child: Text(context.l10n.shopEdit),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _selectedPayment.localizedTitle(context),
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(switch (_selectedPayment) {
                    CheckoutPaymentMethod.creditDebitCard =>
                      context.l10n.shopCardEndingDemo(
                        _cardNumberController.text.length >= 4
                            ? _cardNumberController.text.substring(
                                _cardNumberController.text.length - 4,
                              )
                            : '4242',
                      ),
                    CheckoutPaymentMethod.phoneWallet =>
                      '$_localizedWalletProvider: ${_walletPhoneController.text}',
                    CheckoutPaymentMethod.instaPay =>
                      'IPA: ${_instapayHandleController.text}',
                    CheckoutPaymentMethod.nbeInstallments =>
                      context.l10n.shopInstallmentMonths(_nbeTenureMonths),
                    CheckoutPaymentMethod.divideByDays =>
                      context.l10n.shopInstallmentPayments(_dividePlan),
                    CheckoutPaymentMethod.cashOnDelivery =>
                      context.l10n.shopPayUponDelivery,
                  }, style: TextStyle(color: gearix.textSecondary, fontSize: 13)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),

          // Cart items review list
          Card(
            elevation: 0,
            shape: GearixCutBorder(
              radius: 12,
              cut: 14,
              side: BorderSide(color: gearix.border),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    context.l10n.shopOrderItems(widget.store.cartItemCount),
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: gearix.primary,
                    ),
                  ),
                  const SizedBox(height: 12),
                  for (final line in widget.store.cartItems) ...[
                    Row(
                      children: [
                        SizedBox(
                          width: 50,
                          height: 40,
                          child: ProductArtwork(product: line.product),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                line.product.name,
                                textDirection: TextDirection.ltr,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13,
                                ),
                              ),
                              Text(
                                context.l10n.shopQuantityPrice(
                                  line.quantity,
                                  formatEgp(
                                    line.product.price,
                                    context: context,
                                  ),
                                ),
                                style: TextStyle(
                                  color: gearix.textSecondary,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Flexible(
                          child: Text(
                            formatEgp(line.subtotal, context: context),
                            textAlign: TextAlign.end,
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                              color: gearix.primary,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const Divider(height: 16),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),

          // Cost breakdown
          Card(
            elevation: 0,
            shape: GearixCutBorder(
              radius: 12,
              cut: 14,
              side: BorderSide(color: gearix.border),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  _ReviewPriceRow(
                    label: context.l10n.shopItemsSubtotal,
                    value: _subtotal,
                  ),
                  const SizedBox(height: 6),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          context.l10n.shopDeliveryType(
                            _deliverySpeed.localizedTitle(context),
                          ),
                          style: TextStyle(
                            fontSize: 14,
                            color: gearix.textSecondary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Flexible(
                        child: Text(
                          _shippingFee == 0
                              ? context.l10n.shopFree
                              : formatEgp(_shippingFee, context: context),
                          textAlign: TextAlign.end,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: _shippingFee == 0
                                ? gearix.success
                                : gearix.primary,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (_discount > 0) ...[
                    const SizedBox(height: 6),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            context.l10n.shopDiscountCode(
                              widget.store.appliedPromoCode ?? '',
                            ),
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 14,
                              color: gearix.success,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Flexible(
                          child: Text(
                            '-${formatEgp(_discount, context: context)}',
                            textAlign: TextAlign.end,
                            style: TextStyle(
                              fontSize: 14,
                              color: gearix.success,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 10),
                    child: Divider(),
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          context.l10n.shopTotalEgp,
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: gearix.primary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Flexible(
                        child: Text(
                          formatEgp(_grandTotal, context: context),
                          textAlign: TextAlign.end,
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w900,
                            color: gearix.accent,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),

          // Submit Button with loader & debounce protection
          AnimatedSize(
            duration: _checkoutMotion(context, 180),
            child: _isSubmitting
                ? Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(99),
                      child: context.reduceMotion
                          ? SizedBox(
                              height: 4,
                              child: ColoredBox(
                                color: gearix.accent.withValues(alpha: .35),
                              ),
                            )
                          : LinearProgressIndicator(
                              minHeight: 4,
                              semanticsLabel: context.l10n.shopPlacingOrder,
                              color: gearix.accent,
                              backgroundColor: gearix.accent.withValues(
                                alpha: .12,
                              ),
                            ),
                    ),
                  )
                : const SizedBox.shrink(),
          ),
          GradientButton(
            label: _isSubmitting
                ? context.l10n.shopPlacingOrder
                : context.l10n.shopPlaceOrder,
            icon: _isSubmitting
                ? Icons.hourglass_top_rounded
                : Icons.lock_outline_rounded,
            onPressed: _isSubmitting ? null : _submitOrder,
          ),
        ],
      ),
    );
  }

  // --- VALIDATORS ---
  String? _validateNotEmpty(String? val) {
    if (val == null || val.trim().isEmpty) return context.l10n.shopRequired;
    return null;
  }

  String? _validateEgyptianPhone(String? val) {
    if (val == null || val.trim().isEmpty) {
      return context.l10n.shopPhoneRequired;
    }
    final clean = val.replaceAll(RegExp(r'[\s\-\(\)]'), '');
    if (!RegExp(r'^(\+20|0020|0)?1[0125][0-9]{8}$').hasMatch(clean)) {
      return context.l10n.shopPhoneInvalid;
    }
    return null;
  }

  String? _validateEmail(String? val) {
    if (val == null || val.trim().isEmpty) {
      return context.l10n.shopEmailRequired;
    }
    if (!val.contains('@') || !val.contains('.')) {
      return context.l10n.shopEmailInvalid;
    }
    return null;
  }
}

class _CheckoutStepScroll extends StatelessWidget {
  const _CheckoutStepScroll({
    required this.stepKey,
    required this.child,
    this.bottomPadding = 32,
  });

  final Key stepKey;
  final Widget child;
  final double bottomPadding;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final horizontalPadding = constraints.maxWidth < 380 ? 14.0 : 20.0;
        return Scrollbar(
          child: ListView(
            key: stepKey,
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: EdgeInsets.fromLTRB(
              horizontalPadding,
              18,
              horizontalPadding,
              bottomPadding,
            ),
            children: [
              Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 920),
                  child: child,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _AdaptivePair extends StatelessWidget {
  const _AdaptivePair({
    required this.first,
    required this.second,
    this.breakpoint = 560,
  });

  final Widget first;
  final Widget second;
  final double breakpoint;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < breakpoint) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [first, const SizedBox(height: 12), second],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: first),
            const SizedBox(width: 12),
            Expanded(child: second),
          ],
        );
      },
    );
  }
}

class _AdaptiveActions extends StatelessWidget {
  const _AdaptiveActions({required this.secondary, required this.primary});

  final Widget secondary;
  final Widget primary;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 420) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [secondary, const SizedBox(height: 10), primary],
          );
        }
        return Row(
          children: [
            Expanded(child: secondary),
            const SizedBox(width: 12),
            Expanded(flex: 2, child: primary),
          ],
        );
      },
    );
  }
}

class _DeliverySpeedTile extends StatelessWidget {
  const _DeliverySpeedTile({
    required this.speed,
    required this.selected,
    required this.onTap,
  });

  final CheckoutDeliverySpeed speed;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final gearix = context.gearix;
    return Semantics(
      button: true,
      selected: selected,
      label:
          '${speed.localizedTitle(context)}, ${speed.localizedSubtitle(context)}',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          customBorder: const GearixCutBorder(radius: 10, cut: 12),
          child: AnimatedContainer(
            duration: _checkoutMotion(context, 180),
            padding: const EdgeInsets.all(12),
            decoration: ShapeDecoration(
              color: selected
                  ? gearix.accent.withValues(alpha: .08)
                  : gearix.subtleFill.withValues(alpha: .55),
              shape: GearixCutBorder(
                radius: 10,
                cut: 12,
                side: BorderSide(
                  color: selected ? gearix.accent : gearix.border,
                  width: selected ? 1.5 : 1,
                ),
              ),
            ),
            child: Row(
              children: [
                AnimatedContainer(
                  duration: _checkoutMotion(context, 180),
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: selected
                        ? gearix.accent.withValues(alpha: .16)
                        : gearix.surface,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    speed == CheckoutDeliverySpeed.express
                        ? Icons.bolt_rounded
                        : Icons.local_shipping_outlined,
                    color: selected ? gearix.accent : gearix.textSecondary,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        speed.localizedTitle(context),
                        style: TextStyle(
                          color: gearix.textPrimary,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        speed.localizedSubtitle(context),
                        style: TextStyle(
                          color: gearix.textSecondary,
                          fontSize: 11.5,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      speed.fee == 0
                          ? context.l10n.shopFree
                          : formatEgp(speed.fee, context: context),
                      style: TextStyle(
                        color: speed.fee == 0
                            ? gearix.success
                            : gearix.textPrimary,
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    AnimatedContainer(
                      duration: _checkoutMotion(context, 180),
                      width: 18,
                      height: 18,
                      decoration: BoxDecoration(
                        color: selected ? gearix.accent : Colors.transparent,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: selected ? gearix.accent : gearix.border,
                          width: 1.5,
                        ),
                      ),
                      child: selected
                          ? const Icon(
                              Icons.check_rounded,
                              size: 12,
                              color: Colors.white,
                            )
                          : null,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CheckoutStepper extends StatelessWidget {
  const _CheckoutStepper({required this.currentStep});

  final int currentStep;

  @override
  Widget build(BuildContext context) {
    final gearix = context.gearix;
    final steps = [
      context.l10n.shopShippingStep,
      context.l10n.shopPaymentStep,
      context.l10n.shopReviewStep,
    ];
    return Container(
      color: gearix.surface,
      padding: const EdgeInsets.fromLTRB(16, 11, 16, 10),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: LayoutBuilder(
            builder: (context, constraints) => Stack(
              children: [
                Positioned(
                  top: 15,
                  left: constraints.maxWidth / 6,
                  right: constraints.maxWidth / 6,
                  child: Row(
                    children: [
                      for (int i = 0; i < steps.length - 1; i++)
                        Expanded(
                          child: AnimatedContainer(
                            duration: _checkoutMotion(context, 280),
                            curve: Curves.easeOutCubic,
                            height: 2,
                            color: i < currentStep
                                ? gearix.accent
                                : gearix.border,
                          ),
                        ),
                    ],
                  ),
                ),
                Row(
                  children: [
                    for (int i = 0; i < steps.length; i++)
                      Expanded(
                        child: _StepDot(
                          number: i + 1,
                          title: steps[i],
                          isActive: i == currentStep,
                          isCompleted: i < currentStep,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _StepDot extends StatelessWidget {
  const _StepDot({
    required this.number,
    required this.title,
    required this.isActive,
    required this.isCompleted,
  });

  final int number;
  final String title;
  final bool isActive;
  final bool isCompleted;

  @override
  Widget build(BuildContext context) {
    final gearix = context.gearix;
    final bgColor = isCompleted
        ? gearix.success
        : isActive
        ? gearix.accent
        : gearix.border;
    final textColor = (isActive || isCompleted)
        ? gearix.primary
        : gearix.textSecondary;

    return Semantics(
      label: context.l10n.shopStepTitle(number, title),
      selected: isActive,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedScale(
            duration: _checkoutMotion(context, 220),
            scale: isActive ? 1.08 : 1,
            curve: Curves.easeOutBack,
            child: AnimatedContainer(
              duration: _checkoutMotion(context, 240),
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: bgColor,
                shape: BoxShape.circle,
                border: Border.all(
                  color: isActive
                      ? gearix.accent.withValues(alpha: .35)
                      : bgColor,
                  width: 3,
                ),
                boxShadow: isActive
                    ? [
                        BoxShadow(
                          color: gearix.glow.withValues(alpha: .24),
                          blurRadius: 12,
                        ),
                      ]
                    : null,
              ),
              child: Center(
                child: AnimatedSwitcher(
                  duration: _checkoutMotion(context, 180),
                  transitionBuilder: (child, animation) =>
                      FadeTransition(opacity: animation, child: child),
                  child: isCompleted
                      ? const Icon(
                          Icons.check_rounded,
                          key: ValueKey('complete'),
                          size: 15,
                          color: Colors.white,
                        )
                      : Text(
                          '$number',
                          key: ValueKey('step-number'),
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: isActive
                                ? Colors.white
                                : gearix.textSecondary,
                          ),
                        ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 5),
          AnimatedDefaultTextStyle(
            duration: _checkoutMotion(context, 200),
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: isActive || isCompleted
                  ? FontWeight.w700
                  : FontWeight.w500,
              color: textColor,
            ),
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
            ),
          ),
        ],
      ),
    );
  }
}

class _StepHeaderCard extends StatelessWidget {
  const _StepHeaderCard({
    required this.stepNumber,
    required this.title,
    required this.subtitle,
  });

  final String stepNumber;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final gearix = context.gearix;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: ShapeDecoration(
                color: gearix.accent.withValues(alpha: .15),
                shape: const GearixCutBorder(radius: 10, cut: 10),
              ),
              child: Text(
                context.l10n.shopStepOfThree(stepNumber),
                style: TextStyle(
                  color: gearix.accent,
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: .8,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          title,
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w800,
            color: gearix.primary,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          subtitle,
          style: TextStyle(color: gearix.textSecondary, fontSize: 13),
        ),
      ],
    );
  }
}

class _PaymentMethodTile extends StatelessWidget {
  const _PaymentMethodTile({
    required this.method,
    required this.isSelected,
    required this.onTap,
  });

  final CheckoutPaymentMethod method;
  final bool isSelected;
  final VoidCallback onTap;

  IconData get icon => switch (method) {
    CheckoutPaymentMethod.cashOnDelivery => Icons.payments_outlined,
    CheckoutPaymentMethod.creditDebitCard => Icons.credit_card_rounded,
    CheckoutPaymentMethod.phoneWallet => Icons.phone_android_rounded,
    CheckoutPaymentMethod.instaPay => Icons.bolt_rounded,
    CheckoutPaymentMethod.nbeInstallments => Icons.account_balance_rounded,
    CheckoutPaymentMethod.divideByDays => Icons.calendar_month_rounded,
  };

  @override
  Widget build(BuildContext context) {
    final gearix = context.gearix;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        customBorder: const GearixCutBorder(radius: 12, cut: 14),
        child: AnimatedContainer(
          duration: _checkoutMotion(context, 180),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: ShapeDecoration(
            color: isSelected
                ? gearix.accent.withValues(alpha: .06)
                : gearix.card,
            shape: GearixCutBorder(
              radius: 12,
              cut: 14,
              side: BorderSide(
                color: isSelected ? gearix.accent : gearix.border,
                width: isSelected ? 2 : 1,
              ),
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: isSelected
                      ? gearix.accent.withValues(alpha: .15)
                      : gearix.subtleFill,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  icon,
                  color: isSelected ? gearix.accent : gearix.primary,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      method.localizedTitle(context),
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: isSelected ? gearix.primary : gearix.textPrimary,
                      ),
                    ),
                    Text(
                      method.localizedSubtitle(context),
                      style: TextStyle(
                        fontSize: 11,
                        color: gearix.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              AnimatedContainer(
                duration: _checkoutMotion(context, 180),
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  color: isSelected ? gearix.accent : Colors.transparent,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: isSelected ? gearix.accent : gearix.border,
                    width: 1.5,
                  ),
                ),
                child: isSelected
                    ? const Icon(
                        Icons.check_rounded,
                        color: Colors.white,
                        size: 14,
                      )
                    : null,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ReviewPriceRow extends StatelessWidget {
  const _ReviewPriceRow({required this.label, required this.value});

  final String label;
  final double value;

  @override
  Widget build(BuildContext context) {
    final gearix = context.gearix;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(fontSize: 14, color: gearix.textSecondary),
          ),
        ),
        const SizedBox(width: 12),
        Flexible(
          child: Text(
            formatEgp(value, context: context),
            textAlign: TextAlign.end,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: gearix.primary,
            ),
          ),
        ),
      ],
    );
  }
}
