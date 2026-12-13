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
import '../../core/network/api_exception.dart';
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

  Map<String, Object?>? _request;
  Map<String, dynamic>? _quote;
  String? _quoteOwner;
  String? _error;

  @override
  void initState() {
    super.initState();
    _emailController.text =
        widget.store.authenticatedEmail ?? _emailController.text;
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
    super.dispose();
  }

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
    }
  }

  void _prevStep() {
    FocusManager.instance.primaryFocus?.unfocus();
    if (_isSubmitting) return;
    _error = null;
    if (_currentStep > 0) {
      setState(() {
        _stepDirection = -1;
        _currentStep -= 1;
      });
    } else {
      Navigator.maybePop(context);
    }
  }

  Future<void> _checkout({required bool submit}) async {
    if (_isSubmitting) return;
    final store = widget.store;
    final owner = store.authenticatedEmail;
    final repo = store.checkout;
    if (!store.isAuthenticated || owner == null) {
      await Navigator.pushNamed(context, AppRoutes.signIn);
      return;
    }
    setState(() {
      _isSubmitting = true;
      _error = null;
    });
    try {
      if (repo == null) throw StateError('Checkout unavailable');
      bool sameOwner() =>
          mounted && store.isAuthenticated && store.authenticatedEmail == owner;
      if (submit) {
        if (_quoteOwner != owner) throw StateError('Account changed');
        final url = await repo.submit(owner, sameOwner, _request!, _quote!);
        if (sameOwner()) repo.open(url);
      } else {
        final previous = await repo.pending(owner);
        if (!sameOwner()) return;
        final request =
            previous?['request'] as Map<String, dynamic>? ??
            <String, Object?>{
              'items': [
                for (final line in store.cartItems)
                  {
                    'productId': int.parse(line.product.id),
                    'quantity': line.quantity,
                  },
              ],
              'shippingOptionId': _deliverySpeed.name,
              if (store.appliedPromoCode != null)
                'promotionCode': store.appliedPromoCode!.split(' ').first,
              'customerName':
                  '${_firstNameController.text.trim()} ${_lastNameController.text.trim()}',
              'customerEmail': _emailController.text.trim(),
              'customerPhone': _phoneController.text.trim(),
              'shippingStreet': _streetController.text.trim(),
              'shippingBuilding': _buildingController.text.trim(),
              'shippingCity': _selectedCity,
              'shippingGovernorate': _selectedGovernorate,
            };
        final quote =
            previous?['quote'] as Map<String, dynamic>? ??
            await repo.quote(request);
        if (!sameOwner()) return;
        setState(() {
          _quoteOwner = owner;
          _request = request;
          _quote = quote;
          _currentStep = 2;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(
          () => _error = e is ApiException
              ? e.message
              : context.l10n.checkoutUnavailable,
        );
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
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

  Widget _buildPaymentStep() => _hostedStep(false);
  Widget _buildReviewStep() => _hostedStep(true);

  Widget _hostedStep(bool review) {
    final l = context.l10n;
    return _CheckoutStepScroll(
      stepKey: ValueKey(review),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _StepHeaderCard(
            stepNumber: review ? '3' : '2',
            title: review ? l.shopOrderReview : l.shopPaymentMethod,
            subtitle: l.checkoutHosted,
          ),
          if (review) ...[
            Text(
              "${_request!['customerName']} ? ${_request!['shippingStreet']}, ${_request!['shippingCity']}",
            ),

            for (final line in (_quote!['items'] as List).whereType<Map>())
              ListTile(
                title: Text(line['productName'] as String),
                trailing: Text(
                  "${line['quantity']} × ${line['unitPrice']} ${_quote!['currency']}",
                ),
              ),
            ListTile(
              title: Text(l.shopTotalAmount),
              trailing: Text("${_quote!['total']} ${_quote!['currency']}"),
            ),
          ],
          if (_error != null)
            Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          const SizedBox(height: 20),
          if (_isSubmitting)
            const Center(child: CircularProgressIndicator())
          else
            FilledButton(
              onPressed: () => _checkout(submit: review),
              child: Text(
                !widget.store.isAuthenticated
                    ? l.authSignIn
                    : review
                    ? l.checkoutPay
                    : l.shopReviewOrder,
              ),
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
  const _CheckoutStepScroll({required this.stepKey, required this.child});

  final Key stepKey;
  final Widget child;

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
              32,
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
  const _AdaptivePair({required this.first, required this.second});

  final Widget first;
  final Widget second;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 560) {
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
