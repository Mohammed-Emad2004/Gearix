// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Arabic (`ar`).
class AppLocalizationsAr extends AppLocalizations {
  AppLocalizationsAr([String locale = 'ar']) : super(locale);

  @override
  String get ordersError => 'تعذّر تحميل طلباتك.';

  @override
  String get ordersRefresh => 'تحديث الطلبات';

  @override
  String get ordersFilterEmpty => 'لا توجد طلبات مطابقة';

  @override
  String get ordersPending => 'بانتظار الدفع';

  @override
  String get ordersExpired => 'منتهي الصلاحية';

  @override
  String get ordersShipped => 'تم الشحن';

  @override
  String get ordersPayment => 'حالة الدفع';

  @override
  String get ordersUnpaid => 'غير مدفوع';

  @override
  String get ordersPaid => 'مدفوع';

  @override
  String get ordersPartial => 'مدفوع جزئيًا';

  @override
  String get ordersRefunded => 'تم رد المبلغ';

  @override
  String get ordersPartialRefund => 'تم رد جزء من المبلغ';

  @override
  String get ordersReview => 'يتطلب المراجعة';

  @override
  String get ordersSignIn => 'سجّل الدخول لعرض طلباتك.';

  @override
  String get stripeReturned => 'العودة من صفحة الدفع';

  @override
  String get stripeInterrupted => 'لم تكتمل خطوات الدفع';

  @override
  String get stripeMissing => 'مرجع جلسة الدفع مفقود أو غير صالح.';

  @override
  String get stripeSuccessBody =>
      'تعرض Gearix حالة الدفع بعد التحقق من إشعار الدفع الوارد من Stripe. العودة إلى هذه الصفحة لا تؤكد إتمام الدفع.';

  @override
  String get stripeCancelBody =>
      'لقد غادرت صفحة الدفع في Stripe. لا تؤكد هذه الصفحة إلغاء طلبك أو إتاحة المخزون المحجوز من جديد.';

  @override
  String get stripeReturnStore => 'العودة إلى المتجر';

  @override
  String get coreLoading => 'جارٍ التحميل';

  @override
  String get homeAssistant => 'مساعد Gearix';

  @override
  String get homePreviousItems => 'العناصر السابقة';

  @override
  String get homeNextItems => 'العناصر التالية';

  @override
  String get acctSettings => 'الإعدادات';

  @override
  String get acctAppearance => 'المظهر';

  @override
  String get acctAppearanceHint => 'اختر مظهر Gearix على هذا الجهاز.';

  @override
  String get acctThemeMode => 'وضع المظهر';

  @override
  String get acctSystem => 'النظام';

  @override
  String get acctDark => 'داكن';

  @override
  String get acctLight => 'فاتح';

  @override
  String get acctNotifications => 'الإشعارات';

  @override
  String get acctNotificationsHint => 'تحكّم في التنبيهات التي تصلك.';

  @override
  String get acctPushNotifications => 'الإشعارات الفورية';

  @override
  String get acctPushHint => 'عروض الأجهزة وأخبار Gearix';

  @override
  String get acctOrderAlerts => 'تنبيهات حالة الطلب';

  @override
  String get acctOrderAlertsHint => 'تحديثات الشحن والتوصيل';

  @override
  String get acctPromotionalEmails => 'رسائل العروض';

  @override
  String get acctPromotionalHint => 'خصومات مميزة وقسائم شراء';

  @override
  String get acctRegionDisplay => 'المنطقة والعرض';

  @override
  String get acctLanguage => 'اللغة';

  @override
  String get acctCurrency => 'العملة';

  @override
  String get acctCurrencyCode => 'ج.م.';

  @override
  String get acctLegalApp => 'المعلومات القانونية والتطبيق';

  @override
  String get acctTerms => 'شروط الخدمة';

  @override
  String get acctTermsBody =>
      'باستخدام Gearix، فإنك توافق على شروط الشراء وإجراءات ضمان الشركة المصنّعة وإمكانية الإرجاع خلال 14 يومًا من الاستلام.';

  @override
  String get acctPrivacy => 'سياسة الخصوصية';

  @override
  String get acctPrivacyBody =>
      'يجمع Gearix المعلومات اللازمة فقط لتوصيل الطلبات بأمان وتحسين تجربة تسوّق الأجهزة.';

  @override
  String get acctVersion => 'إصدار التطبيق';

  @override
  String get acctDone => 'تم';

  @override
  String get acctSignOutQuestion => 'هل تريد تسجيل الخروج من Gearix؟';

  @override
  String get acctSignOutHint =>
      'ستبقى سلة التسوّق على هذا الجهاز، ويمكنك تسجيل الدخول مجددًا في أي وقت.';

  @override
  String get acctStaySignedIn => 'البقاء مسجّلًا';

  @override
  String get acctSignOut => 'تسجيل الخروج';

  @override
  String get acctSignOutButton => 'تسجيل الخروج';

  @override
  String get acctMyAccount => 'حسابي';

  @override
  String get acctOrders => 'الطلبات';

  @override
  String get acctAddresses => 'العناوين';

  @override
  String get acctWishlist => 'المفضلة';

  @override
  String get acctYourGearix => 'حسابك في Gearix';

  @override
  String get acctYourGearixHint => 'طلباتك وأجهزتك المفضلة وتفاصيل التوصيل';

  @override
  String get acctMyOrders => 'طلباتي';

  @override
  String get acctMyOrdersHint => 'سجل الطلبات والتتبّع والفواتير';

  @override
  String get acctShippingAddresses => 'عناوين الشحن';

  @override
  String get acctShippingAddressesHint => 'عناوين التوصيل المحفوظة';

  @override
  String get acctFavorites => 'المفضلة وقائمة الرغبات';

  @override
  String get acctFavoritesHint => 'أجهزة محفوظة للشراء لاحقًا';

  @override
  String get acctSupportPreferences => 'الدعم والتفضيلات';

  @override
  String get acctSettingsHint => 'تفضيلات المظهر والإشعارات';

  @override
  String get acctAbout => 'عن Gearix';

  @override
  String get acctAboutHint => 'التزامنا وضمان الأجهزة';

  @override
  String get acctContact => 'تواصل مع الدعم';

  @override
  String get acctContactHint => 'تحدّث مع خبرائنا في الأجهزة';

  @override
  String get acctProfileInitials => 'الصورة الرمزية للحساب';

  @override
  String get acctVerifiedMember => 'عضو موثّق';

  @override
  String get acctEditProfile => 'تعديل الملف الشخصي';

  @override
  String get acctEditProfileTitle => 'تعديل الملف الشخصي';

  @override
  String get acctProtectedAccount => 'حساب Gearix محمي';

  @override
  String get acctProtectedAccountHint => 'شراء آمن وسجلات ضمان معتمدة';

  @override
  String get acctDefaultAddressUpdated => 'تم تحديث عنوان التوصيل الافتراضي';

  @override
  String get acctUndo => 'تراجع';

  @override
  String get acctNoAddresses => 'لا توجد عناوين محفوظة';

  @override
  String get acctNoAddressesHint =>
      'أضف عنوان توصيل الآن لإتمام الشراء بسرعة لاحقًا.';

  @override
  String get acctAddAddress => 'إضافة عنوان';

  @override
  String get acctDeliveryDestinations => 'عناوين التوصيل';

  @override
  String get acctDefaultCheckoutHint =>
      'يتم تحديد عنوانك الافتراضي تلقائيًا عند إتمام الشراء.';

  @override
  String get acctAddNewAddress => 'إضافة عنوان جديد';

  @override
  String get acctAddDeliveryAddress => 'إضافة عنوان توصيل';

  @override
  String get acctDeliveryCalculationHint =>
      'يُستخدم لحساب تكلفة التوصيل عند الشراء';

  @override
  String get acctAddressLabel => 'اسم العنوان';

  @override
  String get acctAddressLabelHint => 'المنزل أو العمل أو أي اسم آخر';

  @override
  String get acctRecipientName => 'اسم المستلم';

  @override
  String get acctPhoneNumber => 'رقم الهاتف';

  @override
  String get acctEgyptPhoneError => 'أدخل رقم هاتف مصريًا صحيحًا';

  @override
  String get acctGovernorate => 'المحافظة';

  @override
  String get acctCityDistrict => 'المدينة / الحي';

  @override
  String get acctStreetBuilding => 'الشارع والمبنى';

  @override
  String get acctFloorApartment => 'الطابق / الشقة (اختياري)';

  @override
  String get acctSaveAddress => 'حفظ العنوان';

  @override
  String get acctDefault => 'افتراضي';

  @override
  String get acctMakeDefault => 'تعيين كافتراضي';

  @override
  String get acctSelectedAtCheckout => 'محدّد عند إتمام الشراء';

  @override
  String get acctRequired => 'هذا الحقل مطلوب';

  @override
  String get acctProfileSaved => 'تم تحديث بيانات الملف الشخصي بنجاح';

  @override
  String get acctPersonalDetails => 'البيانات الشخصية';

  @override
  String get acctPersonalDetailsHint =>
      'احرص على تحديث بيانات التواصل والتوصيل.';

  @override
  String get acctFullName => 'الاسم الكامل';

  @override
  String get acctFullNameError => 'أدخل اسمك الكامل';

  @override
  String get acctEmailAddress => 'البريد الإلكتروني';

  @override
  String get acctEmailError => 'أدخل بريدًا إلكترونيًا صحيحًا';

  @override
  String get acctPhoneError => 'أدخل رقم هاتف صحيحًا';

  @override
  String get acctCityRegion => 'المدينة / المنطقة';

  @override
  String get acctCityRegionError => 'أدخل مدينتك أو منطقتك';

  @override
  String get acctSaveChanges => 'حفظ التغييرات';

  @override
  String get acctChangePhoto => 'تغيير صورة الملف الشخصي';

  @override
  String get acctPhotoComingSoon =>
      'ستتوفر إمكانية اختيار صورة الملف الشخصي قريبًا.';

  @override
  String get acctVerifiedAccount => 'حساب موثّق';

  @override
  String get acctPersonalPrivacy =>
      'تُستخدم بياناتك الشخصية فقط لإتمام الشراء والتوصيل بأمان.';

  @override
  String get acctGenuineProducts => 'منتجات أصلية 100٪';

  @override
  String get acctGenuineProductsHint =>
      'من موزّعين معتمدين مع ضمان رسمي من الشركة المصنّعة.';

  @override
  String get acctFastDelivery => 'توصيل سريع وآمن';

  @override
  String get acctFastDeliveryHint =>
      'توصيل موثوق إلى باب منزلك في القاهرة والجيزة وجميع المحافظات.';

  @override
  String get acctExpertSupport => 'دعم فني متخصص';

  @override
  String get acctExpertSupportHint =>
      'يساعدك خبراء الأجهزة على اختيار قطع متوافقة والتجميعة المناسبة.';

  @override
  String get acctReturnGuarantee => 'ضمان إرجاع خلال 14 يومًا';

  @override
  String get acctReturnGuaranteeHint =>
      'إجراءات واضحة للاستبدال أو استرداد المبلغ للمنتجات المعيبة المستوفية للشروط.';

  @override
  String get acctPromise => 'وعد Gearix';

  @override
  String get acctPromiseHint => 'أجهزة متميزة يدعمها خبراء يفهمون احتياجاتك.';

  @override
  String get acctBuiltForEnthusiasts => 'صُمّم لعشّاق الأجهزة';

  @override
  String get acctBuiltForEnthusiastsHint =>
      'صمّمنا صفحات المنتجات وخطوات الشراء وقنوات الدعم لتسهيل اختيار الأجهزة المناسبة مهما كانت التفاصيل.';

  @override
  String get acctAboutVersion => 'Gearix  •  الإصدار 1.0.0';

  @override
  String get acctCopyright =>
      '© 2026 Gearix Technology Systems S.A.E.\nجميع الحقوق محفوظة.';

  @override
  String get acctHardwareTitle => 'أجهزة GEARIX';

  @override
  String get acctTrustedDestination =>
      'وجهتك الموثوقة لأجهزة الحوسبة والتقنية المتميزة في مصر.';

  @override
  String get acctEgyptianSpecialists => 'خبراء الأجهزة في مصر';

  @override
  String get acctMessageSuccess =>
      'تم إرسال رسالتك. سيتواصل معك فريق الدعم قريبًا.';

  @override
  String get acctRealExperts => 'مساعدة متخصصة من خبراء الأجهزة';

  @override
  String get acctRealExpertsHint =>
      'أخبرنا بما تريد تجميعه أو شراءه أو إصلاحه. نرد عادةً خلال يوم عمل واحد.';

  @override
  String get acctDirectChannels => 'وسائل التواصل المباشر';

  @override
  String get acctCopyHint => 'اضغط على بيانات التواصل لنسخها.';

  @override
  String get acctPhone => 'الهاتف';

  @override
  String get acctEmail => 'البريد الإلكتروني';

  @override
  String get acctSupportHours => 'مواعيد الدعم';

  @override
  String get acctSupportHoursValue =>
      'السبت – الخميس\n9:00 صباحًا – 9:00 مساءً';

  @override
  String get acctSendMessageTitle => 'أرسل رسالة';

  @override
  String get acctIncludeOrderNumber =>
      'اذكر رقم الطلب إذا كان استفسارك متعلقًا بطلب.';

  @override
  String get acctName => 'الاسم';

  @override
  String get acctNameError => 'أدخل اسمك';

  @override
  String get acctTopic => 'الموضوع';

  @override
  String get acctProductInquiry => 'استفسار عن منتج';

  @override
  String get acctOrderStatus => 'حالة الطلب';

  @override
  String get acctWarrantyReturns => 'الضمان والإرجاع';

  @override
  String get acctTechnicalSupport => 'الدعم الفني';

  @override
  String get acctHowCanWeHelp => 'كيف يمكننا مساعدتك؟';

  @override
  String get acctMessageDetailError => 'يرجى إضافة المزيد من التفاصيل';

  @override
  String get acctMessageSent => 'تم إرسال الرسالة';

  @override
  String get acctSendMessage => 'إرسال الرسالة';

  @override
  String get authWelcomeBack => 'مرحبًا بعودتك';

  @override
  String get authSignInHint => 'سجّل الدخول لمتابعة التسوّق مع Gearix';

  @override
  String get authPassword => 'كلمة المرور';

  @override
  String get authPasswordHint => 'أدخل كلمة المرور';

  @override
  String get authShowPassword => 'إظهار كلمة المرور';

  @override
  String get authHidePassword => 'إخفاء كلمة المرور';

  @override
  String get authPasswordError => 'أدخل 6 أحرف على الأقل';

  @override
  String get authForgotPasswordLink => 'هل نسيت كلمة المرور؟';

  @override
  String get authSignIn => 'تسجيل الدخول';

  @override
  String get authOrContinueWith => 'أو المتابعة باستخدام';

  @override
  String get authNoAccount => 'ليس لديك حساب؟';

  @override
  String get authSignUp => 'إنشاء حساب';

  @override
  String get authGuest => 'المتابعة كضيف';

  @override
  String get authAcceptTermsError => 'يرجى الموافقة على الشروط للمتابعة.';

  @override
  String get authCreateAccount => 'إنشاء حساب';

  @override
  String get authCreateAccountHint => 'انضم إلى Gearix واختر تجهيزاتك القادمة';

  @override
  String get authPasswordMinimum => '6 أحرف على الأقل';

  @override
  String get authTermsConsent => 'أوافق على شروط الخدمة وسياسة الخصوصية';

  @override
  String get authAlreadyHaveAccount => 'لديك حساب بالفعل؟';

  @override
  String get authForgotPassword => 'استعادة كلمة المرور';

  @override
  String get authForgotPasswordHint => 'سنرسل رمز التحقّق إلى بريدك الإلكتروني';

  @override
  String get authSendCode => 'إرسال الرمز';

  @override
  String get authVerification => 'التحقّق';

  @override
  String get authCodeSemantics => 'رمز تحقّق مكوّن من أربعة أرقام';

  @override
  String get authVerify => 'تحقّق';

  @override
  String get authCodeSent => 'تم إرسال رمز تجريبي جديد.';

  @override
  String get authResendCode => 'لم يصلك الرمز؟ أعد الإرسال';

  @override
  String get authNewPassword => 'كلمة مرور جديدة';

  @override
  String get authNewPasswordHint => 'اختر كلمة مرور آمنة لحسابك';

  @override
  String get authConfirmPassword => 'تأكيد كلمة المرور';

  @override
  String get authShowPasswordConfirmation => 'إظهار تأكيد كلمة المرور';

  @override
  String get authHidePasswordConfirmation => 'إخفاء تأكيد كلمة المرور';

  @override
  String get authPasswordMismatch => 'كلمتا المرور غير متطابقتين';

  @override
  String get authSavePassword => 'حفظ كلمة المرور';

  @override
  String get authBack => 'رجوع';

  @override
  String get authBuildTitle => 'جهّز تجميعتك القادمة';

  @override
  String get authBuildHint =>
      'أجهزة متميزة ودعم متخصص وتسوّق آمن في مكان واحد.';

  @override
  String get authGoogle => 'Google';

  @override
  String get authFacebook => 'Facebook';

  @override
  String get authEmailError => 'أدخل بريدًا إلكترونيًا صحيحًا';

  @override
  String get authFullNameRequired => 'أدخل اسمك الأول واسم العائلة';

  @override
  String get authPhoneInvalid =>
      'أدخل رقم هاتف محمول مصريًا صحيحًا أو اترك الحقل فارغًا';

  @override
  String get authPasswordRequirements =>
      'استخدم 6 أحرف على الأقل تتضمن حرفًا كبيرًا وصغيرًا ورقمًا ورمزًا';

  @override
  String get authInvalidCredentials =>
      'البريد الإلكتروني أو كلمة المرور غير صحيحة';

  @override
  String get authDuplicateAccount => 'يوجد حساب بهذه البيانات بالفعل';

  @override
  String get authServerValidation => 'تحقق من البيانات المدخلة وحاول مجددًا';

  @override
  String get authRegistrationSuccess => 'تم إنشاء الحساب. سجّل الدخول للمتابعة';

  @override
  String get authLogoutFailed => 'تعذر مسح الجلسة المحفوظة. حاول مجددًا';

  @override
  String get authNetworkFailure =>
      'تعذر الاتصال بـ Gearix. تحقق من الاتصال وحاول مجددًا';

  @override
  String get authTimeout => 'انتهت مهلة الطلب. حاول مجددًا';

  @override
  String get authProviderUnavailable =>
      'مزود تسجيل الدخول غير مُعدّ في هذا الإصدار';

  @override
  String get authRequestFailed => 'تعذر إكمال المصادقة. حاول مجددًا';

  @override
  String get authYourEmail => 'بريدك الإلكتروني';

  @override
  String acctThemeSemantics(String theme) {
    return 'المظهر: $theme';
  }

  @override
  String acctAddressRemoved(String label) {
    return 'تم حذف العنوان: $label';
  }

  @override
  String acctDeleteAddress(String label) {
    return 'حذف العنوان: $label';
  }

  @override
  String acctCopied(String label) {
    return 'تم نسخ $label إلى الحافظة';
  }

  @override
  String authCodeDestination(String destination) {
    return 'أدخل الرمز المكوّن من 4 أرقام المُرسل إلى $destination';
  }

  @override
  String get acctEnglish => 'English';

  @override
  String get acctArabic => 'العربية';

  @override
  String get acctHomeLabel => 'المنزل';

  @override
  String get catHardwareCatalog => 'كتالوج الأجهزة';

  @override
  String get catView => 'عرض';

  @override
  String get catViewCart => 'عرض السلة';

  @override
  String get catAllGear => 'كل الأجهزة';

  @override
  String get catFilterHardware => 'تصفية الأجهزة';

  @override
  String get catReset => 'إعادة ضبط';

  @override
  String get catCategory => 'الفئة';

  @override
  String get catAll => 'الكل';

  @override
  String get catSortBy => 'ترتيب حسب';

  @override
  String get catPriceRange => 'نطاق السعر';

  @override
  String get catInStockOnly => 'المنتجات المتوفرة فقط';

  @override
  String get catBack => 'رجوع';

  @override
  String get catSearchHint =>
      'ابحث عن أجهزة أو حواسيب محمولة أو بطاقات رسومية...';

  @override
  String get catFilterActive => 'تصفية المنتجات، توجد فلاتر مفعّلة';

  @override
  String get catFilterProducts => 'تصفية المنتجات';

  @override
  String get catClearSearch => 'مسح البحث';

  @override
  String get catSubmitSearch => 'بحث';

  @override
  String get catNoProducts => 'لم يتم العثور على منتجات';

  @override
  String get catNoProductsMessage => 'جرّب بحثًا آخر أو عدّل الفلاتر.';

  @override
  String get catNoCategoryProductsTitle => 'لا توجد منتجات في هذه الفئة بعد';

  @override
  String get catNoCategoryProductsMessage =>
      'جرّب فئة أخرى أو تصفح كل المنتجات.';

  @override
  String get catFavorites => 'المفضلة';

  @override
  String get catNoFavorites => 'لا توجد منتجات مفضلة بعد';

  @override
  String get catNoFavoritesMessage =>
      'اضغط على رمز القلب لحفظ المنتج في المفضلة.';

  @override
  String get catRemoveFavorite => 'إزالة من المفضلة';

  @override
  String get catAddFavorite => 'إضافة إلى المفضلة';

  @override
  String get catSavedFavorite => 'تم الحفظ في المفضلة';

  @override
  String get catRemovedFavorite => 'تمت الإزالة من المفضلة';

  @override
  String get catUnavailable => 'غير متوفر حاليًا';

  @override
  String get catUnavailableButton => 'غير متوفر';

  @override
  String get catAdded => 'تمت الإضافة';

  @override
  String get catAddToCart => 'إضافة إلى السلة';

  @override
  String get catAddToCartButton => 'إضافة إلى السلة';

  @override
  String get catOutOfStock => 'نفدت الكمية';

  @override
  String get catCartStockUpdated => 'تم تحديث السلة حسب الكمية المتوفرة';

  @override
  String get catOverview => 'نظرة عامة على المنتج';

  @override
  String get detailsTypeCpu => 'المعالج';

  @override
  String get detailsTypeGpu => 'بطاقة الرسوميات';

  @override
  String get detailsTypeLaptop => 'كمبيوتر محمول';

  @override
  String get detailsTypeRam => 'الذاكرة';

  @override
  String get detailsTypeStorage => 'التخزين';

  @override
  String get detailsTypeMotherboard => 'اللوحة الأم';

  @override
  String get detailsTypePsu => 'مزود الطاقة';

  @override
  String get detailsTypeCooling => 'تبريد المعالج';

  @override
  String get detailsTypeOther => 'عتاد الحاسوب';

  @override
  String get detailsSpecsProcessor => 'مواصفات المعالج';

  @override
  String get detailsSpecsGraphics => 'مواصفات الرسوميات';

  @override
  String get detailsSpecsMemory => 'مواصفات الذاكرة';

  @override
  String get detailsSpecsStorage => 'مواصفات التخزين';

  @override
  String get detailsSpecsMotherboard => 'مواصفات اللوحة الأم';

  @override
  String get detailsSpecsPower => 'مواصفات الطاقة';

  @override
  String get detailsSpecsCooling => 'مواصفات التبريد';

  @override
  String get detailsSpecsGeneric => 'المواصفات';

  @override
  String get detailsSpecCores => 'الأنوية';

  @override
  String get detailsSpecThreads => 'المسارات';

  @override
  String get detailsSpecArchitecture => 'المعمارية';

  @override
  String get detailsSpecSocket => 'المقبس';

  @override
  String get detailsSpecCache => 'الذاكرة المؤقتة';

  @override
  String get detailsSpecTdp => 'القدرة الحرارية';

  @override
  String get detailsSpecBaseClock => 'التردد الأساسي';

  @override
  String get detailsSpecBoostClock => 'التردد المعزز';

  @override
  String get detailsSpecVramCapacity => 'ذاكرة الرسوميات';

  @override
  String get detailsSpecVramType => 'نوع الذاكرة';

  @override
  String get detailsSpecMemoryBus => 'ناقل الذاكرة';

  @override
  String get detailsSpecCoreClock => 'تردد النواة';

  @override
  String get detailsSpecPowerConsumption => 'استهلاك الطاقة';

  @override
  String get detailsSpecRecommendedPsu => 'مزود الطاقة الموصى به';

  @override
  String get detailsSpecCapacity => 'السعة';

  @override
  String get detailsSpecMemoryGeneration => 'جيل الذاكرة';

  @override
  String get detailsSpecMemorySpeed => 'سرعة الذاكرة';

  @override
  String get detailsSpecFormFactor => 'عامل الشكل';

  @override
  String get detailsSpecCasLatency => 'زمن تأخير CAS';

  @override
  String get detailsSpecVoltage => 'الجهد';

  @override
  String get detailsSpecModuleCount => 'عدد الوحدات';

  @override
  String get detailsSpecStorageType => 'نوع التخزين';

  @override
  String get detailsSpecStorageInterface => 'الواجهة';

  @override
  String get detailsSpecPcieGeneration => 'جيل PCIe';

  @override
  String get detailsSpecReadSpeed => 'سرعة القراءة';

  @override
  String get detailsSpecWriteSpeed => 'سرعة الكتابة';

  @override
  String get detailsSpecEndurance => 'عمر التحمل';

  @override
  String get detailsSpecChipset => 'الشريحة الرئيسية';

  @override
  String get detailsSpecWirelessConnectivity => 'الاتصال اللاسلكي';

  @override
  String get detailsSpecRatedWattage => 'القدرة الاسمية';

  @override
  String get detailsSpecEfficiency => 'الكفاءة';

  @override
  String get detailsSpecModularType => 'تصميم الكابلات';

  @override
  String get detailsSpecCoolerType => 'نوع المبرد';

  @override
  String get detailsSpecRadiatorSize => 'حجم المشع';

  @override
  String get detailsSpecFanSize => 'حجم المروحة';

  @override
  String get detailsSpecFanSpeed => 'سرعة المروحة';

  @override
  String get detailsSpecNoiseLevel => 'مستوى الضجيج';

  @override
  String get detailsSpecGraphics => 'الرسوميات';

  @override
  String get detailsLocalReviewsNotice =>
      'تُحفظ هذه التقييمات على هذا الجهاز ولا تتم مزامنتها مع Gearix.';

  @override
  String get catQuantity => 'الكمية';

  @override
  String get catFrontView => 'الواجهة الأمامية';

  @override
  String get catIsometric => 'عرض مجسّم';

  @override
  String get catPorts => 'المنافذ والتوصيلات';

  @override
  String get catSpecifications => 'المواصفات الفنية';

  @override
  String get catRelatedEquipment => 'منتجات ذات صلة';

  @override
  String get recommendationsDirectTitle => 'بدائل مباشرة';

  @override
  String get recommendationsPurchaseTitle => 'بدائل للشراء';

  @override
  String get recommendationsDirectDescription =>
      'منتجات قد تحل محل هذا المنتج. راجع ملاحظات التوافق قبل الاختيار.';

  @override
  String get recommendationsPurchaseDescription =>
      'خيارات أخرى للمقارنة؛ قد يختلف السعر والمواصفات.';

  @override
  String get recommendationsEmpty => 'لا توجد توصيات متاحة لهذا المنتج.';

  @override
  String get recommendationsError => 'تعذر تحميل التوصيات.';

  @override
  String get recommendationsRetry => 'إعادة المحاولة';

  @override
  String get recommendationsReason => 'سبب الاقتراح';

  @override
  String get recommendationsCompatibility => 'التوافق';

  @override
  String get recommendationsCompatibilityConfirmed => 'توافق مؤكد';

  @override
  String get recommendationsCompatibilityConditional => 'توافق مشروط';

  @override
  String get recommendationsCompatibilityIncompatible => 'غير متوافق';

  @override
  String get recommendationsCompatibilityUnknown => 'لم يتم تقييم التوافق';

  @override
  String get recommendationsWarnings => 'ملاحظات';

  @override
  String get recommendationsWarningsAvailable => 'راجع ملاحظات التوافق';

  @override
  String get recommendationsMoreDetails => 'تفاصيل التوصية';

  @override
  String get catTotalPrice => 'السعر الإجمالي';

  @override
  String get catSpecialDeals => 'عروض خاصة';

  @override
  String get catNoDeals => 'لا توجد عروض في هذه الفئة';

  @override
  String get catNoDealsMessage =>
      'جرّب فئة أخرى أو عُد لاحقًا للاطّلاع على العروض الجديدة.';

  @override
  String get catAllDeals => 'كل العروض';

  @override
  String get catCustomerReviews => 'تقييمات العملاء';

  @override
  String get catWriteReview => 'كتابة تقييم';

  @override
  String get catWriteAReview => 'كتابة تقييم';

  @override
  String get catTopRated => 'الأعلى تقييمًا';

  @override
  String get catNewest => 'الأحدث';

  @override
  String get catLowest => 'الأقل تقييمًا';

  @override
  String get catReviewPublished => 'شكرًا لك! تم نشر تقييمك.';

  @override
  String get catVerifiedBuyer => 'مشتري موثّق';

  @override
  String get catOverallRating => 'التقييم العام';

  @override
  String get catYourName => 'اسمك';

  @override
  String get catNameRequired => 'يرجى إدخال الاسم';

  @override
  String get catReviewHeadline => 'عنوان التقييم';

  @override
  String get catHeadlineHint => 'مثال: أداء سريع وتبريد ممتاز';

  @override
  String get catHeadlineRequired => 'يرجى إدخال عنوان التقييم';

  @override
  String get catDetailedExperience => 'تجربتك بالتفصيل';

  @override
  String get catExperienceHint =>
      'شارك تجربتك مع جودة التصنيع أو أداء الألعاب أو التبريد أو الملحقات...';

  @override
  String get catCommentRequired => 'يرجى كتابة تفاصيل التقييم';

  @override
  String get catPublishReview => 'نشر التقييم';

  @override
  String get catDefaultCustomer => 'عميل Gearix';

  @override
  String get catLaptops => 'حواسيب محمولة';

  @override
  String get catDesktops => 'حواسيب مكتبية';

  @override
  String get catComponents => 'مكونات الحاسوب';

  @override
  String get catAccessories => 'ملحقات';

  @override
  String get catUnclassified => 'أخرى';

  @override
  String get catCatalogOrder => 'ترتيب الكتالوج';

  @override
  String get catRetry => 'إعادة المحاولة';

  @override
  String get catalogLoadFailedTitle => 'تعذر تحميل المنتجات';

  @override
  String get catalogLoadFailedMessage => 'تحقق من اتصالك وحاول مرة أخرى.';

  @override
  String get homeCatalogProducts => 'المنتجات المتاحة';

  @override
  String get homeCatalogTag => 'الكتالوج';

  @override
  String get homeBrowseLaptopsSubtitle =>
      'تصفح منتجات الحواسيب المحمولة المتاحة';

  @override
  String get productDetailsLoading => 'تفاصيل المنتج';

  @override
  String get productDetailsLoadingMessage =>
      'جارٍ تحميل تفاصيل المنتج الحالية…';

  @override
  String get productDetailsFailedTitle => 'تعذر تحميل تفاصيل المنتج';

  @override
  String get productDetailsFailedMessage =>
      'لم نتمكن من تحميل هذا المنتج. تحقق من اتصالك وحاول مرة أخرى.';

  @override
  String get productDetailsRetry => 'إعادة المحاولة';

  @override
  String get catFeatured => 'المميزة';

  @override
  String get catPriceLowToHigh => 'السعر: من الأقل إلى الأعلى';

  @override
  String get catPriceHighToLow => 'السعر: من الأعلى إلى الأقل';

  @override
  String get catSortRating => 'الأعلى تقييمًا';

  @override
  String catAddedToCart(String brand) {
    return 'تمت إضافة $brand إلى السلة';
  }

  @override
  String catQuantityAdded(int quantity, String brand) {
    final intl.NumberFormat quantityNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String quantityString = quantityNumberFormat.format(quantity);

    return 'تمت إضافة $quantityString × $brand إلى السلة';
  }

  @override
  String catConfigurations(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString جهاز متاح',
      many: '$countString جهازًا متاحًا',
      few: '$countString أجهزة متاحة',
      two: 'جهازان متاحان',
      one: 'جهاز واحد متاح',
      zero: 'لا توجد أجهزة متاحة',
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
      other: '$countString منتج',
      many: '$countString منتجًا',
      few: '$countString منتجات',
      two: 'منتجان',
      one: 'منتج واحد',
      zero: 'لا توجد منتجات',
    );
    return 'السلة، $_temp0';
  }

  @override
  String catProductsFound(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'تم العثور على $countString منتج',
      many: 'تم العثور على $countString منتجًا',
      few: 'تم العثور على $countString منتجات',
      two: 'تم العثور على منتجين',
      one: 'تم العثور على منتج واحد',
      zero: 'لم يتم العثور على منتجات',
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
      other: '$countString نتيجة',
      many: '$countString نتيجة',
      few: '$countString نتائج',
      two: 'نتيجتان',
      one: 'نتيجة واحدة',
      zero: 'لا توجد نتائج',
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
      other: '$countString جهاز مطابق',
      many: '$countString جهازًا مطابقًا',
      few: '$countString أجهزة مطابقة',
      two: 'جهازان مطابقان',
      one: 'جهاز واحد مطابق',
      zero: 'لا توجد أجهزة مطابقة',
    );
    return '$_temp0';
  }

  @override
  String catShowProducts(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'عرض المنتجات ($countString)';
  }

  @override
  String catPriceRangeValue(String min, String max) {
    return '$min – $max';
  }

  @override
  String catCurrencyAmount(String amount) {
    return '$amount ج.م.';
  }

  @override
  String catSavedConfigurations(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'منتجات محفوظة ($countString)';
  }

  @override
  String catReadyToShip(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'جاهز للشحن ($countString)';
  }

  @override
  String catAvailableSaved(int available, int total) {
    final intl.NumberFormat availableNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String availableString = availableNumberFormat.format(available);
    final intl.NumberFormat totalNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String totalString = totalNumberFormat.format(total);

    return 'جاهز للشحن: $availableString من $totalString';
  }

  @override
  String catSavedValue(String amount) {
    return 'قيمة المنتجات المحفوظة $amount';
  }

  @override
  String catOfficialBrand(String brand) {
    return 'منتج $brand أصلي';
  }

  @override
  String catSku(String sku) {
    return 'رمز المنتج $sku';
  }

  @override
  String catAlreadyInCart(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'في السلة بالفعل ($countString)';
  }

  @override
  String catSavePercent(int percent) {
    final intl.NumberFormat percentNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String percentString = percentNumberFormat.format(percent);

    return 'وفّر $percentString٪';
  }

  @override
  String catDiscountPercent(int percent) {
    final intl.NumberFormat percentNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String percentString = percentNumberFormat.format(percent);

    return 'خصم $percentString٪';
  }

  @override
  String catLowStock(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'الكمية المتبقية: $countString فقط!';
  }

  @override
  String catInStock(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'متوفر ($countString)';
  }

  @override
  String catInstallments(String amount) {
    return 'ادفع $amount شهريًا لمدة ١٢ شهرًا مع تقسيط Gearix أو ValU.';
  }

  @override
  String catProductImage(String view) {
    return 'عرض صورة المنتج: $view';
  }

  @override
  String catCartCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'السلة ($countString)';
  }

  @override
  String catAddQuantity(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'إضافة ($countString)';
  }

  @override
  String catAddMore(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'إضافة المزيد ($countString)';
  }

  @override
  String catLimitedDrops(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'عروض محدودة ($countString)';
  }

  @override
  String catSaveUpTo(int percent) {
    final intl.NumberFormat percentNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String percentString = percentNumberFormat.format(percent);

    return 'وفّر حتى $percentString٪';
  }

  @override
  String catHandPickedDeals(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'ترقيات مختارة بأسعار مخفّضة ($countString)';
  }

  @override
  String catNoStarReviews(int stars) {
    final intl.NumberFormat starsNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String starsString = starsNumberFormat.format(stars);

    return 'لا توجد تقييمات بدرجة $starsString نجوم لهذا المنتج بعد.';
  }

  @override
  String get catNoReviews => 'لا توجد تقييمات لهذا المنتج بعد.';

  @override
  String catVerifiedReviews(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString تقييم',
      many: '$countString تقييمًا',
      few: '$countString تقييمات',
      two: 'تقييمان',
      one: 'تقييم واحد',
      zero: 'لا توجد تقييمات',
    );
    return '$_temp0';
  }

  @override
  String catAllReviews(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'الكل ($countString)';
  }

  @override
  String catPurchasedSpec(String spec) {
    return 'المواصفات عند الشراء: $spec';
  }

  @override
  String catHelpful(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'مفيد ($countString)';
  }

  @override
  String catStarsOfFive(int stars) {
    final intl.NumberFormat starsNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String starsString = starsNumberFormat.format(stars);

    return '$starsString من ٥ نجوم';
  }

  @override
  String catRatingSemantics(String rating) {
    return '$rating من ٥ نجوم';
  }

  @override
  String get catSpecProcessor => 'المعالج';

  @override
  String get catSpecGraphics => 'بطاقة الرسوميات';

  @override
  String get catSpecMemory => 'الذاكرة';

  @override
  String get catSpecStorage => 'التخزين';

  @override
  String get catSpecDisplay => 'الشاشة';

  @override
  String get catSpecRefreshRate => 'معدل التحديث';

  @override
  String get catSpecWarranty => 'الضمان';

  @override
  String get catSpecConnectivity => 'الاتصال';

  @override
  String get catSpecPorts => 'المنافذ';

  @override
  String get catSpecCooling => 'التبريد';

  @override
  String get catSpecMotherboard => 'اللوحة الأم';

  @override
  String get catSpecPowerSupply => 'مزود الطاقة';

  @override
  String get catSpecCase => 'الصندوق';

  @override
  String get catSpecChipset => 'الشريحة';

  @override
  String get catSpecVram => 'ذاكرة الرسوميات';

  @override
  String get catSpecBoostClock => 'تردد التعزيز';

  @override
  String get catSpecInterface => 'الواجهة';

  @override
  String get catSpecCudaCores => 'أنوية CUDA';

  @override
  String get catSpecPower => 'الطاقة';

  @override
  String get catSpecCoresThreads => 'الأنوية / المسارات';

  @override
  String get catSpecBaseBoost => 'التردد الأساسي / التعزيز';

  @override
  String get catSpecSocket => 'المقبس';

  @override
  String get catSpecCache => 'الذاكرة المؤقتة';

  @override
  String get catSpecTdp => 'الطاقة الحرارية التصميمية';

  @override
  String get catSpecSwitches => 'المفاتيح';

  @override
  String get catSpecLayout => 'التخطيط';

  @override
  String get catSpecLighting => 'الإضاءة';

  @override
  String get catSpecConnection => 'التوصيل';

  @override
  String get catSpecSensor => 'المستشعر';

  @override
  String get catSpecDpi => 'دقة DPI';

  @override
  String get catSpecWeight => 'الوزن';

  @override
  String get catSpecBattery => 'البطارية';

  @override
  String get catSpecDrivers => 'المشغلات';

  @override
  String get catSpecFrequency => 'التردد';

  @override
  String get catSpecMicrophone => 'الميكروفون';

  @override
  String get catSpecCompatibility => 'التوافق';

  @override
  String get catSpecOperatingSystem => 'نظام التشغيل';

  @override
  String get catSpecGraphicsCard => 'بطاقة الرسوميات';

  @override
  String get catSpecRam => 'ذاكرة الوصول العشوائي';

  @override
  String get catSpecCoolingInformation => 'معلومات التبريد';

  @override
  String catArtworkSemantics(String product) {
    return 'رسم توضيحي عام لمكوّن الحاسوب $product';
  }

  @override
  String get catIncreaseQuantity => 'زيادة الكمية';

  @override
  String get catDecreaseQuantity => 'تقليل الكمية';

  @override
  String get coreBack => 'رجوع';

  @override
  String get coreAccount => 'الحساب';

  @override
  String get coreDeals => 'العروض';

  @override
  String get coreHome => 'الرئيسية';

  @override
  String get coreCart => 'السلة';

  @override
  String get coreCatalog => 'المنتجات';

  @override
  String coreStatus(String status) {
    return 'الحالة: $status';
  }

  @override
  String corePage(int page, int total) {
    return 'الصفحة $page من $total';
  }

  @override
  String get coreError => 'حدث خطأ. يُرجى المحاولة مرة أخرى.';

  @override
  String get coreRetry => 'إعادة المحاولة';

  @override
  String get coreBrandLogo => 'شعار Gearix';

  @override
  String get coreLogo => 'شعار Gearix';

  @override
  String get coreLaptop => 'حاسوب محمول';

  @override
  String get coreDesktop => 'حاسوب مكتبي';

  @override
  String get splashTagline => 'القوة التي ترتقي بتجهيزاتك';

  @override
  String get welcomeIntro =>
      'مرحبًا بك في Gearix! وجهتك لأجهزة الألعاب المتطورة وتقنيات الحوسبة الحديثة. اكتشف أفضل الحواسيب المحمولة ومحطات العمل والمكونات فائقة السرعة والملحقات الاحترافية.';

  @override
  String get welcomePerformance =>
      'أداء يواكب طموحك. اكتشف أجهزة ألعاب RTX والمعالجات فائقة السرعة ومحطات العمل المصممة للاعبين وصنّاع المحتوى وعشاق التقنية.';

  @override
  String get welcomeSupport =>
      'ارتقِ بتجهيزاتك مع Gearix. ضمانات رسمية من الشركات المصنّعة، وشحن سريع وموثوق، ودعم فني على مدار الساعة. ابدأ الآن وجهّز مساحتك للأفضل!';

  @override
  String get welcomeSkip => 'تخطي';

  @override
  String get welcomeContinue => 'متابعة';

  @override
  String get welcomeStart => 'ابدأ الآن';

  @override
  String get homeSuperDeals => 'عروض مميزة';

  @override
  String get homeSuperDealsSubtitle =>
      'خصم يصل إلى 35% على حواسيب RTX 40 المحمولة';

  @override
  String get homeLimited => 'لفترة محدودة';

  @override
  String get homePerformance => 'أداء فائق';

  @override
  String get homePerformanceSubtitle =>
      'أجهزة ألعاب مجمّعة ومحطات عمل احترافية';

  @override
  String get homeNew => 'وصل حديثًا';

  @override
  String get homeUpgrade => 'ارتقِ بتجهيزاتك';

  @override
  String get homeUpgradeSubtitle =>
      'بطاقات رسومات حديثة وذاكرة RAM ووحدات SSD فائقة السرعة';

  @override
  String get homeStock => 'متوفر';

  @override
  String get homeLaptops => 'حواسيب محمولة';

  @override
  String get homeDesktops => 'حواسيب مكتبية';

  @override
  String get homeComponents => 'المكونات';

  @override
  String get homeAccessories => 'الملحقات';

  @override
  String get homeCategories => 'الفئات';

  @override
  String get homeSeeAll => 'عرض الكل';

  @override
  String get homeHotDeals => 'أقوى العروض';

  @override
  String get homeViewAll => 'عرض الكل';

  @override
  String get homeFeatured => 'منتجات مختارة';

  @override
  String get homeExplore => 'استكشف';

  @override
  String homeAdded(String brand) {
    return 'تمت إضافة $brand إلى السلة';
  }

  @override
  String get homeViewCart => 'عرض السلة';

  @override
  String get homeTagline => 'تقنيات متطورة وتجربة ألعاب استثنائية';

  @override
  String get homeLight => 'التبديل إلى المظهر الفاتح';

  @override
  String get homeDark => 'التبديل إلى المظهر الداكن';

  @override
  String get homeFavorites => 'المفضلة';

  @override
  String get homeSearchLabel => 'البحث في منتجات Gearix';

  @override
  String get homeSearchHint => 'ابحث عن حواسيب ومكونات وملحقات...';

  @override
  String get collectionBuild => 'جمّع جهازك';

  @override
  String get collectionExplore => 'اكتشف Gearix';

  @override
  String get collectionDescription =>
      'منتجات مختارة بعناية لتناسب جميع احتياجاتك.';

  @override
  String get collectionLaptop => 'قوة ترافقك للألعاب والإبداع والعمل.';

  @override
  String get collectionDesktop => 'حواسيب مكتبية فائقة الأداء تتجاوز توقعاتك.';

  @override
  String get collectionComponents =>
      'مكونات حديثة تمنح جهازك سرعة وأداءً أفضل.';

  @override
  String get collectionEnter => 'تصفح متجر Gearix';

  @override
  String get geoCairo => 'القاهرة';

  @override
  String get geoNewCairo => 'القاهرة الجديدة';

  @override
  String get geoNasrCity => 'مدينة نصر';

  @override
  String get geoMaadi => 'المعادي';

  @override
  String get geoHeliopolis => 'مصر الجديدة';

  @override
  String get geoZamalek => 'الزمالك';

  @override
  String get geoDowntown => 'وسط البلد';

  @override
  String get geoShubra => 'شبرا';

  @override
  String get geoMokattam => 'المقطم';

  @override
  String get geoElShorouk => 'الشروق';

  @override
  String get geoMadinaty => 'مدينتي';

  @override
  String get geoGiza => 'الجيزة';

  @override
  String get geo6thOfOctober => 'السادس من أكتوبر';

  @override
  String get geoSheikhZayed => 'الشيخ زايد';

  @override
  String get geoDokki => 'الدقي';

  @override
  String get geoMohandessin => 'المهندسين';

  @override
  String get geoHaram => 'الهرم';

  @override
  String get geoFaisal => 'فيصل';

  @override
  String get geoAgouza => 'العجوزة';

  @override
  String get geoAlexandria => 'الإسكندرية';

  @override
  String get geoSmouha => 'سموحة';

  @override
  String get geoStanley => 'ستانلي';

  @override
  String get geoGleem => 'جليم';

  @override
  String get geoSidiGaber => 'سيدي جابر';

  @override
  String get geoMiami => 'ميامي';

  @override
  String get geoMontaza => 'المنتزه';

  @override
  String get geoRoushdy => 'رشدي';

  @override
  String get geoCampCesar => 'كامب شيزار';

  @override
  String get geoQalyubia => 'القليوبية';

  @override
  String get geoBanha => 'بنها';

  @override
  String get geoShubraElKheima => 'شبرا الخيمة';

  @override
  String get geoQalyub => 'قليوب';

  @override
  String get geoKhanka => 'الخانكة';

  @override
  String get geoObourCity => 'مدينة العبور';

  @override
  String get geoSharqia => 'الشرقية';

  @override
  String get geoZagazig => 'الزقازيق';

  @override
  String get geo10thOfRamadan => 'العاشر من رمضان';

  @override
  String get geoBelbeis => 'بلبيس';

  @override
  String get geoFaqous => 'فاقوس';

  @override
  String get geoMinyaElQamh => 'منيا القمح';

  @override
  String get geoDakahlia => 'الدقهلية';

  @override
  String get geoMansoura => 'المنصورة';

  @override
  String get geoTalkha => 'طلخا';

  @override
  String get geoMitGhamr => 'ميت غمر';

  @override
  String get geoSinbillawin => 'السنبلاوين';

  @override
  String get geoDikirnis => 'دكرنس';

  @override
  String get geoGharbia => 'الغربية';

  @override
  String get geoTanta => 'طنطا';

  @override
  String get geoElMahallaElKubra => 'المحلة الكبرى';

  @override
  String get geoZifta => 'زفتى';

  @override
  String get geoKafrElZayat => 'كفر الزيات';

  @override
  String get geoMenofia => 'المنوفية';

  @override
  String get geoShibinElKom => 'شبين الكوم';

  @override
  String get geoMenouf => 'منوف';

  @override
  String get geoAshmoun => 'أشمون';

  @override
  String get geoSadatCity => 'مدينة السادات';

  @override
  String get geoQuesna => 'قويسنا';

  @override
  String get geoBeheira => 'البحيرة';

  @override
  String get geoDamanhour => 'دمنهور';

  @override
  String get geoKafrElDawwar => 'كفر الدوار';

  @override
  String get geoEdku => 'إدكو';

  @override
  String get geoKomHamada => 'كوم حمادة';

  @override
  String get geoPortSaid => 'بورسعيد';

  @override
  String get geoPortFouad => 'بورفؤاد';

  @override
  String get geoSuez => 'السويس';

  @override
  String get geoArbaeen => 'الأربعين';

  @override
  String get geoAttaka => 'عتاقة';

  @override
  String get geoIsmailia => 'الإسماعيلية';

  @override
  String get geoFayed => 'فايد';

  @override
  String get geoQantara => 'القنطرة';

  @override
  String get geoRedSea => 'البحر الأحمر';

  @override
  String get geoHurghada => 'الغردقة';

  @override
  String get geoElGouna => 'الجونة';

  @override
  String get geoSafaga => 'سفاجا';

  @override
  String get geoMarsaAlam => 'مرسى علم';

  @override
  String get geoAssiut => 'أسيوط';

  @override
  String get geoDairut => 'ديروط';

  @override
  String get geoManfalut => 'منفلوط';

  @override
  String get geoAbnoub => 'أبنوب';

  @override
  String get geoSohag => 'سوهاج';

  @override
  String get geoAkhmim => 'أخميم';

  @override
  String get geoGirga => 'جرجا';

  @override
  String get geoTahta => 'طهطا';

  @override
  String get geoLuxor => 'الأقصر';

  @override
  String get geoArmant => 'أرمنت';

  @override
  String get geoEsna => 'إسنا';

  @override
  String get geoAswan => 'أسوان';

  @override
  String get geoKomOmbo => 'كوم أمبو';

  @override
  String get geoEdfu => 'إدفو';

  @override
  String get geoEgypt => 'مصر';

  @override
  String get geoCenter => 'المركز';

  @override
  String get shopClearCart => 'إفراغ السلة';

  @override
  String get shopClearCartTitle => 'هل تريد إفراغ سلة التسوق؟';

  @override
  String get shopClearCartBody =>
      'ستُحذف جميع المنتجات وكود الخصم المطبّق. لا يمكن التراجع عن هذا الإجراء.';

  @override
  String get shopCancel => 'إلغاء';

  @override
  String get shopClearAll => 'حذف الكل';

  @override
  String get shopEmptyCartTitle => 'ابدأ تجهيز جهازك من هنا';

  @override
  String get shopEmptyCartBody =>
      'سلتك جاهزة لأحدث الأجهزة والمكوّنات. تصفّح اختياراتنا وجهّز نظامك المثالي.';

  @override
  String get shopExploreCatalog => 'تصفّح المنتجات';

  @override
  String get shopPopularHardware => 'الأجهزة الأكثر رواجًا';

  @override
  String get shopCuratedForYou => 'اخترناها لك';

  @override
  String get shopAdded => 'تمت الإضافة';

  @override
  String get shopAddToCart => 'أضف إلى السلة';

  @override
  String get shopFreeDeliveryUnlocked => 'حصلت على توصيل مجاني';

  @override
  String get shopFreeDeliveryBody => 'توصيل آمن إلى جميع أنحاء مصر لهذا الطلب';

  @override
  String get shopUndo => 'تراجع';

  @override
  String get shopRemove => 'إزالة';

  @override
  String get shopDecreaseQuantity => 'تقليل الكمية';

  @override
  String get shopIncreaseQuantity => 'زيادة الكمية';

  @override
  String get shopSubtotal => 'المجموع الفرعي';

  @override
  String get shopOrderSummary => 'ملخّص الطلب';

  @override
  String get shopPromoHint => 'كود الخصم (مثل GEARIX10)';

  @override
  String get shopApply => 'تطبيق';

  @override
  String get shopDeliveryFee => 'رسوم التوصيل';

  @override
  String get shopFree => 'مجانًا';

  @override
  String get shopPromoDiscount => 'خصم الكوبون';

  @override
  String get shopTotalEgp => 'الإجمالي بالجنيه المصري';

  @override
  String get shopProceedCheckout => 'المتابعة لإتمام الشراء';

  @override
  String get shopSecureCheckout => 'دفع مشفّر · حماية المشتري';

  @override
  String get shopInvalidPromo =>
      'كود الخصم غير صالح. جرّب \"GEARIX10\" أو \"TECH15\".';

  @override
  String get shopCartEmpty => 'سلة التسوق فارغة.';

  @override
  String get shopCheckout => 'إتمام الشراء';

  @override
  String get shopEmptyCheckoutTitle => 'السلة فارغة';

  @override
  String get shopEmptyCheckoutBody =>
      'أضف منتجات إلى السلة قبل المتابعة لإتمام الشراء.';

  @override
  String get shopBrowseCatalog => 'تصفّح المنتجات';

  @override
  String get shopBack => 'رجوع';

  @override
  String get shopContactDelivery => 'بيانات التواصل وعنوان التوصيل';

  @override
  String get shopContactDeliveryBody =>
      'أدخل بيانات التوصيل داخل مصر لتجهيز طلبك سريعًا';

  @override
  String get shopPersonalInformation => 'البيانات الشخصية';

  @override
  String get shopFirstName => 'الاسم الأول';

  @override
  String get shopLastName => 'اسم العائلة';

  @override
  String get shopPhoneNumber => 'رقم الهاتف (+20)';

  @override
  String get shopEmailAddress => 'البريد الإلكتروني';

  @override
  String get shopDeliveryLocation => 'موقع التوصيل (مصر)';

  @override
  String get shopGovernorate => 'المحافظة';

  @override
  String get shopCityDistrict => 'المدينة / الحي';

  @override
  String get shopStreetAddress => 'عنوان الشارع';

  @override
  String get shopStreetHint => 'اسم الشارع، أقرب معلم، المنطقة';

  @override
  String get shopBuilding => 'المبنى والطابق والشقة (اختياري)';

  @override
  String get shopBuildingHint => 'مثل: مبنى 12، الطابق 3، شقة 302';

  @override
  String get shopSaveAddress => 'حفظ هذا العنوان للطلبات القادمة';

  @override
  String get shopShippingMethod => 'طريقة التوصيل';

  @override
  String get shopContinuePayment => 'المتابعة إلى الدفع';

  @override
  String get shopPaymentMethod => 'طريقة الدفع';

  @override
  String get shopPaymentMethodBody => 'اختر طريقة الدفع أو التقسيط المناسبة لك';

  @override
  String get shopDemoMode =>
      'الوضع التجريبي مفعّل — لن تُخصم أي مبالغ من بطاقتك. معاينة آمنة لإتمام الشراء.';

  @override
  String get shopReviewOrder => 'مراجعة الطلب';

  @override
  String get shopCardDetails => 'بيانات البطاقة · Visa أو Mastercard أو ميزة';

  @override
  String get shopCardNumber => 'رقم البطاقة';

  @override
  String get shopCardholderName => 'اسم حامل البطاقة';

  @override
  String get shopCardExpiry => 'تاريخ الانتهاء (شهر/سنة)';

  @override
  String get shopCardCvv => 'رمز الأمان CVV';

  @override
  String get shopSelectWallet => 'اختر خدمة محفظة الهاتف';

  @override
  String get shopWalletProvider => 'مزوّد المحفظة';

  @override
  String get shopVodafoneCash => 'فودافون كاش';

  @override
  String get shopOrangeMoney => 'أورنج كاش';

  @override
  String get shopEtisalatCash => 'اتصالات كاش';

  @override
  String get shopWePay => 'وي باي';

  @override
  String get shopWalletOtp =>
      'ستصلك رسالة تأكيد برمز تحقق على محفظتك عند تقديم الطلب.';

  @override
  String get shopInstapayTransfer => 'التحويل المحلي عبر إنستاباي مصر';

  @override
  String get shopInstapayHandle =>
      'عنوان الدفع اللحظي IPA أو رقم الهاتف في إنستاباي';

  @override
  String get shopInstapayHint => 'username@instapay';

  @override
  String get shopInstapayBody =>
      'تحويل فوري بين البنوك تحت إشراف البنك المركزي المصري.';

  @override
  String get shopNbeInstallments => 'تقسيط البنك الأهلي المصري';

  @override
  String get shopInstallmentDuration => 'اختر مدة التقسيط:';

  @override
  String get shopZeroInterest => 'بدون فوائد';

  @override
  String get shopLowInterest => 'فائدة منخفضة';

  @override
  String get shopEstimatedMonthly => 'القسط الشهري التقديري';

  @override
  String get shopFlexiblePayments =>
      'دفعات مرنة · ڤاليو / اشترِ الآن وادفع لاحقًا';

  @override
  String get shopThreePayments => '3 دفعات · 90 يومًا';

  @override
  String get shopFourPayments => '4 دفعات · 120 يومًا';

  @override
  String get shopCashReminder =>
      'يرجى تجهيز المبلغ نقدًا دون الحاجة إلى فكة لتسليم طلبك بسرعة.';

  @override
  String get shopOrderReview => 'مراجعة الطلب';

  @override
  String get shopOrderReviewBody => 'راجع تفاصيل طلبك قبل التأكيد النهائي';

  @override
  String get shopShippingAddress => 'عنوان التوصيل';

  @override
  String get shopEdit => 'تعديل';

  @override
  String get shopPayUponDelivery => 'الدفع عند الاستلام بالجنيه المصري';

  @override
  String get shopItemsSubtotal => 'إجمالي المنتجات';

  @override
  String get shopPlacingOrder => 'جارٍ تقديم الطلب...';

  @override
  String get shopPlaceOrder => 'تأكيد الطلب (تجريبي)';

  @override
  String get shopRequired => 'هذا الحقل مطلوب';

  @override
  String get shopPhoneRequired => 'رقم الهاتف مطلوب';

  @override
  String get shopPhoneInvalid =>
      'أدخل رقم هاتف مصريًا صحيحًا (مثل 01012345678)';

  @override
  String get shopEmailRequired => 'البريد الإلكتروني مطلوب';

  @override
  String get shopEmailInvalid => 'أدخل بريدًا إلكترونيًا صحيحًا';

  @override
  String get shopShippingStep => 'التوصيل';

  @override
  String get shopPaymentStep => 'الدفع';

  @override
  String get shopReviewStep => 'المراجعة';

  @override
  String get shopOrderConfirmed => 'تم تأكيد الطلب';

  @override
  String get shopGearSecured => 'تم حجز منتجاتك';

  @override
  String get shopGearSecuredBody =>
      'سنفحص أجهزتك ونغلّفها بعناية قبل تسليمها إلى شركة الشحن المعتمدة لدينا.';

  @override
  String get shopConfirmed => 'تم التأكيد';

  @override
  String get shopQualityCheck => 'فحص الجودة';

  @override
  String get shopDispatch => 'الشحن';

  @override
  String get shopOrderOverview => 'نظرة عامة على الطلب';

  @override
  String get shopTotalAmount => 'المبلغ الإجمالي';

  @override
  String get shopStatus => 'الحالة';

  @override
  String get shopProcessing => 'قيد التجهيز';

  @override
  String get shopEstimatedDelivery => 'موعد التوصيل المتوقع';

  @override
  String get shopDeliveryEstimate => 'من يومين إلى 3 أيام عمل';

  @override
  String get shopDeliveryAddress => 'عنوان التوصيل';

  @override
  String get shopPurchasedHardware => 'المنتجات المشتراة';

  @override
  String get shopEmailConfirmation => 'أُرسل تأكيد الطلب إلى بريدك الإلكتروني';

  @override
  String get shopTrackOrder => 'تتبّع الطلب';

  @override
  String get shopContinueShopping => 'متابعة التسوق';

  @override
  String get shopMyOrders => 'طلباتي';

  @override
  String get shopOrderHistory => 'سجل الطلبات';

  @override
  String get shopOrderHistoryBody =>
      'تتبّع شحناتك الحالية أو استعرض مشترياتك السابقة.';

  @override
  String get shopNoOrders => 'لا توجد طلبات بعد';

  @override
  String get shopNoOrdersBody => 'ستظهر هنا الطلبات التي تطابق هذه الحالة.';

  @override
  String get shopAllOrders => 'كل الطلبات';

  @override
  String get shopActive => 'جارية';

  @override
  String get shopDelivered => 'تم التسليم';

  @override
  String get shopInTransit => 'قيد الشحن';

  @override
  String get shopCancelled => 'ملغي';

  @override
  String get shopOrderTotal => 'إجمالي الطلب';

  @override
  String get shopViewDetails => 'عرض التفاصيل';

  @override
  String get shopOrderDetails => 'تفاصيل الطلب';

  @override
  String get shopCopyOrderNumber => 'نسخ رقم الطلب';

  @override
  String get shopOrderNumberCopied => 'تم نسخ رقم الطلب';

  @override
  String get shopTrackingTimeline => 'مراحل تتبّع الطلب';

  @override
  String get shopTrackingTimelineBody => 'ستظهر هنا آخر مراحل تنفيذ طلبك.';

  @override
  String get shopItemsInOrder => 'منتجات هذا الطلب';

  @override
  String get shopDeliveryPayment => 'التوصيل والدفع';

  @override
  String get shopOrderHelp => 'هل تحتاج إلى مساعدة بشأن هذا الطلب؟';

  @override
  String get shopOrderPlaced => 'تم تقديم الطلب';

  @override
  String get shopOrderCancelled => 'تم إلغاء الطلب';

  @override
  String get shopOrderCancelledBody => 'لن يُنفَّذ هذا الطلب';

  @override
  String get shopPaymentConfirmed => 'تم تأكيد الدفع';

  @override
  String get shopPaymentVerified => 'تم التحقق من بيانات الدفع';

  @override
  String get shopPreparedShipment => 'التجهيز للشحن';

  @override
  String get shopItemsPreparing => 'جارٍ تجهيز منتجاتك';

  @override
  String get shopPackedGearix => 'تم التغليف لدى Gearix';

  @override
  String get shopTransit => 'قيد الشحن';

  @override
  String get shopPackageMoving => 'شُحنتك في طريقها عبر شبكة التوصيل';

  @override
  String get shopCompleted => 'مكتمل';

  @override
  String get shopWaitingCourier => 'بانتظار استلام شركة الشحن';

  @override
  String get shopPackageDelivered => 'تم تسليم الشحنة بنجاح';

  @override
  String get shopArrivalNotification => 'سنُعلمك عند وصولها';

  @override
  String get shopPaymentMethodLower => 'طريقة الدفع';

  @override
  String get shopShippingAddressLower => 'عنوان التوصيل';

  @override
  String get shopTotalPaid => 'إجمالي المدفوع';

  @override
  String get shopCashDelivery => 'الدفع عند الاستلام';

  @override
  String get shopCashDeliveryBody => 'ادفع نقدًا عند وصول طلبك';

  @override
  String get shopCreditDebit => 'بطاقة ائتمان / خصم مباشر';

  @override
  String get shopCreditDebitBody => 'Visa أو MasterCard أو ميزة (وضع تجريبي)';

  @override
  String get shopPhoneWallet => 'محفظة الهاتف';

  @override
  String get shopPhoneWalletBody => 'فودافون كاش، أورنج كاش، اتصالات، وي';

  @override
  String get shopInstapay => 'إنستاباي مصر';

  @override
  String get shopInstapaySubtitle =>
      'تحويل محلي فوري باستخدام عنوان الدفع اللحظي IPA';

  @override
  String get shopNbe => 'تقسيط البنك الأهلي المصري';

  @override
  String get shopNbeBody => 'حتى 24 شهرًا عبر البنك الأهلي المصري';

  @override
  String get shopDivideDays => 'قسّم دفعاتك';

  @override
  String get shopDivideDaysBody => 'قسّم المبلغ إلى 3 أو 4 دفعات مرنة';

  @override
  String get shopStandardDelivery => 'التوصيل العادي';

  @override
  String get shopStandardDeliveryBody => 'من يومين إلى 4 أيام عمل';

  @override
  String get shopExpressDelivery => 'التوصيل السريع';

  @override
  String get shopExpressDeliveryBody => 'يوم العمل التالي';

  @override
  String shopCartTitle(int count) {
    return 'السلة ($count)';
  }

  @override
  String shopPromoApplied(String code) {
    return 'تم تطبيق كود الخصم \"$code\" بنجاح!';
  }

  @override
  String shopAddedToCart(String name) {
    return 'تمت إضافة $name إلى سلتك';
  }

  @override
  String shopRemoved(String name) {
    return 'تمت إزالة $name';
  }

  @override
  String shopStockLimit(int count) {
    return 'وصلت إلى أقصى كمية متاحة ($count)';
  }

  @override
  String shopReadyCheckout(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count منتج جاهز لإتمام الشراء',
      many: '$count منتجًا جاهزًا لإتمام الشراء',
      few: '$count منتجات جاهزة لإتمام الشراء',
      two: 'منتجان جاهزان لإتمام الشراء',
      one: 'منتج واحد جاهز لإتمام الشراء',
      zero: 'لا توجد منتجات لإتمام الشراء',
    );
    return '$_temp0';
  }

  @override
  String shopPromoCode(String code) {
    return 'كود الخصم: $code';
  }

  @override
  String shopSubtotalItems(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count منتج',
      many: '$count منتجًا',
      few: '$count منتجات',
      two: 'منتجان',
      one: 'منتج واحد',
      zero: 'لا منتجات',
    );
    return 'المجموع الفرعي ($_temp0)';
  }

  @override
  String shopWalletMobile(String provider) {
    return 'رقم الهاتف لمحفظة $provider';
  }

  @override
  String shopMonths(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count شهر',
      many: '$count شهرًا',
      few: '$count أشهر',
      two: 'شهران',
      one: 'شهر واحد',
    );
    return '$_temp0';
  }

  @override
  String shopMonthlyAmount(String amount) {
    return '$amount / شهر';
  }

  @override
  String shopSplitPayment(String amount, int count) {
    return 'ادفع اليوم $amount، وقسّم المبلغ على $count دفعات كل 30 يومًا دون فوائد.';
  }

  @override
  String shopLocationEgypt(String city, String governorate) {
    return '$city، $governorate، مصر';
  }

  @override
  String shopPhoneDelivery(String phone, String delivery) {
    return 'الهاتف: $phone • $delivery';
  }

  @override
  String shopCardEndingDemo(String digits) {
    return 'بطاقة تنتهي بـ $digits (تجريبي)';
  }

  @override
  String shopInstallmentMonths(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count شهر',
      many: '$count شهرًا',
      few: '$count أشهر',
      two: 'شهرين',
      one: 'شهر واحد',
    );
    return 'خطة تقسيط لمدة $_temp0';
  }

  @override
  String shopInstallmentPayments(int count) {
    return '$count دفعات تقسيط';
  }

  @override
  String shopOrderItems(int count) {
    return 'منتجات الطلب ($count)';
  }

  @override
  String shopQuantityPrice(int count, String price) {
    return 'الكمية: $count × $price';
  }

  @override
  String shopDeliveryType(String type) {
    return 'التوصيل ($type)';
  }

  @override
  String shopDiscountCode(String code) {
    return 'خصم الكوبون ($code)';
  }

  @override
  String shopStepTitle(int number, String title) {
    return 'الخطوة $number، $title';
  }

  @override
  String shopStepOfThree(String number) {
    return 'الخطوة $number من 3';
  }

  @override
  String shopOrderConfirmedSemantic(String number) {
    return 'تم تأكيد الطلب $number بنجاح';
  }

  @override
  String shopOrderLines(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count منتج',
      many: '$count منتجًا',
      few: '$count منتجات',
      two: 'منتجان',
      one: 'منتج واحد',
    );
    return '$_temp0';
  }

  @override
  String shopKeepOrder(String number) {
    return 'احتفظ برقم الطلب $number للدعم والتتبّع.';
  }

  @override
  String shopOrdersCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count طلب',
      many: '$count طلبًا',
      few: '$count طلبات',
      two: 'طلبان',
      one: 'طلب واحد',
      zero: 'لا توجد طلبات',
    );
    return '$_temp0';
  }

  @override
  String shopOrderStats(int active, int delivered) {
    return '$active جارية • $delivered تم تسليمها';
  }

  @override
  String shopOrdersOnWay(int count) {
    return '$count في الطريق';
  }

  @override
  String shopFilterCount(String label, int count) {
    return '$label، عدد الطلبات $count';
  }

  @override
  String shopOrderDateItems(String date, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count منتج',
      many: '$count منتجًا',
      few: '$count منتجات',
      two: 'منتجان',
      one: 'منتج واحد',
    );
    return '$date • $_temp0';
  }

  @override
  String shopQuantity(int count) {
    return 'الكمية $count';
  }

  @override
  String shopMoreItems(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count منتج آخر',
      many: '$count منتجًا آخر',
      few: '$count منتجات أخرى',
      two: 'منتجان آخران',
      one: 'منتج آخر',
    );
    return '+$_temp0';
  }

  @override
  String shopPlacedDateItems(String date, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count منتج',
      many: '$count منتجًا',
      few: '$count منتجات',
      two: 'منتجان',
      one: 'منتج واحد',
    );
    return 'بتاريخ $date • $_temp0';
  }

  @override
  String shopCardEnding(String digits) {
    return 'بطاقة ائتمان تنتهي بـ $digits';
  }

  @override
  String get checkoutHosted =>
      'أدخل بيانات بطاقتك لدى Stripe بعد مراجعة عرض السعر من Gearix.';

  @override
  String get checkoutPay => 'المتابعة إلى Stripe';

  @override
  String get checkoutUnavailable =>
      'تعذر إتمام الدفع. تحقق من تسجيل الدخول والاتصال.';

  @override
  String get checkoutReceived =>
      'تم استلام الدفع. تنفيذ الطلب بانتظار التأكيد.';

  @override
  String get checkoutPaid => 'تم تأكيد الدفع';

  @override
  String get checkoutPending => 'بانتظار تأكيد الدفع';

  @override
  String get checkoutClosed => 'هذا الطلب مغلق.';

  @override
  String get checkoutRefresh => 'تحديث حالة الدفع';

  @override
  String get checkoutAttemptEnded => 'انتهت محاولة الدفع دون تأكيد السداد.';

  @override
  String get checkoutNeedsReview => 'يراجع Gearix حالة هذه الدفعة.';

  @override
  String get adminRefundOrders => 'إدارة الاستردادات';

  @override
  String get adminRefundOrdersHint => 'مراجعة الطلبات المالية';

  @override
  String get refundPaymentFilter => 'حالة الدفع';

  @override
  String get refundStateFilter => 'حالة الاسترداد';

  @override
  String get refundAll => 'الكل';

  @override
  String get refundPaid => 'مدفوع';

  @override
  String get refundPartiallyRefunded => 'مسترد جزئيًا';

  @override
  String get refundRefunded => 'مسترد بالكامل';

  @override
  String get refundReview => 'يتطلب مراجعة';

  @override
  String get refundPending => 'استرداد قيد المعالجة';

  @override
  String get refundUnknown => 'نتيجة الاسترداد غير مؤكدة';

  @override
  String get refundNeedsReview => 'الاسترداد يحتاج مراجعة';

  @override
  String get refundNoOrders => 'لا توجد طلبات تطابق هذه الفلاتر.';

  @override
  String get refundForbidden =>
      'ليست لديك صلاحية الوصول إلى الاستردادات المالية.';

  @override
  String get refundLoadError => 'تعذر تحميل معلومات الاسترداد.';

  @override
  String get refundDetails => 'تفاصيل الاسترداد';

  @override
  String get refundHistory => 'سجل الاسترداد';

  @override
  String get refundCapacity => 'المبلغ المتاح للاسترداد';

  @override
  String get refundCaptured => 'المبلغ الأصلي المحصل';

  @override
  String get refundAvailable => 'المتاح للاسترداد';

  @override
  String get refundCharge => 'عملية التحصيل الأصلية';

  @override
  String get refundStatus => 'حالة الاسترداد';

  @override
  String get refundReason => 'السبب';

  @override
  String get refundCreated => 'تاريخ الإنشاء';

  @override
  String get refundUpdated => 'آخر تحديث';

  @override
  String get refundTimeline => 'سجل تغيّر الحالة';

  @override
  String get refundDiagnostic => 'رمز التشخيص';

  @override
  String get refundNoHistory => 'لا توجد طلبات استرداد مسجلة.';

  @override
  String get refundRequestAction => 'طلب استرداد';

  @override
  String get refundApproveDispatch => 'اعتماد وإرسال';

  @override
  String get refundReconcile => 'مطابقة الحالة';

  @override
  String get refundResolveReview => 'حسم المراجعة';

  @override
  String get refundAmount => 'المبلغ';

  @override
  String get refundReasonCategory => 'تصنيف السبب';

  @override
  String get refundReasonDetail => 'تفاصيل السبب';

  @override
  String get refundConfirm => 'تأكيد طلب الاسترداد';

  @override
  String get refundCancel => 'إلغاء';

  @override
  String get refundSubmit => 'إرسال الطلب';

  @override
  String get refundSecondApproval =>
      'يجب أن يعتمد الطلب ويرسله مسؤول مالي آخر مختلف.';

  @override
  String get refundStatusReserved => 'محجوز';

  @override
  String get refundStatusDispatching => 'جارٍ الإرسال';

  @override
  String get refundStatusPending => 'قيد المعالجة';

  @override
  String get refundStatusUnknown => 'غير مؤكد';

  @override
  String get refundStatusSucceeded => 'تم الاسترداد';

  @override
  String get refundStatusFailed => 'فشل';

  @override
  String get refundStatusCanceled => 'ملغي';

  @override
  String get refundStatusNeedsReview => 'يحتاج مراجعة مالية';

  @override
  String get refundReasonCustomerCancellation => 'إلغاء العميل';

  @override
  String get refundReasonDamaged => 'تالف أو معيب';

  @override
  String get refundReasonWrongItem => 'تم تسليم منتج خاطئ';

  @override
  String get refundReasonShortage => 'نقص في تنفيذ الطلب';

  @override
  String get refundReasonOvercharge => 'مبلغ زائد أو مكرر';

  @override
  String get refundReasonGoodwill => 'تسوية تقديرية';

  @override
  String get refundApprovalConflict =>
      'لم يتم قبول العملية. تحقق من حالة الطلب وصلاحية الاعتماد.';

  @override
  String get refundRequestSubmitted => 'تم حجز طلب الاسترداد لاعتماد منفصل.';

  @override
  String get refundNoCapacity => 'المبلغ غير متاح للاسترداد أو يتطلب مراجعة.';

  @override
  String get refundExternal => 'استرداد خارجي من المزود — يتطلب المراجعة';

  @override
  String get refundConfirmAbsence => 'تأكيد عدم وجود استرداد لدى المزود';

  @override
  String get refundActionCompleted =>
      'اكتملت العملية. راجع الحالة الحالية أدناه.';

  @override
  String get refundActiveRequestBlocksNew =>
      'يوجد طلب استرداد غير محسوم يحجز السعة. طابق حالته أو راجعه أولًا.';

  @override
  String get refundNoActivity => 'لا توجد حركة استرداد';

  @override
  String get adminDashboard => 'لوحة تحكم الإدارة';

  @override
  String get adminDashboardHint =>
      'الطلبات والمدفوعات والاستردادات والصلاحيات وسجل التدقيق';

  @override
  String get adminOverview => 'نظرة عامة';

  @override
  String get adminOrdersTab => 'الطلبات';

  @override
  String get adminPermissionsTab => 'الصلاحيات';

  @override
  String get adminAuditTab => 'السجل والتدقيق';

  @override
  String get adminTotalOrders => 'إجمالي الطلبات';

  @override
  String get adminPaidOrders => 'طلبات مدفوعة';

  @override
  String get adminUnpaidOrders => 'طلبات غير مدفوعة';

  @override
  String get adminPartiallyRefundedOrders => 'مستردة جزئيًا';

  @override
  String get adminRefundedOrders => 'مستردة بالكامل';

  @override
  String get adminRequiresReviewOrders => 'تتطلب مراجعة مالية';

  @override
  String get adminPendingRefundRequests => 'طلبات استرداد قيد المعالجة';

  @override
  String get adminUnknownRefundRequests => 'طلبات استرداد غير مؤكدة';

  @override
  String get adminExternalNeedsReview => 'استردادات خارجية تحتاج مراجعة';

  @override
  String get adminRefundsDisabledBanner =>
      'تنفيذ الاستردادات معطل (Refunds:Enabled = false). تعمل اللوحة في وضع المراقبة والقراءة فقط.';

  @override
  String get adminReadOnlyAuditBadge => 'تدقيق مالي للقراءة فقط';

  @override
  String get adminWriteEnabledBadge => 'صلاحية تنفيذ مالي مفعّلة';

  @override
  String get adminOrderIdFilter => 'رقم الطلب';

  @override
  String get adminCustomerFilter => 'العميل (الاسم أو البريد)';

  @override
  String get adminFulfillmentFilter => 'حالة التنفيذ';

  @override
  String get adminProviderFilter => 'مزود الدفع';

  @override
  String get adminDateFrom => 'من تاريخ';

  @override
  String get adminDateTo => 'إلى تاريخ';

  @override
  String get adminClearFilters => 'مسح الفلاتر';

  @override
  String get adminApplyFilters => 'بحث';

  @override
  String get adminOrderInfo => 'معلومات الطلب';

  @override
  String get adminCustomerInfo => 'بيانات العميل';

  @override
  String get adminShippingInfo => 'عنوان الشحن';

  @override
  String get adminItems => 'عناصر الطلب';

  @override
  String get adminPaymentInfo => 'محاولات الدفع والمعاملات';

  @override
  String get adminPaymentAttempts => 'محاولات الدفع';

  @override
  String get adminPaymentTransactions => 'سجل المعاملات';

  @override
  String get adminRefundInfo => 'طلبات الاسترداد والاستردادات الخارجية';

  @override
  String get adminExternalRefunds => 'استردادات Stripe الخارجية';

  @override
  String get adminNoExternalRefunds =>
      'لا توجد استردادات خارجية مسجلة من المزود.';

  @override
  String get adminNoAttempts => 'لا توجد محاولات دفع مسجلة.';

  @override
  String get adminNoTransactions => 'لا توجد معاملات مالية مسجلة.';

  @override
  String get adminRefundsDisabledNotice =>
      'إنشاء الاستردادات والتحقق الحي من السعة معطلان طالما أن Refunds:Enabled = false.';

  @override
  String get adminPermissionsReadOnlyNotice =>
      'شاشة الصلاحيات للقراءة فقط. لا يمكن منح أو تعديل الأدوار المالية من خلال الواجهة.';

  @override
  String get adminRegisteredAdmins => 'حسابات الإدارة المسجلة';

  @override
  String get adminRoleMatrix => 'مصفوفة صلاحيات الأدوار';

  @override
  String get adminEndpointPolicies => 'سياسات حماية نقاط النهاية';

  @override
  String get adminCurrentActor => 'المسؤول المسجل حاليًا';

  @override
  String get adminAllowed => 'مسموح';

  @override
  String get adminForbidden => 'ممنوع';

  @override
  String get adminLockedOut => 'مقفل';

  @override
  String get adminActive => 'نشط';

  @override
  String get adminAuditEmpty => 'لا توجد أحداث تدقيق إدارية أو مالية مسجلة.';

  @override
  String get adminStorefront => 'المتجر';

  @override
  String get adminSignInRequired =>
      'سجّل الدخول بحساب إداري مخوّل لفتح لوحة التحكم.';

  @override
  String get adminUnpaid => 'غير مدفوع';

  @override
  String get adminPartiallyPaid => 'مدفوع جزئيًا';

  @override
  String get adminPaymentPlansTab => 'خطط السداد';

  @override
  String get adminNoPaymentPlans => 'لا توجد خطط سداد.';

  @override
  String get adminInstallments => 'أقساط';

  @override
  String get adminNotificationHistory => 'سجل الإشعارات';

  @override
  String get adminNoNotifications => 'لا توجد إشعارات مسجلة.';

  @override
  String get adminNotificationAttempts => 'المحاولات';

  @override
  String get adminResendNotification => 'إعادة الإرسال إلى قائمة الانتظار';

  @override
  String get adminNotificationQueued => 'تمت إضافة الإشعار إلى قائمة الإرسال.';

  @override
  String get adminCancelPlan => 'إلغاء خطة السداد';

  @override
  String get adminCancelReason => 'السبب (10 أحرف على الأقل)';
}
