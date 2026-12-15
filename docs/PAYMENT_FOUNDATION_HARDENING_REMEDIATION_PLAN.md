# PAYMENT FOUNDATION HARDENING — REMEDIATION PLAN

**Gearix | خطة هندسية للمراجعة قبل التنفيذ | 13 ديسمبر 2026 | قرار الإطلاق: NO-GO**

المرجع الأولي: *Payment System Architecture & Security Audit — December 13, 2026* المقدم في المحادثة. مرجع التحقق المستقل: شجرة العمل عند `23385c824980c5a765c3c01e423861eea4933a50`. كل تغيير أو اختبار أو بوابة قبول أدناه مقترح للمستقبل، ولم يُنفّذ.

## 1. الملخص التنفيذي

احتفظ بـ Stripe Hosted Checkout وJWT وEF Core. ابدأ بمنع تحرير مخزون قد يُدفع ثمنه، ومنع إدخال أموال غير مطابقة في رصيد الطلب. بعدها وحّد قرار التسوية، وأغلق فجوة أعطال الأحداث، ثم اجعل Flutter يستهلك القرار نفسه. لا تبدأ الدفع الجزئي أو تفعيل Live.

**القرار المقترح لاعتماده**: يقبل الخادم الدليل المالي الموثق باسترجاع Session وPaymentIntent من المزود حتى عند تأخر الحدث. يسجل مصدر التحقق، ويمنع التحصيل مجددًا بمجرد ثبوت التحصيل. يُفصل إثبات وصول الحدث عن إثبات التحصيل. يشترط هذا المشروع في بوابة الاختبار النهائية وصول حدث نجاح حقيقي مرتبط ومعالج. لا يُعَدّ تحويل المتصفح أو HTTP 200 أو حدث اصطناعي دليلًا كافيًا. إذا اشترطت الإدارة وصول الحدث قبل الشحن، يُحجز التنفيذ وحده مع إظهار التحصيل الصحيح. يلزم اعتماد هذا القرار قبل تغيير سلوك الواجهة.

**أول حزمة مقترحة**: اختبارات فشل مغلق للتحرير، وقاعدة رصيد حتمية تعمل للمقارنة فقط، وقفل انتقالات الحالة والمراجع. يمكن البدء بهذه الحزمة بعد موافقة صريحة دون تغيير المخطط. لا تُفعّل كتابة قرارات الأهلية الجديدة قبل خطة التوافق في القسم 11.

## 2. النطاق وحدود الإثبات

- أول إجراء كان `git --no-optional-locks status --short --untracked-files=normal`. ظهر `?? theultimateplan.md` وحده. لم يُستعمل كبديل للمصدر ولم يُعدّل. مجلد `docs/audits` غير موجود، فاختير `docs` الموجود.
- أُعيد فحص المصدر والعقود والعمّال والقيود وملفات الترحيل والاختبارات. لم تُفتح قاعدة بيانات أو أسرار، ولم تُستدعَ Stripe API أو تُرسل أحداث أو تُشغل اختبارات أو خدمات. كل ما يخص مخطط SQL هنا **تعريف مستودع**. تطابقه مع أي قاعدة منشورة، ترتيب الأحداث الفعلي، صلاحيات الحساب، زمن التحصيل، نسخة Flutter العاملة، وسلوك الأعطال الحقيقي **NOT VERIFIED**. لا توجد نتائج تنفيذ أو مبالغ عملاء في التقرير.
- `VERIFIED` يعني مسارًا ظاهرًا في المصدر، و`PARTIALLY VERIFIED` يعني أن آلية الخطر موجودة لكن أثرها مشروط. `INFERRED` سيناريو محتمل، `NOT VERIFIED` يحتاج دليلًا، `NOT REPRODUCED` يستلزم محاولة إعادة إنتاج لم تنجح، و`OUTDATED` يستلزم دليلًا على زوال النتيجة. لم تُجر محاولات إعادة إنتاج. لا يوجد ما يثبت زوال نتيجة كاملة من الـ17.
- المسارات نسبة إلى `C:/Users/yamim/Gearix/`. الرموز التالية تحيل إلى **ملفات فعلية** ويشير الرقم بعد الرمز إلى الأسطر في النسخة أعلاه. مكونات التصميم الجديدة تحمل أسماء مقترحة.

### سجل الأدلة

| رمز | الملف | الموضع |
|---|---|---|
|P|[Shopify.Api/Program.cs](../Shopify-Backend-API/Shopify.Api/Program.cs)|40–71، 73–104، 138–160، 209–309|
|Cfg|[Shopify.Api/appsettings.json](../Shopify-Backend-API/Shopify.Api/appsettings.json)|20–23، القيم الملتزم بها فقط|
|PC|[Shopify.Api/Controllers/PaymentsController.cs](../Shopify-Backend-API/Shopify.Api/Controllers/PaymentsController.cs)|10–58 PaymentsController، 60–90 StripeWebhookController|
|OC|[Shopify.Api/Controllers/OrdersController.cs](../Shopify-Backend-API/Shopify.Api/Controllers/OrdersController.cs)|10–90 OrdersController|
|S|[Shopify.Application/Services/PaymentService.cs](../Shopify-Backend-API/Shopify.Application/Services/PaymentService.cs)|8–205 PaymentService|
|C|[Shopify.Application/Services/PaymentContracts.cs](../Shopify-Backend-API/Shopify.Application/Services/PaymentContracts.cs)|20–55 الواجهات، 57–155 DTO، 159–178 الخيارات|
|R|[Shopify.Infrastructure/Services/PaymentRepository.cs](../Shopify-Backend-API/Shopify.Infrastructure/Services/PaymentRepository.cs)|10–341 PaymentRepository|
|G|[Shopify.Infrastructure/Services/StripePaymentGateway.cs](../Shopify-Backend-API/Shopify.Infrastructure/Services/StripePaymentGateway.cs)|8–120 StripePaymentGateway|
|V|[Shopify.Infrastructure/Services/StripeConfigurationValidator.cs](../Shopify-Backend-API/Shopify.Infrastructure/Services/StripeConfigurationValidator.cs)|5–26 StripeConfigurationValidator|
|W|[Shopify.Api/Services/PaymentReconciliationService.cs](../Shopify-Backend-API/Shopify.Api/Services/PaymentReconciliationService.cs)|9–44 PaymentReconciliationService|
|X|[Shopify.Api/Services/OrderReservationExpirationService.cs](../Shopify-Backend-API/Shopify.Api/Services/OrderReservationExpirationService.cs)|6–41 OrderReservationExpirationService|
|O|[Shopify.Infrastructure/Services/OrderCheckoutRepository.cs](../Shopify-Backend-API/Shopify.Infrastructure/Services/OrderCheckoutRepository.cs)|27–260 OrderCheckoutRepository|
|Q|[Shopify.Application/Services/OrderCheckoutService.cs](../Shopify-Backend-API/Shopify.Application/Services/OrderCheckoutService.cs)|16–191 OrderCheckoutService|
|QT|[Shopify.Infrastructure/Services/DataProtectionCheckoutQuoteTokenService.cs](../Shopify-Backend-API/Shopify.Infrastructure/Services/DataProtectionCheckoutQuoteTokenService.cs)|8–50 Protect، TryUnprotect|
|DQ|[Shopify.Application/DTO/Orders/OrderCheckoutRequest.cs](../Shopify-Backend-API/Shopify.Application/DTO/Orders/OrderCheckoutRequest.cs)|5–63 OrderCheckoutRequest، CreateOrderRequest|
|DO|[Shopify.Application/DTO/Orders/OrderResponses.cs](../Shopify-Backend-API/Shopify.Application/DTO/Orders/OrderResponses.cs)|5–49 OrderSummaryResponse وغيرها|
|M|[Shopify.Domain/Entities/Money.cs](../Shopify-Backend-API/Shopify.Domain/Entities/Money.cs)|4–30 Money|
|A|[Shopify.Domain/Entities/PaymentAttempt.cs](../Shopify-Backend-API/Shopify.Domain/Entities/PaymentAttempt.cs)|3–62 PaymentAttempt وحالات الدفع|
|T|[Shopify.Domain/Entities/PaymentTransaction.cs](../Shopify-Backend-API/Shopify.Domain/Entities/PaymentTransaction.cs)|3–19 PaymentTransaction|
|E|[Shopify.Domain/Entities/PaymentWebhookEvent.cs](../Shopify-Backend-API/Shopify.Domain/Entities/PaymentWebhookEvent.cs)|3–19 PaymentWebhookEvent|
|D|[Shopify.Domain/Entities/Order.cs](../Shopify-Backend-API/Shopify.Domain/Entities/Order.cs)|11–66 Order وOrderStatuses وPaymentStatuses|
|DB|[Shopify.Infrastructure/Persistence/AppDbContext.cs](../Shopify-Backend-API/Shopify.Infrastructure/Persistence/AppDbContext.cs)|21–155 AppDbContext.OnModelCreating|
|I0|[Shopify.Infrastructure/Migrations/20261015140239_InitialCreate.cs](../Shopify-Backend-API/Shopify.Infrastructure/Migrations/20261015140239_InitialCreate.cs)|196–226، 268–294، 350–362|
|I1|[Shopify.Infrastructure/Migrations/20261204120000_AddOrderCheckoutFoundation.cs](../Shopify-Backend-API/Shopify.Infrastructure/Migrations/20261204120000_AddOrderCheckoutFoundation.cs)|13–64|
|I2|[Shopify.Infrastructure/Migrations/20261204222301_AddSecurePaymentFoundation.cs](../Shopify-Backend-API/Shopify.Infrastructure/Migrations/20261204222301_AddSecurePaymentFoundation.cs)|12–210|
|Snap|[Shopify.Infrastructure/Migrations/AppDbContextModelSnapshot.cs](../Shopify-Backend-API/Shopify.Infrastructure/Migrations/AppDbContextModelSnapshot.cs)|258–331، 370–618، 834–883|
|F|[lib/data/repositories/checkout_repository.dart](../lib/data/repositories/checkout_repository.dart)|13–272 CheckoutRepository|
|FS|[lib/screens/checkout/checkout_screen.dart](../lib/screens/checkout/checkout_screen.dart)|160–227، 576–627 _CheckoutScreenState|
|FR|[lib/screens/checkout/stripe_return_screen.dart](../lib/screens/checkout/stripe_return_screen.dart)|13–36، 92–131، 174–245 StripeReturnScreen و_PaymentStatusState|
|FT|[lib/data/repositories/checkout_tab_web.dart](../lib/data/repositories/checkout_tab_web.dart)|1–6 read، write، open|
|FA|[lib/core/network/api_client.dart](../lib/core/network/api_client.dart)|30–127 ApiClient|
|AS|[lib/state/app_store.dart](../lib/state/app_store.dart)|65–67، 121–145، 339–352، 670 AppStore|
|FO|[lib/data/repositories/orders_repository.dart](../lib/data/repositories/orders_repository.dart)|5–43 OrdersRepository|
|FM|[lib/models/order_summary.dart](../lib/models/order_summary.dart)|5–30، 68–150 OrderSummary وOrdersPage|
|FD|[lib/screens/orders/order_details_screen.dart](../lib/screens/orders/order_details_screen.dart)|16–32، 137–153، 475–511 OrderDetailsScreen|
|FP|[lib/screens/orders/order_presentation.dart](../lib/screens/orders/order_presentation.dart)|27–38 OrderDisplay.paymentLabel|
|Route|[lib/app.dart](../lib/app.dart)|82–85، 148–155 _GearixAppState._generateRoute|
|Main|[lib/main.dart](../lib/main.dart)|20–56 main و_createRepositories|

تُضاف البادئة `Shopify-Backend-API/` لمسارات `Shopify.*` في العمود أعلاه. الروابط تتضمنها بالفعل.

## 3. تقييم المعمارية الحالية

```mermaid
flowchart LR
 F[Flutter Web] -->|JWT| O[OrdersController]
 O --> Q[OrderCheckoutService] --> OR[OrderCheckoutRepository] --> DB[(SQL Server)]
 F -->|JWT| PC[PaymentsController] --> PS[PaymentService]
 PS --> PR[PaymentRepository] --> DB
 PS --> G[StripePaymentGateway] --> ST[Stripe Checkout]
 ST -->|signed event| WH[StripeWebhookController] --> PS
 ST -->|redirect| RT[StripeReturnScreen] -->|authenticated GET| PC
 W[PaymentReconciliationService] --> PS
 X[OrderReservationExpirationService] --> OR
```

1. **VERIFIED** — `OC:10–64، Q:16–55,71–124,169–190، QT:12–42`. يحسب الخادم أسعار البنود والشحن والخصم والضريبة بـ decimal ويربط عرض السعر بالمالك وبصمتي الطلب والحساب والوقت. إعادة المفتاح نفسه والطلب المطابق تعيد الطلب السابق قبل فحص انتهاء العرض. الحماية هنا للمحاولة التجارية نفسها، ولا تدمج طلبين بمفتاحين مختلفين.
2. **VERIFIED** — `O.FindIdempotentOrderAsync وCreateOrderAtomicallyAsync:27–115، DB:68–72`. داخل ReadCommitted يُخصم المتاح بشرط السعر والاسم والكمية ثم تحفظ اللقطات وPendingPayment/Unpaid. الفشل يتراجع عن الخصم. الفهرس الفريد للمستخدم والمفتاح يحسم التكرار. لا يخصم مسار السداد المخزون مرة ثانية.
3. **VERIFIED** — `PC:15–21، S:13–58، R:13–72، G:45–89`. مفتاح العميل للمحاولة منفصل ويُهشّم مع المالك والطلب. يبدأ Serializable بقفل Orders عبر UPDLOCK/HOLDLOCK. تُعاد المحاولة المطابقة قبل فحص الأهلية، وإلا يتحقق من حجز ساري وعملة EGP وعدم وجود محاولة محمية. يحفظ مفتاح المزود والمبلغ ويمد الحجز ثم ينهي المعاملة قبل الشبكة. Hosted Checkout يستخدم mode=payment وبطاقة وبندًا واحدًا بقيمة الطلب.
4. **VERIFIED** — `PC:60–89، G:18–43، S:87–119، R:304–335`. القراءة UTF-8 من الجسم الأصلي بحد 131072 بايت، وConstructEvent يتحقق من التوقيع والتسامح الزمني وتوافق الإصدار. تُقبل checkout.session.completed وcheckout.session.expired وpayment_intent.succeeded وpayment_intent.payment_failed وpayment_intent.processing فقط بعد رفض Live. تسجيل الاستقبال مستقل عن معاملة التسوية. الحدث المكرر المعالج ينتهي مبكرًا.
5. **VERIFIED** — `S:142–179، R:152–228,287–301`. يُسترجع Session ثم PaymentIntent عند توفر مرجعه. النجاح العادي يتطلب Session مدفوعة وIntent ناجحًا تجريبيًا ومرجعًا متطابقًا ومعرف محاولة ومبلغًا مطلوبًا ومستلمًا مطابقين لعملة المحاولة وإجمالي الطلب. يُسجّل Charge تحت مرجع PaymentIntent وتُحدّث الحالات والحدث المرتبط في معاملة واحدة. النجاح المتأخر على طلب مغلق يذهب للمراجعة. قد تُنجز المصالحة ذلك بلا حدث.
6. **VERIFIED** — `W:13–42، X:10–37، C:159–172`. عامل المصالحة يستعمل نطاق DI للدفعة، والافتراضي 30 ثانية و50 محاولة. عامل انتهاء الحجز مستقل كل 30 ثانية. لا يوجد ضمان أن هذه القيم هي القيم الفعالة. `Cfg:20–23` يضع Enabled وSchemaReady على false في الملف فقط.

## 4. التحقق المستقل من النتائج

يشمل كل بند موضع التنفيذ وسلوكه. يحدد الصف بالمعرّف نفسه في القسم 8 العلاج والاختبار ومعيار القبول. الرمز قبل اسم الدالة يحدد صنف الملف في سجل الأدلة. درجة التقرير الأصلي منفصلة عن أولوية التنفيذ هنا.

### PAY-01 — تجاوز فحص الحجز · HIGH · VERIFIED

O.CancelOrderAsync 137–180 وExpireDueOrdersAsync 183–223 وHasPaymentThatMayCompleteAsync 256–260، P:212–244، X.ExecuteAsync 10–37

SchemaReady=false يعيد false ويلغي شرط NOT EXISTS أيضًا. التشغيل Enabled=true مع المخطط غير الجاهز يُرفض عند البدء. الخطر عند إيقاف الدفع وفقد إشارة الجاهزية مع محاولات سابقة. إيقاف Enabled وحده لا يلغي الحماية.

### PAY-02 — تعريفان للنجاح · HIGH · VERIFIED

S.ReconcilePendingAsync 122–139 وReconcileRecordAsync 142–169، R.ApplyVerifiedProviderStateAsync 175–228 وGetHistoryAsync 98–116، F.status 187–257، FR._read 191–219

المصالحة تقبل الدليل المباشر. Flutter يشترط حدث نجاح معالجًا وقيدًا واحدًا مطابقًا وConfirmed حصرًا حتى بعد انتقال الطلب إلى Processing أو Shipped أو Delivered. قد يبقى Pending رغم التحصيل.

### PAY-03 — غياب مستهلك وحجز عمل · HIGH · VERIFIED

S.ProcessWebhookAsync 87–119، R.RegisterWebhookEventAsync 304–324 وMarkWebhookEventAsync 326–335، W.ExecuteAsync 13–42

تُجدول Retry بدقائق خطية حتى 30 ولا يستهلكها عامل الأحداث. عامل المحاولات لا يكمل سجل الحدث تلقائيًا. التسجيل قبل try وقد يفشل FK لمعرّف غير موجود. غير Processed قد يُعالج بالتوازي، وعدم العثور ينتقل للمراجعة مع إقرار الاستلام. لا يثبت ذلك ضياع حدث محدد.

### PAY-04 — خلط الدليل والتخصيص · HIGH · VERIFIED

S.ValidateSession 172–179، R.ApplyVerifiedProviderStateAsync 175–185 و200–250 وGetHistoryAsync 103–116

Session بعملة مختلفة تُرفض مبكرًا. Intent ناجح مرتبط بمبلغ أو عملة مختلفة قد يسجل Succeeded مع RequiresReview. الجمعان يشملان كل Succeeded دون تصفية أهلية أو عملة وMath.Max يخفي الرصيد السالب في التاريخ. فرع المراجعة يمنع تأكيد الطلب العادي هنا، فلا دليل على شحن خاطئ.

### PAY-05 — غياب شرط الانتقال بعد الجلب · HIGH · PARTIALLY VERIFIED

S.ReconcileRecordAsync 142–169، R.PersistCheckoutSessionAsync 127–137 وMarkAttemptUnknownAsync 139–149 وApplyVerifiedProviderStateAsync 152–185 و252–301

الدليل يُقرأ قبل القفل. كاتب متأخر يقرأ النسخة الحالية ثم يطبق open أو processing قديمًا. RowVersion لا يكشف قدم الشبكة حين تُقرأ النسخة بعد السباق. MarkAttemptUnknownAsync يحمي Succeeded تحديدًا. تراجع المحاولة محتمل، وتراجع الرصيد أو تكرار الخصم غير مثبت.

### PAY-06 — غياب دورة رد · HIGH · VERIFIED

A:43–53، T:3–19، D:57–65، C.IPaymentGateway 30–37، PC:15–43، S.ProcessWebhookAsync 94–97، R.GetHistoryAsync 113

توجد Refund وRelatedTransactionId وحالات رد وطرح حسابي. لا مسار طلب رد أو مطابقة مزود أو أحداث رد ضمن القائمة. لا يمكن اعتبار الرصيد مرآة لرد خارجي.

### PAY-07 — لا عقد تخصيص جزئي · HIGH · VERIFIED

PC.CreateAttempt 15–21، S.CreateFullPaymentAttemptAsync 13–46، R.RegisterFullPaymentAttemptAsync 13–63 وApplyVerifiedProviderStateAsync 175–185، F.status 211–226

لا مبلغ من العميل. FULL_ORDER_EGP_V1، إجمالي الطلب وPendingPayment وUnpaid فقط للمحاولة الجديدة. PartiallyPaid لا يفتح تحصيلًا آخر. هذا قيد نطاق صحيح للدفع الكامل، ولا يثبت قبول دفعات غير مشروعة.

### PAY-08 — خلط انتظار العميل بفشل التحقق · HIGH · VERIFIED

A.ProtectsReservation 40، R.GetDueAttemptIdsAsync 119–125 وApplyVerifiedProviderStateAsync 172–173 و268–285، O.ExpireDueOrdersAsync 183–214، W.ExecuteAsync 25–33

الفحص الناجح لجلسة open يستهلك عداد 12 أيضًا. NeedsReview يحمي المخزون ويخرج من الدفعة العادية. قد يحسمه حدث أو فحص صريح. اختيار أول 100 قبل تخطي المحمي قد يحجب ما بعدها. لا دليل على حجز فعلي معلق الآن.

### PAY-09 — ضعف التحقق قبل الإسناد · MEDIUM · PARTIALLY VERIFIED

G.CreateCheckoutSessionAsync 59–70 وMap 113–119 وGetPaymentIntentAsync 108–110، R.FindAttemptForWebhookAsync 89–96 وApplyVerifiedProviderStateAsync 165–185، S.CreateFullPaymentAttemptAsync 26–30 وReconcileAsync 76–84 وValidateSession 172–179

يُرسل معرّفا الطلب والمحاولة ويعاد استخراج المحاولة فقط. OR مع SingleOrDefault قد يتعارض. تُسنَد المراجع قبل المقارنة. إعادة الرابط الموجود لا تمر عبر ValidateSession. GET يفحصه في S:60–67 بينما آخر جلب للرابط بعد ReconcileAsync لا يعيد الفحص. التوقيع وفحوص أخرى قائمة. لا دليل على ربط فعلي بحساب آخر.

### PAY-10 — تبديل ساعتين · MEDIUM · VERIFIED

S.ToResponse 190–192، C.PaymentAttemptResponse 57–66، G.Map 113–119، R.PersistCheckoutSessionAsync 127–136

يصل ExpiresAt من Stripe لكن DTO يستعمل NextReconciliationAtUtc الذي قد يمثل دقيقة واحدة. لا دليل على اعتماد Flutter الحالي عليه في submit.

### PAY-11 — الاسترداد قد ينشئ · MEDIUM · PARTIALLY VERIFIED

S.CreateFullPaymentAttemptAsync 26–46 وReconcileRecordAsync 142–169، G.CreateCheckoutSessionAsync 45–88، R.RegisterFullPaymentAttemptAsync 49–59

غياب المرجع قد يطلق Create أثناء المصالحة خلال 23 ساعة بالمفتاح الثابت لكن URLs والعمر من خيارات اليوم. قد تتغير المعاملات أو يقترب الانتهاء. لا دليل على Session مكررة. إذا تجاوزت محاولة بلا مرجع النافذة يُسجّل Unknown.

### PAY-12 — تعافٍ مرتبط بالعودة وبنص الخطأ · MEDIUM · PARTIALLY VERIFIED

F.pending 32–42 وsubmit 91–184 وstatus 187–257 وconsumePaidCart 260–266، FS._checkout 160–227، FR._read 191–219، FT:1–6، AS:339–352

مفتاحان ثابتان مع بصمة وحظر التوازي داخل الكائن. إعادة POST للطلب ثم المحاولة حتى مع معرف طلب محفوظ. إغلاق بعض أخطاء 409 يعتمد على نص إنجليزي قبل المعرف. حفظ المحاولة يسبق التحقق من الرابط. إنهاء المسودة يحتاج status أو الرفض المحدد. cartHandled قبل فحص التطابق. لا دليل على تعارض مخزن بعينه.

### PAY-13 — تباين الحدود · MEDIUM · VERIFIED

Q.CalculateAsync 89–117، M.ToMinorUnits 6–15، R.RegisterFullPaymentAttemptAsync 42–47، I2:12–65

حد تخزين decimal لا يضمن صلاحية 1..99,999,999 وحدة صغرى في مسار الدفع. قد يحجز الطلب قبل الرفض. هذا حد Gearix المطبق، وأهلية كل مبلغ في حساب Stripe غير متحققة.

### PAY-14 — تعدد حساب الرصيد · MEDIUM · VERIFIED

O.ToResponse 227–246، R.GetHistoryAsync 98–116 وApplyVerifiedProviderStateAsync 200–228، DO:5–49، C:68–87

الملخص يستنتج من الحالة صفرًا أو الإجمالي أو null، والتاريخ والتسوية يجمعان بشكل منفصل. قراءة الطلب ثم القيود منفصلة وقد تختلف لحظة القراءة.

### PAY-15 — نقص قياس الدورات · MEDIUM · PARTIALLY VERIFIED

W.ExecuteAsync 12–38، X.ExecuteAsync 10–37، PC.ExecuteAsync 48–56 وStripeWebhookController.Receive 84–88، OC:82–90، G:86–107

تنبيهات Take(100) مع HashSet في الذاكرة ورسالة عامة لفشل الدورة. تحويل استثناءات المزود لفئات آمنة مفيد لكن لا يكفي لقياس عمر الطوابير. لا يمكن إثبات غياب مراقبة خارجية أو تسريب فعلي.

### PAY-16 — خلط أزمنة الإثبات · LOW · VERIFIED

G.GetPaymentIntentAsync 109–110، C.GatewayPaymentIntent 136–145، R.ApplyVerifiedProviderStateAsync 211 و244

يمر pi.Created عبر ProviderUpdatedAtUtc إلى ProviderTransactionAtUtc أو يُستخدم now. قد يتطابق وقت الإنشاء والتحصيل لكن الأول لا يثبته.

### PAY-17 — حد بيئة مقصود · INFORMATIONAL · VERIFIED

V.IsValid وIsTestApiKey 7–25، P:223–244، S.ProcessWebhookAsync 94 وValidateSession 174، R.ApplyVerifiedProviderStateAsync 175 و252، F.submit 158–179

حواجز Test في الإعداد والحدث وSession وIntent وcs_test_. يقبل Flutter c/pay وg/pay مع HTTPS والمضيف المطابق و443 وغياب userInfo وثلاث قطع وتطابق Session. هذا إجراء حماية مقصود. صلاحيات المفاتيح الفعلية غير متحققة.

## 5. الأسباب المشتركة

- **VERIFIED** — يعبّر Succeeded في T عن نتيجة مالية مرصودة. يعتمد R على اللفظ نفسه لتحديد ما يجوز خصمه من دين العميل. يضيف F شرطًا متعلقًا بقناة استقبال الدليل. هذه ثلاثة قرارات مختلفة (02،04،14).
- **VERIFIED** — الأقفال تحمي تحديث SQL. عمر الدليل القادم من الشبكة وهوية المورد السابق يحتاجان تحققًا مستقلاً (05،09،11). مفتاح مزود فريد لا يحل تغير معاملات الطلب.
- **VERIFIED** — مهلة Session، وموعد الفحص، وانتهاء الحجز، ووقت التحصيل ساعات مستقلة (08،10،16). في الإعداد الافتراضي C:166–171 وR:135,173 قد تقع القراءة الثانية عشرة بعد نحو 23 دقيقة من حفظ الرابط مقابل 31 دقيقة لعمر الجلسة، بافتراض دقيقة ثم 11 فاصلًا من دقيقتين بلا تأخير. هذا **INFERRED** وليس قياس تشغيل.
- **VERIFIED** — تعافي المحاولات وتعافي الأحداث مساران مختلفان. حدث Processed قد يسجل ProviderPaymentNeedsReview في R:287–299. معالجة الرسالة لا تضمن نجاح الدفع.

## 6. المعمارية المستهدفة المقترحة

```mermaid
flowchart TD
 U[Owner API] --> S[PaymentService]
 H[Raw signed webhook] --> V[Verify and persist inbox]
 V --> W[PaymentWebhookRetryService]
 W --> S
 R[PaymentReconciliationService] --> S
 S --> G[IPaymentGateway - outside SQL]
 G --> N[Normalized provider evidence]
 N --> T[PaymentSettlementService]
 T --> P[PaymentRepository - order lock and fresh snapshot]
 P --> D[PaymentStateMachine + balance + reservation policy]
 D --> A[Atomic ledger, attempt, order and leased event commit]
 A --> SQL[(SQL Server)]
 SQL --> B[Consistent owner projection]
 B --> F[Flutter]
```

### 6.1 OrderPaymentBalanceCalculator

دالة نقية داخل Application تعمل على لقطة كاملة بنفس العملة وبحساب checked long بعد Money.ToMinorUnits، مع رفض الكسور الزائدة. أخرج لكل عملة إجمالي ما رصده المزود، وأظهر منفصلًا المعلّق والمعزول وأسباب العزل. لا تحويل عملات. افحص النوع والحالة والمرجع الفريد والمالك والمبلغ والمزود والطلب والمحاولة والأهلية قبل الجمع. التكرار المتطابق يُحسب مرة، والتعارض يُوقف القرار. القيد المؤهل لا يصبح غير صالح لمجرد وصول نتيجة انتظار قديمة.

| ناتج | قاعدة |
|---|---|
|EligibleSuccessfulChargesMinor|تحصيل مثبت ومتطابق ومخصص لهذا الطلب. النجاح المتأخر بعد الإغلاق يُسجل معزولًا حتى قرار موثق|
|EligibleSuccessfulRefundsMinor|رد ناجح مرتبط بتحصيل مؤهل بنفس العملة والطلب وفي حدود المحصل. يُحتسب مرة|
|NetSettledMinor|التحصيل المؤهل ناقص الرد المؤهل|
|OutstandingMinor|الإجمالي ناقص الصافي، بإشارته. فرق حسابي لا يُنشئ حق تحصيل جديدًا بعد رد|
|ActiveAllocatedMinor|مجموع قيمة كل محاولة قد تكتمل مرة واحدة، دون الجمع مع قيد مستقر لنفس التعرض. حالة مجهولة بلا قيمة موثوقة تمنع التحصيل وتنتج null|
|AvailableToCollectMinor|الفرق الموقّع بين OutstandingMinor وActiveAllocatedMinor عند إمكان الحساب. سلبية أي رصيد غير متوقع أو زيادة التخصيص تفرض RequiresReview|
|CanInitiatePayment|الدفع الكامل فقط. مالك موثق وطلب PendingPayment/Unpaid وحجز سارٍ ومبلغ صالح ومتاح يساوي الإجمالي ولا قيود ناجحة أو ردود أو التزامات أو مراجعة. القرار يُعاد تحت القفل|
|CanFulfill|تحصيل مؤهل تام بلا تعارض أو رد أو مراجعة أو تخصيص معلق، وحالة تسمح بالتنفيذ ولم يُنفّذ مسبقًا. افصل عن عرض إيصال Paid لطلب تم تسليمه|

مثال اختباري بقيمة 25000 قرش. محاولة مفتوحة تجعل المتاح صفرًا مع بقاء المستحق 25000. نجاحان مستقلان مؤهلان بقيمة 25000 لكل منهما يعطيان -25000 ومراجعة. دليل أجنبي معزول لا يغير المستحق ويمنع التحصيل. رد 5000 بعد الدفع يجعل الفرق 5000 ولا يفتح دفعًا جديدًا. احظر الجمع عند تجاوز السعة، ولا تستخدم Math.Max لإخفاء الفرق.

### 6.2 حدود PaymentSettlementService

1. يستخرج PaymentService المالك من JWT في المسار التفاعلي. في الخلفية تُستمد الملكية من العلاقة الموثقة داخل SQL. يتحقق IPaymentGateway من التوقيع قبل الإدخال، ويسترجع الحالة الحالية خارج المعاملة مع مهلة وإلغاء. وسّع GatewayCheckoutSession وGatewayPaymentIntent لإعادة orderId من metadata ووضع Checkout والمرجع العميل عند وجوده. اربطهما بمعرف المحاولة والبيئة والمزود. لا تثق بمعرّف الحدث وحده.
2. خذ نسخة المحاولة عند بدء القراءة. داخل معاملة R القصيرة بقفل الطلب الحالي Serializable ثم المحاولة ثم القيود ثم الحدث، أعد القراءة بسياق جديد. تحقق من UserId في الطلب والمحاولة ومن أن جميع المراجع المتاحة تشير إلى سجل واحد. لا تستبدل مرجعًا مثبتًا ولا تفرغه. اربط مرجعًا مفقودًا فقط بدليل مزود مطابق لكل المعرفات. ارفض التضارب وسجل سببًا آمنًا. تعارض النسخة يستلزم إعادة قراءة بعد فك القفل.
3. اشترط للدفع الكامل Session مكتملة ومدفوعة في payment وIntent ناجحًا تابعًا لها وبنفس العملة والمبلغ المطلوب والمستلم وإجمالي الطلب، ووضع Test على الاثنين. غياب الدليل ينتج انتظارًا أو مراجعة. تحقق من نوع وحالة وارتباط القيد السابق عند تطابق المرجع قبل اعتبار الطلب مكررًا. احفظ التحصيل غير القابل للتخصيص كدليل معزول عند ثبوت ارتباطه، وإلا أبقِ الحدث للمراجعة بلا FK تخميني.
4. احسب الأثر مرة قبل الحفظ بما فيه القيد الجديد. طبّق الانتقالات والحجز وحالة الحدث المحجوز في commit واحد. عند تنازع uniqueness أو deadlock تراجع ثم اقرأ النتيجة بسياق جديد مع حد للمحاولات. لا تُكرر نداء إنشاء Stripe نتيجة إعادة معاملة EF. افصل فشل معالجة الحدث عن سياق متعقب قد يحتوي تغييرات غير ملتزمة.

### 6.3 PaymentStateMachine

| الكيان | انتقال مسموح بشروط | ما يُمنع |
|---|---|---|
|PaymentAttempt|Created إلى RequiresCustomerAction أو Processing أو Unknown أو نجاح موثق. انتظار إلى Expired/Canceled/Failed بدليل نهائي. Unknown وNeedsReview إلى نتيجة مثبتة فقط. عند نجاح متأخر احفظ التحصيل وعلامة مراجعة ولا تفتح الطلب|Succeeded إلى انتظار أو فشل بسبب مهلة، وإسقاط NeedsReview بمجرد open، واعتبار فشل بطاقة نهاية Session مفتوحة|
|PaymentTransaction|سجل Charge أو Refund مستقل بعد الإثبات. قيد Failed يبقى تاريخًا. تصحيح مالي بقيد مقابل مرتبط بعد اعتماد نوعه|تعديل المبلغ أو استبدال النجاح بفشل أو جمع مرجع مرتين. الانعكاس غير المدعوم للمراجعة|
|PaymentWebhookEvent|Received أو Retry مستحق أو Processing منتهي إلى Processing ثم Processed أو Retry أو NeedsReview. إعادة فتح المراجعة بإجراء مدقق فقط|تراجع Processed أو التزام عامل فقد حق المعالجة|
|Order|PendingPayment إلى Confirmed مرة واحدة أو Expired/Cancelled حسب سياسة الحجز. الاحتفاظ بمراحل Processing وShipped وDelivered|إعادة فتح طلب مغلق بسبب حدث متأخر أو تكرار تنفيذ طلب مشحون|
|PaymentStatus|Unpaid إلى Paid بدليل كامل. فرق غير متوقع إلى RequiresReview. Paid إلى PartiallyRefunded ثم Refunded أو رد كامل مباشر بدليل مستقل. المراجعة تُحسم بقرار قابل للتدقيق|إعادة Paid إلى Unpaid لغياب حدث، أو استخدام PartiallyPaid كإذن تحصيل، أو تخطي مراجعة قائمة|

### 6.4 PaymentWebhookRetryService واسترداد المحاولات

- بعد فحص الجسم والتوقيع والإصدار والبيئة احفظ Provider وEventId والنوع ومرجع المورد والتوقيت فقط مع FK موثق أو null، واحتفظ بمسار جلب بيانات المورد عند غياب الربط. لا تخزن الجسم الخام. أعطِ 2xx بعد الحفظ الدائم أو التأكد من التكرار المطابق. فشل الحفظ المؤقت 5xx. توقيع خاطئ 400 بلا صف. الحدث غير المدعوم يوثق بعداد فقط. [Stripe وتكرار الأحداث وعدم ضمان ترتيبها](https://docs.stripe.com/webhooks).
- عامل واحد مسجل لكل مضيف عبر P، يعمل مع عدة نسخ. اختر دفعة محدودة مرتبة بالاستحقاق وId. نفذ انتقالًا شرطيًا لكل سجل على الحالة والوقت وRowVersion، واجعل NextAttemptAtUtc نهاية الإيجار في Processing فقط. زِد ProcessingAttempts مرة في المطالبة. احتفظ بالنسخة الجديدة كإثبات ملكية وافحصها ووقت الانتهاء في التحديث النهائي داخل المعاملة، وصفر صفوف يعني التراجع الكامل. لا تشارك DbContext بين مهام. استخدم ساعة UTC موحدة. لا تنتظر الشبكة أثناء القفل.
- قيمة بدء مقترحة للإيجار تتجاوز مجموع مهل الاسترجاع وإعادة المحاولة بهامش 30 ثانية، مع تجديد مشروط قبل النهاية أو تركه ينتهي. بعد توقف المضيف يستعيد عامل آخر السجل المستحق. أعطال مؤقتة إلى Retry من 30 ثانية بمضاعفة وعشوائية محدودة وسقف 30 دقيقة. بعد 8 مطالبات فاشلة، أو تعارض قاطع، إلى NeedsReview مع سبب وتنبيه ومسؤول. راجع الحدود بقياسات الحمل. المرجع الذي لم يُحفظ بعد قابل لإعادة المحاولة. افصل عداد الأحداث عن عداد المحاولات.
- عند ضياع رد الإنشاء، اجعل الاسترداد بالاستعلام والربط عبر حدث موثق فقط. إن غاب المرجع والدليل فمراجعة، حتى على إعادة POST بنفس المفتاح. لا يُرسل إنشاء إلا للفائز بتسجيل المحاولة الجديدة. يتطلب أي استثناء لاحق إثبات نفس المعاملات غير المتغيرة وضمان صلاحية المفتاح والمواعيد. [Stripe يقارن معاملات المفتاح وقد يزيله بعد 24 ساعة على الأقل](https://docs.stripe.com/api/idempotent_requests). [حد انتهاء Checkout بين 30 دقيقة و24 ساعة من الإنشاء](https://docs.stripe.com/api/checkout/sessions/create) يجعل إعادة بناء الوقت من CreatedAtUtc حساسة للتأخير، خاصة عند ضبط 30 دقيقة. اختر هامشًا قبل الإنشاء الأول وامنع الطلب خارج النافذة.

### 6.5 InventoryReservationPolicy

احتفظ بخصم المتاح عند الإنشاء. لا توجد حاجة لخصم عند التأكيد. الشرط الموحد قابل للترجمة إلى EF ويُعاد داخل UPDATE الشرطي لكل من الإلغاء والانتهاء. فقط PendingPayment وUnpaid بلا تحصيل أو محاولة قد تكتمل أو دليل متعارض وبعد استحقاق الانتهاء أو إلغاء مالك صالح. لا يكفي انتهاء Session مع Intent قيد المعالجة. إن غاب المخطط أو تعذر الاستعلام أوقف التحرير وأبلغ التشغيل. عند تغيير صف طلب واحد فقط أعد كل كمية مرة بترتيب ProductId ثابت، وتحقق من عدد الصفوف لكل منتج وإلا تراجع عن الكل.

PartiallyPaid وRequiresReview وحالات A:40 تحمي الحجز. Expired أو Cancelled لا تعيد مخزونًا مرة أخرى. نجاح متأخر بعدهما يجمد التنفيذ ويحتاج قرار رد أو معالجة معتمدة. عند بلوغ المهلة افحص المزود دون إنشاء، وافصل انتظار open الطبيعي عن إخفاقات الاتصال، وحدد مراجعة بشرية للحالات الغامضة. استبعد المحمي قبل Take أو استخدم ترقيمًا مستقرًا مع إعادة تحقق. حدث انتهاء المحاولة لا يعيد الوحدة بنفسه، فالقرار يخص الطلب.

### 6.6 أساس الرد المالي

مسار مستقل مع صلاحية مالية مفصولة عن CatalogAdmin، وسجل صاحب القرار وسببه ومفتاحه. احسب لكل Charge بنفس العملة **المتاح للرد = المحصل الأصلي − الردود الناجحة − الردود المطلوبة أو المعلقة أو المجهولة** تحت قفل الطلب ثم القيد. لا تخصم الطلب الذي تحوّل إلى قيد مرتين. الحد السالب يوقف المسار. حدد إن كان مرجع Intent يكفي للربط أو يلزم ربط Charge موثق قبل التفعيل. لا تفترض أن ProviderTransactionReference الحالي معرّف Charge في Stripe.

احفظ النية ثم تواصل خارج SQL بمفتاح مزود ثابت بعد تفويض مستقل مستقبلًا. استرجع Refund وتحقق من Intent/Charge والمبلغ والعملة والحساب. عالج [refund.created وrefund.updated وrefund.failed](https://docs.stripe.com/refunds) عبر الوارد بعد التأكد من إصدار SDK والاشتراكات. [الحالات المعلقة أو التي تتطلب إجراءً](https://docs.stripe.com/api/refunds/object) تحجز السقف. الفشل أو الإلغاء المؤكد يحرر مخصص الرد وحده. نجاح جزئي أو كامل ينشئ Refund مرتبطًا ويحجب التنفيذ غير المنجز لحين قرار تجاري. الرد الخارجي أو الانعكاس بعد النجاح يتطلب مطابقة وتحقيقًا مستقلًا. لا تعدّل المخزون تلقائيًا. لا تفعيل في هذه الخطة.

## 7. مصفوفة المسؤوليات المقترحة

| موضع | يحتفظ به | التغيير وحدود المسؤولية |
|---|---|---|
|PC، OC، P|JWT وملكية المستخدم وDI وحدود الطلب والتوقيع|رموز أخطاء ثابتة، فصل قبول الوارد عن التنفيذ، تسجيل العامل مرة|
|Q، QT، O|حماية عرض السعر ولقطات البنود والحجز|حدود موحدة وسياسة حجز واحدة للانتهاء والإلغاء|
|S، C|واجهات IPaymentService وIPaymentRepository وIPaymentGateway|تنسيق الطلب وإدارة المهلة دون استنتاج نهائي منفرد|
|G، V|Stripe SDK والتوقيع والتحقق من بيئة الاختبار|تطبيع أدلة المورد كاملة بلا قرارات دفترية|
|Application قرب S|قواعد مشتركة صغيرة|PaymentSettlementService ينسق قرار التسوية. الحاسبة وآلة الحالات وسياسة الحجز دوال نقية بلا اتصالات أو حاوية خدمات جديدة|
|R، DB|قفل الطلب والمعاملة والقيود|تمرير لقطة للسياسات ثم تنفيذ قرارها. لا اعتماد من Application على EF|
|W، X، عامل الوارد|BackgroundService وDI الحاليان|مسارات منفصلة بحدود زمنية ومؤشرات قابلة للرصد. لا وسيط رسائل جديد|
|F، FS، FR، FO، FM، FD|ApiClient واللغة والتوجيه والمصادقة|استهلاك قرار الخادم وحفظ ارتباط المحاولة بلا حكم مالي محلي|

## 8. مصفوفة المعالجة التفصيلية

P0 حاجز سلامة، P1 شرط موثوقية قبل التوسع، P2 تحسين أو شرط قبل توسيع النطاق، P3 تثبيت سلوك مقصود. الأولوية لا تمنح تفويضًا. «قائم» يستخدم المخطط الحالي. M1–M3 حزم اختيارية أو مشروطة موضحة في القسم 11. أرقام التبعيات تشير إلى PAY.

|ID|التحقق|الأولوية|السبب|الملفات والمواضع|التغيير|مكون جديد|قاعدة البيانات|Flutter|الأمن|المال|الاختبارات|يعتمد على|القبول|التراجع|
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
|PAY-01|VERIFIED|P0|تجاوز فحص الحجز|O.CancelOrderAsync 137–180 وExpireDueOrdersAsync 183–223 وHasPaymentThatMayCompleteAsync 256–260، P:212–244، X.ExecuteAsync 10–37|منع الإلغاء والانتهاء عند تعذر إثبات السلامة وتوحيد الشرط داخل القفل|InventoryReservationPolicy|قائم|خطأ مؤقت|منع تحرير غير مأذون|منع بيع الوحدة مرتين|I1، C3|لا شيء|صفر تحرير مع فحص متعذر|تجميد التحرير مع إبقاء الاستعلام|
|PAY-02|VERIFIED|P0|تعريفان للنجاح|S.ReconcilePendingAsync 122–139 وReconcileRecordAsync 142–169، R.ApplyVerifiedProviderStateAsync 175–228 وGetHistoryAsync 98–116، F.status 187–257، FR._read 191–219|إرجاع قرار واحد مرتبط بالمحاولة مع مصدر الإثبات وحالة الحدث|PaymentSettlementService|قائم ثم M1|عقد وواجهة|منع الثقة بالتحويل|منع إعادة الدفع|K1، B1، B4|04،05،09،14 الأساسي|تعطي القراءة نفس النتيجة قبل الحدث وبعده دون مضاعفة|عرض قيد التحقق ومنع الدفع|
|PAY-03|VERIFIED|P0|غياب مستهلك وحجز عمل|S.ProcessWebhookAsync 87–119، R.RegisterWebhookEventAsync 304–324 وMarkWebhookEventAsync 326–335، W.ExecuteAsync 13–42|حفظ ثم مطالبة ذرية وإعادة تحقق مستقلة|PaymentWebhookRetryService|قائم|عقد الحالة|منع تكرار التنفيذ|سد فجوة القيد والحدث|I2، I3، C2، C4، B3|05،09|عامل واحد يلتزم وحدث واحد ينتهي دون إعادة إرسال|إيقاف الاستهلاك مع حفظ الوارد|
|PAY-04|VERIFIED|P0|خلط الدليل والتخصيص|S.ValidateSession 172–179، R.ApplyVerifiedProviderStateAsync 175–185 و200–250 وGetHistoryAsync 103–116|حفظ الدليل وعزل غير المطابق وإظهار الرصيد الموقّع|OrderPaymentBalanceCalculator|قائم ثم M1|عقد وعرض|عزل المراجع المشكوك فيها|منع خلط العملات|U1، I4، K1|14 الأساسي|قيد USD لا يضيف قرشًا لرصيد EGP|تعليق التحصيل وعدم العودة للجمع القديم|
|PAY-05|PARTIALLY VERIFIED|P0|غياب شرط الانتقال بعد الجلب|S.ReconcileRecordAsync 142–169، R.PersistCheckoutSessionAsync 127–137 وMarkAttemptUnknownAsync 139–149 وApplyVerifiedProviderStateAsync 152–185 و252–301|فحص النسخة والحالة والمراجع في كل كاتب|PaymentStateMachine|قائم|لا|مقاومة النتائج القديمة|عدم إعادة فتح التحصيل|U3، C2، C5|لا شيء|صفر تراجع بعد نجاح موثق|منع كتابات الحالات غير الحاسمة|
|PAY-06|VERIFIED|P1|غياب دورة رد|A:43–53، T:3–19، D:57–65، C.IPaymentGateway 30–37، PC:15–43، S.ProcessWebhookAsync 94–97، R.GetHistoryAsync 113|ربط كل رد بتحصيل أصلي وحجز المتبقي حتى الحسم|RefundRequest وسياسة رد|M3|عقد وعرض لاحق|صلاحية مستقلة|منع الرد الزائد|U4، I6، C6|03،04،05،09،14|صفر تجاوز حتى مع طلبين متزامنين|إيقاف الطلبات الجديدة واستكمال المعلقة|
|PAY-07|VERIFIED|P2|لا عقد تخصيص جزئي|PC.CreateAttempt 15–21، S.CreateFullPaymentAttemptAsync 13–46، R.RegisterFullPaymentAttemptAsync 13–63 وApplyVerifiedProviderStateAsync 175–185، F.status 211–226|تثبيت مسار كامل فقط ورفض حقول المبلغ غير المدعومة دون كسر الجسم الفارغ|لا|لا|لا|منع التباس النية|منع تحصيل إجمالي بدل جزء|U5، I5، C1|04،14|لا محاولة جديدة برصيد جزئي|إبقاء الكامل وحده|
|PAY-08|VERIFIED|P0|خلط انتظار العميل بفشل التحقق|A.ProtectsReservation 40، R.GetDueAttemptIdsAsync 119–125 وApplyVerifiedProviderStateAsync 172–173 و268–285، O.ExpireDueOrdersAsync 183–214، W.ExecuteAsync 25–33|مواعيد حسب الانتهاء وفصل الأخطاء وتمرير الدفعة بعد المحمي|سياسة الحجز نفسها|قائم ثم M2|عرض مراجعة|منع إغلاق مبكر|تقليل تجميد المخزون|I1، I7، C3، B5|01،05،09|فحص الطلب 101 رغم حماية أول 100|حجز محافظ مع قائمة مراجعة|
|PAY-09|PARTIALLY VERIFIED|P0|ضعف التحقق قبل الإسناد|G.CreateCheckoutSessionAsync 59–70 وMap 113–119 وGetPaymentIntentAsync 108–110، R.FindAttemptForWebhookAsync 89–96 وApplyVerifiedProviderStateAsync 165–185، S.CreateFullPaymentAttemptAsync 26–30 وValidateSession 172–179|مقارنة كل المعرفات قبل الربط ورفض التعارض على الإنشاء والاسترجاع|توسيع عقود Gateway|قائم|تشديد عقد|عزل المالك|منع نسب تحصيل لطلب آخر|I4، K2، B7|لا شيء|أي تعارض يمنع التخصيص وتغيير المرجع|تعليق الحالات المتعارضة|
|PAY-10|VERIFIED|P1|تبديل ساعتين|S.ToResponse 190–192، C.PaymentAttemptResponse 57–66، G.Map 113–119، R.PersistCheckoutSessionAsync 127–136|إرجاع انتهاء موثق أو null وحفظه للقراءة المحلية|لا|M2 للحفظ|عقد|تحديد صلاحية الرابط|منع قرار تحرير مبكر|K3، I7|09|تغيير الجدولة لا يغير الانتهاء|إرجاع null|
|PAY-11|PARTIALLY VERIFIED|P1|الاسترداد قد ينشئ|S.CreateFullPaymentAttemptAsync 26–46 وReconcileRecordAsync 142–169، G.CreateCheckoutSessionAsync 45–88، R.RegisterFullPaymentAttemptAsync 49–59|فصل الإنشاء الأول عن الاستعلام ومنع POST تلقائي عند الغموض|لا|قائم|انتظار ومراجعة|منع إعادة تنفيذ غير مقصودة|منع تحصيل مكرر|I8، C1|05،09|صفر Create من العامل عند فقد الرد|إيقاف الإنشاء مع استمرار الاستعلام|
|PAY-12|PARTIALLY VERIFIED|P1|تعافٍ مرتبط بالعودة وبنص الخطأ|F.pending 32–42 وsubmit 91–184 وstatus 187–257 وconsumePaidCart 260–266، FS._checkout 160–227، FR._read 191–219، FT:1–6، AS:339–352|استعلام المالك أولًا ورموز خطأ ثابتة وحماية جيل الجلسة|لا|لا|حالة وواجهة|عزل تبديل الحساب|منع طلب مكرر|K2، K4، B7|02،10،11|فتح مسودة منتهية دون POST أو مسح سلة مختلفة|تعطيل الاستئناف الآلي فقط|
|PAY-13|VERIFIED|P1|تباين الحدود|Q.CalculateAsync 89–117، M.ToMinorUnits 6–15، R.RegisterFullPaymentAttemptAsync 42–47، I2:12–65|سياسة مبلغ موحدة قبل العرض وعند الحجز والمحاولة|دالة مشتركة مع Money|لا|خطأ قابل للفهم|ضبط التحويل|منع حجز غير قابل للدفع|U2، I5|لا شيء|رفض الخارج قبل أي خصم|تعليق الطلبات خارج النطاق|
|PAY-14|VERIFIED|P0|تعدد حساب الرصيد|O.ToResponse 227–246، R.GetHistoryAsync 98–116 وApplyVerifiedProviderStateAsync 200–228، DO:5–49، C:68–87|إسقاط موحد من لقطة واحدة واعتماد الحاسبة في الكتابة والقراءة|حاسبة 04 نفسها|قائم|عقد|اتساق القرار|منع اختلاف الأرصدة|U1، K1، C5|لا شيء|تطابق التاريخ والملخص لنفس النسخة|إخفاء الرصيد غير المحسوم|
|PAY-15|PARTIALLY VERIFIED|P1|نقص قياس الدورات|W.ExecuteAsync 12–38، X.ExecuteAsync 10–37، PC.ExecuteAsync 48–56 وStripeWebhookController.Receive 84–88، OC:82–90، G:86–107|عدادات وأعمار وتنبيهات مستقلة عن ذاكرة العملية مع تنقيح|لا|قائم|رمز تتبع|تقليل إفشاء البيانات|تقليل زمن الأموال المعلقة|I3، K5|03،08|اكتشاف تعطل مستهلك دون أسرار|إيقاف المصدر المعيب فقط|
|PAY-16|VERIFIED|P2|خلط أزمنة الإثبات|G.GetPaymentIntentAsync 109–110، C.GatewayPaymentIntent 136–145، R.ApplyVerifiedProviderStateAsync 211 و244|فصل إنشاء المورد والتحقق ووقت التحصيل الموثق إن توفر|لا|قائم، M2 اختياري|عقد وعرض|قابلية التدقيق|منع نسب مالي لفترة خاطئة|K3|09|الوقت المجهول يبقى مجهولًا|عرض VerifiedAtUtc بتسميته|
|PAY-17|VERIFIED|P3|حد بيئة مقصود|V.IsValid وIsTestApiKey 7–25، P:223–244، S.ProcessWebhookAsync 94 وValidateSession 174، R.ApplyVerifiedProviderStateAsync 175 و252، F.submit 158–179|تثبيت الرفض وإضافة اختبارات سلبية فقط|لا|لا|إبقاء الحارس|عزل Live|منع خصم حقيقي|K2، U6|لا شيء|رفض كل دليل Live اصطناعي|إيقاف التحصيل عند اختلاف البيئة|

## 9. مراحل التنفيذ بعد التفويض

| المرحلة | النطاق والملفات | شرط البدء وأثر SQL | مخاطر وبوابة الخروج | التراجع |
|---|---|---|---|---|
|1 سلامة الدفع|01،02،04،05،08،09 مع نواة 14 وحارس 07. O، A، S، R، C، G، X، F، FR|حسم سياسة إثبات النجاح. ابدأ بحماية الحجز ثم مراجع ثابتة وانتقالات ثم حساب ظل على بيانات معزولة. M1 إذا لم تكفِ الأدلة الحالية|خطر حجب طلبات صحيحة. اختبارات I1 وI4 وC1–C5 وK1 تثبت عدم التحرير أو التراجع أو الخلط. لا نقل لقرار النجاح للعميل قبل حسم مصدره|تعليق الإنشاء والتحرير غير الموثوق، إبقاء قراءة التاريخ|
|2 الموثوقية|03،11،15. P، PC، S، R، W، G، E وعامل الوارد|تحتاج بوابة انتقالات المرحلة 1. إعادة استخدام E وفهرسه. استهلاك واحد منطقي للحدث|خطر سباق الإصدارات. I2 وI3 وI8 وC4 وK5، لا إعادة إنشاء بعد الانقطاع ولا حدث عالق بلا تشخيص|إيقاف العامل الجديد، حفظ الاستلام الدائم وتشغيل مصالحة قراءة آمنة|
|3 العقود وتجربة العميل|10،12،13،14،16،17. Q، M، O، R، C، G، V، F، FS، FR، FO، FM، FD|اكتمال قرار التسوية والتعافي. M2 لحفظ الوقت عند الحاجة. أضف العقد قبل العميل|خطر عميل قديم أو مسودة لمالك سابق. U2 وU6 وK1–K5، تطابق العقدين وانتفاء التحويل الخاطئ|إرجاع الواجهة للعرض المحافظ وعدم إسقاط حقول الخادم|
|4 أساس الرد|06. A، T، C، R، S، G، DB، PC|قبول المراحل السابقة، اعتماد الصلاحيات والمحاسبة وM3 منفصل. يظل التنفيذ الخارجي معطلاً|خطر رد مزدوج. U4 وI6 وC6 في العزل، والتأكد من منع أي نداء فعلي|تعطيل الطلب الجديد، إبقاء سجلات ومتابعة ما سبق|
|5 إثبات الدفع الكامل|مسار B1 بأكمله ثم سيناريوهات مستقلة عند التفويض|نجاح اختبارات العزل والتوافق، قرار موثق بتعطيل الردود، موافقة Sandbox وبيانات معزولة. لا مخطط إضافي|خطر دفع متكرر. إيصال واحد وقيد واحد وخصم واحد وحدث حقيقي وواجهة متسقة|توقف عند الغموض، حفظ الأدلة، استعلام فقط|

نقلت نواة 14 إلى المرحلة الأولى لأن إصلاح 04 في أحد الجمعين وحده يبقي الآخر خاطئًا. تقرير الوقت 10 يُصحّح مؤقتًا إلى null عند غياب الدليل من المرحلة الأولى إذا استُخدم في 08. قياس 15 الأدنى يسبق إطلاق أي عامل. حظر إعادة الإنشاء جزء من بوابة السلامة قبل أي تجربة، حتى لو أُنجز تصميم الاسترداد الكامل في المرحلة الثانية.

## 10. شبكة الاعتماد

```mermaid
flowchart LR
 A[01 freeze unsafe releases] --> H[08 reservation handling]
 B[09 correlation] --> D[02 settlement]
 C[05 transition guards] --> D
 E[14 pure calculator] --> F[04 eligibility]
 F --> D
 D --> H
 D --> I[03 leased inbox]
 B --> J[11 uncertain creates]
 C --> J
 I --> K[15 monitoring]
 H --> K
 J --> L[12 Flutter recovery]
 D --> L
 M[10 clocks] --> L
 F --> N[07 full payment guard]
 F --> O[14 projections]
 I --> P[06 refund foundation disabled]
 O --> P
 K --> Z[Full Sandbox gate]
 L --> Z
 N --> Z
 P --> Z
 Q[13 limits + 16 time + 17 isolation] --> Z
```

التبعيات تخص اكتمال السلوك. يمكن بناء اختبارات العقد والحالات الحديّة مبكرًا. لا يعتمد إيقاف التحرير غير الآمن على اكتمال مخطط جديد.

## 11. خطة قاعدة البيانات

### الدليل الحالي

| المصدر | المفاتيح والحقول المهمة | حدود الضمان |
|---|---|---|
|D وI0 وI1 وDB:42–83 وSnap:258–331|Orders.Id عدد صحيح، TotalAmount بدقة 18,2، حالة الدفع والعملة والمهلة تقبل الغياب تاريخيًا، RowVersion، تفرد UserId + IdempotencyKey عند وجوده وفهرس Status + PaymentStatus + InventoryReservationExpiresAt. OrderItems تحفظ اللقطة والكمية|حجز ضمني في Orders وStockQuantity. لا يظهر سجل حركة مستقل في هذا المسار. لا تستنتج عدد الاستردادات التاريخية من المخزون الحالي|
|A وDB:87–115 وI2 وSnap:370–618|PaymentAttempts.Id من نوع uniqueidentifier، FK للطلب والمستخدم منفصلان وAK على Id وOrderId، RowVersion، تفرد OrderId مع ClientIdempotencyKeyHash وتفرد ProviderIdempotencyKey ومؤشران فريدان مفلتران لمراجع Session وIntent غير الفارغة وفهرس Status مع NextReconciliationAtUtc|لا يثبت FK المنفصل تطابق مالك الطلب. تفرد المفتاح لا يحظر مفتاحين مختلفين. الاعتماد على قفل الطلب مهم|
|T وDB:117–139 وI2 وSnap:370–618,834–883|PaymentTransactions.Id من نوع uniqueidentifier، FK مركب للمحاولة والطلب مع Restrict، تفرد Provider مع ProviderTransactionReference، فهرس OrderId وVerifiedAtUtc، وRelatedTransactionId ذاتي اختياري|يمكن تعدد القيود. لا يثبت المفتاح الذاتي أن الأصل Charge لنفس الطلب والعملة. لا RowVersion هنا. حافظ على القيود المالية كإضافات مستقلة|
|A وT وDB:111–113,134–137|AmountMinor من نوع bigint محصور من 1 إلى 99999999. CurrencyCode بطول 3 مع فحص شكل، والقيد Charge أو Refund بحالة Succeeded أو Failed|الفحص لا يساوي مطابقة عملة الطلب، وقد تتأثر مقارنة الأحرف بترتيب SQL. قارن مراجع المزود حرفيًا أيضًا وتحقق من collation في بيئة معزولة|
|E وDB:141–154 وI2:12–205|PaymentWebhookEvents.Id من نوع uniqueidentifier، تفرد Provider مع ProviderEventId، FK اختياري للمحاولة، RowVersion وفهرس ProcessingStatus مع NextAttemptAtUtc|يكفي للمعالجة المؤجرة إذا اشترك كل كاتب في القاعدة. لا حاجة حاليًا لحقول LeaseOwner أو طابور خارجي|

**بلا ترحيل** يمكن تنفيذ القفل والحراسة والتصفية والحدود والاختبار والمؤشرات واسترداد الوارد وتوحيد العقود مع null للوقت المجهول. في المخطط الحالي لا تُحسب تلقائيًا إلا قيود متطابقة ومثبتة، ويُوقف القرار إذا تعذر فصل دليل استثنائي عن تحصيل مؤهل. لا فهرس فريد جديد على OrderId وحده لأنه يُفقد تاريخ المحاولات. لا إجماليات مخزنة مكررة ولا تعديل قيد سابق لإخفاء التعارض.

### توسعات مشروطة منفصلة تحتاج موافقة

المواصفات التالية اقتراح. الرمز ? يعني NULL والقيمة الافتراضية غائبة لكل الحقول، بما فيها الحقول الإلزامية التي يزودها الكاتب صراحة. جميع المفاتيح الأجنبية المقترحة Restrict. لا تُنشأ فهارس جديدة بلا حاجة تفرد أو استعلام محدد.

| الترتيب والجدول | الحقل والنوع | القيد أو الفهرس | التوافق والملء التاريخي والتراجع |
|---|---|---|---|
|M1 بعد حراسة الكتابة، PaymentTransactions|AllocationStatus nvarchar(16)? وEvidenceSource nvarchar(24)?|CHECK عند وجودهما لقيم Eligible أو Quarantined، ومصدر WebhookFetch أو DirectFetch أو Reviewed. لا تفرد إضافي|موصى به لتثبيت سبب الأهلية إذا لم يكفِ الاشتقاق. null تعني غير مصنف. صنف فقط بدليل قابل لإعادة التحقق. لا تستنتج المصدر من حدث لاحق. أبقِ المجهول للمراجعة. التراجع يبقي الأعمدة ويمنع قارئًا قديمًا من الجمع|
|M2 بعد دعم null، PaymentAttempts|ProviderSessionExpiresAtUtc datetime2(7)?|لا فهرس، الجدولة بالفهرس الحالي|اختياري لقراءة بلا شبكة. املأ من Session موثقة فقط. لا نسخ من NextReconciliationAtUtc. التراجع يتجاهل القيمة|
|M2 عند حاجة تدقيق الوقت، PaymentTransactions|CollectedAtUtc datetime2(7)?|لا فهرس أو FK|مصدر تحصيل موثق فقط. لا تخمن من pi.Created، ولا تعِد كتابة ProviderTransactionAtUtc. عند التراجع يبقى وقت التحقق|
|M3 قبل أي تفعيل مستقبلي، PaymentRefundRequests جديد|Id uniqueidentifier، OriginalTransactionId uniqueidentifier، AmountMinor bigint، CurrencyCode nvarchar(3)، Provider nvarchar(24)|PK على Id وFK للأصل وفحص مبلغ موجب بنفس حد T وعملة صالحة. فهرس OriginalTransactionId مع Status|يبدأ فارغًا. تحقق من الأصل والحد تحت القفل. جرد الردود السابقة منفصل قبل السماح، ولا تولد نيات بأثر رجعي|
|M3 نفس الجدول|ClientKeyHash nvarchar(64)، RequestFingerprint nvarchar(64)، ProviderIdempotencyKey nvarchar(96)، ProviderRefundReference nvarchar(128)?، ResultTransactionId uniqueidentifier?|تفرد OriginalTransactionId مع ClientKeyHash، وتفرد مفتاح المزود، وفريد مفلتر للمزود مع مرجع الرد، وFK فريد مفلتر لقيد النتيجة عند وجوده|ربط النتيجة في نفس معاملة قيد Refund وRelatedTransactionId، والهوية والفئة والعملة تفحص في الخدمة. لا حذف عند التراجع|
|M3 نفس الجدول|Status nvarchar(24)، RequestedByUserId nvarchar(450)، ReasonCode nvarchar(64)، CreatedAtUtc وUpdatedAtUtc من datetime2(7)، NextCheckAtUtc datetime2(7)?، RowVersion rowversion مولد SQL|FK للمستخدم بعد مطابقة نوع PK محليًا، CHECK للقيم Requested وPending وUnknown وSucceeded وFailed وCanceled وNeedsReview، وفهرس Status مع NextCheckAtUtc|كل تاريخ جديد UTC. استمر في قراءة المعلق حتى بعد وقف الإنشاء. لا ترتبط حالة طلب الرد مباشرة بحالة شحن الطلب|

قبل M1 افحص في نسخة معزولة قيود العملة والارتباط والمراجع المكررة والمالكين والحالات القديمة غير المكتملة. الترتيب المقترح إضافة nullable، نشر قارئ محافظ، تحديث جميع الكتّاب، مقارنة ظلية، تصنيف تاريخي منفصل مع موافقة وعدادات قبل وبعد، ثم اعتماد القراءة. إذا لزم قرار مراجعة يغيّر الأهلية لاحقًا فلا تعدّل قيدًا تاريخيًا بصمت. اشترط سجل قرار مستقل غير قابل للاستبدال قبل السماح بذلك. لا يُطلب تغيير تاريخي لتنفيذ الحارس الأول. لا ترحيل عكسي يمس الأموال، خصوصًا أن I2.Down:208–219 يرفض الرجوع بوجود سجلات.

## 12. خطة API

المسارات تحت `/api/orders` ما عدا webhook. الطلبات التفاعلية تمر بالمصادقة الحالية وتستمد هوية المالك من Claims. لا يقبل الخادم مالكًا من DTO. حافظ على 401 للجلسة غير الصالحة و404 لمورد غير مملوك. لا تجعل GET ينشئ موردًا.

| المسار ومصدره | العقد الحالي | التعديل المقترح |
|---|---|---|
|POST /quote، OC:16–22 وDQ وDO:3–20 وF.quote 69–83|بنود وبيانات شحن وعرض. 200 مع items وtotal وcurrency وexpiresAtUtc وquoteToken|فحص الإجمالي النهائي بعد الخصم والشحن والضريبة، وإضافة totalMinor عند الحاجة|
|POST جذر الطلبات، OC:24–36 وQ:26–50 وF:118–146|الطلب مع quoteToken وIdempotency-Key. 201 وOrderSummaryResponse. Flutter يطابق orderId وtotal وcurrency|رمز ثابت للرفض قبل الحجز، وإعادة نفس الطلب عند إعادة مطابقة دون تغيير المفتاح|
|GET الجذر وGET /{id}، OC:38–56 وDO:22–49|صفحة أو ملخص بعملة وحقول decimal اختيارية|إسقاط الحاسبة للصفحة دفعة واحدة وللتفاصيل. حافظ على الحقول القديمة، ولا تعرض صفرًا افتراضيًا لمجهول|
|POST /{id}/cancel، OC:58–64 وO:137–180|إلغاء مالك مشروط|409 للدفع غير المحسوم و503 عند تعذر التحقق من المخطط. لا تستدعه من صفحة العودة|
|POST /{id}/payment-attempts، PC:15–21 وF:148–181|جسم فارغ ومفتاح مستقل. 200 مع paymentAttemptId وorderId وamountMinor وcurrency وstatus وhostedCheckoutUrl? وexpiresAtUtc? وsafeFailureCategory? وcheckoutSessionId?|فرّق بين حالة بلا رابط وحالة جاهزة، لا رابط بعد الإغلاق أو المراجعة. إعادة المفتاح تقرأ الموجود فقط|
|GET /{id}/payment-attempts/{attemptId} وPOST لنفسه مع /reconcile، PC:23–29,39–43 وS:60–85|GET يجلب Session ويفحصها، وReconcile يعيد جلب الرابط بعد المعالجة. الأخير مقيد بمعدل|طبّق نفس التحقق على كل رابط. افصل الفحص عن الإنشاء. لا تستدعِ POST من مؤقت Flutter|
|GET /{id}/payments، PC:31–37 وC:68–87 وR:98–116|200 مع orderId وorderTotalMinor وconfirmedPaidMinor وremainingMinor وcurrency وpaymentStatus وtransactions للناجح فقط|الحالة المالية المرجعية في لقطة واحدة مع المحاولة المعنية. إن توقف المزود حافظ على قراءة محلية موثوقة عند جاهزية المخطط، وميّز القدم|
|POST /api/webhooks/stripe، PC:60–89|AllowAnonymous مع Stripe-Signature والتوقيع الفعلي|نفس الحماية والإصدار وحد الحجم. إقرار بعد حفظ الوارد، دون إرجاع أي تفاصيل مالية|

**العقد المقترح تدريجيًا** في PaymentContracts وOrderResponses مع camelCase على الشبكة. أبقِ PaymentStatus، أضف SettlementStatus بقيم Pending أو Settled أو ClosedUnpaid أو Review أو Refunded أو PartiallyRefunded، وRequiresReview وCanInitiatePayment وCanFulfill، وOrderStatus ومعرّف المحاولة ذات الصلة ومصدر التحقق وحالة الحدث مستقلة. ميّز بين نجاح طلب ونجاح المحاولة المعروضة. أعد OrderTotalMinor وConfirmedPaidMinor كصافي مؤهل وRemainingMinor كفرق موقّع. أضف ActiveAllocatedMinor وAvailableToCollectMinor عند اكتمال احتساب التخصيص. لا تخلط decimal مع minor. عند تعذر تمثيل غياب رصيد أو فرق سالب في عميل قديم استخدم نسخة عقد متفاوضًا عليها أو خطأ مراجعة صريحًا، دون تغيير نوع صامت.

حافظ على transactionId وtype وstatus وamountMinor وcurrency وverifiedAtUtc وpaymentAttemptId وcheckoutSessionId وsuccessWebhookProcessed عند الحاجة للمالك، مع تمييز الأهلية وعدم إظهار أسباب داخلية أو معرفات أسرار. ضع الرابط المؤقت فقط في استجابة المحاولة المخولة وبلا تخزين وسيط. استخدم كودًا ثابتًا مثل QuoteExpired أو OutcomeUnknown مع traceId منقح. القرار المالي يُجمّع باستعلام واحد متسق أو معاملة قراءة قصيرة مناسبة، ولا تفترض تفعيل Snapshot. أعد الفحص تحت القفل حتى لو سمح DTO بالعملية.

## 13. خطة Flutter

- **VERIFIED** — Main:20–56 وFA:30–127 وRoute:82–85,148–155. احتفظ بالمستودع وApiClient الحاليين وبـ JWT وآلية التعامل مع 401. F:13–42,52–67 وFT:1–6 تستعمل حالة تبويب ومفتاحًا مشتقًا من المالك ومسودة FlutterSecureStorage بخيار sessionStorage على الويب. لا تعتبر البصمة إثبات ملكية.
- **مقترح** — عند دخول FS._checkout افحص المالك وجيل الجلسة قبل كل await وبعده وقبل الحفظ والتنقل. استخدم هوية ثابتة من الجلسة الموثقة عند توفرها. AS.orderScope وFR:98–129 يحتاجان تطابق دورة الدخول والخروج. عند تبديل المالك تجاهل ردود الجيل السابق. لا تعرض مسودة قديمة إلا بعد تحقق المالك، ولا تنقل مفاتيحها لغيره.
- عند وجود orderId اقرأ الطلب وتاريخه أولًا. المغلق غير المدفوع ينهي مسودة ذلك الطلب فقط دون مسح السلة. المدفوع يعرض إيصال المالك. المراجعة أو الفشل الشبكي يجمّدان إنشاء بديل. وجود محاولة يستعمل GET للرابط المفتوح المطابق فقط. عند غياب المعرف بعد نتيجة مبهمة لا تُنشئ مفتاحًا آخر، وأعد نفس الطلب بنفس البصمة والمفتاح فقط بإجراء صريح وبعد ضمانات 11. غياب المسودة مع وجود حالة غير محسومة يعرض مسار الاستعلام عن الطلبات. مفتاحان مختلفان في تبويبين لا يضمنان منع شراء تجاري مكرر. لا تدمج مشتريات متشابهة تلقائيًا.
- تحقق من نوع GUID والمبلغ الصغير والعملة وارتباط الطلب والحالة قبل التحويل. احتفظ بشروط F:154–181 كاملة، ولا تعرض URL في تشخيص. إذا غاب الرابط في مرحلة معلقة انتقل لقراءة الحالة. افصل الاستجابة التالفة عن الطلب غير المحسوم. لا تفتح رابطًا بمجرد تحديث الصفحة.
- في FR:18–31,94–131,191–219 أبقِ واجهتي العربية والإنجليزية وRTL/LTR. العودة الناجحة تتطلب تطابق Session والمالك والمحاولة وقرار Settled الموثق. الإلغاء انقطاع متصفح فقط. افحص حالة الخادم في كليهما. حتى 12 قراءة بفاصل 5 ثوانٍ ثم تحديث يدوي آمن. لا نجاح من URL وحده. قارن بصمة السلة وترتيب البنود الموحّد وجيل السلة قبل المسح مرة واحدة. إذا تغيرت السلة احفظ قرار عدم المساس بها نهائيًا لتلك المحاولة حتى إن عادت لاحقًا إلى نفس البنود.
- في FO.getPage/loadAll وFM.OrderSummary وFD وFP.paymentLabel اعرض حالة الشحن والدفع والمراجعة منفصلة والمبالغ التاريخية كما وردت. لا تستخدم جمع العميل لاتخاذ قرار. عند اختلاف نسختين من الطلب أعد القراءة ولا تستنتج عدم الدفع. لا حاجة لتغيير قائمة المنتجات أو صفحات Stripe.

## 14. استراتيجية الاختبار والإثبات

**لم يُنفّذ أي اختبار.** الدليل الحالي مصدر اختبارات فقط. تحت `Shopify-Backend-API/Shopify.Auth.Tests/` توجد `SqlServerPaymentFoundationTests.cs:19–125` للمفتاح الموحد والإلغاء والتأكيد، و`SqlServerPaymentLifecycleTests.cs:21–43,50–83,91–191,199–253` للتكرار والمخالفة وانتهاء الجلسة والمهلة والسباقات. اختبار الترتيب يختلف عن إعادة نتيجة قديمة بعد حفظ نتيجة أحدث. اختبار اختلاف العملة يحتاج أيضًا فحص صافي التاريخ. راجع `StripeConfigurationValidationTests.cs:26–66` و`StripeWebhookCompatibilityTests.cs:13–80` للتوقيع والإصدار و`CheckoutReturnHistoryTests.cs:12–36` لربط الحدث. في Flutter راجع `test/checkout_repository_test.dart:124–218` و`test/hosted_checkout_widget_test.dart:125–155` لحراسة الرابط والعودة. لا تعتبر مجموعات SQL صالحة للتشغيل على قاعدة مشتركة.

كل صف أدناه **اختبار مستقبلي**. الأعمدة الثلاثة الوسطى تصف النتيجة المتوقعة عبر الطبقات. «—» يعني خارج حدود الاختبار. U نقية، K عقود ببيانات اصطناعية وMock HTTP وWidget، I وC في SQL Server مؤقت حصري مع مزود وهمي وساعة مضبوطة، B يحتاج تفويضًا مستقلًا وSandbox عدا الاستثناءات المبينة. لا تعتمد على EF InMemory لاختبار الأقفال. في اختبارات التزامن استخدم سياقات مستقلة وحواجز صريحة قبل الجلب وبعده وقبل الالتزام مع ترتيبين على الأقل، وقارن عدد الصفوف وحقولها والمخزون قبل وبعد.

|الاسم|البداية|الحدث|SQL المتوقع|API المتوقع|Flutter المتوقع|الثابت|
|---|---|---|---|---|---|---|
|U1 SignedBalance|طلب 25000|أضف عملة أجنبية ثم قيدين صالحين في حالتين مستقلتين|—|—|—|الأول معزول والثاني فرق -25000 ومراجعة|
|U2 MoneyBounds|EGP|جرّب -1 و0 وكسر قرش و1 و99999999 و100000000 قرشًا وتجاوز السعة|—|—|—|حد التطبيق يقبل الواحد والأقصى حسابيًا فقط، وقيد المزود الإضافي مستقل|
|U3 TransitionTable|كل حالة في 6.3|مرر كل ملاحظة بما فيها Processing بعد Succeeded ونجاح متأخر|—|—|—|صفر تراجع، المتأخر للمراجعة|
|U4 RefundCapacity|تحصيل 100 ورد 30 ومعلق 20|اطلب 50 ثم اختبر 51 وردًا أجنبيًا|—|—|—|السقف 50 وعدم احتساب المعلق مرتين|
|U5 FingerprintScope|مالك وطلب ومفتاحان|كرر ثم غير المالك والطلب والبصمة|—|—|—|ثبات التطابق وفصل النطاقات ورفض تغير النية|
|U6 TestBoundary|مزود وهمي|حالات Live أو إصدار غير متوافق أو تأكيد صلاحية مفقود|—|—|—|رفض قبل تخصيص أي مبلغ|
|I1 SchemaGuard|طلب محجوز ومحاولة محمية|أوقف الجاهزية منطقيًا ثم جرّب الإلغاء والعامل، وكرر مع تعطيل الإنشاء وحده|لا تحرير|503 عند فقد الثقة أو 409 لمحاولة محمية|انتظار|لا تحرير عند الغموض|
|I2 SignedInbox|حدث موقّع محليًا|غيّر الجسم أو التوقيت ثم أرسل نسخة سليمة قبل ظهور الارتباط في العزل|لا صف للباطل، صف واحد للسليم ثم ارتباط موثق|400 ثم 2xx بعد الحفظ|انتظار|التوقيع قبل الحفظ|
|I3 RetryBudget|Received بلا استجابة مزود|أعطال حتى السقف ثم إعادة تشغيل عامل معزول|Retry ثم NeedsReview وتنبيه|حالة مراجعة بلا نجاح|مراجعة|لا فقد ولا دوران مفتوح|
|I4 EvidenceMismatch|Session مطابقة|بدّل بالتناوب العملة والمستلم والمالك وmetadata ومرجع Intent|لا تخصيص أو تغيير مرجع، عزل ما ثبت|مراجعة أو رفض الرابط|لا تحويل أو نجاح|صفر أثر مالي غير مؤهل|
|I5 FullOnly|عرض متجاوز أو طلب جزئي أو حقل مبلغ دخيل|اطلب عرضًا أو محاولة|لا خصم جديد ولا محاولة|400 للمدخل أو 409 للحالة|تصحيح أو مراجعة|الكامل فقط|
|I6 RefundLifecycle|Charge مؤهل|رد معلق ثم فشل، رد آخر ناجح وتكراره|قيد Refund ناجح واحد مرتبط|سجل يبين الصافي|رد جزئي دون طلب دفع|لا رد مزدوج|
|I7 OpenPolling|100 محمي وطلب تالٍ مستحق|12 فحص open ثم انتهاء موثق بلا Intent ودورتان للتحرير|يمر الطلب التالي، تحرير كل مؤهل مرة|انتظار ثم إغلاق|لا دفع جديد آلي|المهلة وحدها لا تكفي|
|I8 LostCreateResponse|محاولة ومفتاح مزود ثابت|افقد رد الإنشاء، غيّر خيارات الوهمي، مرر 23 ساعة ثم حدثًا مطابقًا|محاولة واحدة تربط فقط بدليل|انتظار ثم حالة موثقة|لا رابط بديل|عدد Create الكلي واحد|
|C1 DoubleSubmission|طلب صالح|كرر الطلب بالمفتاح نفسه ثم محاولتين بمفتاح واحد وبمفتاحين|طلب واحد ومخصص واحد|نفس المعرف أو 409 للمنافس|لا إرسال ثان|حجز ومورد واحد|
|C2 LateSnapshot|استرجاع open معلق|احفظ نجاحًا ثم حرر الرد القديم وكرر مع Persist وUnknown|نجاح ثابت وقيد واحد|Settled|إيصال واحد|لا تراجع|
|C3 ExpiryRace|طلب مستحق|سابق انتهاء وإلغاء وتأكيد، ثم اختبر نجاحًا بعد إغلاق مثبت|إما خصم واحد دون إعادة، أو إعادة واحدة مع عزل المتأخر|تأكيد أو مراجعة|لا تأكيد للمتأخر|لا جمع بين تحرير وتنفيذ|
|C4 LeaseFencing|نسختان وحدث مكرر|أوقف الأولى بعد المطالبة وتجاوز الإيجار ثم أعدها بعد الثانية|Processed واحد وقيد واحد، رفض التزام القديمة|2xx للتكرار المحفوظ|حالة واحدة|كاتب واحد للأثر|
|C5 AtomicRead|دفتر فارغ|افصل بين كتابة القيد والطلب بعطل ثم أعد القراءة مع مصالحة وحدثين مختلفين لنفس Intent|تراجع كلي ثم قيد واحد|لقطة كاملة قبل أو بعد|لا عرض متناقض|ذرية القراءة والكتابة|
|C6 ParallelRefunds|تحصيل 100|طلبا رد 70 متوازيان|حجز رد واحد|رفض المنافس|لا صافي سالب|حد الأصل|
|K1 SettlementContract|JSON حقيقي البنية من تسلسل DTO اصطناعي|بدّل الحدث وحالة الشحن ونسخة العقد|—|ملخص وتاريخ متسقان للنسخة نفسها|إيصال موثوق حتى بعد الشحن، انتظار عند الغموض|قرار واحد|
|K2 RedirectBoundary|محاولة موثقة|c وg ثم HTTP ومضيف ومنفذ وهوية ومسار وجلسة خاطئة ورابط غائب|—|استجابة اختبار لكل حالة|قبول الصحيح فقط، لا تحويل عند الغياب|عزل التحويل|
|K3 DistinctClocks|أوقات الإنشاء والتحقق والانتهاء مختلفة|غيّر موعد المصالحة وحذف دليل وقت التحصيل|—|انتهاء مستقل ووقت تحصيل null|لا توقيت زائف|دقة التدقيق|
|K4 DraftRecovery|مسودة قديمة|عودة يدوية وإلغاء و401 وتبديل حساب وتغيير سلة وإعادة فتح Expired|—|GET للمالك فقط|لا POST تلقائي ولا مسح خاطئ ولا تسريب|عزل المالك والمفتاح|
|K5 RedactedDiagnostics|قيم مراقبة اصطناعية|فشل مزود ودفعة وWebhook|—|كود آمن ومعرف تتبع بلا جسم|رسالة محلية|صفر علامة سرية في السجل والتنبيه|
|B1 FullCheckout|حساب Test وكمية واحدة ومخزون N|مسار الشراء أدناه|طلب ومحاولة وقيد واحد ومخزون N−1|Paid وConfirmed وحدث مرتبط|إيصال وسلة مطابقة ممسوحة مرة|دفع كامل واحد|
|B2 Decline|سيناريو مستقل مصرح|رفض وسيلة اختبار|لا نجاح وحماية الجلسة المفتوحة|غير مدفوع|لا نجاح|لا تسوية زائفة|
|B3 DelayedDuplicate|نجاح موثق وتأخر التسليم|راقب التأخر ثم تسليم التكرار المصرح أو حاكه في C4|حدث واحد لكل EventId وقيد واحد|لا تغير في الصافي|لا مسح ثان|استقلال التسوية عن عدد الرسائل|
|B4 MissingWebhook|مزود ناجح بلا حدث في بيئة مستقلة|مصالحة قراءة فقط|قيد واحد ومصدر مباشر|Settled مع دليل حدث غائب|قرار الخادم، لا إعادة دفع|التحصيل مثبت وبوابة إثبات الحدث تبقى مفتوحة|
|B5 NaturalExpiry|جلسة بلا تحصيل|انتظر الانتهاء والفحص والعامل|Expired وتحرير مرة|ClosedUnpaid|إغلاق المسودة|لا حجز يتيم|
|B6 LateSuccess|طلب مغلق|محاكاة معزولة C3 إذا تعذر ترتيب طبيعي في Sandbox، لا فرض لحالة|دليل معزول بلا خصم جديد|Review|مراجعة|لا شحن تلقائي|
|B7 OwnerIsolation|حسابان اصطناعيان|اقرأ عبر غير المالك وبدّل الحساب أثناء العودة|لا تغيير|401 أو 404|لا كشف أو مسح|صلاحية المالك|

### بروتوكول B1 المستقبلي

1. موافقة مخصصة لمعاملة واحدة. تحقق من هوية بيئة SQL المعزولة ومخططها، ونسخ الخادم والعميل، وحساب Test وإتاحة EGP والبطاقة وحد المبلغ وصلاحيات المفتاح والتوقيع وإصدار الحدث ووجهة HTTPS ومنع التقاط الأجسام. أي نقص يوقف التجربة. لا بيانات أو وسائل حقيقية.
2. اختر منتجًا متاحًا وسجل خط أساس للكمية والطلبات والمحاولات والقيود في عزلة عن تغييرات أخرى. سجّل دخول مالك اختباري واحصل على عرض حديث. تحقق من تطابق المبلغ والعملة في كل مرحلة ومن مفتاح مستقل ثابت لكل عملية دون تسجيل قيمته.
3. نفّذ إرسالًا واحدًا. أثبت طلبًا وحجزًا N−1 ومحاولة واحدة وجلسة Test مطابقة قبل إكمال بطاقة اختبار موثقة. عند غموض الرد توقف واسترجع الموجود فقط. لا محاولة ثانية. لا تشغّل B2–B7 ضمن نفس التفويض.
4. طابق Session وIntent والمبلغ المستلم وهوية المحاولة والطلب مع حدث نجاح حقيقي موقّع ومرجعه وHTTP ناجح وسجل Processed. أثبت Charge واحدًا مؤهلاً في T وصافيًا يساوي الطلب ومتبقيًا صفرًا وحالة Paid وConfirmed. تأكد من عدم خصم جديد بعد المصالحة ومن عدم تحرير الحجز المؤكد.
5. قارن GET الخاص بالمالك بتاريخ الطلب وشاشة العودة وتحديث الصفحة والسلة. احفظ UTC وأعداد الصفوف ومعرفات منقحة ومصدر الدليل. غياب أي حلقة يبقي الاختبار غير مكتمل. المحاكاة لا تثبت وصول حدث حقيقي.

## 15. ثوابت الأمن والسلامة المالية

- لا تصديق بمبلغ أو مالك أو نجاح قادم من Flutter. كل قرار كتابة يعاد تحت قفل الطلب. لا يُسمح للتحويل أو الإلغاء في المتصفح بتغيير المخزون.
- مفتاح الطلب في نطاق المالك، ومفتاح المحاولة في نطاق المالك والطلب، ومفتاح المزود ثابت للمحاولة. لا إعادة تعريف FULL_ORDER_EGP_V1 بأثر رجعي.
- لكل مرجع تحصيل أثر مالي واحد فقط، ولكل EventId استقبال منطقي واحد. تُستوعب رسائل متعددة لنفس الأثر. لا تُساوى ضمانات تكرار الرسالة بضمان عدم تكرار القيد.
- لا جمع عبر العملات، ولا محو لفائض أو دليل متأخر أو قيد سابق. لا تحرير مع التزام مالي ممكن. خطأ التحقق يمنع التحصيل والتنفيذ مع إبقاء الاستعلام متاحًا عند سلامته.
- لا مفاتيح أو أجسام أو تواقيع أو روابط جلسات أو بيانات عميل في السجل. سجّل فئة خطأ ومقياس عمر وtraceId ومراجع داخلية محدودة الصلاحية. لا معرفات فردية كوسوم مقاييس.

## 16. النشر والتراجع المقترحان بعد الاعتماد

1. بيئة معزولة فقط. اختبر توافق النسخة السابقة مع الحقول الإضافية، وحدد آخر نسخة آمنة تعرف الحراس. لا تسمح بتزامن كاتب قديم غير محمي مع الجديد. أوقف قبول الطلبات المالية أثناء انتقال الكتابة إن تعذر ضمان ذلك.
2. افصل مفاتيح تشغيل قبول محاولات جديدة، وتحرير المخزون، واستهلاك الوارد، وقراءة الأدلة. لا تستخدم SchemaReady مفتاح تراجع. لا تُعطّل استقبال الأدلة لمجرد وقف المبيعات. اليوم S.EnsureAvailable وW:15 وP:212–244 تستوجب معالجة هذا الترابط أولًا.
3. جرّب الحساب المقارن دون أثر مالي. أي اختلاف غير مفسر يوقف النقل. افحص أقدم Received وRetry متأخر وProcessing منتهيًا وعدد المراجعات وتعارضات المراجع والأرصدة السالبة وعمر الحجز. اقترح تنبيهًا فوريًا لأي تعارض مالي، وتنبيهًا لتجاوز الاستحقاق بدورتين مع هامش الإيجار. عيّن مسؤول تشغيل للصف ومالكًا ماليًا للحسم. لا تحرير آلي بمرور مهلة التنبيه.
4. فعّل كاتبًا متوافقًا ثم العامل ثم إصدار العقد ثم Flutter. عند خطأ أوقف إنشاء التعرض الجديد والتحرير المشكوك فيه، دع الإيجارات تنقضي، واستعد آخر قارئ آمن. إن لم يوجد استخدم وضع استعلام محافظ. لا Down ولا حذف سجلات أو إعادة طلبات Stripe. استأنف بعد مطابقة الرصيد وعدد المراجع والمخزون وموافقة مستقلة. لا نشر إنتاجي ضمن المهمة.

## 17. سجل المخاطر

|الخطر وترتيبه|المؤشر|المسؤول والإجراء الأول|
|---|---|---|
|P0 تحرير خاطئ أو تجميد طويل 01،08|تغيير مخزون أثناء حماية أو حجز متجاوز|فريق الطلبات يوقف التحرير المعني ويطابق الأدلة|
|P0 تضارب التحصيل 02،04،05،09،14|اختلاف العملة أو المالك أو نسخة القراءة أو تراجع النجاح|فريق المدفوعات يعزل الحالة ويوقف التنفيذ والتحصيل المكرر|
|P0 فشل الوارد 03|ازدياد عمر المستحق أو فقد الإيجار|التشغيل يتحقق من عامل الاسترداد ومنع الكتابة المتزامنة|
|P1 رد أو إنشاء مبهم 06،11|مرجع مفقود أو سقف رد غير متسق|المسؤول المالي يوقف الطلب الخارجي ويطابق الموجود|
|P1 تجربة مضللة 10،12،13|رابط منتهٍ أو تكرار طلب أو رفض بعد الحجز|فريق API وFlutter يحجب الإرسال ويعرض الحالة الموثقة|
|P1/P2 قصور الرصد 15،16|طابور غير مرئي أو زمن غير معلوم|التشغيل يفحص تنقيح السجل ومصدر الوقت|
|P2/P3 تجاوز النطاق 07،17|مبلغ عميل أو بيئة مخالفة|الأمن يرفض العملية ويوقف البوابة. تفعيل Live غير مصرح مهما كانت أولوية صيانة الحارس|

## 18. تعريف الاكتمال

يشترط توثيق نجاح اختبارات العزل على النسخ المستهدفة مع نتائج قابلة للتكرار، وصفر ازدواج وتراجع وتحرير غير آمن، وعدم اختلاف الرصيد بين القراءات المتسقة، واختبار تعطل عاملين واستردادهما، واعتماد سياسة المراجعة والرد والتراجع. يجب اجتياز B1 كاملًا بأدلة منفصلة من المزود والوارد والدفتر والمخزون والواجهة. تسجل الحالات غير القابلة للتجربة في Sandbox صراحة مع بديل العزل وحدود إثباته. لا تُغلق نتيجة بناءً على وجود فئة أو اختبار فقط. لا يساوي اجتياز هذه البوابة تصريح Live.

## 19. متطلبات مؤجلة قبل الدفع الجزئي

يلزم قرار تجاري مستقل بشأن تخصيص المبالغ وتوقيت الشحن ومدة الحجز والتعامل مع رد أو إلغاء بعد التحصيل. تقنيًا يلزم عقد مبلغ بإصدار وبصمة مستقلين، وضمان مجموع المخصص والمحصل تحت القفل، واختبار تعدد التحصيلات وتخصيص الردود وعرض الصافي. لا تُعدّل دلالة المسار الكامل الحالي. الأقساط وBNPL والائتمان والجدولة وتغيير المزود والخدمات المصغرة وإعادة تصميم الدفع خارج النطاق.

## 20. التوصية الهندسية النهائية

**اعتماد تخطيط المرحلة الأولى فقط للمراجعة**. ابدأ عند تفويض منفصل باختبارات I1 وI4 وC2 وC3 وK1، ثم حماية التحرير وتثبيت المراجع والانتقالات والحاسبة المشتركة. احتفظ بخدمات Gearix وبوابة Stripe، واجعل قرار الأهلية والتسوية قابلًا للاختبار بمعزل عن الشبكة. لا تبدأ بترحيل أو بإزالة شرط من Flutter منفردًا.

قبل التنفيذ يحتاج الفريق إلى حسم سياسة الحدث قبل الشحن، ودليل كافٍ لتصنيف السجل القديم، ومدة التصعيد ومسؤول معالجة NeedsReview، ومصدر موثوق لتوقيت التحصيل، وسياسة الردود الخارجية. لم يُتحقق من مخطط منشور أو collation أو حساب Stripe أو إعدادات الرصد أو نتائج السباقات. لا يُستنتج من هذه الخطة وقوع خسارة مالية أو سلامة بيئة تشغيل بعينها.
