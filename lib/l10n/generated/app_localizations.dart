import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;
import 'package:intl/intl.dart' as intl;

import 'app_localizations_ar.dart';
import 'app_localizations_en.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'generated/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations? of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations);
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegates.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        ...GlobalMaterialLocalizations.delegates,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('ar'),
    Locale('en'),
  ];

  /// No description provided for @ordersError.
  ///
  /// In en, this message translates to:
  /// **'Could not load your orders.'**
  String get ordersError;

  /// No description provided for @ordersRefresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh orders'**
  String get ordersRefresh;

  /// No description provided for @ordersFilterEmpty.
  ///
  /// In en, this message translates to:
  /// **'No matching orders'**
  String get ordersFilterEmpty;

  /// No description provided for @ordersPending.
  ///
  /// In en, this message translates to:
  /// **'Pending payment'**
  String get ordersPending;

  /// No description provided for @ordersExpired.
  ///
  /// In en, this message translates to:
  /// **'Expired'**
  String get ordersExpired;

  /// No description provided for @ordersShipped.
  ///
  /// In en, this message translates to:
  /// **'Shipped'**
  String get ordersShipped;

  /// No description provided for @ordersPayment.
  ///
  /// In en, this message translates to:
  /// **'Payment status'**
  String get ordersPayment;

  /// No description provided for @ordersUnpaid.
  ///
  /// In en, this message translates to:
  /// **'Unpaid'**
  String get ordersUnpaid;

  /// No description provided for @ordersPaid.
  ///
  /// In en, this message translates to:
  /// **'Paid'**
  String get ordersPaid;

  /// No description provided for @ordersPartial.
  ///
  /// In en, this message translates to:
  /// **'Partially paid'**
  String get ordersPartial;

  /// No description provided for @ordersRefunded.
  ///
  /// In en, this message translates to:
  /// **'Refunded'**
  String get ordersRefunded;

  /// No description provided for @ordersPartialRefund.
  ///
  /// In en, this message translates to:
  /// **'Partially refunded'**
  String get ordersPartialRefund;

  /// No description provided for @ordersReview.
  ///
  /// In en, this message translates to:
  /// **'Requires review'**
  String get ordersReview;

  /// No description provided for @ordersSignIn.
  ///
  /// In en, this message translates to:
  /// **'Sign in to view your orders.'**
  String get ordersSignIn;

  /// No description provided for @stripeReturned.
  ///
  /// In en, this message translates to:
  /// **'Back from checkout'**
  String get stripeReturned;

  /// No description provided for @stripeInterrupted.
  ///
  /// In en, this message translates to:
  /// **'Checkout interrupted'**
  String get stripeInterrupted;

  /// No description provided for @stripeMissing.
  ///
  /// In en, this message translates to:
  /// **'The checkout reference is missing or invalid.'**
  String get stripeMissing;

  /// No description provided for @stripeSuccessBody.
  ///
  /// In en, this message translates to:
  /// **'Gearix confirms payment through its backend after verifying Stripe’s payment notification. Returning here does not confirm payment.'**
  String get stripeSuccessBody;

  /// No description provided for @stripeCancelBody.
  ///
  /// In en, this message translates to:
  /// **'You left Stripe Checkout. This page cannot confirm that your order was cancelled or that reserved stock was released.'**
  String get stripeCancelBody;

  /// No description provided for @stripeReturnStore.
  ///
  /// In en, this message translates to:
  /// **'Return to store'**
  String get stripeReturnStore;

  /// No description provided for @coreLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading'**
  String get coreLoading;

  /// No description provided for @homeAssistant.
  ///
  /// In en, this message translates to:
  /// **'Gearix assistant'**
  String get homeAssistant;

  /// No description provided for @homePreviousItems.
  ///
  /// In en, this message translates to:
  /// **'Previous items'**
  String get homePreviousItems;

  /// No description provided for @homeNextItems.
  ///
  /// In en, this message translates to:
  /// **'Next items'**
  String get homeNextItems;

  /// No description provided for @acctSettings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get acctSettings;

  /// No description provided for @acctAppearance.
  ///
  /// In en, this message translates to:
  /// **'Appearance'**
  String get acctAppearance;

  /// No description provided for @acctAppearanceHint.
  ///
  /// In en, this message translates to:
  /// **'Choose how Gearix looks on this device.'**
  String get acctAppearanceHint;

  /// No description provided for @acctThemeMode.
  ///
  /// In en, this message translates to:
  /// **'Theme mode'**
  String get acctThemeMode;

  /// No description provided for @acctSystem.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get acctSystem;

  /// No description provided for @acctDark.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get acctDark;

  /// No description provided for @acctLight.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get acctLight;

  /// No description provided for @acctNotifications.
  ///
  /// In en, this message translates to:
  /// **'Notifications'**
  String get acctNotifications;

  /// No description provided for @acctNotificationsHint.
  ///
  /// In en, this message translates to:
  /// **'Control the alerts you receive.'**
  String get acctNotificationsHint;

  /// No description provided for @acctPushNotifications.
  ///
  /// In en, this message translates to:
  /// **'Push notifications'**
  String get acctPushNotifications;

  /// No description provided for @acctPushHint.
  ///
  /// In en, this message translates to:
  /// **'Hardware deals and Gearix news'**
  String get acctPushHint;

  /// No description provided for @acctOrderAlerts.
  ///
  /// In en, this message translates to:
  /// **'Order status alerts'**
  String get acctOrderAlerts;

  /// No description provided for @acctOrderAlertsHint.
  ///
  /// In en, this message translates to:
  /// **'Shipping and delivery updates'**
  String get acctOrderAlertsHint;

  /// No description provided for @acctPromotionalEmails.
  ///
  /// In en, this message translates to:
  /// **'Promotional emails'**
  String get acctPromotionalEmails;

  /// No description provided for @acctPromotionalHint.
  ///
  /// In en, this message translates to:
  /// **'Special discounts and coupons'**
  String get acctPromotionalHint;

  /// No description provided for @acctRegionDisplay.
  ///
  /// In en, this message translates to:
  /// **'Region & display'**
  String get acctRegionDisplay;

  /// No description provided for @acctLanguage.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get acctLanguage;

  /// No description provided for @acctCurrency.
  ///
  /// In en, this message translates to:
  /// **'Currency'**
  String get acctCurrency;

  /// No description provided for @acctCurrencyCode.
  ///
  /// In en, this message translates to:
  /// **'EGP'**
  String get acctCurrencyCode;

  /// No description provided for @acctLegalApp.
  ///
  /// In en, this message translates to:
  /// **'Legal & app'**
  String get acctLegalApp;

  /// No description provided for @acctTerms.
  ///
  /// In en, this message translates to:
  /// **'Terms of Service'**
  String get acctTerms;

  /// No description provided for @acctTermsBody.
  ///
  /// In en, this message translates to:
  /// **'By using Gearix, you agree to our purchase terms, official manufacturer warranty process, and returns within 14 days of delivery.'**
  String get acctTermsBody;

  /// No description provided for @acctPrivacy.
  ///
  /// In en, this message translates to:
  /// **'Privacy Policy'**
  String get acctPrivacy;

  /// No description provided for @acctPrivacyBody.
  ///
  /// In en, this message translates to:
  /// **'Gearix collects only the information required to securely deliver orders and improve your hardware shopping experience.'**
  String get acctPrivacyBody;

  /// No description provided for @acctVersion.
  ///
  /// In en, this message translates to:
  /// **'App version'**
  String get acctVersion;

  /// No description provided for @acctDone.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get acctDone;

  /// No description provided for @acctSignOutQuestion.
  ///
  /// In en, this message translates to:
  /// **'Sign out of Gearix?'**
  String get acctSignOutQuestion;

  /// No description provided for @acctSignOutHint.
  ///
  /// In en, this message translates to:
  /// **'Your cart stays on this device, and you can sign back in at any time.'**
  String get acctSignOutHint;

  /// No description provided for @acctStaySignedIn.
  ///
  /// In en, this message translates to:
  /// **'Stay signed in'**
  String get acctStaySignedIn;

  /// No description provided for @acctSignOut.
  ///
  /// In en, this message translates to:
  /// **'Sign out'**
  String get acctSignOut;

  /// No description provided for @acctSignOutButton.
  ///
  /// In en, this message translates to:
  /// **'Sign Out'**
  String get acctSignOutButton;

  /// No description provided for @acctMyAccount.
  ///
  /// In en, this message translates to:
  /// **'My Account'**
  String get acctMyAccount;

  /// No description provided for @acctOrders.
  ///
  /// In en, this message translates to:
  /// **'Orders'**
  String get acctOrders;

  /// No description provided for @acctAddresses.
  ///
  /// In en, this message translates to:
  /// **'Addresses'**
  String get acctAddresses;

  /// No description provided for @acctWishlist.
  ///
  /// In en, this message translates to:
  /// **'Wishlist'**
  String get acctWishlist;

  /// No description provided for @acctYourGearix.
  ///
  /// In en, this message translates to:
  /// **'Your Gearix'**
  String get acctYourGearix;

  /// No description provided for @acctYourGearixHint.
  ///
  /// In en, this message translates to:
  /// **'Orders, saved gear, and delivery details'**
  String get acctYourGearixHint;

  /// No description provided for @acctMyOrders.
  ///
  /// In en, this message translates to:
  /// **'My Orders'**
  String get acctMyOrders;

  /// No description provided for @acctMyOrdersHint.
  ///
  /// In en, this message translates to:
  /// **'History, tracking, and receipts'**
  String get acctMyOrdersHint;

  /// No description provided for @acctShippingAddresses.
  ///
  /// In en, this message translates to:
  /// **'Shipping Addresses'**
  String get acctShippingAddresses;

  /// No description provided for @acctShippingAddressesHint.
  ///
  /// In en, this message translates to:
  /// **'Saved delivery locations'**
  String get acctShippingAddressesHint;

  /// No description provided for @acctFavorites.
  ///
  /// In en, this message translates to:
  /// **'Favorites & Wishlist'**
  String get acctFavorites;

  /// No description provided for @acctFavoritesHint.
  ///
  /// In en, this message translates to:
  /// **'Hardware saved for later'**
  String get acctFavoritesHint;

  /// No description provided for @acctSupportPreferences.
  ///
  /// In en, this message translates to:
  /// **'Support & preferences'**
  String get acctSupportPreferences;

  /// No description provided for @acctSettingsHint.
  ///
  /// In en, this message translates to:
  /// **'Theme and notification preferences'**
  String get acctSettingsHint;

  /// No description provided for @acctAbout.
  ///
  /// In en, this message translates to:
  /// **'About Gearix'**
  String get acctAbout;

  /// No description provided for @acctAboutHint.
  ///
  /// In en, this message translates to:
  /// **'Our promise and hardware guarantee'**
  String get acctAboutHint;

  /// No description provided for @acctContact.
  ///
  /// In en, this message translates to:
  /// **'Contact Support'**
  String get acctContact;

  /// No description provided for @acctContactHint.
  ///
  /// In en, this message translates to:
  /// **'Talk to our hardware specialists'**
  String get acctContactHint;

  /// No description provided for @acctProfileInitials.
  ///
  /// In en, this message translates to:
  /// **'Profile initials G C'**
  String get acctProfileInitials;

  /// No description provided for @acctVerifiedMember.
  ///
  /// In en, this message translates to:
  /// **'Verified member'**
  String get acctVerifiedMember;

  /// No description provided for @acctEditProfile.
  ///
  /// In en, this message translates to:
  /// **'Edit profile'**
  String get acctEditProfile;

  /// No description provided for @acctEditProfileTitle.
  ///
  /// In en, this message translates to:
  /// **'Edit Profile'**
  String get acctEditProfileTitle;

  /// No description provided for @acctProtectedAccount.
  ///
  /// In en, this message translates to:
  /// **'Protected Gearix account'**
  String get acctProtectedAccount;

  /// No description provided for @acctProtectedAccountHint.
  ///
  /// In en, this message translates to:
  /// **'Secure checkout and official warranty records'**
  String get acctProtectedAccountHint;

  /// No description provided for @acctDefaultAddressUpdated.
  ///
  /// In en, this message translates to:
  /// **'Default delivery address updated'**
  String get acctDefaultAddressUpdated;

  /// No description provided for @acctUndo.
  ///
  /// In en, this message translates to:
  /// **'Undo'**
  String get acctUndo;

  /// No description provided for @acctNoAddresses.
  ///
  /// In en, this message translates to:
  /// **'No saved addresses'**
  String get acctNoAddresses;

  /// No description provided for @acctNoAddressesHint.
  ///
  /// In en, this message translates to:
  /// **'Add a delivery address now for a faster checkout later.'**
  String get acctNoAddressesHint;

  /// No description provided for @acctAddAddress.
  ///
  /// In en, this message translates to:
  /// **'Add Address'**
  String get acctAddAddress;

  /// No description provided for @acctDeliveryDestinations.
  ///
  /// In en, this message translates to:
  /// **'Delivery destinations'**
  String get acctDeliveryDestinations;

  /// No description provided for @acctDefaultCheckoutHint.
  ///
  /// In en, this message translates to:
  /// **'Your default address is preselected at checkout.'**
  String get acctDefaultCheckoutHint;

  /// No description provided for @acctAddNewAddress.
  ///
  /// In en, this message translates to:
  /// **'Add New Address'**
  String get acctAddNewAddress;

  /// No description provided for @acctAddDeliveryAddress.
  ///
  /// In en, this message translates to:
  /// **'Add delivery address'**
  String get acctAddDeliveryAddress;

  /// No description provided for @acctDeliveryCalculationHint.
  ///
  /// In en, this message translates to:
  /// **'Used to calculate delivery at checkout'**
  String get acctDeliveryCalculationHint;

  /// No description provided for @acctAddressLabel.
  ///
  /// In en, this message translates to:
  /// **'Address label'**
  String get acctAddressLabel;

  /// No description provided for @acctAddressLabelHint.
  ///
  /// In en, this message translates to:
  /// **'Home, Office, or another label'**
  String get acctAddressLabelHint;

  /// No description provided for @acctRecipientName.
  ///
  /// In en, this message translates to:
  /// **'Recipient name'**
  String get acctRecipientName;

  /// No description provided for @acctPhoneNumber.
  ///
  /// In en, this message translates to:
  /// **'Phone number'**
  String get acctPhoneNumber;

  /// No description provided for @acctEgyptPhoneError.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid Egyptian phone number'**
  String get acctEgyptPhoneError;

  /// No description provided for @acctGovernorate.
  ///
  /// In en, this message translates to:
  /// **'Governorate'**
  String get acctGovernorate;

  /// No description provided for @acctCityDistrict.
  ///
  /// In en, this message translates to:
  /// **'City / District'**
  String get acctCityDistrict;

  /// No description provided for @acctStreetBuilding.
  ///
  /// In en, this message translates to:
  /// **'Street and building'**
  String get acctStreetBuilding;

  /// No description provided for @acctFloorApartment.
  ///
  /// In en, this message translates to:
  /// **'Floor / Apartment (optional)'**
  String get acctFloorApartment;

  /// No description provided for @acctSaveAddress.
  ///
  /// In en, this message translates to:
  /// **'Save Address'**
  String get acctSaveAddress;

  /// No description provided for @acctDefault.
  ///
  /// In en, this message translates to:
  /// **'Default'**
  String get acctDefault;

  /// No description provided for @acctMakeDefault.
  ///
  /// In en, this message translates to:
  /// **'Make default'**
  String get acctMakeDefault;

  /// No description provided for @acctSelectedAtCheckout.
  ///
  /// In en, this message translates to:
  /// **'Selected at checkout'**
  String get acctSelectedAtCheckout;

  /// No description provided for @acctRequired.
  ///
  /// In en, this message translates to:
  /// **'This field is required'**
  String get acctRequired;

  /// No description provided for @acctProfileSaved.
  ///
  /// In en, this message translates to:
  /// **'Profile information updated successfully'**
  String get acctProfileSaved;

  /// No description provided for @acctPersonalDetails.
  ///
  /// In en, this message translates to:
  /// **'Personal details'**
  String get acctPersonalDetails;

  /// No description provided for @acctPersonalDetailsHint.
  ///
  /// In en, this message translates to:
  /// **'Keep your contact and delivery information current.'**
  String get acctPersonalDetailsHint;

  /// No description provided for @acctFullName.
  ///
  /// In en, this message translates to:
  /// **'Full name'**
  String get acctFullName;

  /// No description provided for @acctFullNameError.
  ///
  /// In en, this message translates to:
  /// **'Enter your full name'**
  String get acctFullNameError;

  /// No description provided for @acctEmailAddress.
  ///
  /// In en, this message translates to:
  /// **'Email address'**
  String get acctEmailAddress;

  /// No description provided for @acctEmailError.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid email address'**
  String get acctEmailError;

  /// No description provided for @acctPhoneError.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid phone number'**
  String get acctPhoneError;

  /// No description provided for @acctCityRegion.
  ///
  /// In en, this message translates to:
  /// **'City / Region'**
  String get acctCityRegion;

  /// No description provided for @acctCityRegionError.
  ///
  /// In en, this message translates to:
  /// **'Enter your city or region'**
  String get acctCityRegionError;

  /// No description provided for @acctSaveChanges.
  ///
  /// In en, this message translates to:
  /// **'Save Changes'**
  String get acctSaveChanges;

  /// No description provided for @acctChangePhoto.
  ///
  /// In en, this message translates to:
  /// **'Change profile photo'**
  String get acctChangePhoto;

  /// No description provided for @acctPhotoComingSoon.
  ///
  /// In en, this message translates to:
  /// **'Profile photo selection is coming soon.'**
  String get acctPhotoComingSoon;

  /// No description provided for @acctVerifiedAccount.
  ///
  /// In en, this message translates to:
  /// **'Verified account'**
  String get acctVerifiedAccount;

  /// No description provided for @acctPersonalPrivacy.
  ///
  /// In en, this message translates to:
  /// **'Your personal details are used only for secure checkout and delivery.'**
  String get acctPersonalPrivacy;

  /// No description provided for @acctGenuineProducts.
  ///
  /// In en, this message translates to:
  /// **'100% genuine products'**
  String get acctGenuineProducts;

  /// No description provided for @acctGenuineProductsHint.
  ///
  /// In en, this message translates to:
  /// **'Sourced from authorized distributors with official manufacturer warranty.'**
  String get acctGenuineProductsHint;

  /// No description provided for @acctFastDelivery.
  ///
  /// In en, this message translates to:
  /// **'Fast, secure delivery'**
  String get acctFastDelivery;

  /// No description provided for @acctFastDeliveryHint.
  ///
  /// In en, this message translates to:
  /// **'Reliable door-to-door delivery across Cairo, Giza, and every governorate.'**
  String get acctFastDeliveryHint;

  /// No description provided for @acctExpertSupport.
  ///
  /// In en, this message translates to:
  /// **'Expert technical support'**
  String get acctExpertSupport;

  /// No description provided for @acctExpertSupportHint.
  ///
  /// In en, this message translates to:
  /// **'Hardware specialists help you choose compatible parts and the right setup.'**
  String get acctExpertSupportHint;

  /// No description provided for @acctReturnGuarantee.
  ///
  /// In en, this message translates to:
  /// **'14-day return guarantee'**
  String get acctReturnGuarantee;

  /// No description provided for @acctReturnGuaranteeHint.
  ///
  /// In en, this message translates to:
  /// **'Straightforward replacement or refund support for eligible defective items.'**
  String get acctReturnGuaranteeHint;

  /// No description provided for @acctPromise.
  ///
  /// In en, this message translates to:
  /// **'The Gearix promise'**
  String get acctPromise;

  /// No description provided for @acctPromiseHint.
  ///
  /// In en, this message translates to:
  /// **'Premium hardware backed by people who understand it.'**
  String get acctPromiseHint;

  /// No description provided for @acctBuiltForEnthusiasts.
  ///
  /// In en, this message translates to:
  /// **'Built for hardware enthusiasts'**
  String get acctBuiltForEnthusiasts;

  /// No description provided for @acctBuiltForEnthusiastsHint.
  ///
  /// In en, this message translates to:
  /// **'Every product page, checkout step, and support channel is designed to make complex hardware decisions feel clear.'**
  String get acctBuiltForEnthusiastsHint;

  /// No description provided for @acctAboutVersion.
  ///
  /// In en, this message translates to:
  /// **'Gearix  •  Version 1.0.0'**
  String get acctAboutVersion;

  /// No description provided for @acctCopyright.
  ///
  /// In en, this message translates to:
  /// **'© 2026 Gearix Technology Systems S.A.E.\nAll rights reserved.'**
  String get acctCopyright;

  /// No description provided for @acctHardwareTitle.
  ///
  /// In en, this message translates to:
  /// **'GEARIX HARDWARE'**
  String get acctHardwareTitle;

  /// No description provided for @acctTrustedDestination.
  ///
  /// In en, this message translates to:
  /// **'Your trusted destination for premium computing and technology hardware in Egypt.'**
  String get acctTrustedDestination;

  /// No description provided for @acctEgyptianSpecialists.
  ///
  /// In en, this message translates to:
  /// **'Egyptian hardware specialists'**
  String get acctEgyptianSpecialists;

  /// No description provided for @acctMessageSuccess.
  ///
  /// In en, this message translates to:
  /// **'Message sent. Our support team will contact you shortly.'**
  String get acctMessageSuccess;

  /// No description provided for @acctRealExperts.
  ///
  /// In en, this message translates to:
  /// **'Hardware help from real experts'**
  String get acctRealExperts;

  /// No description provided for @acctRealExpertsHint.
  ///
  /// In en, this message translates to:
  /// **'Tell us what you are building, buying, or troubleshooting. We usually reply within one business day.'**
  String get acctRealExpertsHint;

  /// No description provided for @acctDirectChannels.
  ///
  /// In en, this message translates to:
  /// **'Direct channels'**
  String get acctDirectChannels;

  /// No description provided for @acctCopyHint.
  ///
  /// In en, this message translates to:
  /// **'Tap a detail to copy it.'**
  String get acctCopyHint;

  /// No description provided for @acctPhone.
  ///
  /// In en, this message translates to:
  /// **'Phone'**
  String get acctPhone;

  /// No description provided for @acctEmail.
  ///
  /// In en, this message translates to:
  /// **'Email'**
  String get acctEmail;

  /// No description provided for @acctSupportHours.
  ///
  /// In en, this message translates to:
  /// **'Support hours'**
  String get acctSupportHours;

  /// No description provided for @acctSupportHoursValue.
  ///
  /// In en, this message translates to:
  /// **'Saturday – Thursday\n9:00 AM – 9:00 PM'**
  String get acctSupportHoursValue;

  /// No description provided for @acctSendMessageTitle.
  ///
  /// In en, this message translates to:
  /// **'Send a message'**
  String get acctSendMessageTitle;

  /// No description provided for @acctIncludeOrderNumber.
  ///
  /// In en, this message translates to:
  /// **'Include an order number when your question is order-related.'**
  String get acctIncludeOrderNumber;

  /// No description provided for @acctName.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get acctName;

  /// No description provided for @acctNameError.
  ///
  /// In en, this message translates to:
  /// **'Enter your name'**
  String get acctNameError;

  /// No description provided for @acctTopic.
  ///
  /// In en, this message translates to:
  /// **'Topic'**
  String get acctTopic;

  /// No description provided for @acctProductInquiry.
  ///
  /// In en, this message translates to:
  /// **'Product Inquiry'**
  String get acctProductInquiry;

  /// No description provided for @acctOrderStatus.
  ///
  /// In en, this message translates to:
  /// **'Order Status'**
  String get acctOrderStatus;

  /// No description provided for @acctWarrantyReturns.
  ///
  /// In en, this message translates to:
  /// **'Warranty & Returns'**
  String get acctWarrantyReturns;

  /// No description provided for @acctTechnicalSupport.
  ///
  /// In en, this message translates to:
  /// **'Technical Support'**
  String get acctTechnicalSupport;

  /// No description provided for @acctHowCanWeHelp.
  ///
  /// In en, this message translates to:
  /// **'How can we help?'**
  String get acctHowCanWeHelp;

  /// No description provided for @acctMessageDetailError.
  ///
  /// In en, this message translates to:
  /// **'Please add a little more detail'**
  String get acctMessageDetailError;

  /// No description provided for @acctMessageSent.
  ///
  /// In en, this message translates to:
  /// **'Message Sent'**
  String get acctMessageSent;

  /// No description provided for @acctSendMessage.
  ///
  /// In en, this message translates to:
  /// **'Send Message'**
  String get acctSendMessage;

  /// No description provided for @authWelcomeBack.
  ///
  /// In en, this message translates to:
  /// **'Welcome back'**
  String get authWelcomeBack;

  /// No description provided for @authSignInHint.
  ///
  /// In en, this message translates to:
  /// **'Sign in to continue shopping with Gearix'**
  String get authSignInHint;

  /// No description provided for @authPassword.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get authPassword;

  /// No description provided for @authPasswordHint.
  ///
  /// In en, this message translates to:
  /// **'Enter your password'**
  String get authPasswordHint;

  /// No description provided for @authShowPassword.
  ///
  /// In en, this message translates to:
  /// **'Show password'**
  String get authShowPassword;

  /// No description provided for @authHidePassword.
  ///
  /// In en, this message translates to:
  /// **'Hide password'**
  String get authHidePassword;

  /// No description provided for @authPasswordError.
  ///
  /// In en, this message translates to:
  /// **'Enter at least 6 characters'**
  String get authPasswordError;

  /// No description provided for @authForgotPasswordLink.
  ///
  /// In en, this message translates to:
  /// **'Forgot password?'**
  String get authForgotPasswordLink;

  /// No description provided for @authSignIn.
  ///
  /// In en, this message translates to:
  /// **'Sign in'**
  String get authSignIn;

  /// No description provided for @authOrContinueWith.
  ///
  /// In en, this message translates to:
  /// **'or continue with'**
  String get authOrContinueWith;

  /// No description provided for @authNoAccount.
  ///
  /// In en, this message translates to:
  /// **'Don\'t have an account?'**
  String get authNoAccount;

  /// No description provided for @authSignUp.
  ///
  /// In en, this message translates to:
  /// **'Sign up'**
  String get authSignUp;

  /// No description provided for @authGuest.
  ///
  /// In en, this message translates to:
  /// **'Continue as guest'**
  String get authGuest;

  /// No description provided for @authAcceptTermsError.
  ///
  /// In en, this message translates to:
  /// **'Please accept the terms to continue.'**
  String get authAcceptTermsError;

  /// No description provided for @authCreateAccount.
  ///
  /// In en, this message translates to:
  /// **'Create account'**
  String get authCreateAccount;

  /// No description provided for @authCreateAccountHint.
  ///
  /// In en, this message translates to:
  /// **'Join Gearix and find your next setup'**
  String get authCreateAccountHint;

  /// No description provided for @authPasswordMinimum.
  ///
  /// In en, this message translates to:
  /// **'At least 6 characters'**
  String get authPasswordMinimum;

  /// No description provided for @authTermsConsent.
  ///
  /// In en, this message translates to:
  /// **'I agree to the Terms of Service and Privacy Policy'**
  String get authTermsConsent;

  /// No description provided for @authAlreadyHaveAccount.
  ///
  /// In en, this message translates to:
  /// **'Already have an account?'**
  String get authAlreadyHaveAccount;

  /// No description provided for @authForgotPassword.
  ///
  /// In en, this message translates to:
  /// **'Forgot password'**
  String get authForgotPassword;

  /// No description provided for @authForgotPasswordHint.
  ///
  /// In en, this message translates to:
  /// **'We\'ll send a verification code to your email'**
  String get authForgotPasswordHint;

  /// No description provided for @authSendCode.
  ///
  /// In en, this message translates to:
  /// **'Send code'**
  String get authSendCode;

  /// No description provided for @authVerification.
  ///
  /// In en, this message translates to:
  /// **'Verification'**
  String get authVerification;

  /// No description provided for @authCodeSemantics.
  ///
  /// In en, this message translates to:
  /// **'Four digit verification code'**
  String get authCodeSemantics;

  /// No description provided for @authVerify.
  ///
  /// In en, this message translates to:
  /// **'Verify'**
  String get authVerify;

  /// No description provided for @authCodeSent.
  ///
  /// In en, this message translates to:
  /// **'A new mock code was sent.'**
  String get authCodeSent;

  /// No description provided for @authResendCode.
  ///
  /// In en, this message translates to:
  /// **'Didn\'t receive a code? Resend'**
  String get authResendCode;

  /// No description provided for @authNewPassword.
  ///
  /// In en, this message translates to:
  /// **'New password'**
  String get authNewPassword;

  /// No description provided for @authNewPasswordHint.
  ///
  /// In en, this message translates to:
  /// **'Choose a secure password for your account'**
  String get authNewPasswordHint;

  /// No description provided for @authConfirmPassword.
  ///
  /// In en, this message translates to:
  /// **'Confirm password'**
  String get authConfirmPassword;

  /// No description provided for @authShowPasswordConfirmation.
  ///
  /// In en, this message translates to:
  /// **'Show password confirmation'**
  String get authShowPasswordConfirmation;

  /// No description provided for @authHidePasswordConfirmation.
  ///
  /// In en, this message translates to:
  /// **'Hide password confirmation'**
  String get authHidePasswordConfirmation;

  /// No description provided for @authPasswordMismatch.
  ///
  /// In en, this message translates to:
  /// **'Passwords do not match'**
  String get authPasswordMismatch;

  /// No description provided for @authSavePassword.
  ///
  /// In en, this message translates to:
  /// **'Save password'**
  String get authSavePassword;

  /// No description provided for @authBack.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get authBack;

  /// No description provided for @authBuildTitle.
  ///
  /// In en, this message translates to:
  /// **'POWER YOUR NEXT BUILD'**
  String get authBuildTitle;

  /// No description provided for @authBuildHint.
  ///
  /// In en, this message translates to:
  /// **'Premium hardware, expert support, and secure shopping in one place.'**
  String get authBuildHint;

  /// No description provided for @authGoogle.
  ///
  /// In en, this message translates to:
  /// **'Google'**
  String get authGoogle;

  /// No description provided for @authFacebook.
  ///
  /// In en, this message translates to:
  /// **'Facebook'**
  String get authFacebook;

  /// No description provided for @authEmailError.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid email'**
  String get authEmailError;

  /// No description provided for @authFullNameRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter your first and last name'**
  String get authFullNameRequired;

  /// No description provided for @authPhoneInvalid.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid Egyptian mobile number or leave this field blank'**
  String get authPhoneInvalid;

  /// No description provided for @authPasswordRequirements.
  ///
  /// In en, this message translates to:
  /// **'Use at least 6 characters with uppercase, lowercase, a number, and a symbol'**
  String get authPasswordRequirements;

  /// No description provided for @authInvalidCredentials.
  ///
  /// In en, this message translates to:
  /// **'The email or password is incorrect'**
  String get authInvalidCredentials;

  /// No description provided for @authDuplicateAccount.
  ///
  /// In en, this message translates to:
  /// **'An account already exists for these details'**
  String get authDuplicateAccount;

  /// No description provided for @authServerValidation.
  ///
  /// In en, this message translates to:
  /// **'Check the entered information and try again'**
  String get authServerValidation;

  /// No description provided for @authRegistrationSuccess.
  ///
  /// In en, this message translates to:
  /// **'Account created. Sign in to continue'**
  String get authRegistrationSuccess;

  /// No description provided for @authLogoutFailed.
  ///
  /// In en, this message translates to:
  /// **'The saved session could not be cleared. Please retry'**
  String get authLogoutFailed;

  /// No description provided for @authNetworkFailure.
  ///
  /// In en, this message translates to:
  /// **'Could not reach Gearix. Check your connection and try again'**
  String get authNetworkFailure;

  /// No description provided for @authTimeout.
  ///
  /// In en, this message translates to:
  /// **'The request timed out. Please try again'**
  String get authTimeout;

  /// No description provided for @authProviderUnavailable.
  ///
  /// In en, this message translates to:
  /// **'This sign-in provider is not configured on this build'**
  String get authProviderUnavailable;

  /// No description provided for @authRequestFailed.
  ///
  /// In en, this message translates to:
  /// **'Authentication could not be completed. Please try again'**
  String get authRequestFailed;

  /// No description provided for @authYourEmail.
  ///
  /// In en, this message translates to:
  /// **'your email'**
  String get authYourEmail;

  /// No description provided for @acctThemeSemantics.
  ///
  /// In en, this message translates to:
  /// **'{theme} theme'**
  String acctThemeSemantics(String theme);

  /// No description provided for @acctAddressRemoved.
  ///
  /// In en, this message translates to:
  /// **'{label} address removed'**
  String acctAddressRemoved(String label);

  /// No description provided for @acctDeleteAddress.
  ///
  /// In en, this message translates to:
  /// **'Delete {label} address'**
  String acctDeleteAddress(String label);

  /// No description provided for @acctCopied.
  ///
  /// In en, this message translates to:
  /// **'{label} copied to clipboard'**
  String acctCopied(String label);

  /// No description provided for @authCodeDestination.
  ///
  /// In en, this message translates to:
  /// **'Enter the 4-digit code sent to {destination}'**
  String authCodeDestination(String destination);

  /// No description provided for @acctEnglish.
  ///
  /// In en, this message translates to:
  /// **'English'**
  String get acctEnglish;

  /// No description provided for @acctArabic.
  ///
  /// In en, this message translates to:
  /// **'العربية'**
  String get acctArabic;

  /// No description provided for @acctHomeLabel.
  ///
  /// In en, this message translates to:
  /// **'Home'**
  String get acctHomeLabel;

  /// No description provided for @catHardwareCatalog.
  ///
  /// In en, this message translates to:
  /// **'Hardware Catalog'**
  String get catHardwareCatalog;

  /// No description provided for @catView.
  ///
  /// In en, this message translates to:
  /// **'VIEW'**
  String get catView;

  /// No description provided for @catViewCart.
  ///
  /// In en, this message translates to:
  /// **'VIEW CART'**
  String get catViewCart;

  /// No description provided for @catAllGear.
  ///
  /// In en, this message translates to:
  /// **'All gear'**
  String get catAllGear;

  /// No description provided for @catFilterHardware.
  ///
  /// In en, this message translates to:
  /// **'Filter Hardware'**
  String get catFilterHardware;

  /// No description provided for @catReset.
  ///
  /// In en, this message translates to:
  /// **'Reset'**
  String get catReset;

  /// No description provided for @catCategory.
  ///
  /// In en, this message translates to:
  /// **'Category'**
  String get catCategory;

  /// No description provided for @catAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get catAll;

  /// No description provided for @catSortBy.
  ///
  /// In en, this message translates to:
  /// **'Sort by'**
  String get catSortBy;

  /// No description provided for @catPriceRange.
  ///
  /// In en, this message translates to:
  /// **'Price range'**
  String get catPriceRange;

  /// No description provided for @catInStockOnly.
  ///
  /// In en, this message translates to:
  /// **'In-stock products only'**
  String get catInStockOnly;

  /// No description provided for @catBack.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get catBack;

  /// No description provided for @catSearchHint.
  ///
  /// In en, this message translates to:
  /// **'Search hardware, laptops, GPUs...'**
  String get catSearchHint;

  /// No description provided for @catFilterActive.
  ///
  /// In en, this message translates to:
  /// **'Filter products, filters active'**
  String get catFilterActive;

  /// No description provided for @catFilterProducts.
  ///
  /// In en, this message translates to:
  /// **'Filter products'**
  String get catFilterProducts;

  /// No description provided for @catClearSearch.
  ///
  /// In en, this message translates to:
  /// **'Clear search'**
  String get catClearSearch;

  /// No description provided for @catSubmitSearch.
  ///
  /// In en, this message translates to:
  /// **'Submit search'**
  String get catSubmitSearch;

  /// No description provided for @catNoProducts.
  ///
  /// In en, this message translates to:
  /// **'No products found'**
  String get catNoProducts;

  /// No description provided for @catNoProductsMessage.
  ///
  /// In en, this message translates to:
  /// **'Try another search or adjust your filters.'**
  String get catNoProductsMessage;

  /// No description provided for @catNoCategoryProductsTitle.
  ///
  /// In en, this message translates to:
  /// **'No products in this category yet'**
  String get catNoCategoryProductsTitle;

  /// No description provided for @catNoCategoryProductsMessage.
  ///
  /// In en, this message translates to:
  /// **'Try another category or browse All Gear.'**
  String get catNoCategoryProductsMessage;

  /// No description provided for @catFavorites.
  ///
  /// In en, this message translates to:
  /// **'Favorites'**
  String get catFavorites;

  /// No description provided for @catNoFavorites.
  ///
  /// In en, this message translates to:
  /// **'No favorites yet'**
  String get catNoFavorites;

  /// No description provided for @catNoFavoritesMessage.
  ///
  /// In en, this message translates to:
  /// **'Tap the heart on a product to keep it close at hand.'**
  String get catNoFavoritesMessage;

  /// No description provided for @catRemoveFavorite.
  ///
  /// In en, this message translates to:
  /// **'Remove from favorites'**
  String get catRemoveFavorite;

  /// No description provided for @catAddFavorite.
  ///
  /// In en, this message translates to:
  /// **'Add to favorites'**
  String get catAddFavorite;

  /// No description provided for @catSavedFavorite.
  ///
  /// In en, this message translates to:
  /// **'Saved to your favorites'**
  String get catSavedFavorite;

  /// No description provided for @catRemovedFavorite.
  ///
  /// In en, this message translates to:
  /// **'Removed from favorites'**
  String get catRemovedFavorite;

  /// No description provided for @catUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Currently unavailable'**
  String get catUnavailable;

  /// No description provided for @catUnavailableButton.
  ///
  /// In en, this message translates to:
  /// **'UNAVAILABLE'**
  String get catUnavailableButton;

  /// No description provided for @catAdded.
  ///
  /// In en, this message translates to:
  /// **'ADDED'**
  String get catAdded;

  /// No description provided for @catAddToCart.
  ///
  /// In en, this message translates to:
  /// **'Add to Cart'**
  String get catAddToCart;

  /// No description provided for @catAddToCartButton.
  ///
  /// In en, this message translates to:
  /// **'ADD TO CART'**
  String get catAddToCartButton;

  /// No description provided for @catOutOfStock.
  ///
  /// In en, this message translates to:
  /// **'Out of Stock'**
  String get catOutOfStock;

  /// No description provided for @catCartStockUpdated.
  ///
  /// In en, this message translates to:
  /// **'Cart updated with available stock'**
  String get catCartStockUpdated;

  /// No description provided for @catOverview.
  ///
  /// In en, this message translates to:
  /// **'Hardware Overview'**
  String get catOverview;

  /// No description provided for @detailsTypeCpu.
  ///
  /// In en, this message translates to:
  /// **'Processor'**
  String get detailsTypeCpu;

  /// No description provided for @detailsTypeGpu.
  ///
  /// In en, this message translates to:
  /// **'Graphics card'**
  String get detailsTypeGpu;

  /// No description provided for @detailsTypeLaptop.
  ///
  /// In en, this message translates to:
  /// **'Laptop'**
  String get detailsTypeLaptop;

  /// No description provided for @detailsTypeRam.
  ///
  /// In en, this message translates to:
  /// **'Memory'**
  String get detailsTypeRam;

  /// No description provided for @detailsTypeStorage.
  ///
  /// In en, this message translates to:
  /// **'Storage'**
  String get detailsTypeStorage;

  /// No description provided for @detailsTypeMotherboard.
  ///
  /// In en, this message translates to:
  /// **'Motherboard'**
  String get detailsTypeMotherboard;

  /// No description provided for @detailsTypePsu.
  ///
  /// In en, this message translates to:
  /// **'Power supply'**
  String get detailsTypePsu;

  /// No description provided for @detailsTypeCooling.
  ///
  /// In en, this message translates to:
  /// **'CPU cooling'**
  String get detailsTypeCooling;

  /// No description provided for @detailsTypeOther.
  ///
  /// In en, this message translates to:
  /// **'Hardware'**
  String get detailsTypeOther;

  /// No description provided for @detailsSpecsProcessor.
  ///
  /// In en, this message translates to:
  /// **'Processor specifications'**
  String get detailsSpecsProcessor;

  /// No description provided for @detailsSpecsGraphics.
  ///
  /// In en, this message translates to:
  /// **'Graphics specifications'**
  String get detailsSpecsGraphics;

  /// No description provided for @detailsSpecsMemory.
  ///
  /// In en, this message translates to:
  /// **'Memory specifications'**
  String get detailsSpecsMemory;

  /// No description provided for @detailsSpecsStorage.
  ///
  /// In en, this message translates to:
  /// **'Storage specifications'**
  String get detailsSpecsStorage;

  /// No description provided for @detailsSpecsMotherboard.
  ///
  /// In en, this message translates to:
  /// **'Motherboard specifications'**
  String get detailsSpecsMotherboard;

  /// No description provided for @detailsSpecsPower.
  ///
  /// In en, this message translates to:
  /// **'Power specifications'**
  String get detailsSpecsPower;

  /// No description provided for @detailsSpecsCooling.
  ///
  /// In en, this message translates to:
  /// **'Cooling specifications'**
  String get detailsSpecsCooling;

  /// No description provided for @detailsSpecsGeneric.
  ///
  /// In en, this message translates to:
  /// **'Specifications'**
  String get detailsSpecsGeneric;

  /// No description provided for @detailsSpecCores.
  ///
  /// In en, this message translates to:
  /// **'Cores'**
  String get detailsSpecCores;

  /// No description provided for @detailsSpecThreads.
  ///
  /// In en, this message translates to:
  /// **'Threads'**
  String get detailsSpecThreads;

  /// No description provided for @detailsSpecArchitecture.
  ///
  /// In en, this message translates to:
  /// **'Architecture'**
  String get detailsSpecArchitecture;

  /// No description provided for @detailsSpecSocket.
  ///
  /// In en, this message translates to:
  /// **'Socket'**
  String get detailsSpecSocket;

  /// No description provided for @detailsSpecCache.
  ///
  /// In en, this message translates to:
  /// **'Cache'**
  String get detailsSpecCache;

  /// No description provided for @detailsSpecTdp.
  ///
  /// In en, this message translates to:
  /// **'TDP'**
  String get detailsSpecTdp;

  /// No description provided for @detailsSpecBaseClock.
  ///
  /// In en, this message translates to:
  /// **'Base clock'**
  String get detailsSpecBaseClock;

  /// No description provided for @detailsSpecBoostClock.
  ///
  /// In en, this message translates to:
  /// **'Boost clock'**
  String get detailsSpecBoostClock;

  /// No description provided for @detailsSpecVramCapacity.
  ///
  /// In en, this message translates to:
  /// **'Graphics memory'**
  String get detailsSpecVramCapacity;

  /// No description provided for @detailsSpecVramType.
  ///
  /// In en, this message translates to:
  /// **'Memory type'**
  String get detailsSpecVramType;

  /// No description provided for @detailsSpecMemoryBus.
  ///
  /// In en, this message translates to:
  /// **'Memory bus'**
  String get detailsSpecMemoryBus;

  /// No description provided for @detailsSpecCoreClock.
  ///
  /// In en, this message translates to:
  /// **'Core clock'**
  String get detailsSpecCoreClock;

  /// No description provided for @detailsSpecPowerConsumption.
  ///
  /// In en, this message translates to:
  /// **'Power consumption'**
  String get detailsSpecPowerConsumption;

  /// No description provided for @detailsSpecRecommendedPsu.
  ///
  /// In en, this message translates to:
  /// **'Recommended PSU'**
  String get detailsSpecRecommendedPsu;

  /// No description provided for @detailsSpecCapacity.
  ///
  /// In en, this message translates to:
  /// **'Capacity'**
  String get detailsSpecCapacity;

  /// No description provided for @detailsSpecMemoryGeneration.
  ///
  /// In en, this message translates to:
  /// **'Memory generation'**
  String get detailsSpecMemoryGeneration;

  /// No description provided for @detailsSpecMemorySpeed.
  ///
  /// In en, this message translates to:
  /// **'Memory speed'**
  String get detailsSpecMemorySpeed;

  /// No description provided for @detailsSpecFormFactor.
  ///
  /// In en, this message translates to:
  /// **'Form factor'**
  String get detailsSpecFormFactor;

  /// No description provided for @detailsSpecCasLatency.
  ///
  /// In en, this message translates to:
  /// **'CAS latency'**
  String get detailsSpecCasLatency;

  /// No description provided for @detailsSpecVoltage.
  ///
  /// In en, this message translates to:
  /// **'Voltage'**
  String get detailsSpecVoltage;

  /// No description provided for @detailsSpecModuleCount.
  ///
  /// In en, this message translates to:
  /// **'Modules'**
  String get detailsSpecModuleCount;

  /// No description provided for @detailsSpecStorageType.
  ///
  /// In en, this message translates to:
  /// **'Storage type'**
  String get detailsSpecStorageType;

  /// No description provided for @detailsSpecStorageInterface.
  ///
  /// In en, this message translates to:
  /// **'Interface'**
  String get detailsSpecStorageInterface;

  /// No description provided for @detailsSpecPcieGeneration.
  ///
  /// In en, this message translates to:
  /// **'PCIe generation'**
  String get detailsSpecPcieGeneration;

  /// No description provided for @detailsSpecReadSpeed.
  ///
  /// In en, this message translates to:
  /// **'Read speed'**
  String get detailsSpecReadSpeed;

  /// No description provided for @detailsSpecWriteSpeed.
  ///
  /// In en, this message translates to:
  /// **'Write speed'**
  String get detailsSpecWriteSpeed;

  /// No description provided for @detailsSpecEndurance.
  ///
  /// In en, this message translates to:
  /// **'Endurance'**
  String get detailsSpecEndurance;

  /// No description provided for @detailsSpecChipset.
  ///
  /// In en, this message translates to:
  /// **'Chipset'**
  String get detailsSpecChipset;

  /// No description provided for @detailsSpecWirelessConnectivity.
  ///
  /// In en, this message translates to:
  /// **'Wireless connectivity'**
  String get detailsSpecWirelessConnectivity;

  /// No description provided for @detailsSpecRatedWattage.
  ///
  /// In en, this message translates to:
  /// **'Rated wattage'**
  String get detailsSpecRatedWattage;

  /// No description provided for @detailsSpecEfficiency.
  ///
  /// In en, this message translates to:
  /// **'Efficiency'**
  String get detailsSpecEfficiency;

  /// No description provided for @detailsSpecModularType.
  ///
  /// In en, this message translates to:
  /// **'Cable design'**
  String get detailsSpecModularType;

  /// No description provided for @detailsSpecCoolerType.
  ///
  /// In en, this message translates to:
  /// **'Cooler type'**
  String get detailsSpecCoolerType;

  /// No description provided for @detailsSpecRadiatorSize.
  ///
  /// In en, this message translates to:
  /// **'Radiator size'**
  String get detailsSpecRadiatorSize;

  /// No description provided for @detailsSpecFanSize.
  ///
  /// In en, this message translates to:
  /// **'Fan size'**
  String get detailsSpecFanSize;

  /// No description provided for @detailsSpecFanSpeed.
  ///
  /// In en, this message translates to:
  /// **'Fan speed'**
  String get detailsSpecFanSpeed;

  /// No description provided for @detailsSpecNoiseLevel.
  ///
  /// In en, this message translates to:
  /// **'Noise level'**
  String get detailsSpecNoiseLevel;

  /// No description provided for @detailsSpecGraphics.
  ///
  /// In en, this message translates to:
  /// **'Graphics'**
  String get detailsSpecGraphics;

  /// No description provided for @detailsLocalReviewsNotice.
  ///
  /// In en, this message translates to:
  /// **'These reviews are stored on this device and are not synced with Gearix.'**
  String get detailsLocalReviewsNotice;

  /// No description provided for @catQuantity.
  ///
  /// In en, this message translates to:
  /// **'Quantity'**
  String get catQuantity;

  /// No description provided for @catFrontView.
  ///
  /// In en, this message translates to:
  /// **'Front View'**
  String get catFrontView;

  /// No description provided for @catIsometric.
  ///
  /// In en, this message translates to:
  /// **'Isometric'**
  String get catIsometric;

  /// No description provided for @catPorts.
  ///
  /// In en, this message translates to:
  /// **'Ports & I/O'**
  String get catPorts;

  /// No description provided for @catSpecifications.
  ///
  /// In en, this message translates to:
  /// **'Technical Specifications'**
  String get catSpecifications;

  /// No description provided for @catRelatedEquipment.
  ///
  /// In en, this message translates to:
  /// **'Related Equipment'**
  String get catRelatedEquipment;

  /// No description provided for @recommendationsDirectTitle.
  ///
  /// In en, this message translates to:
  /// **'Direct Replacements'**
  String get recommendationsDirectTitle;

  /// No description provided for @recommendationsPurchaseTitle.
  ///
  /// In en, this message translates to:
  /// **'Purchase Alternatives'**
  String get recommendationsPurchaseTitle;

  /// No description provided for @recommendationsDirectDescription.
  ///
  /// In en, this message translates to:
  /// **'Possible products to replace this item. Review compatibility notes before choosing.'**
  String get recommendationsDirectDescription;

  /// No description provided for @recommendationsPurchaseDescription.
  ///
  /// In en, this message translates to:
  /// **'Other choices to compare; price and specifications may differ.'**
  String get recommendationsPurchaseDescription;

  /// No description provided for @recommendationsEmpty.
  ///
  /// In en, this message translates to:
  /// **'No recommendations are available for this product.'**
  String get recommendationsEmpty;

  /// No description provided for @recommendationsError.
  ///
  /// In en, this message translates to:
  /// **'Recommendations could not be loaded.'**
  String get recommendationsError;

  /// No description provided for @recommendationsRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get recommendationsRetry;

  /// No description provided for @recommendationsReason.
  ///
  /// In en, this message translates to:
  /// **'Why this product'**
  String get recommendationsReason;

  /// No description provided for @recommendationsCompatibility.
  ///
  /// In en, this message translates to:
  /// **'Compatibility'**
  String get recommendationsCompatibility;

  /// No description provided for @recommendationsCompatibilityConfirmed.
  ///
  /// In en, this message translates to:
  /// **'Confirmed compatible'**
  String get recommendationsCompatibilityConfirmed;

  /// No description provided for @recommendationsCompatibilityConditional.
  ///
  /// In en, this message translates to:
  /// **'Conditional compatibility'**
  String get recommendationsCompatibilityConditional;

  /// No description provided for @recommendationsCompatibilityIncompatible.
  ///
  /// In en, this message translates to:
  /// **'Incompatible'**
  String get recommendationsCompatibilityIncompatible;

  /// No description provided for @recommendationsCompatibilityUnknown.
  ///
  /// In en, this message translates to:
  /// **'Compatibility not evaluated'**
  String get recommendationsCompatibilityUnknown;

  /// No description provided for @recommendationsWarnings.
  ///
  /// In en, this message translates to:
  /// **'Notes'**
  String get recommendationsWarnings;

  /// No description provided for @recommendationsWarningsAvailable.
  ///
  /// In en, this message translates to:
  /// **'Review compatibility notes'**
  String get recommendationsWarningsAvailable;

  /// No description provided for @recommendationsMoreDetails.
  ///
  /// In en, this message translates to:
  /// **'Recommendation details'**
  String get recommendationsMoreDetails;

  /// No description provided for @catTotalPrice.
  ///
  /// In en, this message translates to:
  /// **'TOTAL PRICE'**
  String get catTotalPrice;

  /// No description provided for @catSpecialDeals.
  ///
  /// In en, this message translates to:
  /// **'Special Deals'**
  String get catSpecialDeals;

  /// No description provided for @catNoDeals.
  ///
  /// In en, this message translates to:
  /// **'No deals in this category'**
  String get catNoDeals;

  /// No description provided for @catNoDealsMessage.
  ///
  /// In en, this message translates to:
  /// **'Try another category or check back for the next hardware drop.'**
  String get catNoDealsMessage;

  /// No description provided for @catAllDeals.
  ///
  /// In en, this message translates to:
  /// **'All Deals'**
  String get catAllDeals;

  /// No description provided for @catCustomerReviews.
  ///
  /// In en, this message translates to:
  /// **'Customer Reviews'**
  String get catCustomerReviews;

  /// No description provided for @catWriteReview.
  ///
  /// In en, this message translates to:
  /// **'Write Review'**
  String get catWriteReview;

  /// No description provided for @catWriteAReview.
  ///
  /// In en, this message translates to:
  /// **'Write a Review'**
  String get catWriteAReview;

  /// No description provided for @catTopRated.
  ///
  /// In en, this message translates to:
  /// **'Top Rated'**
  String get catTopRated;

  /// No description provided for @catNewest.
  ///
  /// In en, this message translates to:
  /// **'Newest'**
  String get catNewest;

  /// No description provided for @catLowest.
  ///
  /// In en, this message translates to:
  /// **'Lowest'**
  String get catLowest;

  /// No description provided for @catReviewPublished.
  ///
  /// In en, this message translates to:
  /// **'Thank you! Your review has been published.'**
  String get catReviewPublished;

  /// No description provided for @catVerifiedBuyer.
  ///
  /// In en, this message translates to:
  /// **'Verified Buyer'**
  String get catVerifiedBuyer;

  /// No description provided for @catOverallRating.
  ///
  /// In en, this message translates to:
  /// **'Overall Rating'**
  String get catOverallRating;

  /// No description provided for @catYourName.
  ///
  /// In en, this message translates to:
  /// **'Your Name'**
  String get catYourName;

  /// No description provided for @catNameRequired.
  ///
  /// In en, this message translates to:
  /// **'Name is required'**
  String get catNameRequired;

  /// No description provided for @catReviewHeadline.
  ///
  /// In en, this message translates to:
  /// **'Review Headline'**
  String get catReviewHeadline;

  /// No description provided for @catHeadlineHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. Blazing fast performance & cool thermals'**
  String get catHeadlineHint;

  /// No description provided for @catHeadlineRequired.
  ///
  /// In en, this message translates to:
  /// **'Headline is required'**
  String get catHeadlineRequired;

  /// No description provided for @catDetailedExperience.
  ///
  /// In en, this message translates to:
  /// **'Detailed Experience'**
  String get catDetailedExperience;

  /// No description provided for @catExperienceHint.
  ///
  /// In en, this message translates to:
  /// **'Share your experience with build quality, gaming FPS, thermals, or accessories...'**
  String get catExperienceHint;

  /// No description provided for @catCommentRequired.
  ///
  /// In en, this message translates to:
  /// **'Review comment is required'**
  String get catCommentRequired;

  /// No description provided for @catPublishReview.
  ///
  /// In en, this message translates to:
  /// **'Publish Review'**
  String get catPublishReview;

  /// No description provided for @catDefaultCustomer.
  ///
  /// In en, this message translates to:
  /// **'Gearix Customer'**
  String get catDefaultCustomer;

  /// No description provided for @catLaptops.
  ///
  /// In en, this message translates to:
  /// **'Laptops'**
  String get catLaptops;

  /// No description provided for @catDesktops.
  ///
  /// In en, this message translates to:
  /// **'Desktop PCs'**
  String get catDesktops;

  /// No description provided for @catComponents.
  ///
  /// In en, this message translates to:
  /// **'Components'**
  String get catComponents;

  /// No description provided for @catAccessories.
  ///
  /// In en, this message translates to:
  /// **'Accessories'**
  String get catAccessories;

  /// No description provided for @catUnclassified.
  ///
  /// In en, this message translates to:
  /// **'Other'**
  String get catUnclassified;

  /// No description provided for @catCatalogOrder.
  ///
  /// In en, this message translates to:
  /// **'Catalog order'**
  String get catCatalogOrder;

  /// No description provided for @catRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get catRetry;

  /// No description provided for @catalogLoadFailedTitle.
  ///
  /// In en, this message translates to:
  /// **'Products could not be loaded'**
  String get catalogLoadFailedTitle;

  /// No description provided for @catalogLoadFailedMessage.
  ///
  /// In en, this message translates to:
  /// **'Check your connection and try again.'**
  String get catalogLoadFailedMessage;

  /// No description provided for @homeCatalogProducts.
  ///
  /// In en, this message translates to:
  /// **'Available products'**
  String get homeCatalogProducts;

  /// No description provided for @homeCatalogTag.
  ///
  /// In en, this message translates to:
  /// **'CATALOG'**
  String get homeCatalogTag;

  /// No description provided for @homeBrowseLaptopsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Browse available laptop products'**
  String get homeBrowseLaptopsSubtitle;

  /// No description provided for @productDetailsLoading.
  ///
  /// In en, this message translates to:
  /// **'Product details'**
  String get productDetailsLoading;

  /// No description provided for @productDetailsLoadingMessage.
  ///
  /// In en, this message translates to:
  /// **'Loading current product details…'**
  String get productDetailsLoadingMessage;

  /// No description provided for @productDetailsFailedTitle.
  ///
  /// In en, this message translates to:
  /// **'Product details unavailable'**
  String get productDetailsFailedTitle;

  /// No description provided for @productDetailsFailedMessage.
  ///
  /// In en, this message translates to:
  /// **'We could not load this product. Check your connection and try again.'**
  String get productDetailsFailedMessage;

  /// No description provided for @productDetailsRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get productDetailsRetry;

  /// No description provided for @catFeatured.
  ///
  /// In en, this message translates to:
  /// **'Featured'**
  String get catFeatured;

  /// No description provided for @catPriceLowToHigh.
  ///
  /// In en, this message translates to:
  /// **'Price: low to high'**
  String get catPriceLowToHigh;

  /// No description provided for @catPriceHighToLow.
  ///
  /// In en, this message translates to:
  /// **'Price: high to low'**
  String get catPriceHighToLow;

  /// No description provided for @catSortRating.
  ///
  /// In en, this message translates to:
  /// **'Top rated'**
  String get catSortRating;

  /// No description provided for @catAddedToCart.
  ///
  /// In en, this message translates to:
  /// **'{brand} added to your cart'**
  String catAddedToCart(String brand);

  /// No description provided for @catQuantityAdded.
  ///
  /// In en, this message translates to:
  /// **'{quantity} × {brand} added to your cart'**
  String catQuantityAdded(int quantity, String brand);

  /// No description provided for @catConfigurations.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{NO CONFIGURATIONS AVAILABLE} one{1 CONFIGURATION AVAILABLE} other{{count} CONFIGURATIONS AVAILABLE}}'**
  String catConfigurations(int count);

  /// No description provided for @catCartItems.
  ///
  /// In en, this message translates to:
  /// **'Cart, {count, plural, one{1 item} other{{count} items}}'**
  String catCartItems(int count);

  /// No description provided for @catProductsFound.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{No products found} one{1 product found} other{{count} products found}}'**
  String catProductsFound(int count);

  /// No description provided for @catResults.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one{1 result} other{{count} results}}'**
  String catResults(int count);

  /// No description provided for @catMatching.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one{1 matching configuration} other{{count} matching configurations}}'**
  String catMatching(int count);

  /// No description provided for @catShowProducts.
  ///
  /// In en, this message translates to:
  /// **'SHOW {count} PRODUCTS'**
  String catShowProducts(int count);

  /// No description provided for @catPriceRangeValue.
  ///
  /// In en, this message translates to:
  /// **'{min} – {max}'**
  String catPriceRangeValue(String min, String max);

  /// No description provided for @catCurrencyAmount.
  ///
  /// In en, this message translates to:
  /// **'EGP {amount}'**
  String catCurrencyAmount(String amount);

  /// No description provided for @catSavedConfigurations.
  ///
  /// In en, this message translates to:
  /// **'{count} SAVED CONFIGURATIONS'**
  String catSavedConfigurations(int count);

  /// No description provided for @catReadyToShip.
  ///
  /// In en, this message translates to:
  /// **'{count} ready to ship'**
  String catReadyToShip(int count);

  /// No description provided for @catAvailableSaved.
  ///
  /// In en, this message translates to:
  /// **'{available} of {total} ready to ship'**
  String catAvailableSaved(int available, int total);

  /// No description provided for @catSavedValue.
  ///
  /// In en, this message translates to:
  /// **'Saved collection value {amount}'**
  String catSavedValue(String amount);

  /// No description provided for @catOfficialBrand.
  ///
  /// In en, this message translates to:
  /// **'{brand} OFFICIAL'**
  String catOfficialBrand(String brand);

  /// No description provided for @catSku.
  ///
  /// In en, this message translates to:
  /// **'SKU {sku}'**
  String catSku(String sku);

  /// No description provided for @catAlreadyInCart.
  ///
  /// In en, this message translates to:
  /// **'{count} already in cart'**
  String catAlreadyInCart(int count);

  /// No description provided for @catSavePercent.
  ///
  /// In en, this message translates to:
  /// **'SAVE {percent}%'**
  String catSavePercent(int percent);

  /// No description provided for @catDiscountPercent.
  ///
  /// In en, this message translates to:
  /// **'-{percent}%'**
  String catDiscountPercent(int percent);

  /// No description provided for @catLowStock.
  ///
  /// In en, this message translates to:
  /// **'Only {count} left in stock!'**
  String catLowStock(int count);

  /// No description provided for @catInStock.
  ///
  /// In en, this message translates to:
  /// **'In Stock ({count} units)'**
  String catInStock(int count);

  /// No description provided for @catInstallments.
  ///
  /// In en, this message translates to:
  /// **'Pay {amount} / month for 12 months with Gearix Installments or ValU.'**
  String catInstallments(String amount);

  /// No description provided for @catProductImage.
  ///
  /// In en, this message translates to:
  /// **'Show {view} product image'**
  String catProductImage(String view);

  /// No description provided for @catCartCount.
  ///
  /// In en, this message translates to:
  /// **'Cart ({count})'**
  String catCartCount(int count);

  /// No description provided for @catAddQuantity.
  ///
  /// In en, this message translates to:
  /// **'Add {count}'**
  String catAddQuantity(int count);

  /// No description provided for @catAddMore.
  ///
  /// In en, this message translates to:
  /// **'Add More ({count})'**
  String catAddMore(int count);

  /// No description provided for @catLimitedDrops.
  ///
  /// In en, this message translates to:
  /// **'{count} LIMITED HARDWARE DROPS'**
  String catLimitedDrops(int count);

  /// No description provided for @catSaveUpTo.
  ///
  /// In en, this message translates to:
  /// **'Save up to {percent}%'**
  String catSaveUpTo(int percent);

  /// No description provided for @catHandPickedDeals.
  ///
  /// In en, this message translates to:
  /// **'{count} hand-picked upgrades at drop pricing'**
  String catHandPickedDeals(int count);

  /// No description provided for @catNoStarReviews.
  ///
  /// In en, this message translates to:
  /// **'No {stars}-star reviews yet for this product.'**
  String catNoStarReviews(int stars);

  /// No description provided for @catNoReviews.
  ///
  /// In en, this message translates to:
  /// **'No reviews yet for this product.'**
  String get catNoReviews;

  /// No description provided for @catVerifiedReviews.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one{1 customer review} other{{count} customer reviews}}'**
  String catVerifiedReviews(int count);

  /// No description provided for @catAllReviews.
  ///
  /// In en, this message translates to:
  /// **'All ({count})'**
  String catAllReviews(int count);

  /// No description provided for @catPurchasedSpec.
  ///
  /// In en, this message translates to:
  /// **'Purchased Spec: {spec}'**
  String catPurchasedSpec(String spec);

  /// No description provided for @catHelpful.
  ///
  /// In en, this message translates to:
  /// **'Helpful ({count})'**
  String catHelpful(int count);

  /// No description provided for @catStarsOfFive.
  ///
  /// In en, this message translates to:
  /// **'{stars} / 5 Stars'**
  String catStarsOfFive(int stars);

  /// No description provided for @catRatingSemantics.
  ///
  /// In en, this message translates to:
  /// **'{rating} out of 5 stars'**
  String catRatingSemantics(String rating);

  /// No description provided for @catSpecProcessor.
  ///
  /// In en, this message translates to:
  /// **'Processor'**
  String get catSpecProcessor;

  /// No description provided for @catSpecGraphics.
  ///
  /// In en, this message translates to:
  /// **'Graphics'**
  String get catSpecGraphics;

  /// No description provided for @catSpecMemory.
  ///
  /// In en, this message translates to:
  /// **'Memory'**
  String get catSpecMemory;

  /// No description provided for @catSpecStorage.
  ///
  /// In en, this message translates to:
  /// **'Storage'**
  String get catSpecStorage;

  /// No description provided for @catSpecDisplay.
  ///
  /// In en, this message translates to:
  /// **'Display'**
  String get catSpecDisplay;

  /// No description provided for @catSpecRefreshRate.
  ///
  /// In en, this message translates to:
  /// **'Refresh Rate'**
  String get catSpecRefreshRate;

  /// No description provided for @catSpecWarranty.
  ///
  /// In en, this message translates to:
  /// **'Warranty'**
  String get catSpecWarranty;

  /// No description provided for @catSpecConnectivity.
  ///
  /// In en, this message translates to:
  /// **'Connectivity'**
  String get catSpecConnectivity;

  /// No description provided for @catSpecPorts.
  ///
  /// In en, this message translates to:
  /// **'Ports'**
  String get catSpecPorts;

  /// No description provided for @catSpecCooling.
  ///
  /// In en, this message translates to:
  /// **'Cooling'**
  String get catSpecCooling;

  /// No description provided for @catSpecMotherboard.
  ///
  /// In en, this message translates to:
  /// **'Motherboard'**
  String get catSpecMotherboard;

  /// No description provided for @catSpecPowerSupply.
  ///
  /// In en, this message translates to:
  /// **'Power Supply'**
  String get catSpecPowerSupply;

  /// No description provided for @catSpecCase.
  ///
  /// In en, this message translates to:
  /// **'Case'**
  String get catSpecCase;

  /// No description provided for @catSpecChipset.
  ///
  /// In en, this message translates to:
  /// **'Chipset'**
  String get catSpecChipset;

  /// No description provided for @catSpecVram.
  ///
  /// In en, this message translates to:
  /// **'VRAM'**
  String get catSpecVram;

  /// No description provided for @catSpecBoostClock.
  ///
  /// In en, this message translates to:
  /// **'Boost Clock'**
  String get catSpecBoostClock;

  /// No description provided for @catSpecInterface.
  ///
  /// In en, this message translates to:
  /// **'Interface'**
  String get catSpecInterface;

  /// No description provided for @catSpecCudaCores.
  ///
  /// In en, this message translates to:
  /// **'CUDA Cores'**
  String get catSpecCudaCores;

  /// No description provided for @catSpecPower.
  ///
  /// In en, this message translates to:
  /// **'Power'**
  String get catSpecPower;

  /// No description provided for @catSpecCoresThreads.
  ///
  /// In en, this message translates to:
  /// **'Cores / Threads'**
  String get catSpecCoresThreads;

  /// No description provided for @catSpecBaseBoost.
  ///
  /// In en, this message translates to:
  /// **'Base / Boost'**
  String get catSpecBaseBoost;

  /// No description provided for @catSpecSocket.
  ///
  /// In en, this message translates to:
  /// **'Socket'**
  String get catSpecSocket;

  /// No description provided for @catSpecCache.
  ///
  /// In en, this message translates to:
  /// **'Cache'**
  String get catSpecCache;

  /// No description provided for @catSpecTdp.
  ///
  /// In en, this message translates to:
  /// **'TDP'**
  String get catSpecTdp;

  /// No description provided for @catSpecSwitches.
  ///
  /// In en, this message translates to:
  /// **'Switches'**
  String get catSpecSwitches;

  /// No description provided for @catSpecLayout.
  ///
  /// In en, this message translates to:
  /// **'Layout'**
  String get catSpecLayout;

  /// No description provided for @catSpecLighting.
  ///
  /// In en, this message translates to:
  /// **'Lighting'**
  String get catSpecLighting;

  /// No description provided for @catSpecConnection.
  ///
  /// In en, this message translates to:
  /// **'Connection'**
  String get catSpecConnection;

  /// No description provided for @catSpecSensor.
  ///
  /// In en, this message translates to:
  /// **'Sensor'**
  String get catSpecSensor;

  /// No description provided for @catSpecDpi.
  ///
  /// In en, this message translates to:
  /// **'DPI'**
  String get catSpecDpi;

  /// No description provided for @catSpecWeight.
  ///
  /// In en, this message translates to:
  /// **'Weight'**
  String get catSpecWeight;

  /// No description provided for @catSpecBattery.
  ///
  /// In en, this message translates to:
  /// **'Battery'**
  String get catSpecBattery;

  /// No description provided for @catSpecDrivers.
  ///
  /// In en, this message translates to:
  /// **'Drivers'**
  String get catSpecDrivers;

  /// No description provided for @catSpecFrequency.
  ///
  /// In en, this message translates to:
  /// **'Frequency'**
  String get catSpecFrequency;

  /// No description provided for @catSpecMicrophone.
  ///
  /// In en, this message translates to:
  /// **'Microphone'**
  String get catSpecMicrophone;

  /// No description provided for @catSpecCompatibility.
  ///
  /// In en, this message translates to:
  /// **'Compatibility'**
  String get catSpecCompatibility;

  /// No description provided for @catSpecOperatingSystem.
  ///
  /// In en, this message translates to:
  /// **'Operating System'**
  String get catSpecOperatingSystem;

  /// No description provided for @catSpecGraphicsCard.
  ///
  /// In en, this message translates to:
  /// **'Graphics Card'**
  String get catSpecGraphicsCard;

  /// No description provided for @catSpecRam.
  ///
  /// In en, this message translates to:
  /// **'RAM'**
  String get catSpecRam;

  /// No description provided for @catSpecCoolingInformation.
  ///
  /// In en, this message translates to:
  /// **'Cooling information'**
  String get catSpecCoolingInformation;

  /// No description provided for @catArtworkSemantics.
  ///
  /// In en, this message translates to:
  /// **'Generic hardware illustration for {product}'**
  String catArtworkSemantics(String product);

  /// No description provided for @catIncreaseQuantity.
  ///
  /// In en, this message translates to:
  /// **'Increase quantity'**
  String get catIncreaseQuantity;

  /// No description provided for @catDecreaseQuantity.
  ///
  /// In en, this message translates to:
  /// **'Decrease quantity'**
  String get catDecreaseQuantity;

  /// No description provided for @coreBack.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get coreBack;

  /// No description provided for @coreAccount.
  ///
  /// In en, this message translates to:
  /// **'Account'**
  String get coreAccount;

  /// No description provided for @coreDeals.
  ///
  /// In en, this message translates to:
  /// **'Deals'**
  String get coreDeals;

  /// No description provided for @coreHome.
  ///
  /// In en, this message translates to:
  /// **'Home'**
  String get coreHome;

  /// No description provided for @coreCart.
  ///
  /// In en, this message translates to:
  /// **'Cart'**
  String get coreCart;

  /// No description provided for @coreCatalog.
  ///
  /// In en, this message translates to:
  /// **'Catalog'**
  String get coreCatalog;

  /// No description provided for @coreStatus.
  ///
  /// In en, this message translates to:
  /// **'Status: {status}'**
  String coreStatus(String status);

  /// No description provided for @corePage.
  ///
  /// In en, this message translates to:
  /// **'Page {page} of {total}'**
  String corePage(int page, int total);

  /// No description provided for @coreError.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong.'**
  String get coreError;

  /// No description provided for @coreRetry.
  ///
  /// In en, this message translates to:
  /// **'Try Again'**
  String get coreRetry;

  /// No description provided for @coreBrandLogo.
  ///
  /// In en, this message translates to:
  /// **'Gearix brand logo'**
  String get coreBrandLogo;

  /// No description provided for @coreLogo.
  ///
  /// In en, this message translates to:
  /// **'Gearix logo'**
  String get coreLogo;

  /// No description provided for @coreLaptop.
  ///
  /// In en, this message translates to:
  /// **'Laptop computer'**
  String get coreLaptop;

  /// No description provided for @coreDesktop.
  ///
  /// In en, this message translates to:
  /// **'Desktop computer tower'**
  String get coreDesktop;

  /// No description provided for @splashTagline.
  ///
  /// In en, this message translates to:
  /// **'POWERING YOUR SETUP'**
  String get splashTagline;

  /// No description provided for @welcomeIntro.
  ///
  /// In en, this message translates to:
  /// **'Welcome to Gearix! Your destination for high-end gaming hardware and next-generation computing. Discover top-tier laptops, workstations, high-speed components, and elite peripherals.'**
  String get welcomeIntro;

  /// No description provided for @welcomePerformance.
  ///
  /// In en, this message translates to:
  /// **'Engineered for peak performance. Explore RTX gaming rigs, ultrafast processors, and workstation towers crafted for gamers, creators, and hardware enthusiasts.'**
  String get welcomePerformance;

  /// No description provided for @welcomeSupport.
  ///
  /// In en, this message translates to:
  /// **'Build and elevate your ultimate battlestation with Gearix. Direct manufacturer warranties, fast reliable shipping, and 24/7 technical support. Let\'s power up your setup!'**
  String get welcomeSupport;

  /// No description provided for @welcomeSkip.
  ///
  /// In en, this message translates to:
  /// **'Skip'**
  String get welcomeSkip;

  /// No description provided for @welcomeContinue.
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get welcomeContinue;

  /// No description provided for @welcomeStart.
  ///
  /// In en, this message translates to:
  /// **'Get Started'**
  String get welcomeStart;

  /// No description provided for @homeSuperDeals.
  ///
  /// In en, this message translates to:
  /// **'SUPER DEALS'**
  String get homeSuperDeals;

  /// No description provided for @homeSuperDealsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Up to 35% OFF on RTX 40-Series Laptops'**
  String get homeSuperDealsSubtitle;

  /// No description provided for @homeLimited.
  ///
  /// In en, this message translates to:
  /// **'Limited Time'**
  String get homeLimited;

  /// No description provided for @homePerformance.
  ///
  /// In en, this message translates to:
  /// **'HIGH PERFORMANCE'**
  String get homePerformance;

  /// No description provided for @homePerformanceSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Custom Gaming Rigs & Workstation Towers'**
  String get homePerformanceSubtitle;

  /// No description provided for @homeNew.
  ///
  /// In en, this message translates to:
  /// **'New Arrivals'**
  String get homeNew;

  /// No description provided for @homeUpgrade.
  ///
  /// In en, this message translates to:
  /// **'UPGRADE YOUR SETUP'**
  String get homeUpgrade;

  /// No description provided for @homeUpgradeSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Next-Gen GPUs, High-Speed RAM & SSDs'**
  String get homeUpgradeSubtitle;

  /// No description provided for @homeStock.
  ///
  /// In en, this message translates to:
  /// **'In Stock'**
  String get homeStock;

  /// No description provided for @homeLaptops.
  ///
  /// In en, this message translates to:
  /// **'Laptops'**
  String get homeLaptops;

  /// No description provided for @homeDesktops.
  ///
  /// In en, this message translates to:
  /// **'Desktop PCs'**
  String get homeDesktops;

  /// No description provided for @homeComponents.
  ///
  /// In en, this message translates to:
  /// **'Components'**
  String get homeComponents;

  /// No description provided for @homeAccessories.
  ///
  /// In en, this message translates to:
  /// **'Accessories'**
  String get homeAccessories;

  /// No description provided for @homeCategories.
  ///
  /// In en, this message translates to:
  /// **'Categories'**
  String get homeCategories;

  /// No description provided for @homeSeeAll.
  ///
  /// In en, this message translates to:
  /// **'See all'**
  String get homeSeeAll;

  /// No description provided for @homeHotDeals.
  ///
  /// In en, this message translates to:
  /// **'Hot Deals'**
  String get homeHotDeals;

  /// No description provided for @homeViewAll.
  ///
  /// In en, this message translates to:
  /// **'View all'**
  String get homeViewAll;

  /// No description provided for @homeFeatured.
  ///
  /// In en, this message translates to:
  /// **'Featured Hardware'**
  String get homeFeatured;

  /// No description provided for @homeExplore.
  ///
  /// In en, this message translates to:
  /// **'Explore'**
  String get homeExplore;

  /// No description provided for @homeAdded.
  ///
  /// In en, this message translates to:
  /// **'{brand} added to cart'**
  String homeAdded(String brand);

  /// No description provided for @homeViewCart.
  ///
  /// In en, this message translates to:
  /// **'VIEW CART'**
  String get homeViewCart;

  /// No description provided for @homeTagline.
  ///
  /// In en, this message translates to:
  /// **'Next-Gen Hardware & Gaming'**
  String get homeTagline;

  /// No description provided for @homeLight.
  ///
  /// In en, this message translates to:
  /// **'Switch to Light Mode'**
  String get homeLight;

  /// No description provided for @homeDark.
  ///
  /// In en, this message translates to:
  /// **'Switch to Dark Mode'**
  String get homeDark;

  /// No description provided for @homeFavorites.
  ///
  /// In en, this message translates to:
  /// **'Favorites'**
  String get homeFavorites;

  /// No description provided for @homeSearchLabel.
  ///
  /// In en, this message translates to:
  /// **'Search the Gearix catalog'**
  String get homeSearchLabel;

  /// No description provided for @homeSearchHint.
  ///
  /// In en, this message translates to:
  /// **'Search laptops, PCs, components...'**
  String get homeSearchHint;

  /// No description provided for @collectionBuild.
  ///
  /// In en, this message translates to:
  /// **'BUILD YOUR RIG'**
  String get collectionBuild;

  /// No description provided for @collectionExplore.
  ///
  /// In en, this message translates to:
  /// **'Explore Gearix'**
  String get collectionExplore;

  /// No description provided for @collectionDescription.
  ///
  /// In en, this message translates to:
  /// **'Performance hardware, curated for every kind of setup.'**
  String get collectionDescription;

  /// No description provided for @collectionLaptop.
  ///
  /// In en, this message translates to:
  /// **'Portable power for gaming, creating, and work.'**
  String get collectionLaptop;

  /// No description provided for @collectionDesktop.
  ///
  /// In en, this message translates to:
  /// **'High-performance towers built to go further.'**
  String get collectionDesktop;

  /// No description provided for @collectionComponents.
  ///
  /// In en, this message translates to:
  /// **'Next-gen upgrades for a faster, sharper build.'**
  String get collectionComponents;

  /// No description provided for @collectionEnter.
  ///
  /// In en, this message translates to:
  /// **'Enter Gearix Store'**
  String get collectionEnter;

  /// No description provided for @geoCairo.
  ///
  /// In en, this message translates to:
  /// **'Cairo'**
  String get geoCairo;

  /// No description provided for @geoNewCairo.
  ///
  /// In en, this message translates to:
  /// **'New Cairo'**
  String get geoNewCairo;

  /// No description provided for @geoNasrCity.
  ///
  /// In en, this message translates to:
  /// **'Nasr City'**
  String get geoNasrCity;

  /// No description provided for @geoMaadi.
  ///
  /// In en, this message translates to:
  /// **'Maadi'**
  String get geoMaadi;

  /// No description provided for @geoHeliopolis.
  ///
  /// In en, this message translates to:
  /// **'Heliopolis'**
  String get geoHeliopolis;

  /// No description provided for @geoZamalek.
  ///
  /// In en, this message translates to:
  /// **'Zamalek'**
  String get geoZamalek;

  /// No description provided for @geoDowntown.
  ///
  /// In en, this message translates to:
  /// **'Downtown'**
  String get geoDowntown;

  /// No description provided for @geoShubra.
  ///
  /// In en, this message translates to:
  /// **'Shubra'**
  String get geoShubra;

  /// No description provided for @geoMokattam.
  ///
  /// In en, this message translates to:
  /// **'Mokattam'**
  String get geoMokattam;

  /// No description provided for @geoElShorouk.
  ///
  /// In en, this message translates to:
  /// **'El Shorouk'**
  String get geoElShorouk;

  /// No description provided for @geoMadinaty.
  ///
  /// In en, this message translates to:
  /// **'Madinaty'**
  String get geoMadinaty;

  /// No description provided for @geoGiza.
  ///
  /// In en, this message translates to:
  /// **'Giza'**
  String get geoGiza;

  /// No description provided for @geo6thOfOctober.
  ///
  /// In en, this message translates to:
  /// **'6th of October'**
  String get geo6thOfOctober;

  /// No description provided for @geoSheikhZayed.
  ///
  /// In en, this message translates to:
  /// **'Sheikh Zayed'**
  String get geoSheikhZayed;

  /// No description provided for @geoDokki.
  ///
  /// In en, this message translates to:
  /// **'Dokki'**
  String get geoDokki;

  /// No description provided for @geoMohandessin.
  ///
  /// In en, this message translates to:
  /// **'Mohandessin'**
  String get geoMohandessin;

  /// No description provided for @geoHaram.
  ///
  /// In en, this message translates to:
  /// **'Haram'**
  String get geoHaram;

  /// No description provided for @geoFaisal.
  ///
  /// In en, this message translates to:
  /// **'Faisal'**
  String get geoFaisal;

  /// No description provided for @geoAgouza.
  ///
  /// In en, this message translates to:
  /// **'Agouza'**
  String get geoAgouza;

  /// No description provided for @geoAlexandria.
  ///
  /// In en, this message translates to:
  /// **'Alexandria'**
  String get geoAlexandria;

  /// No description provided for @geoSmouha.
  ///
  /// In en, this message translates to:
  /// **'Smouha'**
  String get geoSmouha;

  /// No description provided for @geoStanley.
  ///
  /// In en, this message translates to:
  /// **'Stanley'**
  String get geoStanley;

  /// No description provided for @geoGleem.
  ///
  /// In en, this message translates to:
  /// **'Gleem'**
  String get geoGleem;

  /// No description provided for @geoSidiGaber.
  ///
  /// In en, this message translates to:
  /// **'Sidi Gaber'**
  String get geoSidiGaber;

  /// No description provided for @geoMiami.
  ///
  /// In en, this message translates to:
  /// **'Miami'**
  String get geoMiami;

  /// No description provided for @geoMontaza.
  ///
  /// In en, this message translates to:
  /// **'Montaza'**
  String get geoMontaza;

  /// No description provided for @geoRoushdy.
  ///
  /// In en, this message translates to:
  /// **'Roushdy'**
  String get geoRoushdy;

  /// No description provided for @geoCampCesar.
  ///
  /// In en, this message translates to:
  /// **'Camp Cesar'**
  String get geoCampCesar;

  /// No description provided for @geoQalyubia.
  ///
  /// In en, this message translates to:
  /// **'Qalyubia'**
  String get geoQalyubia;

  /// No description provided for @geoBanha.
  ///
  /// In en, this message translates to:
  /// **'Banha'**
  String get geoBanha;

  /// No description provided for @geoShubraElKheima.
  ///
  /// In en, this message translates to:
  /// **'Shubra El Kheima'**
  String get geoShubraElKheima;

  /// No description provided for @geoQalyub.
  ///
  /// In en, this message translates to:
  /// **'Qalyub'**
  String get geoQalyub;

  /// No description provided for @geoKhanka.
  ///
  /// In en, this message translates to:
  /// **'Khanka'**
  String get geoKhanka;

  /// No description provided for @geoObourCity.
  ///
  /// In en, this message translates to:
  /// **'Obour City'**
  String get geoObourCity;

  /// No description provided for @geoSharqia.
  ///
  /// In en, this message translates to:
  /// **'Sharqia'**
  String get geoSharqia;

  /// No description provided for @geoZagazig.
  ///
  /// In en, this message translates to:
  /// **'Zagazig'**
  String get geoZagazig;

  /// No description provided for @geo10thOfRamadan.
  ///
  /// In en, this message translates to:
  /// **'10th of Ramadan'**
  String get geo10thOfRamadan;

  /// No description provided for @geoBelbeis.
  ///
  /// In en, this message translates to:
  /// **'Belbeis'**
  String get geoBelbeis;

  /// No description provided for @geoFaqous.
  ///
  /// In en, this message translates to:
  /// **'Faqous'**
  String get geoFaqous;

  /// No description provided for @geoMinyaElQamh.
  ///
  /// In en, this message translates to:
  /// **'Minya El Qamh'**
  String get geoMinyaElQamh;

  /// No description provided for @geoDakahlia.
  ///
  /// In en, this message translates to:
  /// **'Dakahlia'**
  String get geoDakahlia;

  /// No description provided for @geoMansoura.
  ///
  /// In en, this message translates to:
  /// **'Mansoura'**
  String get geoMansoura;

  /// No description provided for @geoTalkha.
  ///
  /// In en, this message translates to:
  /// **'Talkha'**
  String get geoTalkha;

  /// No description provided for @geoMitGhamr.
  ///
  /// In en, this message translates to:
  /// **'Mit Ghamr'**
  String get geoMitGhamr;

  /// No description provided for @geoSinbillawin.
  ///
  /// In en, this message translates to:
  /// **'Sinbillawin'**
  String get geoSinbillawin;

  /// No description provided for @geoDikirnis.
  ///
  /// In en, this message translates to:
  /// **'Dikirnis'**
  String get geoDikirnis;

  /// No description provided for @geoGharbia.
  ///
  /// In en, this message translates to:
  /// **'Gharbia'**
  String get geoGharbia;

  /// No description provided for @geoTanta.
  ///
  /// In en, this message translates to:
  /// **'Tanta'**
  String get geoTanta;

  /// No description provided for @geoElMahallaElKubra.
  ///
  /// In en, this message translates to:
  /// **'El Mahalla El Kubra'**
  String get geoElMahallaElKubra;

  /// No description provided for @geoZifta.
  ///
  /// In en, this message translates to:
  /// **'Zifta'**
  String get geoZifta;

  /// No description provided for @geoKafrElZayat.
  ///
  /// In en, this message translates to:
  /// **'Kafr El Zayat'**
  String get geoKafrElZayat;

  /// No description provided for @geoMenofia.
  ///
  /// In en, this message translates to:
  /// **'Menofia'**
  String get geoMenofia;

  /// No description provided for @geoShibinElKom.
  ///
  /// In en, this message translates to:
  /// **'Shibin El Kom'**
  String get geoShibinElKom;

  /// No description provided for @geoMenouf.
  ///
  /// In en, this message translates to:
  /// **'Menouf'**
  String get geoMenouf;

  /// No description provided for @geoAshmoun.
  ///
  /// In en, this message translates to:
  /// **'Ashmoun'**
  String get geoAshmoun;

  /// No description provided for @geoSadatCity.
  ///
  /// In en, this message translates to:
  /// **'Sadat City'**
  String get geoSadatCity;

  /// No description provided for @geoQuesna.
  ///
  /// In en, this message translates to:
  /// **'Quesna'**
  String get geoQuesna;

  /// No description provided for @geoBeheira.
  ///
  /// In en, this message translates to:
  /// **'Beheira'**
  String get geoBeheira;

  /// No description provided for @geoDamanhour.
  ///
  /// In en, this message translates to:
  /// **'Damanhour'**
  String get geoDamanhour;

  /// No description provided for @geoKafrElDawwar.
  ///
  /// In en, this message translates to:
  /// **'Kafr El Dawwar'**
  String get geoKafrElDawwar;

  /// No description provided for @geoEdku.
  ///
  /// In en, this message translates to:
  /// **'Edku'**
  String get geoEdku;

  /// No description provided for @geoKomHamada.
  ///
  /// In en, this message translates to:
  /// **'Kom Hamada'**
  String get geoKomHamada;

  /// No description provided for @geoPortSaid.
  ///
  /// In en, this message translates to:
  /// **'Port Said'**
  String get geoPortSaid;

  /// No description provided for @geoPortFouad.
  ///
  /// In en, this message translates to:
  /// **'Port Fouad'**
  String get geoPortFouad;

  /// No description provided for @geoSuez.
  ///
  /// In en, this message translates to:
  /// **'Suez'**
  String get geoSuez;

  /// No description provided for @geoArbaeen.
  ///
  /// In en, this message translates to:
  /// **'Arbaeen'**
  String get geoArbaeen;

  /// No description provided for @geoAttaka.
  ///
  /// In en, this message translates to:
  /// **'Attaka'**
  String get geoAttaka;

  /// No description provided for @geoIsmailia.
  ///
  /// In en, this message translates to:
  /// **'Ismailia'**
  String get geoIsmailia;

  /// No description provided for @geoFayed.
  ///
  /// In en, this message translates to:
  /// **'Fayed'**
  String get geoFayed;

  /// No description provided for @geoQantara.
  ///
  /// In en, this message translates to:
  /// **'Qantara'**
  String get geoQantara;

  /// No description provided for @geoRedSea.
  ///
  /// In en, this message translates to:
  /// **'Red Sea'**
  String get geoRedSea;

  /// No description provided for @geoHurghada.
  ///
  /// In en, this message translates to:
  /// **'Hurghada'**
  String get geoHurghada;

  /// No description provided for @geoElGouna.
  ///
  /// In en, this message translates to:
  /// **'El Gouna'**
  String get geoElGouna;

  /// No description provided for @geoSafaga.
  ///
  /// In en, this message translates to:
  /// **'Safaga'**
  String get geoSafaga;

  /// No description provided for @geoMarsaAlam.
  ///
  /// In en, this message translates to:
  /// **'Marsa Alam'**
  String get geoMarsaAlam;

  /// No description provided for @geoAssiut.
  ///
  /// In en, this message translates to:
  /// **'Assiut'**
  String get geoAssiut;

  /// No description provided for @geoDairut.
  ///
  /// In en, this message translates to:
  /// **'Dairut'**
  String get geoDairut;

  /// No description provided for @geoManfalut.
  ///
  /// In en, this message translates to:
  /// **'Manfalut'**
  String get geoManfalut;

  /// No description provided for @geoAbnoub.
  ///
  /// In en, this message translates to:
  /// **'Abnoub'**
  String get geoAbnoub;

  /// No description provided for @geoSohag.
  ///
  /// In en, this message translates to:
  /// **'Sohag'**
  String get geoSohag;

  /// No description provided for @geoAkhmim.
  ///
  /// In en, this message translates to:
  /// **'Akhmim'**
  String get geoAkhmim;

  /// No description provided for @geoGirga.
  ///
  /// In en, this message translates to:
  /// **'Girga'**
  String get geoGirga;

  /// No description provided for @geoTahta.
  ///
  /// In en, this message translates to:
  /// **'Tahta'**
  String get geoTahta;

  /// No description provided for @geoLuxor.
  ///
  /// In en, this message translates to:
  /// **'Luxor'**
  String get geoLuxor;

  /// No description provided for @geoArmant.
  ///
  /// In en, this message translates to:
  /// **'Armant'**
  String get geoArmant;

  /// No description provided for @geoEsna.
  ///
  /// In en, this message translates to:
  /// **'Esna'**
  String get geoEsna;

  /// No description provided for @geoAswan.
  ///
  /// In en, this message translates to:
  /// **'Aswan'**
  String get geoAswan;

  /// No description provided for @geoKomOmbo.
  ///
  /// In en, this message translates to:
  /// **'Kom Ombo'**
  String get geoKomOmbo;

  /// No description provided for @geoEdfu.
  ///
  /// In en, this message translates to:
  /// **'Edfu'**
  String get geoEdfu;

  /// No description provided for @geoEgypt.
  ///
  /// In en, this message translates to:
  /// **'Egypt'**
  String get geoEgypt;

  /// No description provided for @geoCenter.
  ///
  /// In en, this message translates to:
  /// **'Center'**
  String get geoCenter;

  /// No description provided for @shopClearCart.
  ///
  /// In en, this message translates to:
  /// **'Clear Cart'**
  String get shopClearCart;

  /// No description provided for @shopClearCartTitle.
  ///
  /// In en, this message translates to:
  /// **'Clear Shopping Cart?'**
  String get shopClearCartTitle;

  /// No description provided for @shopClearCartBody.
  ///
  /// In en, this message translates to:
  /// **'This removes every item and your applied promo code. This action cannot be undone.'**
  String get shopClearCartBody;

  /// No description provided for @shopCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get shopCancel;

  /// No description provided for @shopClearAll.
  ///
  /// In en, this message translates to:
  /// **'Clear All'**
  String get shopClearAll;

  /// No description provided for @shopEmptyCartTitle.
  ///
  /// In en, this message translates to:
  /// **'Your build starts here'**
  String get shopEmptyCartTitle;

  /// No description provided for @shopEmptyCartBody.
  ///
  /// In en, this message translates to:
  /// **'Your cart is ready for high-performance hardware. Explore curated gear and assemble your ideal setup.'**
  String get shopEmptyCartBody;

  /// No description provided for @shopExploreCatalog.
  ///
  /// In en, this message translates to:
  /// **'Explore Catalog'**
  String get shopExploreCatalog;

  /// No description provided for @shopPopularHardware.
  ///
  /// In en, this message translates to:
  /// **'Popular hardware'**
  String get shopPopularHardware;

  /// No description provided for @shopCuratedForYou.
  ///
  /// In en, this message translates to:
  /// **'CURATED FOR YOU'**
  String get shopCuratedForYou;

  /// No description provided for @shopAdded.
  ///
  /// In en, this message translates to:
  /// **'Added'**
  String get shopAdded;

  /// No description provided for @shopAddToCart.
  ///
  /// In en, this message translates to:
  /// **'Add to Cart'**
  String get shopAddToCart;

  /// No description provided for @shopFreeDeliveryUnlocked.
  ///
  /// In en, this message translates to:
  /// **'Free delivery unlocked'**
  String get shopFreeDeliveryUnlocked;

  /// No description provided for @shopFreeDeliveryBody.
  ///
  /// In en, this message translates to:
  /// **'Secure delivery across Egypt on this order'**
  String get shopFreeDeliveryBody;

  /// No description provided for @shopUndo.
  ///
  /// In en, this message translates to:
  /// **'UNDO'**
  String get shopUndo;

  /// No description provided for @shopRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get shopRemove;

  /// No description provided for @shopDecreaseQuantity.
  ///
  /// In en, this message translates to:
  /// **'Decrease quantity'**
  String get shopDecreaseQuantity;

  /// No description provided for @shopIncreaseQuantity.
  ///
  /// In en, this message translates to:
  /// **'Increase quantity'**
  String get shopIncreaseQuantity;

  /// No description provided for @shopSubtotal.
  ///
  /// In en, this message translates to:
  /// **'Subtotal'**
  String get shopSubtotal;

  /// No description provided for @shopOrderSummary.
  ///
  /// In en, this message translates to:
  /// **'Order summary'**
  String get shopOrderSummary;

  /// No description provided for @shopPromoHint.
  ///
  /// In en, this message translates to:
  /// **'Promo code (e.g. GEARIX10)'**
  String get shopPromoHint;

  /// No description provided for @shopApply.
  ///
  /// In en, this message translates to:
  /// **'Apply'**
  String get shopApply;

  /// No description provided for @shopDeliveryFee.
  ///
  /// In en, this message translates to:
  /// **'Delivery Fee'**
  String get shopDeliveryFee;

  /// No description provided for @shopFree.
  ///
  /// In en, this message translates to:
  /// **'FREE'**
  String get shopFree;

  /// No description provided for @shopPromoDiscount.
  ///
  /// In en, this message translates to:
  /// **'Promo Discount'**
  String get shopPromoDiscount;

  /// No description provided for @shopTotalEgp.
  ///
  /// In en, this message translates to:
  /// **'Total in EGP'**
  String get shopTotalEgp;

  /// No description provided for @shopProceedCheckout.
  ///
  /// In en, this message translates to:
  /// **'Proceed to Checkout'**
  String get shopProceedCheckout;

  /// No description provided for @shopSecureCheckout.
  ///
  /// In en, this message translates to:
  /// **'Encrypted checkout · Buyer protection'**
  String get shopSecureCheckout;

  /// No description provided for @shopInvalidPromo.
  ///
  /// In en, this message translates to:
  /// **'Invalid promo code. Try \"GEARIX10\" or \"TECH15\".'**
  String get shopInvalidPromo;

  /// No description provided for @shopCartEmpty.
  ///
  /// In en, this message translates to:
  /// **'Your cart is empty.'**
  String get shopCartEmpty;

  /// No description provided for @shopCheckout.
  ///
  /// In en, this message translates to:
  /// **'Checkout'**
  String get shopCheckout;

  /// No description provided for @shopEmptyCheckoutTitle.
  ///
  /// In en, this message translates to:
  /// **'Cart is empty'**
  String get shopEmptyCheckoutTitle;

  /// No description provided for @shopEmptyCheckoutBody.
  ///
  /// In en, this message translates to:
  /// **'Please add products to your cart before proceeding to checkout.'**
  String get shopEmptyCheckoutBody;

  /// No description provided for @shopBrowseCatalog.
  ///
  /// In en, this message translates to:
  /// **'Browse Catalog'**
  String get shopBrowseCatalog;

  /// No description provided for @shopBack.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get shopBack;

  /// No description provided for @shopContactDelivery.
  ///
  /// In en, this message translates to:
  /// **'Contact & Delivery Address'**
  String get shopContactDelivery;

  /// No description provided for @shopContactDeliveryBody.
  ///
  /// In en, this message translates to:
  /// **'Provide your Egyptian shipping details for prompt dispatch'**
  String get shopContactDeliveryBody;

  /// No description provided for @shopPersonalInformation.
  ///
  /// In en, this message translates to:
  /// **'Personal Information'**
  String get shopPersonalInformation;

  /// No description provided for @shopFirstName.
  ///
  /// In en, this message translates to:
  /// **'First name'**
  String get shopFirstName;

  /// No description provided for @shopLastName.
  ///
  /// In en, this message translates to:
  /// **'Last name'**
  String get shopLastName;

  /// No description provided for @shopPhoneNumber.
  ///
  /// In en, this message translates to:
  /// **'Phone number (+20)'**
  String get shopPhoneNumber;

  /// No description provided for @shopEmailAddress.
  ///
  /// In en, this message translates to:
  /// **'Email address'**
  String get shopEmailAddress;

  /// No description provided for @shopDeliveryLocation.
  ///
  /// In en, this message translates to:
  /// **'Delivery Location (Egypt)'**
  String get shopDeliveryLocation;

  /// No description provided for @shopGovernorate.
  ///
  /// In en, this message translates to:
  /// **'Governorate'**
  String get shopGovernorate;

  /// No description provided for @shopCityDistrict.
  ///
  /// In en, this message translates to:
  /// **'City / District'**
  String get shopCityDistrict;

  /// No description provided for @shopStreetAddress.
  ///
  /// In en, this message translates to:
  /// **'Street address'**
  String get shopStreetAddress;

  /// No description provided for @shopStreetHint.
  ///
  /// In en, this message translates to:
  /// **'Street name, landmark, area'**
  String get shopStreetHint;

  /// No description provided for @shopBuilding.
  ///
  /// In en, this message translates to:
  /// **'Building, Floor & Apartment (optional)'**
  String get shopBuilding;

  /// No description provided for @shopBuildingHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. Building 12, Floor 3, Apt 302'**
  String get shopBuildingHint;

  /// No description provided for @shopSaveAddress.
  ///
  /// In en, this message translates to:
  /// **'Save this address for future hardware orders'**
  String get shopSaveAddress;

  /// No description provided for @shopShippingMethod.
  ///
  /// In en, this message translates to:
  /// **'Shipping Method'**
  String get shopShippingMethod;

  /// No description provided for @shopContinuePayment.
  ///
  /// In en, this message translates to:
  /// **'Continue to Payment'**
  String get shopContinuePayment;

  /// No description provided for @shopPaymentMethod.
  ///
  /// In en, this message translates to:
  /// **'Payment Method'**
  String get shopPaymentMethod;

  /// No description provided for @shopPaymentMethodBody.
  ///
  /// In en, this message translates to:
  /// **'Choose your preferred payment or installment option'**
  String get shopPaymentMethodBody;

  /// No description provided for @shopDemoMode.
  ///
  /// In en, this message translates to:
  /// **'DEMO MODE ACTIVE — No real card charges will occur. Safe checkout preview.'**
  String get shopDemoMode;

  /// No description provided for @shopReviewOrder.
  ///
  /// In en, this message translates to:
  /// **'Review Order'**
  String get shopReviewOrder;

  /// No description provided for @shopCardDetails.
  ///
  /// In en, this message translates to:
  /// **'Card Details · Visa, Mastercard or Meeza'**
  String get shopCardDetails;

  /// No description provided for @shopCardNumber.
  ///
  /// In en, this message translates to:
  /// **'Card Number'**
  String get shopCardNumber;

  /// No description provided for @shopCardholderName.
  ///
  /// In en, this message translates to:
  /// **'Cardholder Name'**
  String get shopCardholderName;

  /// No description provided for @shopCardExpiry.
  ///
  /// In en, this message translates to:
  /// **'Expires (MM/YY)'**
  String get shopCardExpiry;

  /// No description provided for @shopCardCvv.
  ///
  /// In en, this message translates to:
  /// **'CVV'**
  String get shopCardCvv;

  /// No description provided for @shopSelectWallet.
  ///
  /// In en, this message translates to:
  /// **'Select Mobile Wallet Provider'**
  String get shopSelectWallet;

  /// No description provided for @shopWalletProvider.
  ///
  /// In en, this message translates to:
  /// **'Wallet Provider'**
  String get shopWalletProvider;

  /// No description provided for @shopVodafoneCash.
  ///
  /// In en, this message translates to:
  /// **'Vodafone Cash (فودافون كاش)'**
  String get shopVodafoneCash;

  /// No description provided for @shopOrangeMoney.
  ///
  /// In en, this message translates to:
  /// **'Orange Money (أورنج كاش)'**
  String get shopOrangeMoney;

  /// No description provided for @shopEtisalatCash.
  ///
  /// In en, this message translates to:
  /// **'Etisalat Cash (اتصالات كاش)'**
  String get shopEtisalatCash;

  /// No description provided for @shopWePay.
  ///
  /// In en, this message translates to:
  /// **'WE Pay (وي باي)'**
  String get shopWePay;

  /// No description provided for @shopWalletOtp.
  ///
  /// In en, this message translates to:
  /// **'You will receive an OTP request on your wallet upon order placement.'**
  String get shopWalletOtp;

  /// No description provided for @shopInstapayTransfer.
  ///
  /// In en, this message translates to:
  /// **'InstaPay Egypt National Transfer'**
  String get shopInstapayTransfer;

  /// No description provided for @shopInstapayHandle.
  ///
  /// In en, this message translates to:
  /// **'InstaPay IPA Handle or Mobile'**
  String get shopInstapayHandle;

  /// No description provided for @shopInstapayHint.
  ///
  /// In en, this message translates to:
  /// **'username@instapay'**
  String get shopInstapayHint;

  /// No description provided for @shopInstapayBody.
  ///
  /// In en, this message translates to:
  /// **'Instant bank-to-bank settlement backed by the Central Bank of Egypt.'**
  String get shopInstapayBody;

  /// No description provided for @shopNbeInstallments.
  ///
  /// In en, this message translates to:
  /// **'National Bank of Egypt Installments'**
  String get shopNbeInstallments;

  /// No description provided for @shopInstallmentDuration.
  ///
  /// In en, this message translates to:
  /// **'Choose installment duration:'**
  String get shopInstallmentDuration;

  /// No description provided for @shopZeroInterest.
  ///
  /// In en, this message translates to:
  /// **'0% Int'**
  String get shopZeroInterest;

  /// No description provided for @shopLowInterest.
  ///
  /// In en, this message translates to:
  /// **'Low Int'**
  String get shopLowInterest;

  /// No description provided for @shopEstimatedMonthly.
  ///
  /// In en, this message translates to:
  /// **'Estimated monthly'**
  String get shopEstimatedMonthly;

  /// No description provided for @shopFlexiblePayments.
  ///
  /// In en, this message translates to:
  /// **'Flexible payments · ValU / BNPL'**
  String get shopFlexiblePayments;

  /// No description provided for @shopThreePayments.
  ///
  /// In en, this message translates to:
  /// **'3 Payments · 90 Days'**
  String get shopThreePayments;

  /// No description provided for @shopFourPayments.
  ///
  /// In en, this message translates to:
  /// **'4 Payments · 120 Days'**
  String get shopFourPayments;

  /// No description provided for @shopCashReminder.
  ///
  /// In en, this message translates to:
  /// **'Please have the exact cash amount ready upon delivery for fastest handover.'**
  String get shopCashReminder;

  /// No description provided for @shopOrderReview.
  ///
  /// In en, this message translates to:
  /// **'Order Review'**
  String get shopOrderReview;

  /// No description provided for @shopOrderReviewBody.
  ///
  /// In en, this message translates to:
  /// **'Verify your order details before final confirmation'**
  String get shopOrderReviewBody;

  /// No description provided for @shopShippingAddress.
  ///
  /// In en, this message translates to:
  /// **'Shipping Address'**
  String get shopShippingAddress;

  /// No description provided for @shopEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get shopEdit;

  /// No description provided for @shopPayUponDelivery.
  ///
  /// In en, this message translates to:
  /// **'Pay upon delivery in Egyptian Pounds'**
  String get shopPayUponDelivery;

  /// No description provided for @shopItemsSubtotal.
  ///
  /// In en, this message translates to:
  /// **'Items Subtotal'**
  String get shopItemsSubtotal;

  /// No description provided for @shopPlacingOrder.
  ///
  /// In en, this message translates to:
  /// **'Placing Order...'**
  String get shopPlacingOrder;

  /// No description provided for @shopPlaceOrder.
  ///
  /// In en, this message translates to:
  /// **'Place Order (Demo)'**
  String get shopPlaceOrder;

  /// No description provided for @shopRequired.
  ///
  /// In en, this message translates to:
  /// **'This field is required'**
  String get shopRequired;

  /// No description provided for @shopPhoneRequired.
  ///
  /// In en, this message translates to:
  /// **'Phone number is required'**
  String get shopPhoneRequired;

  /// No description provided for @shopPhoneInvalid.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid Egyptian phone number (e.g. 01012345678)'**
  String get shopPhoneInvalid;

  /// No description provided for @shopEmailRequired.
  ///
  /// In en, this message translates to:
  /// **'Email is required'**
  String get shopEmailRequired;

  /// No description provided for @shopEmailInvalid.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid email address'**
  String get shopEmailInvalid;

  /// No description provided for @shopShippingStep.
  ///
  /// In en, this message translates to:
  /// **'Shipping'**
  String get shopShippingStep;

  /// No description provided for @shopPaymentStep.
  ///
  /// In en, this message translates to:
  /// **'Payment'**
  String get shopPaymentStep;

  /// No description provided for @shopReviewStep.
  ///
  /// In en, this message translates to:
  /// **'Review'**
  String get shopReviewStep;

  /// No description provided for @shopOrderConfirmed.
  ///
  /// In en, this message translates to:
  /// **'Order Confirmed'**
  String get shopOrderConfirmed;

  /// No description provided for @shopGearSecured.
  ///
  /// In en, this message translates to:
  /// **'Your gear is secured'**
  String get shopGearSecured;

  /// No description provided for @shopGearSecuredBody.
  ///
  /// In en, this message translates to:
  /// **'We’ll test and securely pack your hardware before handing it to our verified courier.'**
  String get shopGearSecuredBody;

  /// No description provided for @shopConfirmed.
  ///
  /// In en, this message translates to:
  /// **'Confirmed'**
  String get shopConfirmed;

  /// No description provided for @shopQualityCheck.
  ///
  /// In en, this message translates to:
  /// **'Quality check'**
  String get shopQualityCheck;

  /// No description provided for @shopDispatch.
  ///
  /// In en, this message translates to:
  /// **'Dispatch'**
  String get shopDispatch;

  /// No description provided for @shopOrderOverview.
  ///
  /// In en, this message translates to:
  /// **'Order overview'**
  String get shopOrderOverview;

  /// No description provided for @shopTotalAmount.
  ///
  /// In en, this message translates to:
  /// **'Total amount'**
  String get shopTotalAmount;

  /// No description provided for @shopStatus.
  ///
  /// In en, this message translates to:
  /// **'Status'**
  String get shopStatus;

  /// No description provided for @shopProcessing.
  ///
  /// In en, this message translates to:
  /// **'Processing'**
  String get shopProcessing;

  /// No description provided for @shopEstimatedDelivery.
  ///
  /// In en, this message translates to:
  /// **'Estimated delivery'**
  String get shopEstimatedDelivery;

  /// No description provided for @shopDeliveryEstimate.
  ///
  /// In en, this message translates to:
  /// **'2–3 business days'**
  String get shopDeliveryEstimate;

  /// No description provided for @shopDeliveryAddress.
  ///
  /// In en, this message translates to:
  /// **'DELIVERY ADDRESS'**
  String get shopDeliveryAddress;

  /// No description provided for @shopPurchasedHardware.
  ///
  /// In en, this message translates to:
  /// **'Purchased hardware'**
  String get shopPurchasedHardware;

  /// No description provided for @shopEmailConfirmation.
  ///
  /// In en, this message translates to:
  /// **'Confirmation sent to your email'**
  String get shopEmailConfirmation;

  /// No description provided for @shopTrackOrder.
  ///
  /// In en, this message translates to:
  /// **'Track Order'**
  String get shopTrackOrder;

  /// No description provided for @shopContinueShopping.
  ///
  /// In en, this message translates to:
  /// **'Continue Shopping'**
  String get shopContinueShopping;

  /// No description provided for @shopMyOrders.
  ///
  /// In en, this message translates to:
  /// **'My Orders'**
  String get shopMyOrders;

  /// No description provided for @shopOrderHistory.
  ///
  /// In en, this message translates to:
  /// **'Order history'**
  String get shopOrderHistory;

  /// No description provided for @shopOrderHistoryBody.
  ///
  /// In en, this message translates to:
  /// **'Track active shipments or revisit past purchases.'**
  String get shopOrderHistoryBody;

  /// No description provided for @shopNoOrders.
  ///
  /// In en, this message translates to:
  /// **'No orders here yet'**
  String get shopNoOrders;

  /// No description provided for @shopNoOrdersBody.
  ///
  /// In en, this message translates to:
  /// **'Orders matching this status will appear here.'**
  String get shopNoOrdersBody;

  /// No description provided for @shopAllOrders.
  ///
  /// In en, this message translates to:
  /// **'All Orders'**
  String get shopAllOrders;

  /// No description provided for @shopActive.
  ///
  /// In en, this message translates to:
  /// **'Active'**
  String get shopActive;

  /// No description provided for @shopDelivered.
  ///
  /// In en, this message translates to:
  /// **'Delivered'**
  String get shopDelivered;

  /// No description provided for @shopInTransit.
  ///
  /// In en, this message translates to:
  /// **'In Transit'**
  String get shopInTransit;

  /// No description provided for @shopCancelled.
  ///
  /// In en, this message translates to:
  /// **'Cancelled'**
  String get shopCancelled;

  /// No description provided for @shopOrderTotal.
  ///
  /// In en, this message translates to:
  /// **'ORDER TOTAL'**
  String get shopOrderTotal;

  /// No description provided for @shopViewDetails.
  ///
  /// In en, this message translates to:
  /// **'View details'**
  String get shopViewDetails;

  /// No description provided for @shopOrderDetails.
  ///
  /// In en, this message translates to:
  /// **'Order Details'**
  String get shopOrderDetails;

  /// No description provided for @shopCopyOrderNumber.
  ///
  /// In en, this message translates to:
  /// **'Copy order number'**
  String get shopCopyOrderNumber;

  /// No description provided for @shopOrderNumberCopied.
  ///
  /// In en, this message translates to:
  /// **'Order number copied'**
  String get shopOrderNumberCopied;

  /// No description provided for @shopTrackingTimeline.
  ///
  /// In en, this message translates to:
  /// **'Tracking timeline'**
  String get shopTrackingTimeline;

  /// No description provided for @shopTrackingTimelineBody.
  ///
  /// In en, this message translates to:
  /// **'The latest order milestones appear here.'**
  String get shopTrackingTimelineBody;

  /// No description provided for @shopItemsInOrder.
  ///
  /// In en, this message translates to:
  /// **'Items in this order'**
  String get shopItemsInOrder;

  /// No description provided for @shopDeliveryPayment.
  ///
  /// In en, this message translates to:
  /// **'Delivery & payment'**
  String get shopDeliveryPayment;

  /// No description provided for @shopOrderHelp.
  ///
  /// In en, this message translates to:
  /// **'Need help with this order?'**
  String get shopOrderHelp;

  /// No description provided for @shopOrderPlaced.
  ///
  /// In en, this message translates to:
  /// **'Order placed'**
  String get shopOrderPlaced;

  /// No description provided for @shopOrderCancelled.
  ///
  /// In en, this message translates to:
  /// **'Order cancelled'**
  String get shopOrderCancelled;

  /// No description provided for @shopOrderCancelledBody.
  ///
  /// In en, this message translates to:
  /// **'This order will not be fulfilled'**
  String get shopOrderCancelledBody;

  /// No description provided for @shopPaymentConfirmed.
  ///
  /// In en, this message translates to:
  /// **'Payment confirmed'**
  String get shopPaymentConfirmed;

  /// No description provided for @shopPaymentVerified.
  ///
  /// In en, this message translates to:
  /// **'Payment details verified'**
  String get shopPaymentVerified;

  /// No description provided for @shopPreparedShipment.
  ///
  /// In en, this message translates to:
  /// **'Prepared for shipment'**
  String get shopPreparedShipment;

  /// No description provided for @shopItemsPreparing.
  ///
  /// In en, this message translates to:
  /// **'Your items are being prepared'**
  String get shopItemsPreparing;

  /// No description provided for @shopPackedGearix.
  ///
  /// In en, this message translates to:
  /// **'Packed by Gearix'**
  String get shopPackedGearix;

  /// No description provided for @shopTransit.
  ///
  /// In en, this message translates to:
  /// **'In transit'**
  String get shopTransit;

  /// No description provided for @shopPackageMoving.
  ///
  /// In en, this message translates to:
  /// **'Your package is moving through the delivery network'**
  String get shopPackageMoving;

  /// No description provided for @shopCompleted.
  ///
  /// In en, this message translates to:
  /// **'Completed'**
  String get shopCompleted;

  /// No description provided for @shopWaitingCourier.
  ///
  /// In en, this message translates to:
  /// **'Waiting for courier pickup'**
  String get shopWaitingCourier;

  /// No description provided for @shopPackageDelivered.
  ///
  /// In en, this message translates to:
  /// **'Package delivered successfully'**
  String get shopPackageDelivered;

  /// No description provided for @shopArrivalNotification.
  ///
  /// In en, this message translates to:
  /// **'We will notify you when it arrives'**
  String get shopArrivalNotification;

  /// No description provided for @shopPaymentMethodLower.
  ///
  /// In en, this message translates to:
  /// **'Payment method'**
  String get shopPaymentMethodLower;

  /// No description provided for @shopShippingAddressLower.
  ///
  /// In en, this message translates to:
  /// **'Shipping address'**
  String get shopShippingAddressLower;

  /// No description provided for @shopTotalPaid.
  ///
  /// In en, this message translates to:
  /// **'Total paid'**
  String get shopTotalPaid;

  /// No description provided for @shopCashDelivery.
  ///
  /// In en, this message translates to:
  /// **'Cash on Delivery'**
  String get shopCashDelivery;

  /// No description provided for @shopCashDeliveryBody.
  ///
  /// In en, this message translates to:
  /// **'Pay in cash when your order arrives'**
  String get shopCashDeliveryBody;

  /// No description provided for @shopCreditDebit.
  ///
  /// In en, this message translates to:
  /// **'Credit / Debit Card'**
  String get shopCreditDebit;

  /// No description provided for @shopCreditDebitBody.
  ///
  /// In en, this message translates to:
  /// **'Visa, MasterCard, or Meeza (Demo Mode)'**
  String get shopCreditDebitBody;

  /// No description provided for @shopPhoneWallet.
  ///
  /// In en, this message translates to:
  /// **'Phone Wallet'**
  String get shopPhoneWallet;

  /// No description provided for @shopPhoneWalletBody.
  ///
  /// In en, this message translates to:
  /// **'Vodafone Cash, Orange Money, Etisalat, WE'**
  String get shopPhoneWalletBody;

  /// No description provided for @shopInstapay.
  ///
  /// In en, this message translates to:
  /// **'InstaPay Egypt'**
  String get shopInstapay;

  /// No description provided for @shopInstapaySubtitle.
  ///
  /// In en, this message translates to:
  /// **'Instant national transfer via IPA handle'**
  String get shopInstapaySubtitle;

  /// No description provided for @shopNbe.
  ///
  /// In en, this message translates to:
  /// **'NBE Installments'**
  String get shopNbe;

  /// No description provided for @shopNbeBody.
  ///
  /// In en, this message translates to:
  /// **'Up to 24 months via National Bank of Egypt'**
  String get shopNbeBody;

  /// No description provided for @shopDivideDays.
  ///
  /// In en, this message translates to:
  /// **'Divide by Days'**
  String get shopDivideDays;

  /// No description provided for @shopDivideDaysBody.
  ///
  /// In en, this message translates to:
  /// **'Split into 3 or 4 flexible payments'**
  String get shopDivideDaysBody;

  /// No description provided for @shopStandardDelivery.
  ///
  /// In en, this message translates to:
  /// **'Standard Delivery'**
  String get shopStandardDelivery;

  /// No description provided for @shopStandardDeliveryBody.
  ///
  /// In en, this message translates to:
  /// **'2–4 business days'**
  String get shopStandardDeliveryBody;

  /// No description provided for @shopExpressDelivery.
  ///
  /// In en, this message translates to:
  /// **'Express Delivery'**
  String get shopExpressDelivery;

  /// No description provided for @shopExpressDeliveryBody.
  ///
  /// In en, this message translates to:
  /// **'Next business day'**
  String get shopExpressDeliveryBody;

  /// No description provided for @shopCartTitle.
  ///
  /// In en, this message translates to:
  /// **'Cart ({count})'**
  String shopCartTitle(int count);

  /// No description provided for @shopPromoApplied.
  ///
  /// In en, this message translates to:
  /// **'Promo code \"{code}\" applied successfully!'**
  String shopPromoApplied(String code);

  /// No description provided for @shopAddedToCart.
  ///
  /// In en, this message translates to:
  /// **'{name} added to your cart'**
  String shopAddedToCart(String name);

  /// No description provided for @shopRemoved.
  ///
  /// In en, this message translates to:
  /// **'{name} removed'**
  String shopRemoved(String name);

  /// No description provided for @shopStockLimit.
  ///
  /// In en, this message translates to:
  /// **'Max available stock reached ({count})'**
  String shopStockLimit(int count);

  /// No description provided for @shopReadyCheckout.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 item ready for checkout} other{{count} items ready for checkout}}'**
  String shopReadyCheckout(int count);

  /// No description provided for @shopPromoCode.
  ///
  /// In en, this message translates to:
  /// **'Promo: {code}'**
  String shopPromoCode(String code);

  /// No description provided for @shopSubtotalItems.
  ///
  /// In en, this message translates to:
  /// **'Subtotal ({count} items)'**
  String shopSubtotalItems(int count);

  /// No description provided for @shopWalletMobile.
  ///
  /// In en, this message translates to:
  /// **'{provider} Mobile Number'**
  String shopWalletMobile(String provider);

  /// No description provided for @shopMonths.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 month} other{{count} months}}'**
  String shopMonths(int count);

  /// No description provided for @shopMonthlyAmount.
  ///
  /// In en, this message translates to:
  /// **'{amount} / month'**
  String shopMonthlyAmount(String amount);

  /// No description provided for @shopSplitPayment.
  ///
  /// In en, this message translates to:
  /// **'Pay today {amount}, remaining {count} parts every 30 days without interest.'**
  String shopSplitPayment(String amount, int count);

  /// No description provided for @shopLocationEgypt.
  ///
  /// In en, this message translates to:
  /// **'{city}, {governorate}, Egypt'**
  String shopLocationEgypt(String city, String governorate);

  /// No description provided for @shopPhoneDelivery.
  ///
  /// In en, this message translates to:
  /// **'Phone: {phone} • {delivery}'**
  String shopPhoneDelivery(String phone, String delivery);

  /// No description provided for @shopCardEndingDemo.
  ///
  /// In en, this message translates to:
  /// **'Card ending in {digits} (Demo)'**
  String shopCardEndingDemo(String digits);

  /// No description provided for @shopInstallmentMonths.
  ///
  /// In en, this message translates to:
  /// **'{count} months installment plan'**
  String shopInstallmentMonths(int count);

  /// No description provided for @shopInstallmentPayments.
  ///
  /// In en, this message translates to:
  /// **'{count} installment payments'**
  String shopInstallmentPayments(int count);

  /// No description provided for @shopOrderItems.
  ///
  /// In en, this message translates to:
  /// **'Order Items ({count})'**
  String shopOrderItems(int count);

  /// No description provided for @shopQuantityPrice.
  ///
  /// In en, this message translates to:
  /// **'Qty: {count} × {price}'**
  String shopQuantityPrice(int count, String price);

  /// No description provided for @shopDeliveryType.
  ///
  /// In en, this message translates to:
  /// **'Delivery ({type})'**
  String shopDeliveryType(String type);

  /// No description provided for @shopDiscountCode.
  ///
  /// In en, this message translates to:
  /// **'Promo Discount ({code})'**
  String shopDiscountCode(String code);

  /// No description provided for @shopStepTitle.
  ///
  /// In en, this message translates to:
  /// **'Step {number}, {title}'**
  String shopStepTitle(int number, String title);

  /// No description provided for @shopStepOfThree.
  ///
  /// In en, this message translates to:
  /// **'STEP {number} OF 3'**
  String shopStepOfThree(String number);

  /// No description provided for @shopOrderConfirmedSemantic.
  ///
  /// In en, this message translates to:
  /// **'Order {number} confirmed successfully'**
  String shopOrderConfirmedSemantic(String number);

  /// No description provided for @shopOrderLines.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 line} other{{count} lines}}'**
  String shopOrderLines(int count);

  /// No description provided for @shopKeepOrder.
  ///
  /// In en, this message translates to:
  /// **'Keep {number} for support and tracking.'**
  String shopKeepOrder(String number);

  /// No description provided for @shopOrdersCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 order} other{{count} orders}}'**
  String shopOrdersCount(int count);

  /// No description provided for @shopOrderStats.
  ///
  /// In en, this message translates to:
  /// **'{active} active • {delivered} delivered'**
  String shopOrderStats(int active, int delivered);

  /// No description provided for @shopOrdersOnWay.
  ///
  /// In en, this message translates to:
  /// **'{count} on the way'**
  String shopOrdersOnWay(int count);

  /// No description provided for @shopFilterCount.
  ///
  /// In en, this message translates to:
  /// **'{label} orders, {count}'**
  String shopFilterCount(String label, int count);

  /// No description provided for @shopOrderDateItems.
  ///
  /// In en, this message translates to:
  /// **'{date} • {count, plural, =1{1 item} other{{count} items}}'**
  String shopOrderDateItems(String date, int count);

  /// No description provided for @shopQuantity.
  ///
  /// In en, this message translates to:
  /// **'Quantity {count}'**
  String shopQuantity(int count);

  /// No description provided for @shopMoreItems.
  ///
  /// In en, this message translates to:
  /// **'+{count} more items'**
  String shopMoreItems(int count);

  /// No description provided for @shopPlacedDateItems.
  ///
  /// In en, this message translates to:
  /// **'Placed {date} • {count, plural, =1{1 item} other{{count} items}}'**
  String shopPlacedDateItems(String date, int count);

  /// No description provided for @shopCardEnding.
  ///
  /// In en, this message translates to:
  /// **'Credit card ending in {digits}'**
  String shopCardEnding(String digits);

  /// No description provided for @checkoutHosted.
  ///
  /// In en, this message translates to:
  /// **'Enter your card details on Stripe after reviewing your Gearix quote.'**
  String get checkoutHosted;

  /// No description provided for @checkoutPay.
  ///
  /// In en, this message translates to:
  /// **'Continue to Stripe'**
  String get checkoutPay;

  /// No description provided for @checkoutUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Checkout is unavailable. Check your sign-in and connection.'**
  String get checkoutUnavailable;

  /// No description provided for @checkoutReceived.
  ///
  /// In en, this message translates to:
  /// **'Payment received. Fulfillment awaits confirmation.'**
  String get checkoutReceived;

  /// No description provided for @checkoutPaid.
  ///
  /// In en, this message translates to:
  /// **'Payment confirmed'**
  String get checkoutPaid;

  /// No description provided for @checkoutPending.
  ///
  /// In en, this message translates to:
  /// **'Awaiting payment confirmation'**
  String get checkoutPending;

  /// No description provided for @checkoutClosed.
  ///
  /// In en, this message translates to:
  /// **'This order is closed.'**
  String get checkoutClosed;

  /// No description provided for @checkoutRefresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh payment status'**
  String get checkoutRefresh;

  /// No description provided for @checkoutAttemptEnded.
  ///
  /// In en, this message translates to:
  /// **'The payment attempt ended without a confirmed payment.'**
  String get checkoutAttemptEnded;

  /// No description provided for @checkoutNeedsReview.
  ///
  /// In en, this message translates to:
  /// **'Gearix is reviewing this payment.'**
  String get checkoutNeedsReview;

  /// No description provided for @adminRefundOrders.
  ///
  /// In en, this message translates to:
  /// **'Refund management'**
  String get adminRefundOrders;

  /// No description provided for @adminRefundOrdersHint.
  ///
  /// In en, this message translates to:
  /// **'Financial order review'**
  String get adminRefundOrdersHint;

  /// No description provided for @refundPaymentFilter.
  ///
  /// In en, this message translates to:
  /// **'Payment status'**
  String get refundPaymentFilter;

  /// No description provided for @refundStateFilter.
  ///
  /// In en, this message translates to:
  /// **'Refund status'**
  String get refundStateFilter;

  /// No description provided for @refundAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get refundAll;

  /// No description provided for @refundPaid.
  ///
  /// In en, this message translates to:
  /// **'Paid'**
  String get refundPaid;

  /// No description provided for @refundPartiallyRefunded.
  ///
  /// In en, this message translates to:
  /// **'Partially refunded'**
  String get refundPartiallyRefunded;

  /// No description provided for @refundRefunded.
  ///
  /// In en, this message translates to:
  /// **'Refunded'**
  String get refundRefunded;

  /// No description provided for @refundReview.
  ///
  /// In en, this message translates to:
  /// **'Requires review'**
  String get refundReview;

  /// No description provided for @refundPending.
  ///
  /// In en, this message translates to:
  /// **'Refund pending'**
  String get refundPending;

  /// No description provided for @refundUnknown.
  ///
  /// In en, this message translates to:
  /// **'Refund outcome unknown'**
  String get refundUnknown;

  /// No description provided for @refundNeedsReview.
  ///
  /// In en, this message translates to:
  /// **'Refund needs review'**
  String get refundNeedsReview;

  /// No description provided for @refundNoOrders.
  ///
  /// In en, this message translates to:
  /// **'No orders match these filters.'**
  String get refundNoOrders;

  /// No description provided for @refundForbidden.
  ///
  /// In en, this message translates to:
  /// **'You do not have financial refund access.'**
  String get refundForbidden;

  /// No description provided for @refundLoadError.
  ///
  /// In en, this message translates to:
  /// **'Refund information could not be loaded.'**
  String get refundLoadError;

  /// No description provided for @refundDetails.
  ///
  /// In en, this message translates to:
  /// **'Refund details'**
  String get refundDetails;

  /// No description provided for @refundHistory.
  ///
  /// In en, this message translates to:
  /// **'Refund history'**
  String get refundHistory;

  /// No description provided for @refundCapacity.
  ///
  /// In en, this message translates to:
  /// **'Refund capacity'**
  String get refundCapacity;

  /// No description provided for @refundCaptured.
  ///
  /// In en, this message translates to:
  /// **'Original captured amount'**
  String get refundCaptured;

  /// No description provided for @refundAvailable.
  ///
  /// In en, this message translates to:
  /// **'Available to refund'**
  String get refundAvailable;

  /// No description provided for @refundCharge.
  ///
  /// In en, this message translates to:
  /// **'Original charge'**
  String get refundCharge;

  /// No description provided for @refundStatus.
  ///
  /// In en, this message translates to:
  /// **'Refund status'**
  String get refundStatus;

  /// No description provided for @refundReason.
  ///
  /// In en, this message translates to:
  /// **'Reason'**
  String get refundReason;

  /// No description provided for @refundCreated.
  ///
  /// In en, this message translates to:
  /// **'Created'**
  String get refundCreated;

  /// No description provided for @refundUpdated.
  ///
  /// In en, this message translates to:
  /// **'Last updated'**
  String get refundUpdated;

  /// No description provided for @refundTimeline.
  ///
  /// In en, this message translates to:
  /// **'Status history'**
  String get refundTimeline;

  /// No description provided for @refundDiagnostic.
  ///
  /// In en, this message translates to:
  /// **'Diagnostic code'**
  String get refundDiagnostic;

  /// No description provided for @refundNoHistory.
  ///
  /// In en, this message translates to:
  /// **'No refund requests recorded.'**
  String get refundNoHistory;

  /// No description provided for @refundRequestAction.
  ///
  /// In en, this message translates to:
  /// **'Request refund'**
  String get refundRequestAction;

  /// No description provided for @refundApproveDispatch.
  ///
  /// In en, this message translates to:
  /// **'Approve and dispatch'**
  String get refundApproveDispatch;

  /// No description provided for @refundReconcile.
  ///
  /// In en, this message translates to:
  /// **'Reconcile'**
  String get refundReconcile;

  /// No description provided for @refundResolveReview.
  ///
  /// In en, this message translates to:
  /// **'Resolve review'**
  String get refundResolveReview;

  /// No description provided for @refundAmount.
  ///
  /// In en, this message translates to:
  /// **'Amount'**
  String get refundAmount;

  /// No description provided for @refundReasonCategory.
  ///
  /// In en, this message translates to:
  /// **'Reason category'**
  String get refundReasonCategory;

  /// No description provided for @refundReasonDetail.
  ///
  /// In en, this message translates to:
  /// **'Reason details'**
  String get refundReasonDetail;

  /// No description provided for @refundConfirm.
  ///
  /// In en, this message translates to:
  /// **'Confirm refund request'**
  String get refundConfirm;

  /// No description provided for @refundCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get refundCancel;

  /// No description provided for @refundSubmit.
  ///
  /// In en, this message translates to:
  /// **'Submit request'**
  String get refundSubmit;

  /// No description provided for @refundSecondApproval.
  ///
  /// In en, this message translates to:
  /// **'A different financial administrator must approve and dispatch this request.'**
  String get refundSecondApproval;

  /// No description provided for @refundStatusReserved.
  ///
  /// In en, this message translates to:
  /// **'Reserved'**
  String get refundStatusReserved;

  /// No description provided for @refundStatusDispatching.
  ///
  /// In en, this message translates to:
  /// **'Dispatching'**
  String get refundStatusDispatching;

  /// No description provided for @refundStatusPending.
  ///
  /// In en, this message translates to:
  /// **'Pending'**
  String get refundStatusPending;

  /// No description provided for @refundStatusUnknown.
  ///
  /// In en, this message translates to:
  /// **'Unknown'**
  String get refundStatusUnknown;

  /// No description provided for @refundStatusSucceeded.
  ///
  /// In en, this message translates to:
  /// **'Succeeded'**
  String get refundStatusSucceeded;

  /// No description provided for @refundStatusFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed'**
  String get refundStatusFailed;

  /// No description provided for @refundStatusCanceled.
  ///
  /// In en, this message translates to:
  /// **'Canceled'**
  String get refundStatusCanceled;

  /// No description provided for @refundStatusNeedsReview.
  ///
  /// In en, this message translates to:
  /// **'Needs financial review'**
  String get refundStatusNeedsReview;

  /// No description provided for @refundReasonCustomerCancellation.
  ///
  /// In en, this message translates to:
  /// **'Customer cancellation'**
  String get refundReasonCustomerCancellation;

  /// No description provided for @refundReasonDamaged.
  ///
  /// In en, this message translates to:
  /// **'Damaged or defective'**
  String get refundReasonDamaged;

  /// No description provided for @refundReasonWrongItem.
  ///
  /// In en, this message translates to:
  /// **'Wrong item delivered'**
  String get refundReasonWrongItem;

  /// No description provided for @refundReasonShortage.
  ///
  /// In en, this message translates to:
  /// **'Fulfillment shortage'**
  String get refundReasonShortage;

  /// No description provided for @refundReasonOvercharge.
  ///
  /// In en, this message translates to:
  /// **'Overcharge or duplicate'**
  String get refundReasonOvercharge;

  /// No description provided for @refundReasonGoodwill.
  ///
  /// In en, this message translates to:
  /// **'Goodwill adjustment'**
  String get refundReasonGoodwill;

  /// No description provided for @refundApprovalConflict.
  ///
  /// In en, this message translates to:
  /// **'This action was not accepted. Check the request state and approval permissions.'**
  String get refundApprovalConflict;

  /// No description provided for @refundRequestSubmitted.
  ///
  /// In en, this message translates to:
  /// **'Refund request reserved for separate approval.'**
  String get refundRequestSubmitted;

  /// No description provided for @refundNoCapacity.
  ///
  /// In en, this message translates to:
  /// **'Refund capacity is unavailable or requires review.'**
  String get refundNoCapacity;

  /// No description provided for @refundExternal.
  ///
  /// In en, this message translates to:
  /// **'External provider refund — review required'**
  String get refundExternal;

  /// No description provided for @refundConfirmAbsence.
  ///
  /// In en, this message translates to:
  /// **'Confirm no provider refund exists'**
  String get refundConfirmAbsence;

  /// No description provided for @refundActionCompleted.
  ///
  /// In en, this message translates to:
  /// **'Refund action completed. Confirm the current status below.'**
  String get refundActionCompleted;

  /// No description provided for @refundActiveRequestBlocksNew.
  ///
  /// In en, this message translates to:
  /// **'An unresolved refund already reserves capacity. Reconcile or review that request first.'**
  String get refundActiveRequestBlocksNew;

  /// No description provided for @refundNoActivity.
  ///
  /// In en, this message translates to:
  /// **'No refund activity'**
  String get refundNoActivity;

  /// No description provided for @adminDashboard.
  ///
  /// In en, this message translates to:
  /// **'Admin Dashboard'**
  String get adminDashboard;

  /// No description provided for @adminDashboardHint.
  ///
  /// In en, this message translates to:
  /// **'Orders, payments, refunds, permissions & audit'**
  String get adminDashboardHint;

  /// No description provided for @adminOverview.
  ///
  /// In en, this message translates to:
  /// **'Overview'**
  String get adminOverview;

  /// No description provided for @adminOrdersTab.
  ///
  /// In en, this message translates to:
  /// **'Orders'**
  String get adminOrdersTab;

  /// No description provided for @adminPermissionsTab.
  ///
  /// In en, this message translates to:
  /// **'Permissions'**
  String get adminPermissionsTab;

  /// No description provided for @adminAuditTab.
  ///
  /// In en, this message translates to:
  /// **'Audit & Activity'**
  String get adminAuditTab;

  /// No description provided for @adminTotalOrders.
  ///
  /// In en, this message translates to:
  /// **'Total orders'**
  String get adminTotalOrders;

  /// No description provided for @adminPaidOrders.
  ///
  /// In en, this message translates to:
  /// **'Paid orders'**
  String get adminPaidOrders;

  /// No description provided for @adminUnpaidOrders.
  ///
  /// In en, this message translates to:
  /// **'Unpaid orders'**
  String get adminUnpaidOrders;

  /// No description provided for @adminPartiallyRefundedOrders.
  ///
  /// In en, this message translates to:
  /// **'Partially refunded'**
  String get adminPartiallyRefundedOrders;

  /// No description provided for @adminRefundedOrders.
  ///
  /// In en, this message translates to:
  /// **'Fully refunded'**
  String get adminRefundedOrders;

  /// No description provided for @adminRequiresReviewOrders.
  ///
  /// In en, this message translates to:
  /// **'Requires financial review'**
  String get adminRequiresReviewOrders;

  /// No description provided for @adminPendingRefundRequests.
  ///
  /// In en, this message translates to:
  /// **'Pending refund requests'**
  String get adminPendingRefundRequests;

  /// No description provided for @adminUnknownRefundRequests.
  ///
  /// In en, this message translates to:
  /// **'Unknown refund requests'**
  String get adminUnknownRefundRequests;

  /// No description provided for @adminExternalNeedsReview.
  ///
  /// In en, this message translates to:
  /// **'External refunds requiring review'**
  String get adminExternalNeedsReview;

  /// No description provided for @adminRefundsDisabledBanner.
  ///
  /// In en, this message translates to:
  /// **'Refund execution is disabled (Refunds:Enabled = false). Dashboard is running in read-only monitoring mode.'**
  String get adminRefundsDisabledBanner;

  /// No description provided for @adminReadOnlyAuditBadge.
  ///
  /// In en, this message translates to:
  /// **'Read-only financial audit'**
  String get adminReadOnlyAuditBadge;

  /// No description provided for @adminWriteEnabledBadge.
  ///
  /// In en, this message translates to:
  /// **'Financial write enabled'**
  String get adminWriteEnabledBadge;

  /// No description provided for @adminOrderIdFilter.
  ///
  /// In en, this message translates to:
  /// **'Order ID'**
  String get adminOrderIdFilter;

  /// No description provided for @adminCustomerFilter.
  ///
  /// In en, this message translates to:
  /// **'Customer (name or email)'**
  String get adminCustomerFilter;

  /// No description provided for @adminFulfillmentFilter.
  ///
  /// In en, this message translates to:
  /// **'Fulfillment status'**
  String get adminFulfillmentFilter;

  /// No description provided for @adminProviderFilter.
  ///
  /// In en, this message translates to:
  /// **'Payment provider'**
  String get adminProviderFilter;

  /// No description provided for @adminDateFrom.
  ///
  /// In en, this message translates to:
  /// **'From date'**
  String get adminDateFrom;

  /// No description provided for @adminDateTo.
  ///
  /// In en, this message translates to:
  /// **'To date'**
  String get adminDateTo;

  /// No description provided for @adminClearFilters.
  ///
  /// In en, this message translates to:
  /// **'Clear filters'**
  String get adminClearFilters;

  /// No description provided for @adminApplyFilters.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get adminApplyFilters;

  /// No description provided for @adminOrderInfo.
  ///
  /// In en, this message translates to:
  /// **'Order information'**
  String get adminOrderInfo;

  /// No description provided for @adminCustomerInfo.
  ///
  /// In en, this message translates to:
  /// **'Customer information'**
  String get adminCustomerInfo;

  /// No description provided for @adminShippingInfo.
  ///
  /// In en, this message translates to:
  /// **'Shipping address'**
  String get adminShippingInfo;

  /// No description provided for @adminItems.
  ///
  /// In en, this message translates to:
  /// **'Order items'**
  String get adminItems;

  /// No description provided for @adminPaymentInfo.
  ///
  /// In en, this message translates to:
  /// **'Payment attempts & transactions'**
  String get adminPaymentInfo;

  /// No description provided for @adminPaymentAttempts.
  ///
  /// In en, this message translates to:
  /// **'Payment attempts'**
  String get adminPaymentAttempts;

  /// No description provided for @adminPaymentTransactions.
  ///
  /// In en, this message translates to:
  /// **'Transactions ledger'**
  String get adminPaymentTransactions;

  /// No description provided for @adminRefundInfo.
  ///
  /// In en, this message translates to:
  /// **'Refund requests & external refunds'**
  String get adminRefundInfo;

  /// No description provided for @adminExternalRefunds.
  ///
  /// In en, this message translates to:
  /// **'External Stripe refunds'**
  String get adminExternalRefunds;

  /// No description provided for @adminNoExternalRefunds.
  ///
  /// In en, this message translates to:
  /// **'No external provider refunds recorded.'**
  String get adminNoExternalRefunds;

  /// No description provided for @adminNoAttempts.
  ///
  /// In en, this message translates to:
  /// **'No payment attempts recorded.'**
  String get adminNoAttempts;

  /// No description provided for @adminNoTransactions.
  ///
  /// In en, this message translates to:
  /// **'No payment transactions recorded.'**
  String get adminNoTransactions;

  /// No description provided for @adminRefundsDisabledNotice.
  ///
  /// In en, this message translates to:
  /// **'Live refund creation and provider capacity verification are disabled while Refunds:Enabled is false.'**
  String get adminRefundsDisabledNotice;

  /// No description provided for @adminPermissionsReadOnlyNotice.
  ///
  /// In en, this message translates to:
  /// **'Permissions management is strictly read-only. Financial role assignment cannot be changed through the UI.'**
  String get adminPermissionsReadOnlyNotice;

  /// No description provided for @adminRegisteredAdmins.
  ///
  /// In en, this message translates to:
  /// **'Registered administrative users'**
  String get adminRegisteredAdmins;

  /// No description provided for @adminRoleMatrix.
  ///
  /// In en, this message translates to:
  /// **'Role permissions matrix'**
  String get adminRoleMatrix;

  /// No description provided for @adminEndpointPolicies.
  ///
  /// In en, this message translates to:
  /// **'Endpoint authorization policies'**
  String get adminEndpointPolicies;

  /// No description provided for @adminCurrentActor.
  ///
  /// In en, this message translates to:
  /// **'Authenticated administrator'**
  String get adminCurrentActor;

  /// No description provided for @adminAllowed.
  ///
  /// In en, this message translates to:
  /// **'Allowed'**
  String get adminAllowed;

  /// No description provided for @adminForbidden.
  ///
  /// In en, this message translates to:
  /// **'Forbidden'**
  String get adminForbidden;

  /// No description provided for @adminLockedOut.
  ///
  /// In en, this message translates to:
  /// **'Locked out'**
  String get adminLockedOut;

  /// No description provided for @adminActive.
  ///
  /// In en, this message translates to:
  /// **'Active'**
  String get adminActive;

  /// No description provided for @adminAuditEmpty.
  ///
  /// In en, this message translates to:
  /// **'No administrative or financial audit events found.'**
  String get adminAuditEmpty;

  /// No description provided for @adminStorefront.
  ///
  /// In en, this message translates to:
  /// **'Storefront'**
  String get adminStorefront;

  /// No description provided for @adminSignInRequired.
  ///
  /// In en, this message translates to:
  /// **'Sign in with an authorized administrative account to open the dashboard.'**
  String get adminSignInRequired;

  /// No description provided for @adminUnpaid.
  ///
  /// In en, this message translates to:
  /// **'Unpaid'**
  String get adminUnpaid;

  /// No description provided for @adminPartiallyPaid.
  ///
  /// In en, this message translates to:
  /// **'Partially paid'**
  String get adminPartiallyPaid;

  /// No description provided for @adminPaymentPlansTab.
  ///
  /// In en, this message translates to:
  /// **'Payment plans'**
  String get adminPaymentPlansTab;

  /// No description provided for @adminNoPaymentPlans.
  ///
  /// In en, this message translates to:
  /// **'No payment plans found.'**
  String get adminNoPaymentPlans;

  /// No description provided for @adminInstallments.
  ///
  /// In en, this message translates to:
  /// **'installments'**
  String get adminInstallments;

  /// No description provided for @adminNotificationHistory.
  ///
  /// In en, this message translates to:
  /// **'Notification history'**
  String get adminNotificationHistory;

  /// No description provided for @adminNoNotifications.
  ///
  /// In en, this message translates to:
  /// **'No notifications recorded.'**
  String get adminNoNotifications;

  /// No description provided for @adminNotificationAttempts.
  ///
  /// In en, this message translates to:
  /// **'Attempts'**
  String get adminNotificationAttempts;

  /// No description provided for @adminResendNotification.
  ///
  /// In en, this message translates to:
  /// **'Queue resend'**
  String get adminResendNotification;

  /// No description provided for @adminNotificationQueued.
  ///
  /// In en, this message translates to:
  /// **'Notification queued for delivery.'**
  String get adminNotificationQueued;

  /// No description provided for @adminCancelPlan.
  ///
  /// In en, this message translates to:
  /// **'Cancel payment plan'**
  String get adminCancelPlan;

  /// No description provided for @adminCancelReason.
  ///
  /// In en, this message translates to:
  /// **'Reason (at least 10 characters)'**
  String get adminCancelReason;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['ar', 'en'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'ar':
      return AppLocalizationsAr();
    case 'en':
      return AppLocalizationsEn();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
