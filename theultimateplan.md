# تقرير التدقيق الشامل لنظام المدفوعات في Gearix

**Payment System Architecture & Security Audit**

| البند | النتيجة |
|---|---|
| تاريخ التدقيق | 13 ديسمبر 2026 |
| نطاق التدقيق | ASP.NET Core، Flutter، Stripe، EF Core، SQL Server |
| نوع التدقيق | Read-only Source Code & Architecture Audit |
| جاهزية الدفع الكامل | مطبّق برمجيًا مع فجوات تشغيلية وأمنية |
| جاهزية الدفع الجزئي | غير مكتمل |
| جاهزية التقسيط | غير مطبّق |
| جاهزية الإنتاج | **NOT READY** |
| التوصية المعمارية | تطوير النظام الحالي تدريجيًا وإعادة استخدام مكوناته الآمنة |

---

# 1. الملخص التنفيذي — Executive Summary

يمتلك Gearix أساسًا معماريًا جيدًا لنظام دفع إلكتروني حقيقي. يتضمن النظام بالفعل عناصر مهمة مثل:

- إنشاء الطلبات بناءً على الأسعار المحفوظة في قاعدة البيانات.
- حماية عروض الأسعار باستخدام `ASP.NET Core Data Protection`.
- حجز المخزون داخل معاملات SQL.
- إنشاء `PaymentAttempt` مستقل لكل محاولة دفع.
- استخدام Stripe Hosted Checkout.
- تطبيق `Idempotency` على إنشاء الطلب ومحاولة الدفع.
- التحقق من توقيع Stripe Webhook.
- تسجيل المعاملات المالية في `PaymentTransactions`.
- المصالحة التلقائية عبر `PaymentReconciliationService`.
- الحماية من تكرار تسجيل المعاملة المالية نفسها.

لكن التدقيق كشف أن النظام مصمم حاليًا لتنفيذ **دفعة واحدة تغطي كامل قيمة الطلب**.

وجود `PartiallyPaid` و`Refunded` وبعض العمليات الحسابية الخاصة بالأرصدة لا يعني أن النظام يدعم تلك العمليات بصورة مكتملة.

## أهم النتائج

| النتيجة | التقييم |
|---|---|
| الخادم يحدد مبلغ الدفع من الطلب المحفوظ | جيد |
| العميل لا يستطيع تحديد مبلغ دفعة تعسفي عبر العقد الحالي | جيد |
| التحقق من Stripe يعتمد على بيانات المزود الفعلية | جيد |
| الحماية من تكرار المعاملات | جيدة مع فجوات |
| دعم الدفع الجزئي | غير مكتمل |
| دعم الاسترداد المالي | غير مكتمل |
| دعم التقسيط | غير موجود |
| معالجة Webhooks الفاشلة | غير مكتملة |
| اتساق حالة الدفع بين Flutter والخادم | يحتاج إصلاحًا |
| حماية المخزون عند تعطل إعدادات الدفع | تحتاج إصلاحًا |
| دعم Stripe Live Mode | محظور حاليًا في الكود |
| إثبات نجاح دفع كامل حقيقي End-to-End | غير متاح لهذا التدقيق |

**القرار الرئيسي:** أوصي بالاحتفاظ بالبنية الحالية وعدم إعادة بناء نظام Stripe من البداية. الأولوية هي إصلاح سلامة التسوية المالية وإدارة حالات الدفع، ثم إضافة الدفع الجزئي، ثم بناء التقسيط فوق هذا الأساس.

## 1.1 منهجية التدقيق وحدوده

استخدمت التصنيفات التالية:

| التصنيف | المعنى |
|---|---|
| **VERIFIED** | سلوك أو تعريف تم التحقق منه مباشرة من المصدر |
| **INFERRED** | نتيجة مستنتجة من تتبع مسار التنفيذ |
| **NOT IMPLEMENTED** | لم أجد تنفيذًا يدعم الميزة في المسارات ذات الصلة |
| **NOT VERIFIED** | يتطلب إثباتًا تشغيليًا أو معلومات غير متاحة |
| **REQUIRES INVESTIGATION** | خطر محتمل يحتاج اختبارًا مخصصًا لتحديد أثره الفعلي |

شمل التدقيق ملفات الكود الحالية، بما فيها التعديلات الموجودة في مساحة العمل، وتعريفات EF Core وملفات Migrations والاختبارات.

**قيود الإثبات:**

- لم يتوفر اتصال SQL مستقل ومثبت الصلاحيات للقراءة فقط.
- لم أتصل بقاعدة البيانات للتحقق من تطابق المخطط المنشور مع ملفات EF Core.
- لم أستدعِ Stripe API.
- لم أقرأ مفاتيح Stripe أو أسرار التطبيق.
- لم أشغّل اختبارات تنشئ أو تحذف سجلات.
- لم أنفذ عملية دفع أو Webhook.
- لم أعد تشغيل أي خدمة.
- لم أعدّل أي ملف.

لذلك، تقييم قاعدة البيانات في هذا التقرير يتعلق بالمخطط المعرّف في المشروع، وليس شهادة بأن قاعدة البيانات التشغيلية مطابقة له بالكامل.

---

# 2. المعمارية الحالية — Existing Architecture

## 2.1 المخطط العام

```mermaid
flowchart TD
    A[Flutter CheckoutScreen]
    B[CheckoutRepository]
    C[ApiClient + JWT]
    D[OrdersController]
    E[PaymentsController]
    F[OrderCheckoutService]
    G[PaymentService]
    H[OrderCheckoutRepository]
    I[PaymentRepository]
    J[(SQL Server)]
    K[StripePaymentGateway]
    L[Stripe Hosted Checkout]
    M[StripeWebhookController]
    N[PaymentReconciliationService]
    O[OrderReservationExpirationService]
    P[StripeReturnScreen]

    A --> B
    B --> C
    C --> D
    C --> E

    D --> F
    F --> H
    H --> J

    E --> G
    G --> I
    I --> J

    G --> K
    K --> L

    L -->|Browser redirect| P
    P --> B

    L -->|Signed webhook| M
    M --> G

    N --> G
    O --> H
```

## 2.2 مسؤولية كل مكوّن

جميع مسارات Backend التالية تبدأ من:

`C:\Users\yamim\Gearix\Shopify-Backend-API\`

| المكوّن | المسؤولية | الدليل |
|---|---|---|
| `CheckoutScreen` | جمع بيانات الطلب وعرض السعر وتنفيذ الانتقال للدفع | [checkout_screen.dart:160–227](C:/Users/yamim/Gearix/lib/screens/checkout/checkout_screen.dart#L160) |
| `CheckoutRepository` | طلب عرض السعر، إنشاء الطلب، إنشاء محاولة الدفع، التحقق من النتيجة | [checkout_repository.dart:69–269](C:/Users/yamim/Gearix/lib/data/repositories/checkout_repository.dart#L69) |
| `ApiClient` | إرسال JWT وIdempotency-Key ومعالجة HTTP | [api_client.dart:36–127](C:/Users/yamim/Gearix/lib/core/network/api_client.dart#L36) |
| `OrdersController` | واجهة إنشاء وإدارة الطلبات | [OrdersController.cs:10–90](C:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Api/Controllers/OrdersController.cs#L10) |
| `OrderCheckoutService` | التحقق من الطلب والتسعير والتوقيع والمخزون | [OrderCheckoutService.cs:16–191](C:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Application/Services/OrderCheckoutService.cs#L16) |
| `OrderCheckoutRepository` | حفظ الطلب وحجز المخزون وإلغاؤه وانتهاء صلاحيته | [OrderCheckoutRepository.cs:27–260](C:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Infrastructure/Services/OrderCheckoutRepository.cs#L27) |
| `PaymentsController` | إنشاء المحاولات وقراءة السجل والمصالحة | [PaymentsController.cs:10–58](C:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Api/Controllers/PaymentsController.cs#L10) |
| `StripeWebhookController` | استقبال الجسم الأصلي للـ Webhook والتوقيع | [PaymentsController.cs:60–90](C:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Api/Controllers/PaymentsController.cs#L60) |
| `PaymentService` | تنسيق عمليات الدفع والاتصال بالمزود والمصالحة | [PaymentService.cs:8–205](C:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Application/Services/PaymentService.cs#L8) |
| `PaymentRepository` | تسجيل المحاولات والتسوية المالية وتحديث الأرصدة | [PaymentRepository.cs:10–341](C:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Infrastructure/Services/PaymentRepository.cs#L10) |
| `StripePaymentGateway` | التعامل مع Stripe SDK والتحقق من التوقيع | [StripePaymentGateway.cs:8–120](C:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Infrastructure/Services/StripePaymentGateway.cs#L8) |
| `AppDbContext` | تعريف العلاقات والقيود والفهارس | [AppDbContext.cs:42–155](C:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Infrastructure/Persistence/AppDbContext.cs#L42) |

### ملاحظة تنظيمية

`StripeWebhookController` موجود فعليًا داخل ملف `PaymentsController.cs`. لم أجد ملفًا منفصلًا يحمل اسمه.

العقود التالية موجودة في ملف موحد:

[PaymentContracts.cs:20–178](C:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Application/Services/PaymentContracts.cs#L20)

- `IPaymentService`
- `IPaymentGateway`
- `IPaymentRepository`
- `PaymentAttemptResponse`
- `PaymentHistoryResponse`
- `GatewayCheckoutRequest`
- `GatewayCheckoutSession`
- `GatewayPaymentIntent`
- `VerifiedPaymentWebhook`
- `PaymentGatewayOptions`
- `StripeSecrets`

## 2.3 مسار تنفيذ الدفع الكامل

```mermaid
sequenceDiagram
    participant F as Flutter
    participant O as Orders API
    participant P as PaymentService
    participant DB as SQL Server
    participant S as Stripe
    participant W as Webhook Controller

    F->>O: POST orders/quote
    O->>DB: Read catalog and stock
    O-->>F: Protected quote + total

    F->>O: POST orders + Idempotency-Key
    O->>DB: Reserve stock and persist order
    DB-->>O: PendingPayment / Unpaid
    O-->>F: OrderSummaryResponse

    F->>P: POST payment-attempts
    P->>DB: Lock order and register attempt
    P->>S: Create Checkout Session
    S-->>P: Session reference and URL
    P->>DB: Persist Session reference
    P-->>F: PaymentAttemptResponse

    F->>S: Open hosted Checkout

    S->>W: Signed webhook
    W->>P: ProcessWebhookAsync
    P->>S: Retrieve Session and PaymentIntent
    P->>DB: Apply verified provider state

    F->>O: GET order
    F->>P: GET payment history
    P-->>F: Authoritative payment evidence
```

## 2.4 التحقق من الملاحظات التسع السابقة

| الملاحظة | النتيجة | المرجع |
|---|---|---|
| `CreateFullPaymentAttemptAsync` ينشئ دفعة كاملة | VERIFIED | `PaymentService.cs:13–46` |
| البصمة `FULL_ORDER_EGP_V1` | VERIFIED | `PaymentService.cs:20` |
| الطلب يجب أن يكون `PendingPayment / Unpaid` | VERIFIED | `PaymentRepository.cs:31–33` |
| المبلغ من `order.TotalAmount` | VERIFIED | `PaymentRepository.cs:42–47` |
| وجود `PartiallyPaid` | VERIFIED | `Order.cs:57–65` و`PaymentRepository.cs:228` |
| حساب الرصيد المتبقي | VERIFIED مع قيود | `PaymentRepository.cs:98–116` |
| Flutter يشترط `cs_test_` | VERIFIED | `checkout_repository.dart:154–160` |
| Flutter يحتاج معاملة وWebhook نجاح معالجًا | VERIFIED | `checkout_repository.dart:211–226` |
| Backend يرفض Live Mode | VERIFIED | `PaymentService.cs:94,172–179` |

---

# 3. مصفوفة القدرات الحالية — Current Capabilities

### درجات التصنيف

- **A:** تنفيذ مكتمل يمكن إثباته ضمن نطاق المراجعة المحدد.
- **B:** تنفيذ جزئي أو مسار يحتاج استكمالًا أو إثباتًا تشغيليًا.
- **C:** تعريفات أو بنية بيانات دون تدفق وظيفي مكتمل.
- **D:** غير مطبّق.
- **E:** لا يمكن التحقق منه بالأدلة المتاحة.

| القدرة | التصنيف | التقييم والأدلة |
|---|---|---|
| إنشاء عرض سعر آمن | A | إعادة التسعير والتوقيع والتحقق من المالك والصلاحية، `OrderCheckoutService.cs:16–55` |
| إنشاء طلب وحجز مخزون | A | معاملة قاعدة بيانات وتحديث شرطي، `OrderCheckoutRepository.cs:40–115` |
| إنشاء دفعة كاملة | B | المسار البرمجي مكتمل، لكن النجاح الحقيقي End-to-End غير مثبت، `PaymentService.cs:13–58` |
| اختيار العميل مبلغًا جزئيًا | D | لا يوجد مبلغ في عقد إنشاء المحاولة، `PaymentsController.cs:15–21` |
| `PartiallyPaid` | C | موجود في حالات النظام ومسار التسوية، دون إنشاء دفعات جزئية |
| دفعات ناجحة متعددة مقصودة للطلب | C | المخطط يسمح بعدة سجلات، بينما قواعد الإنشاء تمنع التدفق |
| حساب الرصيد المتبقي | B | موجود مع قصور في العملات والاستردادات، `PaymentRepository.cs:113–116` |
| سجل المدفوعات | B | يعرض المعاملات الناجحة فقط |
| إعادة المحاولة | B | مفاتيح ثابتة واسترداد للمحاولة، مع مشكلات الحالات القديمة |
| إلغاء الطلب غير المدفوع | A | حماية متزامنة واستعادة مشروطة للمخزون، `OrderCheckoutRepository.cs:137–180` |
| إلغاء الدفع عند Stripe | D | لا توجد عملية `CancelPaymentIntent` أو `ExpireSession` في عقد البوابة |
| معالجة فشل البطاقة | B | يدعم المحاولة مجددًا داخل Session مفتوحة |
| انتهاء الدفع | B | يعتمد على حالة المزود والمصالحة وعامل انتهاء الحجز |
| Refund | C | نوع معاملة وحالات وحسابات، دون تنفيذ دورة الاسترداد |
| منع تكرار المعاملة نفسها | A | مفتاح مزود فريد وأقفال SQL، `PaymentRepository.cs:159–213` |
| منع مجموع مدفوعات زائدة | B | حماية للمحاولة النشطة وكشف لاحق، دون حجز مالي للرصيد |
| المصالحة | B | عامل تلقائي ومسار يدوي، دون معالجة محلية مكتملة لإعادة Webhooks |
| المدفوعات المتأخرة | B | تحفظ الدفعة وتحوّل للمراجعة دون إعادة تأكيد الطلب |
| التقسيط الداخلي | D | لا يوجد نموذج أو جدول زمني أو خدمة |
| BNPL | D | تكامل Stripe يقتصر على `card` |
| تسوية ناجحة فعلية في Sandbox | E | لا يوجد إثبات جديد لهذه العملية ضمن التدقيق |
| Stripe Live Mode | D | محظور حاليًا |

---

# 4. النتائج الأمنية والمعمارية الحرجة

## ملخص المخاطر

| المعرّف | الخطورة | المشكلة |
|---|---|---|
| PAY-01 | HIGH | إمكانية تجاهل حماية المحاولات النشطة عند تعطيل `SchemaReady` |
| PAY-02 | HIGH | اختلاف معيار إثبات الدفع بين Flutter والخادم |
| PAY-03 | HIGH | عدم اكتمال معالجة Webhooks الفاشلة |
| PAY-04 | HIGH | احتساب معاملات مختلفة العملة ضمن الرصيد |
| PAY-05 | HIGH | ضعف حماية انتقالات الحالة من نتائج المصالحة القديمة |
| PAY-06 | HIGH | عدم وجود دورة Refund مكتملة |
| PAY-07 | HIGH | عدم جاهزية التحقق المالي للدفع الجزئي |
| PAY-08 | HIGH | إمكانية بقاء المخزون محجوزًا بسبب `NeedsReview` |
| PAY-09 | MEDIUM | قصور التحقق من ترابط المراجع والبيانات الوصفية |
| PAY-10 | MEDIUM | قيمة `ExpiresAtUtc` غير صحيحة في الاستجابة |
| PAY-11 | MEDIUM | إعادة إنشاء Session بعد نتائج غير مؤكدة |
| PAY-12 | MEDIUM | تعارض حالة Checkout القديمة مع طلب جديد |
| PAY-13 | MEDIUM | اختلاف حدود قيمة الطلب عن حدود الدفع |
| PAY-14 | MEDIUM | تجزئة منطق الحساب المالي بين أكثر من مكوّن |
| PAY-15 | MEDIUM | قصور المراقبة التشغيلية والتعامل مع الأخطاء |
| PAY-16 | LOW | تسجيل توقيت إنشاء PaymentIntent كتوقيت للمعاملة |
| PAY-17 | INFORMATIONAL | القيود الصريحة الخاصة بـ Stripe Sandbox |

لم أجد دليلًا كافيًا على ثغرة **CRITICAL** تسمح حاليًا للعميل بإعلان الدفع الناجح مباشرة دون تحقق الخادم. يظل هذا الحكم محدودًا بالمراجعة الساكنة.

---

## PAY-01 — تجاوز حماية المحاولات عند تعطيل SchemaReady

**الخطورة: HIGH**

**الحالة: VERIFIED في المصدر، والأثر التشغيلي يحتاج اختبارًا.**

### الأدلة

- [OrderCheckoutRepository.cs:157–162](C:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Infrastructure/Services/OrderCheckoutRepository.cs#L157)
- [OrderCheckoutRepository.cs:207–219](C:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Infrastructure/Services/OrderCheckoutRepository.cs#L207)
- [OrderCheckoutRepository.cs:256–260](C:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Infrastructure/Services/OrderCheckoutRepository.cs#L256)
- [Program.cs:212–215](C:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Api/Program.cs#L212)

الدالة `HasPaymentThatMayCompleteAsync` تُرجع `false` عندما تكون `SchemaReady=false`.

كذلك، استعلام إلغاء الطلب وانتهاء الحجز يضيف فحص `PaymentAttempts` فقط عندما تكون `SchemaReady=true`.

في الوقت نفسه، يتم تسجيل `OrderReservationExpirationService` بصورة مستقلة عن تفعيل الدفع.

### الأثر المحتمل

إذا كان النظام يحتوي على محاولة دفع فعلية غير محسومة ثم تغيرت إعدادات التشغيل إلى `SchemaReady=false`، فقد يتوقف مسار انتهاء الحجز عن مراعاة تلك المحاولة.

قد ينتج عن ذلك:

- استعادة المخزون قبل حسم الدفع.
- قبول دفعة متأخرة بعد تحرير المخزون.
- الحاجة إلى استرداد أو تدخل يدوي.
- احتمال بيع الوحدة المحجوزة لعميل آخر.

### التوصية

فصل جاهزية مخطط البيانات عن تفعيل استقبال مدفوعات جديدة.

يجب أن تظل حماية المحاولات السابقة فعالة عند تعطيل إنشاء المدفوعات. وعند تعذر التحقق من حالة المحاولات، يجب تعليق تحرير الحجوزات المعرضة للخطر.

**اختبار مطلوب:** تغيير حالة إعدادات الدفع بعد تسجيل محاولة نشطة والتحقق من عدم تحرير المخزون تلقائيًا.

---

## PAY-02 — اختلاف معيار نجاح الدفع بين Backend وFlutter

**الخطورة: HIGH**

### الأدلة

[PaymentRepository.cs:175–228](C:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Infrastructure/Services/PaymentRepository.cs#L175)

[PaymentService.cs:122–169](C:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Application/Services/PaymentService.cs#L122)

[checkout_repository.dart:211–226](C:/Users/yamim/Gearix/lib/data/repositories/checkout_repository.dart#L211)

الخادم يستطيع تأكيد الدفع عن طريق استرجاع `Checkout Session` و`PaymentIntent` مباشرة من Stripe أثناء المصالحة.

يمكن أن يصل الطلب إلى:

```text
OrderStatus = Confirmed
PaymentStatus = Paid
```

حتى لو لم يوجد Webhook نجاح معالج.

لكن Flutter يتطلب أيضًا:

```text
successWebhookProcessed = true
```

ويشترط أن تكون هناك معاملة واحدة تطابق كامل قيمة الطلب.

### سيناريو الخلل

| المكوّن | الحالة المحتملة |
|---|---|
| Stripe | Paid |
| SQL Server | Paid |
| Order | Confirmed |
| PaymentTransaction | Succeeded |
| Success Webhook | مفقود أو متأخر |
| Flutter | Pending |

هذا لا يعني أن المصالحة المباشرة غير موثوقة. المشكلة هي أن النظام يستخدم معيارين مختلفين لإظهار النتيجة النهائية.

كذلك، Flutter يشترط `Confirmed` حرفيًا. إذا تطور الطلب إلى `Processing` أو `Shipped` أو `Delivered` قبل إعادة فتح صفحة النجاح، فقد لا يتعرف على الدفع بصورة صحيحة.

### الأثر المالي

قد يعتقد العميل أن الدفع لم ينجح ويبدأ عملية شراء جديدة رغم وجود معاملة ناجحة.

### التوصية

إنشاء نتيجة تسوية موحدة يملكها الخادم، تتضمن مثلًا:

- `SettlementStatus`
- `ConfirmedPaidMinor`
- `RemainingMinor`
- `VerificationSource`
- `RequiresReview`
- `CanInitiatePayment`
- `CanFulfill`

إذا كانت سياسة Gearix تشترط Webhook نجاح معالجًا، يجب فرض الشرط في الخادم أيضًا. وإذا اعتمدت المصالحة المباشرة كمصدر إثبات مستقل، يجب تسجيل هذا الإثبات والسماح للواجهة بعرضه وفق سياسة موحدة.

---

## PAY-03 — لا يوجد Webhook Retry Worker مكتمل

**الخطورة: HIGH**

### الأدلة

[PaymentRepository.cs:326–334](C:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Infrastructure/Services/PaymentRepository.cs#L326)

[PaymentService.cs:87–139](C:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Application/Services/PaymentService.cs#L87)

[PaymentReconciliationService.cs:13–42](C:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Api/Services/PaymentReconciliationService.cs#L13)

يوجد بالفعل:

- `PaymentWebhookStatuses.Retry`
- `NextAttemptAtUtc`
- `ProcessingAttempts`
- فهرس لاسترجاع Webhooks المستحقة.

لكن عامل المصالحة الحالي يجلب `PaymentAttempts` المستحقة، ولا يعالج قائمة Webhooks ذات الحالة `Retry` أو `Received`.

### حالات غير محسومة

1. تسجيل الحدث ثم تعطل الخدمة قبل اكتمال المعالجة.
2. وصول حدث قبل اكتمال حفظ مرجع المحاولة.
3. فشل الاسترجاع من Stripe.
4. تسجيل حدث `NeedsReview` لعدم العثور على المحاولة ثم إعادة HTTP 200.
5. تسجيل `Retry` لبعض المسارات دون ضمان وجود عامل محلي يعيد التنفيذ.

كما أن الحدث الذي يحمل `PaymentAttemptId` غير موجود قد يصطدم بقيد المفتاح الخارجي أثناء التسجيل، قبل الوصول إلى معالجة `AttemptNotFound`.

### الأثر

قد تبقى أحداث مالية معلقة، وقد تنجح المصالحة المالية بينما يظل دليل الـ Webhook ناقصًا.

### التوصية

استكمال نمط `Transactional Inbox` بإضافة عامل متخصص لإعادة معالجة الأحداث المسجلة.

يشمل ذلك:

- حجز الحدث لمعالج واحد.
- انتهاء صلاحية الحجز عند تعطل العامل.
- إعادة المحاولة بتأخير متزايد.
- حد أقصى للمحاولات.
- مراجعة يدوية بعد تجاوز الحد.
- منع إعادة حدث `Processed` إلى `Retry`.
- تسجيل المراجع غير المرتبطة قبل فرض الربط النهائي بالمحاولة.

توثيق Stripe يؤكد ضرورة مراعاة التكرار وعدم ضمان ترتيب الأحداث. [Stripe Webhooks](https://docs.stripe.com/webhooks)

---

## PAY-04 — خلط العملات داخل الرصيد المالي

**الخطورة: HIGH**

### الأدلة

[PaymentRepository.cs:98–116](C:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Infrastructure/Services/PaymentRepository.cs#L98)

[PaymentRepository.cs:230–250](C:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Infrastructure/Services/PaymentRepository.cs#L230)

هذا من أهم الاكتشافات في التدقيق.

عند وصول نتيجة نجاح مرتبطة بالمحاولة ولكنها تحتوي على مبلغ أو عملة غير مطابقة، يستطيع المستودع تسجيل معاملة:

```text
Type = Charge
Status = Succeeded
CurrencyCode = Provider currency
```

ثم يحول الطلب إلى `RequiresReview`.

تسجيل الواقعة المالية الفعلية مفيد، لكن `GetHistoryAsync` يجمع المعاملات الناجحة دون اشتراط تطابق العملة مع عملة الطلب.

### مثال توضيحي

طلب قيمته:

```text
250.00 EGP
```

ووصلت معاملة خاطئة قيمتها:

```text
250.00 USD
```

القيمة الرقمية في الوحدات الصغرى قد تكون `25000` في الحالتين.

قد ينتج حساب الرصيد الحالي:

```text
ConfirmedPaidMinor = 25000
RemainingMinor = 0
Currency = EGP
```

مع بقاء الطلب في `RequiresReview`.

هذا مثال تحليلي مستنتج من الكود، ولم يُنفذ كمعاملة فعلية.

### الأثر

- عرض رصيد غير صحيح.
- أخطاء محاسبية عند إضافة الدفع الجزئي.
- احتمال تفسير المعاملات غير المطابقة باعتبارها دفعات مؤهلة.

### التوصية

الفصل بين:

1. الواقعة المالية التي حدثت لدى المزود.
2. المبلغ المؤهل لتسوية الطلب.

يجب ألا تدخل المعاملة في رصيد الطلب إلا بعد التحقق من عملتها وربطها ومبلغها وحالة مراجعتها.

---

## PAY-05 — مخاطر النتائج القديمة والتزامن

**الخطورة: HIGH**

### الأدلة

[PaymentRepository.cs:127–149](C:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Infrastructure/Services/PaymentRepository.cs#L127)

[PaymentRepository.cs:152–185](C:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Infrastructure/Services/PaymentRepository.cs#L152)

[PaymentRepository.cs:252–301](C:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Infrastructure/Services/PaymentRepository.cs#L252)

الخادم يستخدم `Serializable` و`UPDLOCK` و`HOLDLOCK` و`RowVersion`، وهي ضوابط قوية.

لكن الاستعلام عن Stripe يحدث قبل الحصول على قفل تطبيق النتيجة في قاعدة البيانات.

### سيناريو يحتاج اختبارًا

- العامل الأول يسترجع نتيجة `processing`.
- العامل الثاني يسترجع نتيجة أحدث `succeeded`.
- العامل الثاني يسجل النجاح.
- العامل الأول يحصل على القفل لاحقًا ويطبق النتيجة القديمة.

لا يوجد حارس شامل داخل `ApplyVerifiedProviderStateAsync` يمنع محاولة `Succeeded` من الرجوع إلى `Processing` أو `Unknown` بناء على نتيجة أقدم.

كما أن `PersistCheckoutSessionAsync` يكتب حالة المحاولة ومراجعها دون تطبيق قواعد انتقال نهائية موحدة.

### الأثر المحتمل

- محاولة في حالة غير متوافقة مع الدفتر المالي.
- تكرار المصالحة غير الضرورية.
- قرارات غير دقيقة بشأن المخزون.
- حالات مالية تتطلب مراجعة يدوية.

لا تثبت هذه الملاحظة أن معاملة مالية مكررة حدثت فعليًا.

### التوصية

إنشاء `PaymentStateMachine` أو سياسة انتقالات موحدة تمنع تراجع الحالات المالية النهائية بسبب نتائج قديمة، مع إعادة قراءة الحالة الحالية داخل المعاملة وتطبيق قواعد خاصة بالاستردادات والتصحيحات.

---

## PAY-06 — دورة Refund غير مكتملة

**الخطورة: HIGH**

### الأدلة

- [PaymentAttempt.cs:43–53](C:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Domain/Entities/PaymentAttempt.cs#L43)
- [PaymentTransaction.cs:3–19](C:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Domain/Entities/PaymentTransaction.cs#L3)
- [PaymentContracts.cs:30–37](C:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Application/Services/PaymentContracts.cs#L30)
- [PaymentService.cs:95–97](C:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Application/Services/PaymentService.cs#L95)

الموجود:

- `PaymentTransactionTypes.Refund`
- `RelatedTransactionId`
- `PartiallyRefunded`
- `Refunded`
- طرح الاستردادات المسجلة من الرصيد.

المفقود:

- طلب Refund مصرح به.
- تنفيذ الاسترداد عبر Stripe.
- استرجاع Refund من المزود.
- استقبال أحداث Refund.
- منع تجاوز إجمالي الاستردادات للمبلغ المحصل.
- ربط الاسترداد بالدفعة الأصلية والتحقق من العملة.
- معالجة فشل الاسترداد وتغير حالته.

### الأثر

قد تختلف حالة Gearix عن Stripe إذا تم الاسترداد خارجيًا.

### التوصية

إضافة دورة مستقلة للاستردادات تعتمد على سجلات مالية عكسية، مع صلاحيات إدارية محددة ومصالحة للمزود.

مرجع المزود: [Stripe Refunds](https://docs.stripe.com/refunds).

---

## PAY-07 — النظام غير جاهز لتعدد الدفعات

**الخطورة: HIGH عند توسيع النظام**

المواضع الرئيسية:

- `PaymentService.cs:13–24`
- `PaymentRepository.cs:31–47`
- `PaymentRepository.cs:175–185`
- `checkout_repository.dart:211–226`

إنشاء الدفع يعتمد على القيمة الكاملة للطلب، والتحقق من نجاحه يشترط:

```text
Attempt.AmountMinor == Order.TotalAmount in minor units
```

وبالتالي فإن تغيير واجهة Flutter للسماح بإدخال مبلغ جزئي لن يكون كافيًا.

حتى لو سُمح بإنشاء محاولة جزئية دون تعديل التسوية، ستفشل مطابقة المبلغ مع إجمالي الطلب، وقد تدخل المحاولة في `NeedsReview`.

### التوصية

تصميم دورة مستقلة لتخصيص مبلغ الدفع من الرصيد المتبقي قبل إنشاء Stripe Session.

---

## PAY-08 — احتمال استمرار حجز المخزون مدة غير محددة

**الخطورة: HIGH**

### الأدلة

- `PaymentRepository.cs:119–125`
- `PaymentRepository.cs:139–149`
- `PaymentRepository.cs:281–286`
- `OrderCheckoutRepository.cs:183–223`
- `PaymentReconciliationService.cs:25–33`

عندما تصل المحاولة إلى حد المصالحة، يمكن أن تنتقل إلى:

```text
NeedsReview
NextReconciliationAtUtc = null
```

هذه الحالة:

- تحمي المخزون من التحرير.
- تمنع إنشاء محاولة دفع جديدة.
- لا تدخل ضمن الاستعلام المعتاد للمحاولات المستحقة.
- تظهر في سجل تحذيرات عامل المصالحة.

لا يوجد مسار تشغيلي إداري مكتمل لإدارة جميع هذه الحالات.

وعند الإعدادات الافتراضية، قد يصل تكرار المصالحة إلى الحد قبل انتهاء Session مدتها 31 دقيقة.

### التوصية

- فصل عدد الاستعلامات الطبيعية عن عدد أخطاء المزود.
- استمرار مراقبة Session المفتوحة حتى موعد انتهائها الفعلي.
- إضافة قائمة مراجعة إدارية.
- تحديد مدة استجابة تشغيلية لحالات `NeedsReview`.
- منع تحرير الحجز إلا بعد حسم نتيجة المزود.

---

## PAY-09 — التحقق من ترابط مراجع Stripe غير مكتمل

**الخطورة: MEDIUM**

### الأدلة

- `StripePaymentGateway.cs:59–70,108–118`
- `PaymentService.cs:26–30,172–179`
- `PaymentRepository.cs:89–96,165–185`

يتم إرسال `gearix_order_id` و`gearix_payment_attempt_id` إلى Stripe، لكن نموذج الاسترجاع يعتمد بصورة رئيسية على `PaymentAttemptId`.

لا يتم الاحتفاظ بكل بيانات ارتباط الطلب القادم من Stripe والتحقق منها صراحة في جميع المسارات.

توجد أيضًا ملاحظتان:

- البحث عن المحاولة للـ Webhook يعتمد على شروط `OR` بين المراجع المختلفة.
- بعض مراجع المزود تُكتب داخل المحاولة قبل اكتمال المقارنات النهائية.

مسار إعادة استخدام Session الموجودة في `CreateFullPaymentAttemptAsync` يعيد الرابط دون استدعاء `ValidateSession` الموجود في مسارات أخرى.

### التوصية

مطابقة المراجع المحفوظة مع المسترجعة قبل تحديثها، واشتراط توافق جميع المراجع المتاحة، والتحقق من هوية الحساب والبيئة والطلب والمحاولة.

---

## PAY-10 — ExpiresAtUtc يعرض موعد المصالحة

**الخطورة: MEDIUM**

**الحالة: VERIFIED — عيب برمجي محدد.**

[PaymentContracts.cs:57–66](C:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Application/Services/PaymentContracts.cs#L57)

يحتوي `PaymentAttemptResponse` على:

```text
ExpiresAtUtc
```

لكن:

[PaymentService.cs:190–192](C:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Application/Services/PaymentService.cs#L190)

يمرر إلى هذا الحقل:

```text
attempt.NextReconciliationAtUtc
```

موعد المصالحة التالية قد يكون بعد دقيقة أو دقيقتين، بينما تنتهي Stripe Checkout Session في توقيت مختلف تمامًا.

### الأثر

أي واجهة مستقبلية تعرض عداد انتهاء الصلاحية ستعرض وقتًا غير صحيح.

### التوصية

تخزين `ProviderSessionExpiresAtUtc` الفعلي وإرجاعه بصورة مستقلة عن `NextReconciliationAtUtc`.

---

## PAY-11 — إعادة المحاولة بعد نتيجة مزود غير مؤكدة

**الخطورة: MEDIUM**

[PaymentService.cs:34–46,142–152](C:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Application/Services/PaymentService.cs#L142)

عندما لا يوجد مرجع Session، تستطيع المصالحة استدعاء إنشاء Session مجددًا باستخدام نفس `ProviderIdempotencyKey` خلال 23 ساعة.

المبدأ جيد، لكن تاريخ الانتهاء يُحسب من وقت إنشاء محاولة Gearix الأصلية.

يفرض Stripe على `expires_at` أن يقع ضمن فترة تبدأ من 30 دقيقة وتنتهي بعد 24 ساعة من إنشاء Session.

بالتالي، إذا لم يصل الطلب الأصلي إلى Stripe وتأخرت إعادة المحاولة، فقد يصبح تاريخ الانتهاء غير صالح لإنشاء Session جديدة.

كما أن تغيير روابط العودة أو إعدادات مدة الجلسة بين المحاولات قد يؤدي إلى اختلاف معاملات الطلب مع الاحتفاظ بنفس المفتاح.

المراجع:

- [Stripe Checkout Session creation](https://docs.stripe.com/api/checkout/sessions/create)
- [Stripe Idempotent requests](https://docs.stripe.com/api/idempotent_requests)

### التوصية

حفظ نسخة ثابتة من معاملات طلب المزود، وفصل استرداد نتيجة طلب غير مؤكدة عن إنشاء محاولة تجارية جديدة.

---

## PAY-12 — حالة Checkout قديمة تعوق الشراء التالي

**الخطورة: MEDIUM**

[checkout_repository.dart:32–42,94–135,227–233](C:/Users/yamim/Gearix/lib/data/repositories/checkout_repository.dart#L32)

[checkout_screen.dart:182–215](C:/Users/yamim/Gearix/lib/screens/checkout/checkout_screen.dart#L182)

تستخدم Flutter:

- `sessionStorage`
- مسودة محفوظة باستخدام `FlutterSecureStorage`
- بصمة للطلب.
- مفتاحًا لإنشاء الطلب.
- مفتاحًا لإنشاء محاولة الدفع.

هذه الحماية جيدة لإعادة المحاولة بعد انقطاع الشبكة.

لكن `pending()` تسترجع المسودة غير المكتملة دون التحقق أولًا من انتهاء الطلب لدى الخادم.

ويمكن أن يعيد `submit()` استخدام مفاتيح الطلب السابق، بينما تظل Session منتهية ولا تحتوي على رابط صالح.

### التوصية

إضافة عملية `RecoverCheckoutAsync` منطقية عند فتح Checkout تستعلم عن الحالة الموثوقة، وتقرر ما إذا كان يجب عرض الاستئناف أو الإغلاق أو انتظار المصالحة.

يجب الاحتفاظ بالمفاتيح عند الشك، مع إنهاء المسودة فقط عند ثبوت الحالة النهائية.

---

## PAY-13 — اختلاف النطاق المالي بين الطلب ومحاولة الدفع

**الخطورة: MEDIUM**

- `OrderCheckoutService.cs:113–117`
- `PaymentRepository.cs:42–47`
- `Money.cs:6–15`

يسمح حساب الطلب بمبالغ ضمن نطاق `decimal(18,2)`.

تفرض محاولة الدفع حدًا يتراوح بين:

```text
1 ... 99,999,999 minor units
```

أي حد أقصى داخل التطبيق قدره:

```text
999,999.99 EGP
```

قد يُنشأ طلب خارج حدود الدفع أو بإجمالي صفري، ثم تُرفض محاولة الدفع بعد حجز المخزون.

### التوصية

التحقق من قابلية دفع الرصيد ضمن حدود المزود المعتمدة قبل تثبيت الطلب، ووضع سياسة منفصلة وصريحة للطلبات ذات الإجمالي الصفري.

---

## PAY-14 — تعدد مصادر حساب الرصيد

**الخطورة: MEDIUM**

هناك ثلاثة مواضع رئيسية للحساب:

| الموضع | المسؤولية |
|---|---|
| `PaymentRepository.cs:113–116` | حساب سجل المدفوعات |
| `PaymentRepository.cs:200–228` | حساب التسوية |
| `OrderCheckoutRepository.cs:227–246` | إعداد ملخص الطلب |

يقوم ملخص الطلب حاليًا بتعيين القيم المؤكدة بصورة مباشرة عند `Paid` و`Unpaid`، وإرجاع `null` في حالات أخرى.

لا يستخرج ملخص الطلب أرصدة `PartiallyPaid` الفعلية من الدفتر.

### التوصية

توحيد الحساب في مكوّن مركزي مثل `OrderPaymentBalanceCalculator` تستخدمه التسوية وسجل المدفوعات وملخص الطلب.

---

## PAY-15 — المراقبة ومعالجة الأخطاء

**الخطورة: MEDIUM**

- `PaymentsController.cs:48–56,80–87`
- `PaymentReconciliationService.cs:12–38`
- `StripePaymentGateway.cs:85–107`
- `OrdersController.cs:66–85`

النقاط الإيجابية:

- لا يعيد المتحكم تفاصيل استثناءات Stripe للعميل.
- استخدام `TraceId`.
- استخدام `SafeFailureCategory`.
- عدم حفظ جسم Webhook كاملًا في نموذج الحدث.

الفجوات:

- عامل المصالحة يسجل تحذيرًا عامًا عند بعض الأخطاء.
- يتم تتبع التحذيرات في `HashSet` داخل ذاكرة العملية.
- يتم استرجاع أول 100 محاولة مراجعة دون ترتيب تشغيلي واضح.
- لا توجد لوحة تشغيلية أو مسار تصعيد مثبت.
- لم يتم إثبات تنقيح سجلات البنية التحتية والوسطاء والشبكة من البيانات الحساسة.

### التوصية

إضافة مؤشرات تشغيلية للأحداث العالقة، وعمر المحاولات، والفروق المالية، وفشل التوقيع، وتأخر التسوية، مع سياسة Redaction موحدة.

---

## PAY-16 — توقيت المعاملة المالية

**الخطورة: LOW**

[StripePaymentGateway.cs:108–110](C:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Infrastructure/Services/StripePaymentGateway.cs#L108)

[PaymentRepository.cs:206–212](C:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Infrastructure/Services/PaymentRepository.cs#L206)

تتم تعبئة `ProviderUpdatedAtUtc` باستخدام `PaymentIntent.Created`، ثم يُستخدم ذلك كتوقيت المعاملة.

وقت إنشاء PaymentIntent قد يختلف عن وقت نجاح التحصيل.

يجب الفصل بين:

- `ProviderCreatedAtUtc`
- `ProviderSucceededAtUtc`
- `VerifiedAtUtc`
- `RecordedAtUtc`

وهذا مهم للتقارير المالية والتقسيط والاستردادات.

---

# 5. تحليل جاهزية الدفع الجزئي — Partial Payments

## 5.1 هل يمكن تنفيذ السيناريو المطلوب حاليًا؟

**الإجابة: لا.**

السيناريو المطلوب:

| الدفعة | القيمة | المدفوع التراكمي | المتبقي | الحالة |
|---|---:|---:|---:|---|
| إنشاء الطلب | — | 0 | 10,000 | Unpaid |
| الأولى | 4,000 | 4,000 | 6,000 | PartiallyPaid |
| الثانية | 2,000 | 6,000 | 4,000 | PartiallyPaid |
| الثالثة | 4,000 | 10,000 | 0 | Paid |

النظام الحالي سيحاول إنشاء دفعة قيمتها 10,000 EGP مباشرة.

## 5.2 الإجابات التفصيلية

| السؤال | الإجابة الحالية | الدليل |
|---|---|---|
| هل يمكن للعميل اختيار مبلغ؟ | لا | `PaymentsController.cs:15–21` |
| هل يتم فحص المبلغ مقابل الرصيد المتبقي؟ | لا | `PaymentRepository.cs:42–47` |
| هل يقبل طلبًا `PartiallyPaid` لإنشاء محاولة جديدة؟ | لا | `PaymentRepository.cs:31–33` |
| هل يمكن تخزين عدة محاولات للطلب؟ | نعم | `AppDbContext.cs:101–108` |
| هل يمكن تخزين عدة معاملات؟ | نعم | `AppDbContext.cs:125–131` |
| هل تجمع المدفوعات الناجحة؟ | نعم | `PaymentRepository.cs:113` |
| هل تُخصم الاستردادات المسجلة؟ | نعم حسابيًا | `PaymentRepository.cs:113,202` |
| هل توجد دورة Refund حقيقية؟ | لا | `PaymentContracts.cs:30–37` |
| هل يمنع وجود محاولتين نشطتين؟ | نعم ضمن مسار التسجيل الحالي | `PaymentRepository.cs:16–40` |
| هل يضمن عدم تجاوز الرصيد في نظام دفعات جزئية؟ | لا | لا توجد آلية تخصيص للرصيد |
| هل تدعم البصمة مبالغ مختلفة؟ | لا | `PaymentService.cs:20` |
| هل يمكن تأكيد دفعة جزئية صحيحة دون تأكيد الطلب؟ | لا بصورة مكتملة | `PaymentRepository.cs:175–185` |

## 5.3 المشكلة الأساسية في التسوية

التحقق الحالي يساوي بين:

```text
Order Total
Payment Attempt Amount
Checkout Session Amount
PaymentIntent Amount
PaymentIntent Amount Received
```

هذا صحيح لنظام الدفع الكامل الحالي.

التصميم المطلوب للدفع الجزئي يحتاج مستويين من المطابقة:

### المستوى الأول — التحقق من الدفعة

```text
PaymentAttempt.AmountMinor
        =
CheckoutSession.AmountTotal
        =
PaymentIntent.Amount
        =
PaymentIntent.AmountReceived
```

مع التحقق من العملة والبيئة والمراجع.

### المستوى الثاني — تسوية الطلب

```text
NetPaidMinor =
    SuccessfulAllocatedCharges
    - SuccessfulRefunds
```

```text
OutstandingMinor =
    OrderTotalMinor - NetPaidMinor
```

```text
AvailableToCollectMinor =
    OutstandingMinor - ActiveAllocatedAmounts
```

يجب حماية القيم السالبة وتحويل التجاوزات إلى مراجعة مالية. لا يكفي استخدام `Math.Max(0, ...)` لإخفاء الرصيد الزائد.

## 5.4 أبسط استراتيجية آمنة

أوصي في الإصدار الأول بدعم:

- دفعات جزئية يطلبها العميل بنفسه.
- محاولة دفع نشطة واحدة فقط لكل طلب.
- Stripe Checkout Session مستقلة لكل دفعة.
- مفتاح Idempotency مستقل لكل دفعة تجارية.
- إعادة استخدام المفتاح نفسه عند إعادة محاولة غير محسومة.
- منع تنفيذ الشحن قبل اكتمال السداد.
- رفض الدفع الجزئي عندما تكون توجد مراجعة مالية غير محسومة.

### دورة الحالة المقترحة

```mermaid
stateDiagram-v2
    [*] --> Unpaid
    Unpaid --> PartiallyPaid: Verified partial charge
    Unpaid --> Paid: Verified full charge
    PartiallyPaid --> PartiallyPaid: Another verified charge
    PartiallyPaid --> Paid: Balance reaches zero
    Paid --> PartiallyRefunded: Verified partial refund
    PartiallyRefunded --> Refunded: Full refund
    Paid --> Refunded: Full refund
    Unpaid --> RequiresReview: Financial mismatch
    PartiallyPaid --> RequiresReview: Financial mismatch
    Paid --> RequiresReview: Unexpected payment
```

يجب أن تظل حالة الطلب `PendingPayment` خلال الدفع الجزئي، ما لم يتم اعتماد سياسة تجارية صريحة للمراحل الأخرى.

## 5.5 حجز المخزون يمثل قرارًا أساسيًا

قبل إضافة الدفع الجزئي يجب تحديد الآتي:

- مدة السماح بإكمال المبلغ.
- مدة حجز المخزون للعميل الذي دفع جزءًا من السعر.
- سياسة التأخر عن السداد.
- سياسة إلغاء الطلب بعد الدفعة الأولى.
- سياسة رد المبالغ.
- ما إذا كانت الدفعة الأولى عربونًا أو دفعة عادية.
- شروط تثبيت السعر.

منطق انتهاء الطلب الحالي يستهدف `PendingPayment / Unpaid` فقط.

لذلك فإن إدخال `PartiallyPaid` دون تعديل سياسة الحجز يمكن أن يؤدي إلى استمرار حجز المخزون بلا نهاية.

---

# 6. تحليل جاهزية التقسيط — Installment Payments

## 6.1 ما هو الموجود فعليًا؟

في Flutter توجد تعريفات:

[checkout_models.dart:5–39](C:/Users/yamim/Gearix/lib/screens/checkout/checkout_models.dart#L5)

- `nbeInstallments`
- `divideByDays`

ويوجد عرض ترويجي للتقسيط في:

[product_details_screen.dart:624](C:/Users/yamim/Gearix/lib/screens/catalog/product_details_screen.dart#L624)

لكن هذا العرض مشروط بعدم استخدام الكتالوج البعيد.

مسار الدفع الفعلي في:

[checkout_screen.dart:576–627](C:/Users/yamim/Gearix/lib/screens/checkout/checkout_screen.dart#L576)

يعتمد على Hosted Checkout.

وتحدد بوابة Stripe:

[StripePaymentGateway.cs:51–58](C:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Infrastructure/Services/StripePaymentGateway.cs#L51)

أن الدفع من نوع `payment` وبطاقات `card`.

**لم أجد تكاملًا فعليًا للتقسيط البنكي أو BNPL.**

## 6.2 مصفوفة التقسيط

| الميزة | الحالة |
|---|---|
| InstallmentPlan | NOT IMPLEMENTED |
| InstallmentSchedule | NOT IMPLEMENTED |
| DueDate | NOT IMPLEMENTED |
| سجل كل قسط | NOT IMPLEMENTED |
| توزيع المدفوعات على الأقساط | NOT IMPLEMENTED |
| Payment reminders | NOT IMPLEMENTED |
| Overdue detection | NOT IMPLEMENTED |
| Failed installment retry | NOT IMPLEMENTED |
| إغلاق خطة التقسيط | NOT IMPLEMENTED |
| إلغاء الخطة | NOT IMPLEMENTED |
| استردادات مرتبطة بالأقساط | NOT IMPLEMENTED |
| سجل الأقساط للعميل | NOT IMPLEMENTED |
| مراقبة إدارية للأقساط | NOT IMPLEMENTED |
| تحصيل تلقائي مستقبلي | NOT IMPLEMENTED |

الأدلة المعمارية:

- `AppDbContext.cs:21–29`
- `PaymentContracts.cs:20–55`
- `StripePaymentGateway.cs:45–89`
- `PaymentsController.cs:10–58`
- ملفات Migrations الثلاثة الموجودة.

## 6.3 الفرق بين نماذج الدفع الثلاثة

| الخاصية | Partial Payments | Scheduled Installments | BNPL |
|---|---|---|---|
| من يحدد المبلغ؟ | العميل ضمن سياسة الخادم | الخطة | مزود التمويل |
| تاريخ الاستحقاق | اختياري | إلزامي | يحدده المزود |
| تعدد الدفعات | نعم | نعم | حسب اتفاقية المزود |
| التحصيل التلقائي | غير مطلوب | اختياري ومعقد | مسؤولية المزود حسب العقد |
| مخاطر التعثر | تعتمد على سياسة التسليم | تعتمد على الجهة الممولة | تعتمد على الاتفاقية |
| نموذج بيانات مستقل | بسيط نسبيًا | ضروري | يحتاج تكاملًا خاصًا |
| جاهزية Gearix الحالية | أساس جزئي | غير جاهز | غير جاهز |

## 6.4 النموذج المقترح للتقسيط

```mermaid
erDiagram
    ORDER ||--o| INSTALLMENT_PLAN : has
    INSTALLMENT_PLAN ||--|{ INSTALLMENT : schedules
    ORDER ||--o{ PAYMENT_ATTEMPT : receives
    PAYMENT_ATTEMPT ||--o{ PAYMENT_TRANSACTION : produces
    PAYMENT_TRANSACTION ||--o{ PAYMENT_ALLOCATION : funds
    INSTALLMENT ||--o{ PAYMENT_ALLOCATION : receives
    INSTALLMENT_PLAN ||--o{ PLAN_EVENT : records
```

### InstallmentPlans

الحقول المقترحة:

- `Id`
- `OrderId`
- `CustomerId`
- `CurrencyCode`
- `PrincipalMinor`
- `TotalPayableMinor`
- `InstallmentCount`
- `PlanStatus`
- `CreatedAtUtc`
- `AcceptedAtUtc`
- `TermsVersion`
- `RowVersion`

### Installments

- `Id`
- `PlanId`
- `SequenceNumber`
- `AmountDueMinor`
- `DueAtUtc`
- `Status`
- `PaidAtUtc`
- `RowVersion`

### PaymentAllocations

- `Id`
- `PaymentTransactionId`
- `InstallmentId`
- `AllocatedMinor`
- `AllocatedAtUtc`

### مثال لطلب بقيمة 12,000 EGP

| القسط | الاستحقاق | المبلغ | المتبقي بعد السداد |
|---|---|---:|---:|
| 1 | الشهر الأول | 4,000 | 8,000 |
| 2 | الشهر الثاني | 4,000 | 4,000 |
| 3 | الشهر الثالث | 4,000 | 0 |

كل عملية تحصيل تستخدم `PaymentAttempt` الموجود بعد تعميمه.

القسط يمثل التزامًا ماليًا مستحقًا، بينما محاولة الدفع تمثل محاولة لتنفيذ التحصيل. قد يحتاج القسط الواحد إلى أكثر من محاولة.

## 6.5 التوصية التجارية

أوصي بالبدء بالدفع الجزئي اليدوي مع تسليم المنتج بعد اكتمال السداد.

أما السماح بتسليم المنتج قبل اكتمال الأقساط، فيحتاج مراجعة ائتمانية وتعاقدية وقانونية مستقلة، وتحديد المسؤول عن التمويل والتحصيل والتعثر.

لم يتحقق التدقيق من أهلية حساب Gearix لأي منتج تمويل أو BNPL لدى Stripe.

---

# 7. تدقيق قاعدة البيانات — Database Architecture

## 7.1 المخطط الحالي

```mermaid
erDiagram
    ASPNETUSERS ||--o{ ORDERS : owns
    ASPNETUSERS ||--o{ PAYMENTATTEMPTS : initiates
    ORDERS ||--|{ ORDERITEMS : contains
    PRODUCTS ||--o{ ORDERITEMS : referenced
    ORDERS ||--o{ PAYMENTATTEMPTS : has
    ORDERS ||--o{ PAYMENTTRANSACTIONS : records
    PAYMENTATTEMPTS ||--o{ PAYMENTTRANSACTIONS : produces
    PAYMENTATTEMPTS o|--o{ PAYMENTWEBHOOKEVENTS : correlates
    PAYMENTTRANSACTIONS o|--o{ PAYMENTTRANSACTIONS : relates
```

## 7.2 ملفات Migrations

| Migration | المسؤولية |
|---|---|
| [20261015140239_InitialCreate.cs](C:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Infrastructure/Migrations/20261015140239_InitialCreate.cs#L196) | إنشاء الجداول الأساسية للطلبات والمنتجات |
| [20261204120000_AddOrderCheckoutFoundation.cs](C:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Infrastructure/Migrations/20261204120000_AddOrderCheckoutFoundation.cs#L13) | أعمدة Checkout والحجوزات وIdempotency |
| [20261204222301_AddSecurePaymentFoundation.cs](C:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Infrastructure/Migrations/20261204222301_AddSecurePaymentFoundation.cs#L12) | جداول المدفوعات والفهارس والقيود |

راجعت كذلك:

[AppDbContextModelSnapshot.cs:370–618](C:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Infrastructure/Migrations/AppDbContextModelSnapshot.cs#L370)

## 7.3 جدول Orders

المراجع:

- [Order.cs:11–43](C:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Domain/Entities/Order.cs#L11)
- `AppDbContext.cs:42–73`

| الحقل | النوع أو الخاصية | التقييم |
|---|---|---|
| `Id` | int | مناسب |
| `UserId` | FK | مناسب |
| `TotalAmount` | decimal(18,2) | مناسب لـ EGP |
| `CurrencyCode` | nvarchar(3), nullable | يحتاج سياسة للطلبات القديمة |
| `Status` | nvarchar(32) | يحتاج قيود انتقال |
| `PaymentStatus` | nullable | يحتاج قواعد للبيانات القديمة |
| `InventoryReservationExpiresAt` | datetime2 | مناسب للحجز المؤقت |
| `IdempotencyKey` | nvarchar(64) | مفهرس بصورة فريدة مع المستخدم |
| `RequestFingerprint` | nvarchar(64) | مناسب |
| `RowVersion` | rowversion | جيد |

لا يوجد جدول مستقل لحركات حجز المخزون. يتم تمثيل الحجز بواسطة حالة الطلب وموعد انتهاء الحجز وبنود الطلب وتحديث `StockQuantity`.

## 7.4 جدول PaymentAttempts

المراجع:

- [PaymentAttempt.cs:3–40](C:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Domain/Entities/PaymentAttempt.cs#L3)
- `AppDbContext.cs:87–115`
- `AddSecurePaymentFoundation.cs:14–57,133–167`

### نقاط القوة

- مفتاح أساسي `Guid`.
- مرجع للطلب.
- مرجع للمستخدم.
- مبلغ من نوع `bigint`.
- `RowVersion`.
- `ProviderIdempotencyKey`.
- مرجعا Stripe Session وPaymentIntent.
- بيانات المصالحة وأسباب الفشل الآمنة.

### الفهارس المهمة

| الفهرس | النوع |
|---|---|
| `(OrderId, ClientIdempotencyKeyHash)` | Unique |
| `ProviderIdempotencyKey` | Unique |
| `ProviderCheckoutSessionReference` | Filtered Unique |
| `ProviderPaymentIntentReference` | Filtered Unique |
| `(Status, NextReconciliationAtUtc)` | Composite |
| `(Id, OrderId)` | Alternate Key |

### القيود

- المبلغ أكبر من صفر.
- المبلغ لا يتجاوز `99,999,999`.
- قيود على شكل العملة.
- قائمة حالات محددة.

### الفجوات

- لا يوجد حقل مستقل لتاريخ انتهاء Session.
- لا يوجد تخصيص مالي من الرصيد المتبقي.
- لا يوجد معرف خطة أو قسط.
- لا يوجد معرف موحد لحساب المزود وبيئة الدفع.
- لا يوجد قيد بنيوي مستقل يضمن تطابق `UserId` للمحاولة مع مالك الطلب.
- لا يوجد فهرس فريد يضمن بذاته محاولة مالية نشطة واحدة لكل طلب.

تطبق بعض هذه الضوابط داخل المستودع، لكن قاعدة البيانات لا تفرضها جميعًا بصورة مستقلة.

## 7.5 جدول PaymentTransactions

المراجع:

- [PaymentTransaction.cs:3–19](C:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Domain/Entities/PaymentTransaction.cs#L3)
- `AppDbContext.cs:117–139`
- `AddSecurePaymentFoundation.cs:59–101,169–188`

### نقاط القوة

- دعم عدة معاملات لكل طلب.
- استخدام `AmountMinor`.
- فهرس فريد على `(Provider, ProviderTransactionReference)`.
- مفتاح خارجي مركب يضمن ارتباط المحاولة بالطلب الصحيح.
- دعم بنيوي لعلاقة الاسترداد بالمعاملة الأصلية.
- `DeleteBehavior.Restrict` للعلاقات المالية الرئيسية.

### الفجوات

1. `RelatedTransactionId` وحده لا يضمن أن الاسترداد يتبع الطلب والعملة نفسيهما.
2. لا يوجد قيد يضمن مجموع الاستردادات ضمن حدود المعاملة الأصلية.
3. لا يوجد فصل صريح بين المعاملة المرصودة والمعاملة المؤهلة للتسوية.
4. لا توجد حماية مثبتة تجعل الدفتر غير قابل للتعديل بعد التسجيل.
5. مرجع المعاملة المالية في المسار الحالي هو `PaymentIntent ID`، ولا يوجد حقل مستقل واضح لحفظ `Stripe Charge ID`.
6. لا يوجد نموذج لتخصيص المعاملة على عدة أقساط.

## 7.6 جدول PaymentWebhookEvents

المراجع:

- [PaymentWebhookEvent.cs:3–19](C:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Domain/Entities/PaymentWebhookEvent.cs#L3)
- `AppDbContext.cs:141–155`
- `AddSecurePaymentFoundation.cs:103–131,190–204`

### نقاط القوة

- منع تسجيل `ProviderEventId` نفسه مرتين.
- حفظ نوع الحدث.
- حفظ وقت الاستقبال والمعالجة.
- حفظ محاولات المعالجة.
- دعم `Retry` و`NeedsReview`.
- `RowVersion`.

### الفجوات

- لا يوجد عامل إعادة معالجة مكتمل.
- لا يتم حفظ `ApiVersion` و`Livemode` في سجل الحدث رغم وجودهما في العقد الوسيط.
- لا توجد ملكية حجز معالجة واضحة بين عدة نسخ من التطبيق.
- لا يوجد سجل تفصيلي مستقل لكل محاولة معالجة.
- لا يوجد ربط مثبت بين الحدث والحساب التجاري للمزود.

## 7.7 هل المخطط الحالي يدعم تعدد الدفعات؟

**نعم من ناحية العلاقات الأساسية، ولا من ناحية الضوابط المالية المتكاملة.**

لا يحتاج المشروع لإعادة بناء الجداول الثلاثة.

أوصي بإضافات مدروسة تشمل:

| الإضافة المقترحة | الهدف |
|---|---|
| `PaymentPurpose` | تمييز Full وPartial وInstallment |
| `ProviderSessionExpiresAtUtc` | حفظ تاريخ الانتهاء الصحيح |
| `ProviderAccountReference` | عزل حسابات الدفع |
| `ProviderEnvironment` | عزل Test عن Live |
| `FinancialAllocationStatus` | منع إدخال المعاملات غير المطابقة في الرصيد |
| `PaymentAllocations` | تخصيص المدفوعات |
| `PaymentRefunds` | تتبع دورة الاسترداد |
| `InventoryReservationMovements` | إثبات الحجز والتحرير والتثبيت |
| `PaymentStateHistory` | تتبع انتقالات الحالة |
| `WebhookProcessingLease` أو حقول مكافئة | منع تداخل العمال |

قبل إنشاء أي Migration يجب تحديد سياسة البيانات القديمة وآلية ترحيلها دون تغيير معناها المالي.

---

# 8. توافق Flutter مع Backend API

## 8.1 جدول توافق العقود

| Endpoint | عقد Backend الفعلي | استخدام Flutter | النتيجة |
|---|---|---|---|
| `POST /api/orders/quote` | `OrderCheckoutRequest` | يرسل البنود والشحن والعميل | متوافق |
| `POST /api/orders` | `CreateOrderRequest` و`Idempotency-Key` | يضيف `quoteToken` | متوافق |
| `GET /api/orders` | `PagedOrdersResponse` | يستخدمه OrdersRepository | متوافق |
| `GET /api/orders/{id}` | `OrderSummaryResponse` | قراءة حالة الطلب بعد العودة | متوافق |
| `POST /api/orders/{id}/cancel` | إلغاء طلب مؤهل | غير مستخدم في CheckoutRepository | غير مدمج |
| `POST /api/orders/{id}/payment-attempts` | لا يوجد DTO لمبلغ الدفع | يرسل `{}` ومفتاحًا منفصلًا | متوافق للدفع الكامل |
| `GET /api/orders/{id}/payment-attempts/{attemptId}` | `PaymentAttemptResponse` | التحقق من المحاولة | متوافق جزئيًا |
| `GET /api/orders/{id}/payments` | `PaymentHistoryResponse` | التحقق من المعاملات والأرصدة | متوافق للدفع الكامل بشروط |
| `POST /api/orders/{id}/payment-attempts/{attemptId}/reconcile` | مصالحة يدوية | لا يوجد استدعاء من CheckoutRepository | غير مدمج |
| `POST /api/webhooks/stripe` | الجسم الأصلي وتوقيع Stripe | لا يستدعيه Flutter | صحيح |

المراجع:

- [OrdersController.cs:10–64](C:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Api/Controllers/OrdersController.cs#L10)
- [PaymentsController.cs:10–89](C:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Api/Controllers/PaymentsController.cs#L10)
- [OrderCheckoutRequest.cs:5–63](C:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Application/DTO/Orders/OrderCheckoutRequest.cs#L5)
- [OrderResponses.cs:5–49](C:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Application/DTO/Orders/OrderResponses.cs#L5)
- [PaymentContracts.cs:57–87](C:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Application/Services/PaymentContracts.cs#L57)

## 8.2 توافق الحقول

| الحقل | Backend | Flutter | التقييم |
|---|---|---|---|
| `orderId` | int | int موجب | صحيح |
| `total` | decimal | num | صحيح للدفق الحالي، يفضل Minor Units للتسوية |
| `currency` | string | EGP | صحيح ضمن النطاق الحالي |
| `paymentAttemptId` | Guid | String | لا يفحص Flutter صيغة GUID بالكامل |
| `checkoutSessionId` | nullable string | يتطلب `cs_test_` | مناسب للاختبار فقط |
| `hostedCheckoutUrl` | nullable string | يتطلب رابطًا صالحًا عند التسليم | مشكلة عند استرداد Session منتهية |
| `amountMinor` | long | لا يطابقه Flutter عند التحويل للدفع | نقص تحقق دفاعي |
| `expiresAtUtc` | DateTime? | غير مستخدم بفعالية | خطأ دلالي في Backend |
| `orderTotalMinor` | long | مقارنة حسابية | متوافق جزئيًا |
| `confirmedPaidMinor` | long | يجب أن يساوي كامل الطلب | لا يدعم الدفع الجزئي |
| `remainingMinor` | long | يجب أن يساوي صفرًا | صحيح لإعلان النجاح الكامل |
| `successWebhookProcessed` | bool | يجب أن يكون true | قد يتعارض مع المصالحة المباشرة |
| `transactions` | قائمة | يحتاج Charge واحدة بكامل المبلغ | غير صالح لتعدد الدفعات |
| `paymentStatus` | nullable في ملخص الطلب | مقارنة بحالات محددة | يحتاج معالجة أكثر شمولًا |

لم أجد اختلافًا مثبتًا في أسماء الحقول الأساسية أو مسارات الطلبات المستخدمة حاليًا.

## 8.3 التحقق من رابط Stripe

[checkout_repository.dart:154–179](C:/Users/yamim/Gearix/lib/data/repositories/checkout_repository.dart#L154)

النسخة الحالية في المصدر تتحقق من:

- عدم تغير مالك الجلسة.
- `https`.
- النطاق `checkout.stripe.com` حرفيًا.
- عدم وجود `userInfo`.
- المنفذ 443.
- ثلاثة مقاطع للمسار.
- دعم `/c/pay/` و`/g/pay/`.
- مطابقة Session ID.

هذه ضوابط جيدة.

لكن التحقق من بادئة `cs_test_` يمنع استخدام Live Checkout، ويجب الاحتفاظ بهذا المنع إلى أن يتم تصميم دعم الإنتاج بصورة مستقلة.

لم أتحقق من JavaScript الذي تخدمه نسخة Flutter العاملة حاليًا ضمن هذا التدقيق.

## 8.4 العودة من Stripe ومسح السلة

المراجع:

- [stripe_return_screen.dart:18–31](C:/Users/yamim/Gearix/lib/screens/checkout/stripe_return_screen.dart#L18)
- [stripe_return_screen.dart:94–131](C:/Users/yamim/Gearix/lib/screens/checkout/stripe_return_screen.dart#L94)
- [stripe_return_screen.dart:180–245](C:/Users/yamim/Gearix/lib/screens/checkout/stripe_return_screen.dart#L180)
- `checkout_repository.dart:187–267`

### النقاط الإيجابية

- لا يتم اعتبار Redirect دليلًا على الدفع.
- يتم طلب حالة الطلب من الخادم.
- يتم طلب سجل المعاملات.
- التحقق من مالك الجلسة.
- التحقق من ارتباط المعاملة بالمحاولة.
- عدم مسح السلة بمجرد فتح صفحة النجاح.
- فحص بصمة السلة قبل مسحها.

### الفجوات

- انتظار 12 دورة قراءة تقريبًا بفاصل 5 ثوانٍ قد ينتهي قبل وصول التسوية.
- قد تعجز الواجهة عن التعرف على الدفع عند فقد حالة التبويب.
- `cartHandled` يتم تسجيله قبل التحقق النهائي من تطابق بصمة السلة.
- إعادة ترتيب نفس البنود قد تؤدي إلى اختلاف البصمة.
- حالة `PartiallyPaid` لا تمتلك تجربة عرض واستكمال متخصصة.
- `Failed` أو `Expired` للمحاولة لا ينهيان بالضرورة المسودة إذا كان الطلب نفسه ما زال مفتوحًا.

## 8.5 مشكلة الدفع الجزئي في Flutter

افترض أن الطلب قيمته 10,000 جنيه وتم دفعه كالتالي:

```text
4,000 + 2,000 + 4,000 = 10,000 EGP
```

حتى لو أصبح الخادم يدعم ذلك، Flutter الحالي يشترط وجود معاملة واحدة تحقق:

```text
transaction.amountMinor == history.orderTotalMinor
```

لا تحقق أي دفعة من الدفعات الثلاث هذا الشرط.

يجب أن تعرض الواجهة إجمالي التسوية المؤكد من الخادم مع سجل الدفعات الفردية، مع استمرار منع إعلان النجاح الكامل تلقائيًا من بيانات المتصفح.

## 8.6 دعم المنصات

[checkout_tab_web.dart:1–6](C:/Users/yamim/Gearix/lib/data/repositories/checkout_tab_web.dart#L1)

[checkout_tab_stub.dart:1–5](C:/Users/yamim/Gearix/lib/data/repositories/checkout_tab_stub.dart#L1)

التسليم الحالي للدفع مستند إلى Flutter Web.

التنفيذ البديل للمنصات الأخرى يرمي `UnsupportedError`.

لذلك لا يمكن اعتبار الدفع عبر Android وiOS جاهزًا اعتمادًا على هذا المسار.

---

# 9. تقييم الأمان والسلامة المالية

## 9.1 سلامة المبلغ — Amount Integrity

**التقييم: جيد للدفع الكامل.**

[Money.cs:4–29](C:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Domain/Entities/Money.cs#L4)

- العمليات الحسابية الخلفية تستخدم `decimal`.
- التحويل للمزود يستخدم `long`.
- يتم رفض الكسور التي تتجاوز دقة العملة.
- يستخدم التحويل `checked` لاكتشاف Overflow.
- يتم رفض المبالغ السالبة.
- يتم رفض مبلغ محاولة الدفع الصفري.
- لا يستطيع Flutter تحديد سعر المنتجات مباشرة.
- الخادم يعيد قراءة سعر المنتج وتوفره.

مثال:

| المبلغ | الوحدات الصغرى |
|---|---:|
| 250.00 EGP | 25000 |
| 4,000.00 EGP | 400000 |
| 10,000.00 EGP | 1000000 |

لا يوجد تحويل تلقائي للعملات في المسار الحالي. العملة مدعومة هنا بصورة مقيدة بـ EGP.

## 9.2 Idempotency

### إنشاء الطلب

[OrderCheckoutService.cs:26–55,169–190](C:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Application/Services/OrderCheckoutService.cs#L26)

- مفتاح إلزامي.
- الحد الأقصى 128 حرفًا.
- تخزين SHA-256 للمفتاح.
- الربط بالمستخدم.
- مقارنة بصمة الطلب.
- إعادة الطلب السابق عند تطابق المفتاح والبصمة.
- رفض اختلاف الطلب مع إعادة استخدام المفتاح.

### إنشاء محاولة الدفع

[PaymentService.cs:13–23](C:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Application/Services/PaymentService.cs#L13)

يعتمد المفتاح المخزن على:

```text
UserId + OrderId + ClientIdempotencyKey
```

ويتم استخدام بصمة ثابتة:

```text
FULL_ORDER_EGP_V1
```

### Stripe

[PaymentRepository.cs:53–58](C:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Infrastructure/Services/PaymentRepository.cs#L53)

[StripePaymentGateway.cs:85](C:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Infrastructure/Services/StripePaymentGateway.cs#L85)

يتم إنشاء مفتاح خاص بالمزود وتخزينه قبل إرسال الطلب إلى Stripe.

### الفجوة عند الدفع الجزئي

يجب أن تشمل البصمة المستقبلية:

- معرف الطلب.
- المبلغ بالوحدات الصغرى.
- العملة.
- نوع الدفع.
- القسط إن وجد.
- إصدار قواعد العملية.

إعادة استخدام نفس المفتاح مع مبلغ مختلف يجب أن تؤدي إلى `409 Conflict`.

## 9.3 Webhook Security

### التحقق الحالي

| عنصر الحماية | التقييم |
|---|---|
| استقبال الجسم الأصلي قبل تحليل JSON | جيد |
| اشتراط `Stripe-Signature` | جيد |
| تحديد حجم الطلب | جيد |
| Stripe SDK signature verification | جيد |
| التحقق من توافق API Version | جيد |
| رفض Live Mode | جيد لبيئة Sandbox |
| إعادة استعلام المزود | جيد |
| منع تكرار Event ID | جيد |
| منع تكرار Transaction Reference | جيد |
| إعادة معالجة الأحداث الفاشلة | غير مكتملة |
| حماية الحالات من النتائج الأقدم | تحتاج تحسينًا |
| إثبات هوية حساب المزود | غير مكتمل |

التحقق يستخدم:

`EventUtility.ConstructEvent`

داخل `StripePaymentGateway.cs:18–43`.

المتحكم يقرأ الجسم باستخدام `StreamReader` بترميز UTF-8، دون إعادة تسلسل كائن JSON قبل التحقق.

### الأحداث المدعومة فعليًا

| Event | المعالجة |
|---|---|
| `checkout.session.completed` | نعم |
| `checkout.session.expired` | نعم |
| `payment_intent.succeeded` | نعم |
| `payment_intent.payment_failed` | نعم |
| `payment_intent.processing` | نعم |
| `payment_intent.canceled` | غير موجود ضمن قائمة الأحداث المقبولة |
| `charge.refunded` | غير مدعوم |
| `refund.created` | غير مدعوم |
| `refund.updated` | غير مدعوم |
| `refund.failed` | غير مدعوم |
| أحداث Disputes | غير مدعومة |

المرجع: `PaymentService.cs:87–119`.

يمكن اكتشاف بعض حالات إلغاء المحاولة من خلال الاستعلام المباشر عن المزود، حتى مع غياب الحدث المخصص.

## 9.4 التعامل مع التزامن

| السيناريو | الحماية الحالية | النتيجة |
|---|---|---|
| طلبان بنفس المفتاح | Unique Index وFingerprint | جيدة |
| محاولتان لنفس الطلب | Serializable وقفل الطلب | جيدة للدفع الكامل |
| وصول Webhook نفسه مرتين | Unique Event ID | جيدة مع احتمال معالجة متزامنة |
| وصول تأكيدين لنفس PaymentIntent | Unique Provider Reference | جيدة |
| وصول تأكيد أثناء انتهاء الطلب | قفل الطلب وفحص الحالة | جيدة |
| وصول نتيجة مزود قديمة بعد نتيجة جديدة | لا توجد سياسة انتقال شاملة | خطر |
| دفعتان جزئيتان تتجاوزان الرصيد | لا يوجد Balance Allocation | غير مدعوم |
| تشغيل أكثر من عامل مصالحة | لا يوجد حجز موزع واضح للمحاولة | يحتاج تحسينًا |

تجدر الإشارة إلى أن منع تكرار إدخال سجل Webhook لا يمنع بالضرورة بدء أكثر من عملية معالجة للحدث نفسه أثناء كونه غير مكتمل.

## 9.5 هل يستطيع الطلب أن يصبح Paid دون دفع؟

لم أجد في مسارات التطبيق المدققة Endpoint عامًا يسمح للعميل بتغيير حالة الدفع إلى `Paid`.

المسار المالي الرئيسي يشترط:

- `PaymentIntent.Status == succeeded`
- عدم استخدام Live Mode.
- تطابق معرف المحاولة.
- تطابق مرجع PaymentIntent.
- `Session.PaymentStatus == paid`
- تطابق المبلغ المطلوب والمستلم.
- تطابق العملة.
- مطابقة إجمالي الطلب.
- فحص المعاملات السابقة.
- عدم تأكيد طلب ملغى أو منتهي الصلاحية.

الدليل: `PaymentRepository.cs:175–228`.

لكن لم يتم إثبات منع الكتابة الإدارية المباشرة في SQL، أو مراجعة الصلاحيات التشغيلية لجميع حسابات الخدمة.

## 9.6 Stripe Environment Safety

المرجع:

- [StripeConfigurationValidator.cs:7–25](C:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Infrastructure/Services/StripeConfigurationValidator.cs#L7)
- [Program.cs:214–257](C:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Api/Program.cs#L214)
- `PaymentService.cs:94,172–179`
- `checkout_repository.dart:154–179`

### إعدادات التحقق

| الإعداد | القاعدة الحالية |
|---|---|
| `Payments:Enabled` | مطلوب لتشغيل الدفع |
| `Payments:SchemaReady` | مطلوب عند تفعيل الدفع |
| `Payments:Provider` | Stripe أو Mock في Development بشروط |
| `Payments:SuccessUrl` | يجب أن يتضمن `{CHECKOUT_SESSION_ID}` |
| `Payments:CancelUrl` | مطلوب |
| `Payments:RequestTimeoutSeconds` | من 3 إلى 60 |
| `Payments:WebhookToleranceSeconds` | من 60 إلى 600 |
| `Payments:SessionLifetimeMinutes` | من 30 إلى 1440 |
| `Payments:ResolutionGraceMinutes` | من 0 إلى 60 |
| `Payments:ReconciliationIntervalSeconds` | من 10 إلى 3600 |
| `Payments:ReconciliationBatchSize` | من 1 إلى 200 |
| `Stripe:SecretKey` | Test Mode فقط |
| `Stripe:RestrictedKeyPermissionsConfirmed` | مطلوب عند استخدام Restricted Key |
| `Stripe:WebhookSecret` | Signing Secret بالشكل المطلوب |
| `Stripe:WebhookSecretRotationConfirmed` | يجب تأكيده |
| `Stripe:WebhookApiVersion` | يجب أن يتوافق مع SDK |

إصدار الحزمة الموجود:

`Stripe.net 53.2.0`

المرجع: [Shopify.Infrastructure.csproj:26](C:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Infrastructure/Shopify.Infrastructure.csproj#L26).

### الإعدادات الملتزم بها داخل المشروع

[appsettings.json:20–23](C:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Api/appsettings.json#L20)

| الإعداد | القيمة |
|---|---|
| Enabled | false |
| SchemaReady | false |
| Provider | Stripe |

هذه إعدادات الملف فقط. لم أتحقق من القيم الفعالة داخل العملية الجارية أو User Secrets.

### هل النظام يسمح بالدفع الحقيقي؟

**لا، وفق التنفيذ الحالي الطبيعي.**

توجد حواجز مستقلة:

1. `StripeConfigurationValidator` يقبل مفاتيح الاختبار.
2. `PaymentService` يرفض Webhook الحي.
3. `ValidateSession` يرفض Session الحية.
4. `PaymentRepository` يمنع التسوية الطبيعية للنتائج الحية.
5. Flutter يشترط `cs_test_`.

لا أوصي بإزالة هذه الشروط منفردة. يجب تصميم فصل صريح بين بيئات الدفع، وإثبات هوية الحساب والبيئة عند الإنشاء والتسوية والتخزين.

---

# 10. تغطية الاختبارات — Test Coverage Audit

## 10.1 الاختبارات الموجودة

| ملف الاختبار | التغطية |
|---|---|
| [OrderCheckoutServiceTests.cs:12–100](C:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Auth.Tests/OrderCheckoutServiceTests.cs#L12) | العملات وعروض الأسعار وتغير السعر وIdempotency |
| [SqlServerPaymentFoundationTests.cs:19–125](C:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Auth.Tests/SqlServerPaymentFoundationTests.cs#L19) | تزامن المحاولات والتسوية وتكرار النجاح |
| [SqlServerPaymentLifecycleTests.cs:21–253](C:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Auth.Tests/SqlServerPaymentLifecycleTests.cs#L21) | Webhooks والمصالحة والأخطاء والتزامن |
| [SqlServerCheckoutBusinessLogicTests.cs:64–374](C:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Auth.Tests/SqlServerCheckoutBusinessLogicTests.cs#L64) | حجز المخزون والإلغاء والانتهاء والتزامن |
| [StripeWebhookCompatibilityTests.cs:13–85](C:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Auth.Tests/StripeWebhookCompatibilityTests.cs#L13) | التوقيع والتلاعب والتوقيت وتوافق الإصدار |
| [StripeConfigurationValidationTests.cs:26–66](C:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Auth.Tests/StripeConfigurationValidationTests.cs#L26) | قيود المفاتيح وإعدادات Stripe |
| [CheckoutReturnHistoryTests.cs:12–36](C:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Auth.Tests/CheckoutReturnHistoryTests.cs#L12) | تطابق دليل Webhook مع المعاملة والمالك |
| [ApiSecurityTests.cs:18–24](C:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Auth.Tests/ApiSecurityTests.cs#L18) | رفض الوصول المجهول وWebhook غير الموقع |
| [checkout_repository_test.dart:124–218](C:/Users/yamim/Gearix/test/checkout_repository_test.dart#L124) | مفاتيح المحاولات وروابط Stripe وحالات العودة |
| [hosted_checkout_widget_test.dart:38–155](C:/Users/yamim/Gearix/test/hosted_checkout_widget_test.dart#L38) | رحلة Flutter باستخدام HTTP وهمي |
| [stripe_return_test.dart:17–60](C:/Users/yamim/Gearix/test/stripe_return_test.dart#L17) | صفحات العودة والمراجع غير الصحيحة |

## 10.2 التقييم الفعلي للتغطية

| السيناريو | التغطية الموجودة |
|---|---|
| نجاح الدفع الكامل ببيانات مزود اختبارية | موجود |
| تكرار طلب إنشاء الدفع | موجود |
| تكرار Webhook | موجود |
| Webhook بتوقيع غير صالح | موجود |
| Webhook بتاريخ قديم | موجود |
| اختلاف العملة أو المبلغ | موجود جزئيًا |
| فشل البطاقة داخل Session مفتوحة | موجود |
| انتهاء Session واستعادة المخزون | موجود |
| PaymentIntent قيد المعالجة عند انتهاء Session | موجود |
| Timeout ثم مصالحة | موجود |
| تزامن نجاح الدفع مع الإلغاء | موجود |
| تزامن نجاح الدفع مع انتهاء الحجز | موجود |
| نجاح دفع حقيقي عبر Stripe Sandbox | غير مثبت |
| Webhook Retry Worker | غير موجود |
| وصول نتيجة مزود أقدم بعد نجاح أحدث | غير مثبت |
| تكرار تسجيل نجاح بعد Refund | غير موجود |
| Partial payment | غير موجود |
| Multiple successful partial payments | غير موجود |
| Overpayment فعلي متعدد المحاولات | غير موجود |
| Refund كامل وجزئي | غير موجود |
| نجاح متأخر بعد إلغاء مكتمل مسبقًا | لم أجد اختبارًا مباشرًا كافيًا |
| تقسيط وجدولة | غير موجود |
| استعادة Checkout بعد إغلاق التبويب | غير مثبت |
| تشغيل أكثر من نسخة Backend | غير مثبت |

### ملاحظة مهمة حول اختبار Out-of-Order

الاختبار:

`FullWebhookProcessingIsIdempotentForDuplicateAndOutOfOrderDelivery`

في `SqlServerPaymentLifecycleTests.cs:21–43` يعيد تقديم أحداث مختلفة الترتيب بينما تظل حالة المزود المسترجعة هي حالة النجاح.

هذا اختبار مفيد، لكنه لا يثبت سلامة تطبيق نتيجة استعلام قديمة بعد تطبيق نتيجة أحدث بالتزامن.

### ملاحظة حول اختلاف العملة

اختبار `SqlServerPaymentLifecycleTests.cs:64–83` يتأكد من الوصول إلى `RequiresReview` ومن وجود معاملة مالية، لكنه لا يثبت أن `GetHistoryAsync` يستبعد تلك المعاملة من الرصيد المؤهل.

## 10.3 نتائج التنفيذ

لم أشغّل اختبارات في جلسة التدقيق الحالية، التزامًا بطلب عدم تعديل الملفات أو إنشاء بيانات أو تشغيل عمليات قد تؤثر على قاعدة البيانات.

بعض اختبارات SQL تقوم بإنشاء بيانات ثم حذفها، ومن ذلك:

`SqlServerPaymentFoundationTests.cs:50,74,125,150–162`.

نتائج Flutter السابقة البالغة 390 اختبارًا ناجحًا لا تمثل دليلًا على نجاح دورة Stripe الحقيقية.

## 10.4 خطة الاختبارات ذات الأولوية

### P0 — قبل أي توسع

1. نجاح المصالحة المباشرة دون وصول Webhook.
2. وصول Webhook بعد المصالحة المباشرة.
3. وصول نتيجة `Processing` قديمة بعد `Succeeded`.
4. سباق بين Webhook وعامل المصالحة.
5. إعادة تشغيل الخدمة بعد تسجيل الحدث وقبل تطبيقه.
6. عدم احتساب معاملات العملة المختلفة.
7. تعطيل `SchemaReady` مع وجود دفع نشط.
8. إثبات استعادة المخزون مرة واحدة.
9. وصول نجاح بعد انتهاء الطلب وإعادة المخزون.
10. إثبات عدم إعادة محاولة نهائية إلى حالة نشطة.
11. التحقق من تاريخ انتهاء Session الحقيقي.
12. نجاح Sandbox كامل مع مقارنة سجل المزود والدفتر والمخزون.

### P1 — قبل إطلاق الدفع الجزئي

1. دفعات 4,000 ثم 2,000 ثم 4,000.
2. طلب دفعة أكبر من الرصيد.
3. دفعتان متزامنتان تتجاوزان الرصيد.
4. إعادة استخدام المفتاح مع مبلغ مختلف.
5. محاولتان من تبويبين مختلفين.
6. فشل الدفعة الثانية دون فقد الأولى.
7. انتهاء Session جزئية.
8. منع الشحن قبل اكتمال السداد.
9. استرداد دفعة جزئية.
10. استرداد أكثر من القيمة المحصلة.
11. معالجة فروق التقريب.
12. إظهار Flutter للرصيد الصحيح دون مسح السلة مبكرًا.

### P2 — قبل التقسيط

- مجموع الأقساط يساوي الإجمالي.
- توزيع فروق التقريب.
- الأقساط المتأخرة.
- إعادة المحاولة.
- السداد المبكر.
- الاسترداد الجزئي.
- إلغاء الخطة.
- تعطل عامل الجدولة.
- عدم تحصيل القسط نفسه مرتين.
- استعادة حالة الخطة بعد إعادة تشغيل الخدمة.

---

# 11. المعمارية المقترحة وخطة التنفيذ

## 11.1 المعمارية المقترحة

```mermaid
flowchart TD
    A[Flutter Checkout and Order Payments]
    B[PaymentsController]
    C[PaymentService]
    D[PaymentAllocationService]
    E[OrderPaymentBalanceCalculator]
    F[PaymentSettlementService]
    G[PaymentRepository]
    H[StripePaymentGateway]
    I[(SQL Server)]
    J[Webhook Inbox Worker]
    K[Payment Reconciliation Worker]
    L[RefundService]
    M[InstallmentService]
    N[Installment Scheduler]
    O[Inventory Reservation Policy]

    A --> B
    B --> C
    C --> D
    D --> E
    C --> H
    C --> G
    G --> I

    H --> F
    J --> F
    K --> F
    F --> E
    F --> G
    F --> O

    L --> H
    L --> F

    M --> D
    N --> M
    M --> G
```

## 11.2 المكونات التي ينبغي الاحتفاظ بها

| المكوّن | القرار |
|---|---|
| `ApiClient` | إعادة الاستخدام |
| JWT Authentication | إعادة الاستخدام |
| `OrdersController` | إعادة الاستخدام |
| `OrderCheckoutService` | الاحتفاظ مع تحسين حدود الدفع |
| `PaymentAttempt` | التوسيع |
| `PaymentTransaction` | التوسيع والحماية |
| `PaymentWebhookEvent` | استكمال Inbox |
| `IPaymentGateway` | التوسيع |
| `StripePaymentGateway` | إعادة الاستخدام |
| `PaymentService` | تقسيم المسؤوليات تدريجيًا |
| `PaymentRepository` | الاحتفاظ بآليات الأقفال وفصل سياسات التسوية |
| `PaymentReconciliationService` | التطوير |
| `CheckoutRepository` | تطوير الاسترداد والتحقق |
| My Orders | التوسيع لعرض الرصيد وسجل الدفعات |

## 11.3 المكونات الجديدة المقترحة

| المكوّن | المسؤولية |
|---|---|
| `OrderPaymentBalanceCalculator` | مصدر موحد للأرصدة |
| `PaymentAllocationService` | اعتماد المبلغ المطلوب وحجزه ماليًا |
| `PaymentSettlementService` | تطبيق التسوية والتحقق من انتقال الحالات |
| `PaymentStateMachine` | منع التراجعات غير القانونية للحالات |
| `PaymentWebhookRetryService` | معالجة الأحداث المعلقة |
| `RefundService` | إدارة الاستردادات |
| `InventoryReservationPolicy` | تحديد سياسة الحجز للمدفوعات المتعددة |
| `InstallmentService` | إنشاء وإدارة الخطط |
| `InstallmentScheduler` | الاستحقاقات والتذكيرات عند الحاجة |

لا أوصي حاليًا بتحويل هذه المكونات إلى Microservices منفصلة. يمكن تنفيذها داخل الـ Backend الحالي مع حدود واضحة للمسؤوليات.

---

## 11.4 المرحلة الأولى — إصلاح مشكلات الدفع الحالية

**الأولوية: P0**

### النطاق

- إصلاح `ExpiresAtUtc`.
- توحيد تعريف نجاح الدفع.
- تأمين `SchemaReady`.
- تقوية التحقق من ارتباط Stripe.
- منع تراجع الحالات النهائية.
- معالجة Webhooks العالقة.
- إصلاح رصيد العملات المختلفة.
- تحسين استعادة مسودات Flutter.

### الملفات المتوقعة

- `PaymentService.cs`
- `PaymentContracts.cs`
- `PaymentRepository.cs`
- `OrderCheckoutRepository.cs`
- `StripePaymentGateway.cs`
- `PaymentReconciliationService.cs`
- `checkout_repository.dart`
- `stripe_return_screen.dart`

### قاعدة البيانات

قد تحتاج حقول انتهاء Session ومعلومات المعالجة وإثبات التسوية إلى Migration إضافية بعد مراجعة منفصلة.

### المخاطر

تغيير سلوك المصالحة أو انتهاء الحجز للمحاولات الموجودة.

### شروط القبول

- نجاح دفعة Sandbox كاملة.
- تسجيل معاملة واحدة فقط.
- عدم ازدواج خصم المخزون.
- استحالة اعتبار المعاملة غير المطابقة رصيدًا مؤهلًا.
- توافق Flutter والخادم بشأن نتيجة الدفع.
- نجاح اختبارات السباقات وإعادة التشغيل.

---

## 11.5 المرحلة الثانية — تجهيز Backend لتعدد الدفعات

### النطاق

- إنشاء حساب موحد للرصيد.
- إضافة Payment Allocation.
- تعميم بصمة الطلب.
- فصل المبلغ المصرح به للمحاولة عن إجمالي الطلب.
- تحديد قواعد التزامن.
- تصميم الاستردادات وربطها بالمعاملة الأصلية.

### الملفات المتوقعة

- `PaymentContracts.cs`
- `PaymentService.cs`
- `PaymentRepository.cs`
- `PaymentAttempt.cs`
- `PaymentTransaction.cs`
- `OrderCheckoutRepository.cs`
- `AppDbContext.cs`

### قاعدة البيانات

- حقول نوع الدفع.
- تخصيص الدفعات.
- قيود الاستردادات.
- سجل انتقالات الحالات.
- فهارس حماية المحاولات النشطة إذا تقررت سياسة المحاولة الواحدة.

### التبعيات

إكمال المرحلة الأولى وتحديد سياسة الحجز والإلغاء.

### شروط القبول

- حساب الأرصدة من مصدر موحد.
- منع تجاوز المبلغ القابل للتحصيل.
- الحفاظ على المعاملات التاريخية.
- استمرار عمل الدفع الكامل الحالي.

---

## 11.6 المرحلة الثالثة — الدفع الجزئي بواسطة العميل

### النطاق

تقديم خيار دفعة جزئية عبر عقد API واضح يدعم مبلغًا بالوحدات الصغرى.

يمكن الاحتفاظ بمسار الدفع الكامل الحالي للتوافق، وإضافة عقد مخصص للدفع الجزئي أو إصدار جديد من العقد بعد اعتماد تصميمه.

### الملفات المتوقعة

- `PaymentsController.cs`
- `PaymentService.cs`
- `PaymentContracts.cs`
- `PaymentRepository.cs`
- `PaymentAllocationService`
- `PaymentSettlementService`

### قاعدة البيانات

استخدام نموذج التخصيص المالي من المرحلة السابقة.

### المخاطر

- التحصيل الزائد.
- إعادة استخدام المفاتيح بصورة غير سليمة.
- تأكيد الطلب قبل تغطية الإجمالي.
- بقاء الحجوزات بلا نهاية.

### شروط القبول

إتمام سيناريو 10,000 EGP بدفعات 4,000 و2,000 و4,000، مع تأكيد الطلب فقط بعد اكتمال الرصيد.

---

## 11.7 المرحلة الرابعة — Flutter Partial Payments

### النطاق

- عرض إجمالي الطلب.
- عرض المدفوع المؤكد.
- عرض الرصيد المتبقي.
- إدخال مبلغ الدفعة المسموح بها.
- عرض تاريخ الدفعات.
- دعم استئناف طلب موجود.
- فصل حالة نجاح الدفعة عن اكتمال سداد الطلب.

### الملفات المتوقعة

- `checkout_repository.dart`
- `checkout_screen.dart`
- `stripe_return_screen.dart`
- `orders_repository.dart`
- `order_summary.dart`
- `orders_screen.dart`
- `order_details_screen.dart`
- ملفات الترجمة.

### قاعدة البيانات

لا ينبغي أن تتطلب الواجهة تغييرات إضافية على المخطط إذا كانت عقود المرحلة السابقة مكتملة.

### شروط القبول

- دعم العربية والإنجليزية.
- الحفاظ على ملكية الطلب.
- عدم فقد المدفوعات عند إغلاق المتصفح.
- عدم استخدام رصيد محسوب محليًا كمرجع للتحصيل.
- عدم عرض `Paid` قبل تأكيد الخادم.
- منع تكرار الدفع نتيجة الضغط المتكرر.

---

## 11.8 المرحلة الخامسة — التقسيط

### النطاق

- إنشاء خطط التقسيط.
- إنشاء الجداول الزمنية.
- إدارة المدفوعات المستحقة.
- التذكيرات.
- التأخر والتسوية.
- الاستردادات.
- شاشة العميل.
- المتابعة الإدارية.

### قاعدة البيانات

- `InstallmentPlans`
- `Installments`
- `PaymentAllocations`
- `InstallmentPlanEvents`

### التبعيات

- إكمال الدفع الجزئي.
- اعتماد سياسة التمويل.
- اعتماد شروط التسليم والاسترداد.
- التحقق من دعم المزود للمنتج المالي المطلوب.

### شروط القبول

- مجموع الأقساط يطابق المبلغ المستحق.
- كل تحصيل مرتبط بقسط أو تخصيص معروف.
- منع التحصيل المزدوج.
- إغلاق الخطة فقط بعد التسوية الكاملة وفق شروطها.

---

## 11.9 المرحلة السادسة — الاختبارات والتحقق الأمني

### النطاق

- Unit Tests.
- Contract Tests.
- SQL Server Integration Tests معزولة.
- Stripe Sandbox E2E.
- Webhook Replay Tests داخل بيئة اختبار.
- Concurrency Tests.
- اختبار توقف الخدمات واستعادة الحالة.
- اختبار تعدد الأجهزة والتبويبات.
- Financial invariant tests.

### شروط القبول

- عدم وجود معاملات مالية مكررة.
- عدم وجود رصيد غير مفسر.
- عدم وجود اختلاف عملات محتسب كرصيد.
- عدم وجود حجز مخزون غير قابل للتفسير.
- عدم وجود نتائج HIGH أو CRITICAL غير معالجة.

ينبغي كتابة اختبارات كل مرحلة أثناء تنفيذها، ثم إجراء مراجعة شاملة في هذه المرحلة.

---

## 11.10 المرحلة السابعة — Production Readiness

### النطاق

- فصل Sandbox وLive.
- عزل حسابات المزود.
- تهيئة أسرار الإنتاج بصورة آمنة.
- اعتماد HTTPS وروابط العودة الرسمية.
- إدارة مفاتيح Data Protection بين نسخ الخدمة.
- تدقيق تسجيل البيانات الحساسة.
- إعداد مراقبة مالية وتنبيهات.
- إجراءات الاسترداد والمراجعة اليدوية.
- مراجعة الصلاحيات الفعلية لقاعدة البيانات.
- إجراءات النسخ الاحتياطي والاستعادة.
- التحقق من أهلية العملة وحساب Stripe.
- اعتماد شروط الاستخدام والتقسيط والضرائب.

### شروط القبول

لا يتم تمكين Live Mode حتى:

- إثبات نجاح Sandbox كامل.
- تطبيق سياسة فصل البيئات.
- إغلاق المخاطر المرتفعة.
- إثبات سلامة الاستردادات.
- إثبات تسوية الدفعات المتكررة.
- اعتماد عملية التشغيل والمراجعة المالية.

---

# 12. القرار المعماري النهائي

## السؤال الأول: هل يستحق النظام الحالي التطوير؟

**نعم.**

يوجد أساس قوي يستحق الاحتفاظ به، خصوصًا فصل الطبقات، وسجل المعاملات، والمفاتيح الفريدة، وحجز المخزون، والتوقيع، والمصالحة.

إعادة بناء هذه العناصر ستضيف تكلفة ومخاطر غير ضرورية.

## السؤال الثاني: هل نعيد هيكلة الخدمات أم ننشئ خدمات جديدة؟

**الاثنان بصورة محدودة ومدروسة.**

يجب تخفيف المسؤوليات الموجودة داخل `PaymentRepository` و`PaymentService`، مع إضافة خدمات متخصصة للحساب المالي والتخصيص والتسوية والاستردادات.

## السؤال الثالث: هل يمكن إضافة Partial Payments دون إعادة بناء Stripe؟

**نعم.**

يمكن الاستفادة من `StripePaymentGateway` الحالي لإنشاء Session مستقلة لكل مبلغ معتمد.

التغيير الرئيسي مطلوب في قواعد Gearix الداخلية المتعلقة باعتماد المبلغ، والرصيد، والتخصيص، والمصالحة، والواجهة.

## السؤال الرابع: هل يستخدم التقسيط PaymentAttempt نفسه؟

**نعم، لتمثيل محاولات التحصيل.**

ويجب إنشاء نموذج مستقل لتمثيل خطة التقسيط والاستحقاقات والتخصيصات.

## السؤال الخامس: ما الذي يجب إصلاحه أولًا؟

بالترتيب:

1. توحيد إثبات التسوية بين Flutter والخادم.
2. حماية الحجوزات عند تعطل إعدادات الدفع.
3. منع خلط العملات والمعاملات غير المؤهلة.
4. منع تراجع حالات الدفع النهائية.
5. استكمال Webhook Retry.
6. إصلاح `ExpiresAtUtc`.
7. تحسين استعادة Checkout.
8. تصميم Refund.
9. إثبات نجاح دورة Sandbox كاملة.

## السؤال السادس: ما التسلسل الأكثر أمانًا؟

```text
Stabilize Full Payments
          ↓
Verified Sandbox Purchase
          ↓
Unified Financial Balance
          ↓
Refund Foundation
          ↓
Multiple Payment Attempts
          ↓
Customer-Initiated Partial Payments
          ↓
Flutter Partial Payment UX
          ↓
Installment Domain
          ↓
Production Security Review
```

## السؤال السابع: ما موانع الإنتاج؟

| المانع | الحالة |
|---|---|
| دعم Stripe Live Mode | محظور بالكود الحالي |
| نجاح Sandbox End-to-End مثبت | غير متحقق |
| معالجة Webhooks الفاشلة | غير مكتملة |
| الاستردادات | غير مكتملة |
| سلامة الأرصدة متعددة العملات | تحتاج إصلاحًا |
| اتساق Flutter وBackend | يحتاج إصلاحًا |
| مراقبة حالات NeedsReview | غير مكتملة |
| مراجعة الصلاحيات التشغيلية | غير متحققة |
| مطابقة قاعدة البيانات المنشورة للمخطط | غير متحققة |
| سجل حركات المخزون المستقل | غير موجود |
| دعم الدفع عبر تطبيقات الهاتف | غير مكتمل |
| سياسة الضرائب الإنتاجية | تدعم حاليًا معدلًا صفريًا في تحقق التشغيل |
| سياسة التقسيط والتمويل | غير معتمدة |
| المراقبة المالية والاستجابة للحوادث | تحتاج استكمالًا |

---

# 13. التقييم الرقمي النهائي

هذه الدرجات تقدير هندسي موزون استنادًا إلى الأدلة المتاحة. لا تمثل شهادة امتثال أو نتيجة اختبار اختراق أو إثباتًا لنجاح معاملات حقيقية.

## A. Overall System Readiness

# **62 / 100**

| العنصر | المحقق | الحد الأقصى |
|---|---:|---:|
| المعمارية وفصل الطبقات | 17 | 20 |
| الطلبات والمخزون | 15 | 20 |
| الدفع والتسوية | 12 | 20 |
| تكامل Flutter | 10 | 15 |
| الاختبارات والإثبات التشغيلي | 6 | 15 |
| التشغيل والاسترداد والمراقبة | 2 | 10 |
| **الإجمالي** | **62** | **100** |

الأساس البرمجي جيد، لكن الفجوات التشغيلية والمالية تمنع اعتبار النظام جاهزًا بالكامل.

## B. Payment Security Readiness

# **67 / 100**

| العنصر | المحقق | الحد الأقصى |
|---|---:|---:|
| المصادقة وملكية الطلب | 14 | 15 |
| سلامة المبلغ والتسعير | 14 | 15 |
| Idempotency والتزامن | 14 | 20 |
| توقيع Webhooks والتحقق من المزود | 13 | 20 |
| سلامة الدفتر المالي والاستردادات | 6 | 15 |
| عزل البيئات والمراقبة والاسترداد | 6 | 15 |
| **الإجمالي** | **67** | **100** |

النظام يحتوي على ضوابط أمنية حقيقية، لكن سلامة الأرصدة والمصالحة وإدارة الحالات الاستثنائية لا تزال تحتاج أعمالًا جوهرية.

## C. Partial Payment Readiness

# **35 / 100**

| العنصر | المحقق | الحد الأقصى |
|---|---:|---:|
| نموذج المحاولات والمعاملات | 16 | 20 |
| حساب الرصيد | 9 | 15 |
| اعتماد مبلغ جزئي | 0 | 15 |
| تسوية عدة دفعات | 4 | 15 |
| التزامن وتخصيص الرصيد | 4 | 15 |
| تجربة العميل | 2 | 10 |
| اختبارات الدفع الجزئي | 0 | 10 |
| **الإجمالي** | **35** | **100** |

توجد بنية قابلة للتوسيع، لكن رحلة الدفع الجزئي الفعلية غير مدعومة.

## D. Installment Readiness

# **12 / 100**

| العنصر | المحقق | الحد الأقصى |
|---|---:|---:|
| مكونات الدفع القابلة لإعادة الاستخدام | 10 | 20 |
| نموذج خطط التقسيط | 0 | 20 |
| الجدولة والاستحقاقات | 0 | 15 |
| التحصيل وإعادة المحاولة | 0 | 15 |
| واجهة الخيارات الأولية | 2 | 10 |
| الاستردادات وإدارة المخاطر | 0 | 10 |
| الاختبارات والمراقبة | 0 | 10 |
| **الإجمالي** | **12** | **100** |

وجود خيارات مرئية للتقسيط داخل بعض نماذج Flutter لا يعادل وجود نظام تقسيط مالي.

---

## E. Production Deployment Readiness

# 🔴 NOT READY

| التقييم النهائي | النتيجة |
|---|---:|
| Overall System Readiness | **62%** |
| Payment Security Readiness | **67%** |
| Partial Payment Readiness | **35%** |
| Installment Readiness | **12%** |
| Production Deployment | **NOT READY** |

---

# الخلاصة النهائية

**Gearix يمتلك نظام دفع كامل قابلًا للتطوير، لكنه يحتاج إلى تثبيت سلامة التسوية المالية قبل إضافة الدفع الجزئي والتقسيط.**

أفضل استثمار هندسي في المرحلة المقبلة هو تنفيذ **Payment Foundation Hardening**، مع الاحتفاظ ببوابة Stripe الحالية وتحسين الدفتر المالي والمصالحة وإدارة المخزون.

إضافة حقل `amount` إلى API الحالي وحدها ستؤدي إلى تعارض مع شروط إنشاء المحاولة والتحقق من نجاح الدفع وحساب الأرصدة وتأكيد الطلب ومعالجة Flutter.

أوصي بإغلاق تلك الفجوات أولًا، وإثبات نجاح دفعة Sandbox واحدة بصورة كاملة، ثم الانتقال إلى بنية متعددة الدفعات ذات رصيد مالي موحد.

---

**إقرار سلامة التدقيق:** لم يتم تعديل أي ملف أو إعداد أو سجل في قاعدة البيانات، ولم يتم إنشاء Migration أو Order أو PaymentAttempt أو Stripe Session أو Refund، ولم يتم استدعاء Stripe API أو الوصول إلى قاعدة بيانات الإنتاج. اقتصر العمل على قراءة المصدر ومراجعة الاختبارات والرجوع إلى الوثائق العامة الرسمية للمزود.