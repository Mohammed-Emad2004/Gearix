// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get ordersError => 'Could not load your orders.';

  @override
  String get ordersRefresh => 'Refresh orders';

  @override
  String get ordersFilterEmpty => 'No matching orders';

  @override
  String get ordersPending => 'Pending payment';

  @override
  String get ordersExpired => 'Expired';

  @override
  String get ordersShipped => 'Shipped';

  @override
  String get ordersPayment => 'Payment status';

  @override
  String get ordersUnpaid => 'Unpaid';

  @override
  String get ordersPaid => 'Paid';

  @override
  String get ordersPartial => 'Partially paid';

  @override
  String get ordersRefunded => 'Refunded';

  @override
  String get ordersPartialRefund => 'Partially refunded';

  @override
  String get ordersReview => 'Requires review';

  @override
  String get ordersSignIn => 'Sign in to view your orders.';

  @override
  String get stripeReturned => 'Back from checkout';

  @override
  String get stripeInterrupted => 'Checkout interrupted';

  @override
  String get stripeMissing => 'The checkout reference is missing or invalid.';

  @override
  String get stripeSuccessBody =>
      'Gearix confirms payment through its backend after verifying Stripe’s payment notification. Returning here does not confirm payment.';

  @override
  String get stripeCancelBody =>
      'You left Stripe Checkout. This page cannot confirm that your order was cancelled or that reserved stock was released.';

  @override
  String get stripeReturnStore => 'Return to store';

  @override
  String get coreLoading => 'Loading';

  @override
  String get homeAssistant => 'Gearix assistant';

  @override
  String get homePreviousItems => 'Previous items';

  @override
  String get homeNextItems => 'Next items';

  @override
  String get acctSettings => 'Settings';

  @override
  String get acctAppearance => 'Appearance';

  @override
  String get acctAppearanceHint => 'Choose how Gearix looks on this device.';

  @override
  String get acctThemeMode => 'Theme mode';

  @override
  String get acctSystem => 'System';

  @override
  String get acctDark => 'Dark';

  @override
  String get acctLight => 'Light';

  @override
  String get acctNotifications => 'Notifications';

  @override
  String get acctNotificationsHint => 'Control the alerts you receive.';

  @override
  String get acctPushNotifications => 'Push notifications';

  @override
  String get acctPushHint => 'Hardware deals and Gearix news';

  @override
  String get acctOrderAlerts => 'Order status alerts';

  @override
  String get acctOrderAlertsHint => 'Shipping and delivery updates';

  @override
  String get acctPromotionalEmails => 'Promotional emails';

  @override
  String get acctPromotionalHint => 'Special discounts and coupons';

  @override
  String get acctRegionDisplay => 'Region & display';

  @override
  String get acctLanguage => 'Language';

  @override
  String get acctCurrency => 'Currency';

  @override
  String get acctCurrencyCode => 'EGP';

  @override
  String get acctLegalApp => 'Legal & app';

  @override
  String get acctTerms => 'Terms of Service';

  @override
  String get acctTermsBody =>
      'By using Gearix, you agree to our purchase terms, official manufacturer warranty process, and returns within 14 days of delivery.';

  @override
  String get acctPrivacy => 'Privacy Policy';

  @override
  String get acctPrivacyBody =>
      'Gearix collects only the information required to securely deliver orders and improve your hardware shopping experience.';

  @override
  String get acctVersion => 'App version';

  @override
  String get acctDone => 'Done';

  @override
  String get acctSignOutQuestion => 'Sign out of Gearix?';

  @override
  String get acctSignOutHint =>
      'Your cart stays on this device, and you can sign back in at any time.';

  @override
  String get acctStaySignedIn => 'Stay signed in';

  @override
  String get acctSignOut => 'Sign out';

  @override
  String get acctSignOutButton => 'Sign Out';

  @override
  String get acctMyAccount => 'My Account';

  @override
  String get acctOrders => 'Orders';

  @override
  String get acctAddresses => 'Addresses';

  @override
  String get acctWishlist => 'Wishlist';

  @override
  String get acctYourGearix => 'Your Gearix';

  @override
  String get acctYourGearixHint => 'Orders, saved gear, and delivery details';

  @override
  String get acctMyOrders => 'My Orders';

  @override
  String get acctMyOrdersHint => 'History, tracking, and receipts';

  @override
  String get acctShippingAddresses => 'Shipping Addresses';

  @override
  String get acctShippingAddressesHint => 'Saved delivery locations';

  @override
  String get acctFavorites => 'Favorites & Wishlist';

  @override
  String get acctFavoritesHint => 'Hardware saved for later';

  @override
  String get acctSupportPreferences => 'Support & preferences';

  @override
  String get acctSettingsHint => 'Theme and notification preferences';

  @override
  String get acctAbout => 'About Gearix';

  @override
  String get acctAboutHint => 'Our promise and hardware guarantee';

  @override
  String get acctContact => 'Contact Support';

  @override
  String get acctContactHint => 'Talk to our hardware specialists';

  @override
  String get acctProfileInitials => 'Profile initials G C';

  @override
  String get acctVerifiedMember => 'Verified member';

  @override
  String get acctEditProfile => 'Edit profile';

  @override
  String get acctEditProfileTitle => 'Edit Profile';

  @override
  String get acctProtectedAccount => 'Protected Gearix account';

  @override
  String get acctProtectedAccountHint =>
      'Secure checkout and official warranty records';

  @override
  String get acctDefaultAddressUpdated => 'Default delivery address updated';

  @override
  String get acctUndo => 'Undo';

  @override
  String get acctNoAddresses => 'No saved addresses';

  @override
  String get acctNoAddressesHint =>
      'Add a delivery address now for a faster checkout later.';

  @override
  String get acctAddAddress => 'Add Address';

  @override
  String get acctDeliveryDestinations => 'Delivery destinations';

  @override
  String get acctDefaultCheckoutHint =>
      'Your default address is preselected at checkout.';

  @override
  String get acctAddNewAddress => 'Add New Address';

  @override
  String get acctAddDeliveryAddress => 'Add delivery address';

  @override
  String get acctDeliveryCalculationHint =>
      'Used to calculate delivery at checkout';

  @override
  String get acctAddressLabel => 'Address label';

  @override
  String get acctAddressLabelHint => 'Home, Office, or another label';

  @override
  String get acctRecipientName => 'Recipient name';

  @override
  String get acctPhoneNumber => 'Phone number';

  @override
  String get acctEgyptPhoneError => 'Enter a valid Egyptian phone number';

  @override
  String get acctGovernorate => 'Governorate';

  @override
  String get acctCityDistrict => 'City / District';

  @override
  String get acctStreetBuilding => 'Street and building';

  @override
  String get acctFloorApartment => 'Floor / Apartment (optional)';

  @override
  String get acctSaveAddress => 'Save Address';

  @override
  String get acctDefault => 'Default';

  @override
  String get acctMakeDefault => 'Make default';

  @override
  String get acctSelectedAtCheckout => 'Selected at checkout';

  @override
  String get acctRequired => 'This field is required';

  @override
  String get acctProfileSaved => 'Profile information updated successfully';

  @override
  String get acctPersonalDetails => 'Personal details';

  @override
  String get acctPersonalDetailsHint =>
      'Keep your contact and delivery information current.';

  @override
  String get acctFullName => 'Full name';

  @override
  String get acctFullNameError => 'Enter your full name';

  @override
  String get acctEmailAddress => 'Email address';

  @override
  String get acctEmailError => 'Enter a valid email address';

  @override
  String get acctPhoneError => 'Enter a valid phone number';

  @override
  String get acctCityRegion => 'City / Region';

  @override
  String get acctCityRegionError => 'Enter your city or region';

  @override
  String get acctSaveChanges => 'Save Changes';

  @override
  String get acctChangePhoto => 'Change profile photo';

  @override
  String get acctPhotoComingSoon => 'Profile photo selection is coming soon.';

  @override
  String get acctVerifiedAccount => 'Verified account';

  @override
  String get acctPersonalPrivacy =>
      'Your personal details are used only for secure checkout and delivery.';

  @override
  String get acctGenuineProducts => '100% genuine products';

  @override
  String get acctGenuineProductsHint =>
      'Sourced from authorized distributors with official manufacturer warranty.';

  @override
  String get acctFastDelivery => 'Fast, secure delivery';

  @override
  String get acctFastDeliveryHint =>
      'Reliable door-to-door delivery across Cairo, Giza, and every governorate.';

  @override
  String get acctExpertSupport => 'Expert technical support';

  @override
  String get acctExpertSupportHint =>
      'Hardware specialists help you choose compatible parts and the right setup.';

  @override
  String get acctReturnGuarantee => '14-day return guarantee';

  @override
  String get acctReturnGuaranteeHint =>
      'Straightforward replacement or refund support for eligible defective items.';

  @override
  String get acctPromise => 'The Gearix promise';

  @override
  String get acctPromiseHint =>
      'Premium hardware backed by people who understand it.';

  @override
  String get acctBuiltForEnthusiasts => 'Built for hardware enthusiasts';

  @override
  String get acctBuiltForEnthusiastsHint =>
      'Every product page, checkout step, and support channel is designed to make complex hardware decisions feel clear.';

  @override
  String get acctAboutVersion => 'Gearix  •  Version 1.0.0';

  @override
  String get acctCopyright =>
      '© 2026 Gearix Technology Systems S.A.E.\nAll rights reserved.';

  @override
  String get acctHardwareTitle => 'GEARIX HARDWARE';

  @override
  String get acctTrustedDestination =>
      'Your trusted destination for premium computing and technology hardware in Egypt.';

  @override
  String get acctEgyptianSpecialists => 'Egyptian hardware specialists';

  @override
  String get acctMessageSuccess =>
      'Message sent. Our support team will contact you shortly.';

  @override
  String get acctRealExperts => 'Hardware help from real experts';

  @override
  String get acctRealExpertsHint =>
      'Tell us what you are building, buying, or troubleshooting. We usually reply within one business day.';

  @override
  String get acctDirectChannels => 'Direct channels';

  @override
  String get acctCopyHint => 'Tap a detail to copy it.';

  @override
  String get acctPhone => 'Phone';

  @override
  String get acctEmail => 'Email';

  @override
  String get acctSupportHours => 'Support hours';

  @override
  String get acctSupportHoursValue => 'Saturday – Thursday\n9:00 AM – 9:00 PM';

  @override
  String get acctSendMessageTitle => 'Send a message';

  @override
  String get acctIncludeOrderNumber =>
      'Include an order number when your question is order-related.';

  @override
  String get acctName => 'Name';

  @override
  String get acctNameError => 'Enter your name';

  @override
  String get acctTopic => 'Topic';

  @override
  String get acctProductInquiry => 'Product Inquiry';

  @override
  String get acctOrderStatus => 'Order Status';

  @override
  String get acctWarrantyReturns => 'Warranty & Returns';

  @override
  String get acctTechnicalSupport => 'Technical Support';

  @override
  String get acctHowCanWeHelp => 'How can we help?';

  @override
  String get acctMessageDetailError => 'Please add a little more detail';

  @override
  String get acctMessageSent => 'Message Sent';

  @override
  String get acctSendMessage => 'Send Message';

  @override
  String get authWelcomeBack => 'Welcome back';

  @override
  String get authSignInHint => 'Sign in to continue shopping with Gearix';

  @override
  String get authPassword => 'Password';

  @override
  String get authPasswordHint => 'Enter your password';

  @override
  String get authShowPassword => 'Show password';

  @override
  String get authHidePassword => 'Hide password';

  @override
  String get authPasswordError => 'Enter at least 6 characters';

  @override
  String get authForgotPasswordLink => 'Forgot password?';

  @override
  String get authSignIn => 'Sign in';

  @override
  String get authOrContinueWith => 'or continue with';

  @override
  String get authNoAccount => 'Don\'t have an account?';

  @override
  String get authSignUp => 'Sign up';

  @override
  String get authGuest => 'Continue as guest';

  @override
  String get authAcceptTermsError => 'Please accept the terms to continue.';

  @override
  String get authCreateAccount => 'Create account';

  @override
  String get authCreateAccountHint => 'Join Gearix and find your next setup';

  @override
  String get authPasswordMinimum => 'At least 6 characters';

  @override
  String get authTermsConsent =>
      'I agree to the Terms of Service and Privacy Policy';

  @override
  String get authAlreadyHaveAccount => 'Already have an account?';

  @override
  String get authForgotPassword => 'Forgot password';

  @override
  String get authForgotPasswordHint =>
      'We\'ll send a verification code to your email';

  @override
  String get authSendCode => 'Send code';

  @override
  String get authVerification => 'Verification';

  @override
  String get authCodeSemantics => 'Four digit verification code';

  @override
  String get authVerify => 'Verify';

  @override
  String get authCodeSent => 'A new mock code was sent.';

  @override
  String get authResendCode => 'Didn\'t receive a code? Resend';

  @override
  String get authNewPassword => 'New password';

  @override
  String get authNewPasswordHint => 'Choose a secure password for your account';

  @override
  String get authConfirmPassword => 'Confirm password';

  @override
  String get authShowPasswordConfirmation => 'Show password confirmation';

  @override
  String get authHidePasswordConfirmation => 'Hide password confirmation';

  @override
  String get authPasswordMismatch => 'Passwords do not match';

  @override
  String get authSavePassword => 'Save password';

  @override
  String get authBack => 'Back';

  @override
  String get authBuildTitle => 'POWER YOUR NEXT BUILD';

  @override
  String get authBuildHint =>
      'Premium hardware, expert support, and secure shopping in one place.';

  @override
  String get authGoogle => 'Google';

  @override
  String get authFacebook => 'Facebook';

  @override
  String get authEmailError => 'Enter a valid email';

  @override
  String get authFullNameRequired => 'Enter your first and last name';

  @override
  String get authPhoneInvalid =>
      'Enter a valid Egyptian mobile number or leave this field blank';

  @override
  String get authPasswordRequirements =>
      'Use at least 6 characters with uppercase, lowercase, a number, and a symbol';

  @override
  String get authInvalidCredentials => 'The email or password is incorrect';

  @override
  String get authDuplicateAccount =>
      'An account already exists for these details';

  @override
  String get authServerValidation =>
      'Check the entered information and try again';

  @override
  String get authRegistrationSuccess => 'Account created. Sign in to continue';

  @override
  String get authLogoutFailed =>
      'The saved session could not be cleared. Please retry';

  @override
  String get authNetworkFailure =>
      'Could not reach Gearix. Check your connection and try again';

  @override
  String get authTimeout => 'The request timed out. Please try again';

  @override
  String get authProviderUnavailable =>
      'This sign-in provider is not configured on this build';

  @override
  String get authRequestFailed =>
      'Authentication could not be completed. Please try again';

  @override
  String get authYourEmail => 'your email';

  @override
  String acctThemeSemantics(String theme) {
    return '$theme theme';
  }

  @override
  String acctAddressRemoved(String label) {
    return '$label address removed';
  }

  @override
  String acctDeleteAddress(String label) {
    return 'Delete $label address';
  }

  @override
  String acctCopied(String label) {
    return '$label copied to clipboard';
  }

  @override
  String authCodeDestination(String destination) {
    return 'Enter the 4-digit code sent to $destination';
  }

  @override
  String get acctEnglish => 'English';

  @override
  String get acctArabic => 'العربية';

  @override
  String get acctHomeLabel => 'Home';

  @override
  String get catHardwareCatalog => 'Hardware Catalog';

  @override
  String get catView => 'VIEW';

  @override
  String get catViewCart => 'VIEW CART';

  @override
  String get catAllGear => 'All gear';

  @override
  String get catFilterHardware => 'Filter Hardware';

  @override
  String get catReset => 'Reset';

  @override
  String get catCategory => 'Category';

  @override
  String get catAll => 'All';

  @override
  String get catSortBy => 'Sort by';

  @override
  String get catPriceRange => 'Price range';

  @override
  String get catInStockOnly => 'In-stock products only';

  @override
  String get catBack => 'Back';

  @override
  String get catSearchHint => 'Search hardware, laptops, GPUs...';

  @override
  String get catFilterActive => 'Filter products, filters active';

  @override
  String get catFilterProducts => 'Filter products';

  @override
  String get catClearSearch => 'Clear search';

  @override
  String get catSubmitSearch => 'Submit search';

  @override
  String get catNoProducts => 'No products found';

  @override
  String get catNoProductsMessage =>
      'Try another search or adjust your filters.';

  @override
  String get catNoCategoryProductsTitle => 'No products in this category yet';

  @override
  String get catNoCategoryProductsMessage =>
      'Try another category or browse All Gear.';

  @override
  String get catFavorites => 'Favorites';

  @override
  String get catNoFavorites => 'No favorites yet';

  @override
  String get catNoFavoritesMessage =>
      'Tap the heart on a product to keep it close at hand.';

  @override
  String get catRemoveFavorite => 'Remove from favorites';

  @override
  String get catAddFavorite => 'Add to favorites';

  @override
  String get catSavedFavorite => 'Saved to your favorites';

  @override
  String get catRemovedFavorite => 'Removed from favorites';

  @override
  String get catUnavailable => 'Currently unavailable';

  @override
  String get catUnavailableButton => 'UNAVAILABLE';

  @override
  String get catAdded => 'ADDED';

  @override
  String get catAddToCart => 'Add to Cart';

  @override
  String get catAddToCartButton => 'ADD TO CART';

  @override
  String get catOutOfStock => 'Out of Stock';

  @override
  String get catCartStockUpdated => 'Cart updated with available stock';

  @override
  String get catOverview => 'Hardware Overview';

  @override
  String get detailsTypeCpu => 'Processor';

  @override
  String get detailsTypeGpu => 'Graphics card';

  @override
  String get detailsTypeLaptop => 'Laptop';

  @override
  String get detailsTypeRam => 'Memory';

  @override
  String get detailsTypeStorage => 'Storage';

  @override
  String get detailsTypeMotherboard => 'Motherboard';

  @override
  String get detailsTypePsu => 'Power supply';

  @override
  String get detailsTypeCooling => 'CPU cooling';

  @override
  String get detailsTypeOther => 'Hardware';

  @override
  String get detailsSpecsProcessor => 'Processor specifications';

  @override
  String get detailsSpecsGraphics => 'Graphics specifications';

  @override
  String get detailsSpecsMemory => 'Memory specifications';

  @override
  String get detailsSpecsStorage => 'Storage specifications';

  @override
  String get detailsSpecsMotherboard => 'Motherboard specifications';

  @override
  String get detailsSpecsPower => 'Power specifications';

  @override
  String get detailsSpecsCooling => 'Cooling specifications';

  @override
  String get detailsSpecsGeneric => 'Specifications';

  @override
  String get detailsSpecCores => 'Cores';

  @override
  String get detailsSpecThreads => 'Threads';

  @override
  String get detailsSpecArchitecture => 'Architecture';

  @override
  String get detailsSpecSocket => 'Socket';

  @override
  String get detailsSpecCache => 'Cache';

  @override
  String get detailsSpecTdp => 'TDP';

  @override
  String get detailsSpecBaseClock => 'Base clock';

  @override
  String get detailsSpecBoostClock => 'Boost clock';

  @override
  String get detailsSpecVramCapacity => 'Graphics memory';

  @override
  String get detailsSpecVramType => 'Memory type';

  @override
  String get detailsSpecMemoryBus => 'Memory bus';

  @override
  String get detailsSpecCoreClock => 'Core clock';

  @override
  String get detailsSpecPowerConsumption => 'Power consumption';

  @override
  String get detailsSpecRecommendedPsu => 'Recommended PSU';

  @override
  String get detailsSpecCapacity => 'Capacity';

  @override
  String get detailsSpecMemoryGeneration => 'Memory generation';

  @override
  String get detailsSpecMemorySpeed => 'Memory speed';

  @override
  String get detailsSpecFormFactor => 'Form factor';

  @override
  String get detailsSpecCasLatency => 'CAS latency';

  @override
  String get detailsSpecVoltage => 'Voltage';

  @override
  String get detailsSpecModuleCount => 'Modules';

  @override
  String get detailsSpecStorageType => 'Storage type';

  @override
  String get detailsSpecStorageInterface => 'Interface';

  @override
  String get detailsSpecPcieGeneration => 'PCIe generation';

  @override
  String get detailsSpecReadSpeed => 'Read speed';

  @override
  String get detailsSpecWriteSpeed => 'Write speed';

  @override
  String get detailsSpecEndurance => 'Endurance';

  @override
  String get detailsSpecChipset => 'Chipset';

  @override
  String get detailsSpecWirelessConnectivity => 'Wireless connectivity';

  @override
  String get detailsSpecRatedWattage => 'Rated wattage';

  @override
  String get detailsSpecEfficiency => 'Efficiency';

  @override
  String get detailsSpecModularType => 'Cable design';

  @override
  String get detailsSpecCoolerType => 'Cooler type';

  @override
  String get detailsSpecRadiatorSize => 'Radiator size';

  @override
  String get detailsSpecFanSize => 'Fan size';

  @override
  String get detailsSpecFanSpeed => 'Fan speed';

  @override
  String get detailsSpecNoiseLevel => 'Noise level';

  @override
  String get detailsSpecGraphics => 'Graphics';

  @override
  String get detailsLocalReviewsNotice =>
      'These reviews are stored on this device and are not synced with Gearix.';

  @override
  String get catQuantity => 'Quantity';

  @override
  String get catFrontView => 'Front View';

  @override
  String get catIsometric => 'Isometric';

  @override
  String get catPorts => 'Ports & I/O';

  @override
  String get catSpecifications => 'Technical Specifications';

  @override
  String get catRelatedEquipment => 'Related Equipment';

  @override
  String get recommendationsDirectTitle => 'Direct Replacements';

  @override
  String get recommendationsPurchaseTitle => 'Purchase Alternatives';

  @override
  String get recommendationsDirectDescription =>
      'Possible products to replace this item. Review compatibility notes before choosing.';

  @override
  String get recommendationsPurchaseDescription =>
      'Other choices to compare; price and specifications may differ.';

  @override
  String get recommendationsEmpty =>
      'No recommendations are available for this product.';

  @override
  String get recommendationsError => 'Recommendations could not be loaded.';

  @override
  String get recommendationsRetry => 'Retry';

  @override
  String get recommendationsReason => 'Why this product';

  @override
  String get recommendationsCompatibility => 'Compatibility';

  @override
  String get recommendationsCompatibilityConfirmed => 'Confirmed compatible';

  @override
  String get recommendationsCompatibilityConditional =>
      'Conditional compatibility';

  @override
  String get recommendationsCompatibilityIncompatible => 'Incompatible';

  @override
  String get recommendationsCompatibilityUnknown =>
      'Compatibility not evaluated';

  @override
  String get recommendationsWarnings => 'Notes';

  @override
  String get recommendationsWarningsAvailable => 'Review compatibility notes';

  @override
  String get recommendationsMoreDetails => 'Recommendation details';

  @override
  String get catTotalPrice => 'TOTAL PRICE';

  @override
  String get catSpecialDeals => 'Special Deals';

  @override
  String get catNoDeals => 'No deals in this category';

  @override
  String get catNoDealsMessage =>
      'Try another category or check back for the next hardware drop.';

  @override
  String get catAllDeals => 'All Deals';

  @override
  String get catCustomerReviews => 'Customer Reviews';

  @override
  String get catWriteReview => 'Write Review';

  @override
  String get catWriteAReview => 'Write a Review';

  @override
  String get catTopRated => 'Top Rated';

  @override
  String get catNewest => 'Newest';

  @override
  String get catLowest => 'Lowest';

  @override
  String get catReviewPublished => 'Thank you! Your review has been published.';

  @override
  String get catVerifiedBuyer => 'Verified Buyer';

  @override
  String get catOverallRating => 'Overall Rating';

  @override
  String get catYourName => 'Your Name';

  @override
  String get catNameRequired => 'Name is required';

  @override
  String get catReviewHeadline => 'Review Headline';

  @override
  String get catHeadlineHint => 'e.g. Blazing fast performance & cool thermals';

  @override
  String get catHeadlineRequired => 'Headline is required';

  @override
  String get catDetailedExperience => 'Detailed Experience';

  @override
  String get catExperienceHint =>
      'Share your experience with build quality, gaming FPS, thermals, or accessories...';

  @override
  String get catCommentRequired => 'Review comment is required';

  @override
  String get catPublishReview => 'Publish Review';

  @override
  String get catDefaultCustomer => 'Gearix Customer';

  @override
  String get catLaptops => 'Laptops';

  @override
  String get catDesktops => 'Desktop PCs';

  @override
  String get catComponents => 'Components';

  @override
  String get catAccessories => 'Accessories';

  @override
  String get catUnclassified => 'Other';

  @override
  String get catCatalogOrder => 'Catalog order';

  @override
  String get catRetry => 'Retry';

  @override
  String get catalogLoadFailedTitle => 'Products could not be loaded';

  @override
  String get catalogLoadFailedMessage => 'Check your connection and try again.';

  @override
  String get homeCatalogProducts => 'Available products';

  @override
  String get homeCatalogTag => 'CATALOG';

  @override
  String get homeBrowseLaptopsSubtitle => 'Browse available laptop products';

  @override
  String get productDetailsLoading => 'Product details';

  @override
  String get productDetailsLoadingMessage => 'Loading current product details…';

  @override
  String get productDetailsFailedTitle => 'Product details unavailable';

  @override
  String get productDetailsFailedMessage =>
      'We could not load this product. Check your connection and try again.';

  @override
  String get productDetailsRetry => 'Retry';

  @override
  String get catFeatured => 'Featured';

  @override
  String get catPriceLowToHigh => 'Price: low to high';

  @override
  String get catPriceHighToLow => 'Price: high to low';

  @override
  String get catSortRating => 'Top rated';

  @override
  String catAddedToCart(String brand) {
    return '$brand added to your cart';
  }

  @override
  String catQuantityAdded(int quantity, String brand) {
    final intl.NumberFormat quantityNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String quantityString = quantityNumberFormat.format(quantity);

    return '$quantityString × $brand added to your cart';
  }

  @override
  String catConfigurations(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString CONFIGURATIONS AVAILABLE',
      one: '1 CONFIGURATION AVAILABLE',
      zero: 'NO CONFIGURATIONS AVAILABLE',
    );
    return '$_temp0';
  }

  @override
  String catCartItems(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString items',
      one: '1 item',
    );
    return 'Cart, $_temp0';
  }

  @override
  String catProductsFound(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString products found',
      one: '1 product found',
      zero: 'No products found',
    );
    return '$_temp0';
  }

  @override
  String catResults(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString results',
      one: '1 result',
    );
    return '$_temp0';
  }

  @override
  String catMatching(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString matching configurations',
      one: '1 matching configuration',
    );
    return '$_temp0';
  }

  @override
  String catShowProducts(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'SHOW $countString PRODUCTS';
  }

  @override
  String catPriceRangeValue(String min, String max) {
    return '$min – $max';
  }

  @override
  String catCurrencyAmount(String amount) {
    return 'EGP $amount';
  }

  @override
  String catSavedConfigurations(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString SAVED CONFIGURATIONS';
  }

  @override
  String catReadyToShip(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString ready to ship';
  }

  @override
  String catAvailableSaved(int available, int total) {
    final intl.NumberFormat availableNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String availableString = availableNumberFormat.format(available);
    final intl.NumberFormat totalNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String totalString = totalNumberFormat.format(total);

    return '$availableString of $totalString ready to ship';
  }

  @override
  String catSavedValue(String amount) {
    return 'Saved collection value $amount';
  }

  @override
  String catOfficialBrand(String brand) {
    return '$brand OFFICIAL';
  }

  @override
  String catSku(String sku) {
    return 'SKU $sku';
  }

  @override
  String catAlreadyInCart(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString already in cart';
  }

  @override
  String catSavePercent(int percent) {
    final intl.NumberFormat percentNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String percentString = percentNumberFormat.format(percent);

    return 'SAVE $percentString%';
  }

  @override
  String catDiscountPercent(int percent) {
    final intl.NumberFormat percentNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String percentString = percentNumberFormat.format(percent);

    return '-$percentString%';
  }

  @override
  String catLowStock(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Only $countString left in stock!';
  }

  @override
  String catInStock(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'In Stock ($countString units)';
  }

  @override
  String catInstallments(String amount) {
    return 'Pay $amount / month for 12 months with Gearix Installments or ValU.';
  }

  @override
  String catProductImage(String view) {
    return 'Show $view product image';
  }

  @override
  String catCartCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Cart ($countString)';
  }

  @override
  String catAddQuantity(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Add $countString';
  }

  @override
  String catAddMore(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Add More ($countString)';
  }

  @override
  String catLimitedDrops(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString LIMITED HARDWARE DROPS';
  }

  @override
  String catSaveUpTo(int percent) {
    final intl.NumberFormat percentNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String percentString = percentNumberFormat.format(percent);

    return 'Save up to $percentString%';
  }

  @override
  String catHandPickedDeals(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString hand-picked upgrades at drop pricing';
  }

  @override
  String catNoStarReviews(int stars) {
    final intl.NumberFormat starsNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String starsString = starsNumberFormat.format(stars);

    return 'No $starsString-star reviews yet for this product.';
  }

  @override
  String get catNoReviews => 'No reviews yet for this product.';

  @override
  String catVerifiedReviews(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString customer reviews',
      one: '1 customer review',
    );
    return '$_temp0';
  }

  @override
  String catAllReviews(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'All ($countString)';
  }

  @override
  String catPurchasedSpec(String spec) {
    return 'Purchased Spec: $spec';
  }

  @override
  String catHelpful(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Helpful ($countString)';
  }

  @override
  String catStarsOfFive(int stars) {
    final intl.NumberFormat starsNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String starsString = starsNumberFormat.format(stars);

    return '$starsString / 5 Stars';
  }

  @override
  String catRatingSemantics(String rating) {
    return '$rating out of 5 stars';
  }

  @override
  String get catSpecProcessor => 'Processor';

  @override
  String get catSpecGraphics => 'Graphics';

  @override
  String get catSpecMemory => 'Memory';

  @override
  String get catSpecStorage => 'Storage';

  @override
  String get catSpecDisplay => 'Display';

  @override
  String get catSpecRefreshRate => 'Refresh Rate';

  @override
  String get catSpecWarranty => 'Warranty';

  @override
  String get catSpecConnectivity => 'Connectivity';

  @override
  String get catSpecPorts => 'Ports';

  @override
  String get catSpecCooling => 'Cooling';

  @override
  String get catSpecMotherboard => 'Motherboard';

  @override
  String get catSpecPowerSupply => 'Power Supply';

  @override
  String get catSpecCase => 'Case';

  @override
  String get catSpecChipset => 'Chipset';

  @override
  String get catSpecVram => 'VRAM';

  @override
  String get catSpecBoostClock => 'Boost Clock';

  @override
  String get catSpecInterface => 'Interface';

  @override
  String get catSpecCudaCores => 'CUDA Cores';

  @override
  String get catSpecPower => 'Power';

  @override
  String get catSpecCoresThreads => 'Cores / Threads';

  @override
  String get catSpecBaseBoost => 'Base / Boost';

  @override
  String get catSpecSocket => 'Socket';

  @override
  String get catSpecCache => 'Cache';

  @override
  String get catSpecTdp => 'TDP';

  @override
  String get catSpecSwitches => 'Switches';

  @override
  String get catSpecLayout => 'Layout';

  @override
  String get catSpecLighting => 'Lighting';

  @override
  String get catSpecConnection => 'Connection';

  @override
  String get catSpecSensor => 'Sensor';

  @override
  String get catSpecDpi => 'DPI';

  @override
  String get catSpecWeight => 'Weight';

  @override
  String get catSpecBattery => 'Battery';

  @override
  String get catSpecDrivers => 'Drivers';

  @override
  String get catSpecFrequency => 'Frequency';

  @override
  String get catSpecMicrophone => 'Microphone';

  @override
  String get catSpecCompatibility => 'Compatibility';

  @override
  String get catSpecOperatingSystem => 'Operating System';

  @override
  String get catSpecGraphicsCard => 'Graphics Card';

  @override
  String get catSpecRam => 'RAM';

  @override
  String get catSpecCoolingInformation => 'Cooling information';

  @override
  String catArtworkSemantics(String product) {
    return 'Generic hardware illustration for $product';
  }

  @override
  String get catIncreaseQuantity => 'Increase quantity';

  @override
  String get catDecreaseQuantity => 'Decrease quantity';

  @override
  String get coreBack => 'Back';

  @override
  String get coreAccount => 'Account';

  @override
  String get coreDeals => 'Deals';

  @override
  String get coreHome => 'Home';

  @override
  String get coreCart => 'Cart';

  @override
  String get coreCatalog => 'Catalog';

  @override
  String coreStatus(String status) {
    return 'Status: $status';
  }

  @override
  String corePage(int page, int total) {
    return 'Page $page of $total';
  }

  @override
  String get coreError => 'Something went wrong.';

  @override
  String get coreRetry => 'Try Again';

  @override
  String get coreBrandLogo => 'Gearix brand logo';

  @override
  String get coreLogo => 'Gearix logo';

  @override
  String get coreLaptop => 'Laptop computer';

  @override
  String get coreDesktop => 'Desktop computer tower';

  @override
  String get splashTagline => 'POWERING YOUR SETUP';

  @override
  String get welcomeIntro =>
      'Welcome to Gearix! Your destination for high-end gaming hardware and next-generation computing. Discover top-tier laptops, workstations, high-speed components, and elite peripherals.';

  @override
  String get welcomePerformance =>
      'Engineered for peak performance. Explore RTX gaming rigs, ultrafast processors, and workstation towers crafted for gamers, creators, and hardware enthusiasts.';

  @override
  String get welcomeSupport =>
      'Build and elevate your ultimate battlestation with Gearix. Direct manufacturer warranties, fast reliable shipping, and 24/7 technical support. Let\'s power up your setup!';

  @override
  String get welcomeSkip => 'Skip';

  @override
  String get welcomeContinue => 'Continue';

  @override
  String get welcomeStart => 'Get Started';

  @override
  String get homeSuperDeals => 'SUPER DEALS';

  @override
  String get homeSuperDealsSubtitle => 'Up to 35% OFF on RTX 40-Series Laptops';

  @override
  String get homeLimited => 'Limited Time';

  @override
  String get homePerformance => 'HIGH PERFORMANCE';

  @override
  String get homePerformanceSubtitle =>
      'Custom Gaming Rigs & Workstation Towers';

  @override
  String get homeNew => 'New Arrivals';

  @override
  String get homeUpgrade => 'UPGRADE YOUR SETUP';

  @override
  String get homeUpgradeSubtitle => 'Next-Gen GPUs, High-Speed RAM & SSDs';

  @override
  String get homeStock => 'In Stock';

  @override
  String get homeLaptops => 'Laptops';

  @override
  String get homeDesktops => 'Desktop PCs';

  @override
  String get homeComponents => 'Components';

  @override
  String get homeAccessories => 'Accessories';

  @override
  String get homeCategories => 'Categories';

  @override
  String get homeSeeAll => 'See all';

  @override
  String get homeHotDeals => 'Hot Deals';

  @override
  String get homeViewAll => 'View all';

  @override
  String get homeFeatured => 'Featured Hardware';

  @override
  String get homeExplore => 'Explore';

  @override
  String homeAdded(String brand) {
    return '$brand added to cart';
  }

  @override
  String get homeViewCart => 'VIEW CART';

  @override
  String get homeTagline => 'Next-Gen Hardware & Gaming';

  @override
  String get homeLight => 'Switch to Light Mode';

  @override
  String get homeDark => 'Switch to Dark Mode';

  @override
  String get homeFavorites => 'Favorites';

  @override
  String get homeSearchLabel => 'Search the Gearix catalog';

  @override
  String get homeSearchHint => 'Search laptops, PCs, components...';

  @override
  String get collectionBuild => 'BUILD YOUR RIG';

  @override
  String get collectionExplore => 'Explore Gearix';

  @override
  String get collectionDescription =>
      'Performance hardware, curated for every kind of setup.';

  @override
  String get collectionLaptop =>
      'Portable power for gaming, creating, and work.';

  @override
  String get collectionDesktop =>
      'High-performance towers built to go further.';

  @override
  String get collectionComponents =>
      'Next-gen upgrades for a faster, sharper build.';

  @override
  String get collectionEnter => 'Enter Gearix Store';

  @override
  String get geoCairo => 'Cairo';

  @override
  String get geoNewCairo => 'New Cairo';

  @override
  String get geoNasrCity => 'Nasr City';

  @override
  String get geoMaadi => 'Maadi';

  @override
  String get geoHeliopolis => 'Heliopolis';

  @override
  String get geoZamalek => 'Zamalek';

  @override
  String get geoDowntown => 'Downtown';

  @override
  String get geoShubra => 'Shubra';

  @override
  String get geoMokattam => 'Mokattam';

  @override
  String get geoElShorouk => 'El Shorouk';

  @override
  String get geoMadinaty => 'Madinaty';

  @override
  String get geoGiza => 'Giza';

  @override
  String get geo6thOfOctober => '6th of October';

  @override
  String get geoSheikhZayed => 'Sheikh Zayed';

  @override
  String get geoDokki => 'Dokki';

  @override
  String get geoMohandessin => 'Mohandessin';

  @override
  String get geoHaram => 'Haram';

  @override
  String get geoFaisal => 'Faisal';

  @override
  String get geoAgouza => 'Agouza';

  @override
  String get geoAlexandria => 'Alexandria';

  @override
  String get geoSmouha => 'Smouha';

  @override
  String get geoStanley => 'Stanley';

  @override
  String get geoGleem => 'Gleem';

  @override
  String get geoSidiGaber => 'Sidi Gaber';

  @override
  String get geoMiami => 'Miami';

  @override
  String get geoMontaza => 'Montaza';

  @override
  String get geoRoushdy => 'Roushdy';

  @override
  String get geoCampCesar => 'Camp Cesar';

  @override
  String get geoQalyubia => 'Qalyubia';

  @override
  String get geoBanha => 'Banha';

  @override
  String get geoShubraElKheima => 'Shubra El Kheima';

  @override
  String get geoQalyub => 'Qalyub';

  @override
  String get geoKhanka => 'Khanka';

  @override
  String get geoObourCity => 'Obour City';

  @override
  String get geoSharqia => 'Sharqia';

  @override
  String get geoZagazig => 'Zagazig';

  @override
  String get geo10thOfRamadan => '10th of Ramadan';

  @override
  String get geoBelbeis => 'Belbeis';

  @override
  String get geoFaqous => 'Faqous';

  @override
  String get geoMinyaElQamh => 'Minya El Qamh';

  @override
  String get geoDakahlia => 'Dakahlia';

  @override
  String get geoMansoura => 'Mansoura';

  @override
  String get geoTalkha => 'Talkha';

  @override
  String get geoMitGhamr => 'Mit Ghamr';

  @override
  String get geoSinbillawin => 'Sinbillawin';

  @override
  String get geoDikirnis => 'Dikirnis';

  @override
  String get geoGharbia => 'Gharbia';

  @override
  String get geoTanta => 'Tanta';

  @override
  String get geoElMahallaElKubra => 'El Mahalla El Kubra';

  @override
  String get geoZifta => 'Zifta';

  @override
  String get geoKafrElZayat => 'Kafr El Zayat';

  @override
  String get geoMenofia => 'Menofia';

  @override
  String get geoShibinElKom => 'Shibin El Kom';

  @override
  String get geoMenouf => 'Menouf';

  @override
  String get geoAshmoun => 'Ashmoun';

  @override
  String get geoSadatCity => 'Sadat City';

  @override
  String get geoQuesna => 'Quesna';

  @override
  String get geoBeheira => 'Beheira';

  @override
  String get geoDamanhour => 'Damanhour';

  @override
  String get geoKafrElDawwar => 'Kafr El Dawwar';

  @override
  String get geoEdku => 'Edku';

  @override
  String get geoKomHamada => 'Kom Hamada';

  @override
  String get geoPortSaid => 'Port Said';

  @override
  String get geoPortFouad => 'Port Fouad';

  @override
  String get geoSuez => 'Suez';

  @override
  String get geoArbaeen => 'Arbaeen';

  @override
  String get geoAttaka => 'Attaka';

  @override
  String get geoIsmailia => 'Ismailia';

  @override
  String get geoFayed => 'Fayed';

  @override
  String get geoQantara => 'Qantara';

  @override
  String get geoRedSea => 'Red Sea';

  @override
  String get geoHurghada => 'Hurghada';

  @override
  String get geoElGouna => 'El Gouna';

  @override
  String get geoSafaga => 'Safaga';

  @override
  String get geoMarsaAlam => 'Marsa Alam';

  @override
  String get geoAssiut => 'Assiut';

  @override
  String get geoDairut => 'Dairut';

  @override
  String get geoManfalut => 'Manfalut';

  @override
  String get geoAbnoub => 'Abnoub';

  @override
  String get geoSohag => 'Sohag';

  @override
  String get geoAkhmim => 'Akhmim';

  @override
  String get geoGirga => 'Girga';

  @override
  String get geoTahta => 'Tahta';

  @override
  String get geoLuxor => 'Luxor';

  @override
  String get geoArmant => 'Armant';

  @override
  String get geoEsna => 'Esna';

  @override
  String get geoAswan => 'Aswan';

  @override
  String get geoKomOmbo => 'Kom Ombo';

  @override
  String get geoEdfu => 'Edfu';

  @override
  String get geoEgypt => 'Egypt';

  @override
  String get geoCenter => 'Center';

  @override
  String get shopClearCart => 'Clear Cart';

  @override
  String get shopClearCartTitle => 'Clear Shopping Cart?';

  @override
  String get shopClearCartBody =>
      'This removes every item and your applied promo code. This action cannot be undone.';

  @override
  String get shopCancel => 'Cancel';

  @override
  String get shopClearAll => 'Clear All';

  @override
  String get shopEmptyCartTitle => 'Your build starts here';

  @override
  String get shopEmptyCartBody =>
      'Your cart is ready for high-performance hardware. Explore curated gear and assemble your ideal setup.';

  @override
  String get shopExploreCatalog => 'Explore Catalog';

  @override
  String get shopPopularHardware => 'Popular hardware';

  @override
  String get shopCuratedForYou => 'CURATED FOR YOU';

  @override
  String get shopAdded => 'Added';

  @override
  String get shopAddToCart => 'Add to Cart';

  @override
  String get shopFreeDeliveryUnlocked => 'Free delivery unlocked';

  @override
  String get shopFreeDeliveryBody =>
      'Secure delivery across Egypt on this order';

  @override
  String get shopUndo => 'UNDO';

  @override
  String get shopRemove => 'Remove';

  @override
  String get shopDecreaseQuantity => 'Decrease quantity';

  @override
  String get shopIncreaseQuantity => 'Increase quantity';

  @override
  String get shopSubtotal => 'Subtotal';

  @override
  String get shopOrderSummary => 'Order summary';

  @override
  String get shopPromoHint => 'Promo code (e.g. GEARIX10)';

  @override
  String get shopApply => 'Apply';

  @override
  String get shopDeliveryFee => 'Delivery Fee';

  @override
  String get shopFree => 'FREE';

  @override
  String get shopPromoDiscount => 'Promo Discount';

  @override
  String get shopTotalEgp => 'Total in EGP';

  @override
  String get shopProceedCheckout => 'Proceed to Checkout';

  @override
  String get shopSecureCheckout => 'Encrypted checkout · Buyer protection';

  @override
  String get shopInvalidPromo =>
      'Invalid promo code. Try \"GEARIX10\" or \"TECH15\".';

  @override
  String get shopCartEmpty => 'Your cart is empty.';

  @override
  String get shopCheckout => 'Checkout';

  @override
  String get shopEmptyCheckoutTitle => 'Cart is empty';

  @override
  String get shopEmptyCheckoutBody =>
      'Please add products to your cart before proceeding to checkout.';

  @override
  String get shopBrowseCatalog => 'Browse Catalog';

  @override
  String get shopBack => 'Back';

  @override
  String get shopContactDelivery => 'Contact & Delivery Address';

  @override
  String get shopContactDeliveryBody =>
      'Provide your Egyptian shipping details for prompt dispatch';

  @override
  String get shopPersonalInformation => 'Personal Information';

  @override
  String get shopFirstName => 'First name';

  @override
  String get shopLastName => 'Last name';

  @override
  String get shopPhoneNumber => 'Phone number (+20)';

  @override
  String get shopEmailAddress => 'Email address';

  @override
  String get shopDeliveryLocation => 'Delivery Location (Egypt)';

  @override
  String get shopGovernorate => 'Governorate';

  @override
  String get shopCityDistrict => 'City / District';

  @override
  String get shopStreetAddress => 'Street address';

  @override
  String get shopStreetHint => 'Street name, landmark, area';

  @override
  String get shopBuilding => 'Building, Floor & Apartment (optional)';

  @override
  String get shopBuildingHint => 'e.g. Building 12, Floor 3, Apt 302';

  @override
  String get shopSaveAddress => 'Save this address for future hardware orders';

  @override
  String get shopShippingMethod => 'Shipping Method';

  @override
  String get shopContinuePayment => 'Continue to Payment';

  @override
  String get shopPaymentMethod => 'Payment Method';

  @override
  String get shopPaymentMethodBody =>
      'Choose your preferred payment or installment option';

  @override
  String get shopDemoMode =>
      'DEMO MODE ACTIVE — No real card charges will occur. Safe checkout preview.';

  @override
  String get shopReviewOrder => 'Review Order';

  @override
  String get shopCardDetails => 'Card Details · Visa, Mastercard or Meeza';

  @override
  String get shopCardNumber => 'Card Number';

  @override
  String get shopCardholderName => 'Cardholder Name';

  @override
  String get shopCardExpiry => 'Expires (MM/YY)';

  @override
  String get shopCardCvv => 'CVV';

  @override
  String get shopSelectWallet => 'Select Mobile Wallet Provider';

  @override
  String get shopWalletProvider => 'Wallet Provider';

  @override
  String get shopVodafoneCash => 'Vodafone Cash (فودافون كاش)';

  @override
  String get shopOrangeMoney => 'Orange Money (أورنج كاش)';

  @override
  String get shopEtisalatCash => 'Etisalat Cash (اتصالات كاش)';

  @override
  String get shopWePay => 'WE Pay (وي باي)';

  @override
  String get shopWalletOtp =>
      'You will receive an OTP request on your wallet upon order placement.';

  @override
  String get shopInstapayTransfer => 'InstaPay Egypt National Transfer';

  @override
  String get shopInstapayHandle => 'InstaPay IPA Handle or Mobile';

  @override
  String get shopInstapayHint => 'username@instapay';

  @override
  String get shopInstapayBody =>
      'Instant bank-to-bank settlement backed by the Central Bank of Egypt.';

  @override
  String get shopNbeInstallments => 'National Bank of Egypt Installments';

  @override
  String get shopInstallmentDuration => 'Choose installment duration:';

  @override
  String get shopZeroInterest => '0% Int';

  @override
  String get shopLowInterest => 'Low Int';

  @override
  String get shopEstimatedMonthly => 'Estimated monthly';

  @override
  String get shopFlexiblePayments => 'Flexible payments · ValU / BNPL';

  @override
  String get shopThreePayments => '3 Payments · 90 Days';

  @override
  String get shopFourPayments => '4 Payments · 120 Days';

  @override
  String get shopCashReminder =>
      'Please have the exact cash amount ready upon delivery for fastest handover.';

  @override
  String get shopOrderReview => 'Order Review';

  @override
  String get shopOrderReviewBody =>
      'Verify your order details before final confirmation';

  @override
  String get shopShippingAddress => 'Shipping Address';

  @override
  String get shopEdit => 'Edit';

  @override
  String get shopPayUponDelivery => 'Pay upon delivery in Egyptian Pounds';

  @override
  String get shopItemsSubtotal => 'Items Subtotal';

  @override
  String get shopPlacingOrder => 'Placing Order...';

  @override
  String get shopPlaceOrder => 'Place Order (Demo)';

  @override
  String get shopRequired => 'This field is required';

  @override
  String get shopPhoneRequired => 'Phone number is required';

  @override
  String get shopPhoneInvalid =>
      'Enter a valid Egyptian phone number (e.g. 01012345678)';

  @override
  String get shopEmailRequired => 'Email is required';

  @override
  String get shopEmailInvalid => 'Enter a valid email address';

  @override
  String get shopShippingStep => 'Shipping';

  @override
  String get shopPaymentStep => 'Payment';

  @override
  String get shopReviewStep => 'Review';

  @override
  String get shopOrderConfirmed => 'Order Confirmed';

  @override
  String get shopGearSecured => 'Your gear is secured';

  @override
  String get shopGearSecuredBody =>
      'We’ll test and securely pack your hardware before handing it to our verified courier.';

  @override
  String get shopConfirmed => 'Confirmed';

  @override
  String get shopQualityCheck => 'Quality check';

  @override
  String get shopDispatch => 'Dispatch';

  @override
  String get shopOrderOverview => 'Order overview';

  @override
  String get shopTotalAmount => 'Total amount';

  @override
  String get shopStatus => 'Status';

  @override
  String get shopProcessing => 'Processing';

  @override
  String get shopEstimatedDelivery => 'Estimated delivery';

  @override
  String get shopDeliveryEstimate => '2–3 business days';

  @override
  String get shopDeliveryAddress => 'DELIVERY ADDRESS';

  @override
  String get shopPurchasedHardware => 'Purchased hardware';

  @override
  String get shopEmailConfirmation => 'Confirmation sent to your email';

  @override
  String get shopTrackOrder => 'Track Order';

  @override
  String get shopContinueShopping => 'Continue Shopping';

  @override
  String get shopMyOrders => 'My Orders';

  @override
  String get shopOrderHistory => 'Order history';

  @override
  String get shopOrderHistoryBody =>
      'Track active shipments or revisit past purchases.';

  @override
  String get shopNoOrders => 'No orders here yet';

  @override
  String get shopNoOrdersBody =>
      'Orders matching this status will appear here.';

  @override
  String get shopAllOrders => 'All Orders';

  @override
  String get shopActive => 'Active';

  @override
  String get shopDelivered => 'Delivered';

  @override
  String get shopInTransit => 'In Transit';

  @override
  String get shopCancelled => 'Cancelled';

  @override
  String get shopOrderTotal => 'ORDER TOTAL';

  @override
  String get shopViewDetails => 'View details';

  @override
  String get shopOrderDetails => 'Order Details';

  @override
  String get shopCopyOrderNumber => 'Copy order number';

  @override
  String get shopOrderNumberCopied => 'Order number copied';

  @override
  String get shopTrackingTimeline => 'Tracking timeline';

  @override
  String get shopTrackingTimelineBody =>
      'The latest order milestones appear here.';

  @override
  String get shopItemsInOrder => 'Items in this order';

  @override
  String get shopDeliveryPayment => 'Delivery & payment';

  @override
  String get shopOrderHelp => 'Need help with this order?';

  @override
  String get shopOrderPlaced => 'Order placed';

  @override
  String get shopOrderCancelled => 'Order cancelled';

  @override
  String get shopOrderCancelledBody => 'This order will not be fulfilled';

  @override
  String get shopPaymentConfirmed => 'Payment confirmed';

  @override
  String get shopPaymentVerified => 'Payment details verified';

  @override
  String get shopPreparedShipment => 'Prepared for shipment';

  @override
  String get shopItemsPreparing => 'Your items are being prepared';

  @override
  String get shopPackedGearix => 'Packed by Gearix';

  @override
  String get shopTransit => 'In transit';

  @override
  String get shopPackageMoving =>
      'Your package is moving through the delivery network';

  @override
  String get shopCompleted => 'Completed';

  @override
  String get shopWaitingCourier => 'Waiting for courier pickup';

  @override
  String get shopPackageDelivered => 'Package delivered successfully';

  @override
  String get shopArrivalNotification => 'We will notify you when it arrives';

  @override
  String get shopPaymentMethodLower => 'Payment method';

  @override
  String get shopShippingAddressLower => 'Shipping address';

  @override
  String get shopTotalPaid => 'Total paid';

  @override
  String get shopCashDelivery => 'Cash on Delivery';

  @override
  String get shopCashDeliveryBody => 'Pay in cash when your order arrives';

  @override
  String get shopCreditDebit => 'Credit / Debit Card';

  @override
  String get shopCreditDebitBody => 'Visa, MasterCard, or Meeza (Demo Mode)';

  @override
  String get shopPhoneWallet => 'Phone Wallet';

  @override
  String get shopPhoneWalletBody => 'Vodafone Cash, Orange Money, Etisalat, WE';

  @override
  String get shopInstapay => 'InstaPay Egypt';

  @override
  String get shopInstapaySubtitle => 'Instant national transfer via IPA handle';

  @override
  String get shopNbe => 'NBE Installments';

  @override
  String get shopNbeBody => 'Up to 24 months via National Bank of Egypt';

  @override
  String get shopDivideDays => 'Divide by Days';

  @override
  String get shopDivideDaysBody => 'Split into 3 or 4 flexible payments';

  @override
  String get shopStandardDelivery => 'Standard Delivery';

  @override
  String get shopStandardDeliveryBody => '2–4 business days';

  @override
  String get shopExpressDelivery => 'Express Delivery';

  @override
  String get shopExpressDeliveryBody => 'Next business day';

  @override
  String shopCartTitle(int count) {
    return 'Cart ($count)';
  }

  @override
  String shopPromoApplied(String code) {
    return 'Promo code \"$code\" applied successfully!';
  }

  @override
  String shopAddedToCart(String name) {
    return '$name added to your cart';
  }

  @override
  String shopRemoved(String name) {
    return '$name removed';
  }

  @override
  String shopStockLimit(int count) {
    return 'Max available stock reached ($count)';
  }

  @override
  String shopReadyCheckout(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count items ready for checkout',
      one: '1 item ready for checkout',
    );
    return '$_temp0';
  }

  @override
  String shopPromoCode(String code) {
    return 'Promo: $code';
  }

  @override
  String shopSubtotalItems(int count) {
    return 'Subtotal ($count items)';
  }

  @override
  String shopWalletMobile(String provider) {
    return '$provider Mobile Number';
  }

  @override
  String shopMonths(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count months',
      one: '1 month',
    );
    return '$_temp0';
  }

  @override
  String shopMonthlyAmount(String amount) {
    return '$amount / month';
  }

  @override
  String shopSplitPayment(String amount, int count) {
    return 'Pay today $amount, remaining $count parts every 30 days without interest.';
  }

  @override
  String shopLocationEgypt(String city, String governorate) {
    return '$city, $governorate, Egypt';
  }

  @override
  String shopPhoneDelivery(String phone, String delivery) {
    return 'Phone: $phone • $delivery';
  }

  @override
  String shopCardEndingDemo(String digits) {
    return 'Card ending in $digits (Demo)';
  }

  @override
  String shopInstallmentMonths(int count) {
    return '$count months installment plan';
  }

  @override
  String shopInstallmentPayments(int count) {
    return '$count installment payments';
  }

  @override
  String shopOrderItems(int count) {
    return 'Order Items ($count)';
  }

  @override
  String shopQuantityPrice(int count, String price) {
    return 'Qty: $count × $price';
  }

  @override
  String shopDeliveryType(String type) {
    return 'Delivery ($type)';
  }

  @override
  String shopDiscountCode(String code) {
    return 'Promo Discount ($code)';
  }

  @override
  String shopStepTitle(int number, String title) {
    return 'Step $number, $title';
  }

  @override
  String shopStepOfThree(String number) {
    return 'STEP $number OF 3';
  }

  @override
  String shopOrderConfirmedSemantic(String number) {
    return 'Order $number confirmed successfully';
  }

  @override
  String shopOrderLines(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count lines',
      one: '1 line',
    );
    return '$_temp0';
  }

  @override
  String shopKeepOrder(String number) {
    return 'Keep $number for support and tracking.';
  }

  @override
  String shopOrdersCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count orders',
      one: '1 order',
    );
    return '$_temp0';
  }

  @override
  String shopOrderStats(int active, int delivered) {
    return '$active active • $delivered delivered';
  }

  @override
  String shopOrdersOnWay(int count) {
    return '$count on the way';
  }

  @override
  String shopFilterCount(String label, int count) {
    return '$label orders, $count';
  }

  @override
  String shopOrderDateItems(String date, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count items',
      one: '1 item',
    );
    return '$date • $_temp0';
  }

  @override
  String shopQuantity(int count) {
    return 'Quantity $count';
  }

  @override
  String shopMoreItems(int count) {
    return '+$count more items';
  }

  @override
  String shopPlacedDateItems(String date, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count items',
      one: '1 item',
    );
    return 'Placed $date • $_temp0';
  }

  @override
  String shopCardEnding(String digits) {
    return 'Credit card ending in $digits';
  }

  @override
  String get checkoutHosted =>
      'Enter your card details on Stripe after reviewing your Gearix quote.';

  @override
  String get checkoutPay => 'Continue to Stripe';

  @override
  String get checkoutUnavailable =>
      'Checkout is unavailable. Check your sign-in and connection.';

  @override
  String get checkoutReceived =>
      'Payment received. Fulfillment awaits confirmation.';

  @override
  String get checkoutPaid => 'Payment confirmed';

  @override
  String get checkoutPending => 'Awaiting payment confirmation';

  @override
  String get checkoutClosed => 'This order is closed.';

  @override
  String get checkoutRefresh => 'Refresh payment status';

  @override
  String get checkoutAttemptEnded =>
      'The payment attempt ended without a confirmed payment.';

  @override
  String get checkoutNeedsReview => 'Gearix is reviewing this payment.';

  @override
  String get adminRefundOrders => 'Refund management';

  @override
  String get adminRefundOrdersHint => 'Financial order review';

  @override
  String get refundPaymentFilter => 'Payment status';

  @override
  String get refundStateFilter => 'Refund status';

  @override
  String get refundAll => 'All';

  @override
  String get refundPaid => 'Paid';

  @override
  String get refundPartiallyRefunded => 'Partially refunded';

  @override
  String get refundRefunded => 'Refunded';

  @override
  String get refundReview => 'Requires review';

  @override
  String get refundPending => 'Refund pending';

  @override
  String get refundUnknown => 'Refund outcome unknown';

  @override
  String get refundNeedsReview => 'Refund needs review';

  @override
  String get refundNoOrders => 'No orders match these filters.';

  @override
  String get refundForbidden => 'You do not have financial refund access.';

  @override
  String get refundLoadError => 'Refund information could not be loaded.';

  @override
  String get refundDetails => 'Refund details';

  @override
  String get refundHistory => 'Refund history';

  @override
  String get refundCapacity => 'Refund capacity';

  @override
  String get refundCaptured => 'Original captured amount';

  @override
  String get refundAvailable => 'Available to refund';

  @override
  String get refundCharge => 'Original charge';

  @override
  String get refundStatus => 'Refund status';

  @override
  String get refundReason => 'Reason';

  @override
  String get refundCreated => 'Created';

  @override
  String get refundUpdated => 'Last updated';

  @override
  String get refundTimeline => 'Status history';

  @override
  String get refundDiagnostic => 'Diagnostic code';

  @override
  String get refundNoHistory => 'No refund requests recorded.';

  @override
  String get refundRequestAction => 'Request refund';

  @override
  String get refundApproveDispatch => 'Approve and dispatch';

  @override
  String get refundReconcile => 'Reconcile';

  @override
  String get refundResolveReview => 'Resolve review';

  @override
  String get refundAmount => 'Amount';

  @override
  String get refundReasonCategory => 'Reason category';

  @override
  String get refundReasonDetail => 'Reason details';

  @override
  String get refundConfirm => 'Confirm refund request';

  @override
  String get refundCancel => 'Cancel';

  @override
  String get refundSubmit => 'Submit request';

  @override
  String get refundSecondApproval =>
      'A different financial administrator must approve and dispatch this request.';

  @override
  String get refundStatusReserved => 'Reserved';

  @override
  String get refundStatusDispatching => 'Dispatching';

  @override
  String get refundStatusPending => 'Pending';

  @override
  String get refundStatusUnknown => 'Unknown';

  @override
  String get refundStatusSucceeded => 'Succeeded';

  @override
  String get refundStatusFailed => 'Failed';

  @override
  String get refundStatusCanceled => 'Canceled';

  @override
  String get refundStatusNeedsReview => 'Needs financial review';

  @override
  String get refundReasonCustomerCancellation => 'Customer cancellation';

  @override
  String get refundReasonDamaged => 'Damaged or defective';

  @override
  String get refundReasonWrongItem => 'Wrong item delivered';

  @override
  String get refundReasonShortage => 'Fulfillment shortage';

  @override
  String get refundReasonOvercharge => 'Overcharge or duplicate';

  @override
  String get refundReasonGoodwill => 'Goodwill adjustment';

  @override
  String get refundApprovalConflict =>
      'This action was not accepted. Check the request state and approval permissions.';

  @override
  String get refundRequestSubmitted =>
      'Refund request reserved for separate approval.';

  @override
  String get refundNoCapacity =>
      'Refund capacity is unavailable or requires review.';

  @override
  String get refundExternal => 'External provider refund — review required';

  @override
  String get refundConfirmAbsence => 'Confirm no provider refund exists';

  @override
  String get refundActionCompleted =>
      'Refund action completed. Confirm the current status below.';

  @override
  String get refundActiveRequestBlocksNew =>
      'An unresolved refund already reserves capacity. Reconcile or review that request first.';

  @override
  String get refundNoActivity => 'No refund activity';

  @override
  String get adminDashboard => 'Admin Dashboard';

  @override
  String get adminDashboardHint =>
      'Orders, payments, refunds, permissions & audit';

  @override
  String get adminOverview => 'Overview';

  @override
  String get adminOrdersTab => 'Orders';

  @override
  String get adminPermissionsTab => 'Permissions';

  @override
  String get adminAuditTab => 'Audit & Activity';

  @override
  String get adminTotalOrders => 'Total orders';

  @override
  String get adminPaidOrders => 'Paid orders';

  @override
  String get adminUnpaidOrders => 'Unpaid orders';

  @override
  String get adminPartiallyRefundedOrders => 'Partially refunded';

  @override
  String get adminRefundedOrders => 'Fully refunded';

  @override
  String get adminRequiresReviewOrders => 'Requires financial review';

  @override
  String get adminPendingRefundRequests => 'Pending refund requests';

  @override
  String get adminUnknownRefundRequests => 'Unknown refund requests';

  @override
  String get adminExternalNeedsReview => 'External refunds requiring review';

  @override
  String get adminRefundsDisabledBanner =>
      'Refund execution is disabled (Refunds:Enabled = false). Dashboard is running in read-only monitoring mode.';

  @override
  String get adminReadOnlyAuditBadge => 'Read-only financial audit';

  @override
  String get adminWriteEnabledBadge => 'Financial write enabled';

  @override
  String get adminOrderIdFilter => 'Order ID';

  @override
  String get adminCustomerFilter => 'Customer (name or email)';

  @override
  String get adminFulfillmentFilter => 'Fulfillment status';

  @override
  String get adminProviderFilter => 'Payment provider';

  @override
  String get adminDateFrom => 'From date';

  @override
  String get adminDateTo => 'To date';

  @override
  String get adminClearFilters => 'Clear filters';

  @override
  String get adminApplyFilters => 'Search';

  @override
  String get adminOrderInfo => 'Order information';

  @override
  String get adminCustomerInfo => 'Customer information';

  @override
  String get adminShippingInfo => 'Shipping address';

  @override
  String get adminItems => 'Order items';

  @override
  String get adminPaymentInfo => 'Payment attempts & transactions';

  @override
  String get adminPaymentAttempts => 'Payment attempts';

  @override
  String get adminPaymentTransactions => 'Transactions ledger';

  @override
  String get adminRefundInfo => 'Refund requests & external refunds';

  @override
  String get adminExternalRefunds => 'External Stripe refunds';

  @override
  String get adminNoExternalRefunds => 'No external provider refunds recorded.';

  @override
  String get adminNoAttempts => 'No payment attempts recorded.';

  @override
  String get adminNoTransactions => 'No payment transactions recorded.';

  @override
  String get adminRefundsDisabledNotice =>
      'Live refund creation and provider capacity verification are disabled while Refunds:Enabled is false.';

  @override
  String get adminPermissionsReadOnlyNotice =>
      'Permissions management is strictly read-only. Financial role assignment cannot be changed through the UI.';

  @override
  String get adminRegisteredAdmins => 'Registered administrative users';

  @override
  String get adminRoleMatrix => 'Role permissions matrix';

  @override
  String get adminEndpointPolicies => 'Endpoint authorization policies';

  @override
  String get adminCurrentActor => 'Authenticated administrator';

  @override
  String get adminAllowed => 'Allowed';

  @override
  String get adminForbidden => 'Forbidden';

  @override
  String get adminLockedOut => 'Locked out';

  @override
  String get adminActive => 'Active';

  @override
  String get adminAuditEmpty =>
      'No administrative or financial audit events found.';

  @override
  String get adminStorefront => 'Storefront';

  @override
  String get adminSignInRequired =>
      'Sign in with an authorized administrative account to open the dashboard.';

  @override
  String get adminUnpaid => 'Unpaid';

  @override
  String get adminPartiallyPaid => 'Partially paid';

  @override
  String get adminPaymentPlansTab => 'Payment plans';

  @override
  String get adminNoPaymentPlans => 'No payment plans found.';

  @override
  String get adminInstallments => 'installments';

  @override
  String get adminNotificationHistory => 'Notification history';

  @override
  String get adminNoNotifications => 'No notifications recorded.';

  @override
  String get adminNotificationAttempts => 'Attempts';

  @override
  String get adminResendNotification => 'Queue resend';

  @override
  String get adminNotificationQueued => 'Notification queued for delivery.';

  @override
  String get adminCancelPlan => 'Cancel payment plan';

  @override
  String get adminCancelReason => 'Reason (at least 10 characters)';
}
