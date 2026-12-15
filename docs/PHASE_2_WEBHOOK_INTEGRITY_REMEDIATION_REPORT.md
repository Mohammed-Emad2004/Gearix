# تقرير علاج سلامة Webhook — C1 و C3 و C4

**الحالة النهائية: COMPLETE**

## الملخص

عالج هذا التقرير ثلاثة اختبارات دورة حياة دفع فاشلة على SQL Server:

- **C1 (ترتيب الأحداث خارج التسلسل):** كان `StripePaymentReferenceValidator.Event` يرفض الحدث الأقدم لأن حالته المعلنة لا تتطابق مع حالة الكائن المسترجَع لاحقًا، فهرب استثناء `PaymentWebhookReviewException` من مسار المعالجة المباشرة. فُصل التحقق إلى "الهوية" و"اقتران الحالة"، وأُضيف سياسة استئناس صريح: الحدث الأقدم الموثّق يُعتمد كقديم (stale) وينتهي `Processed` مرتبطًا بالمحاولة عند اكتمال استئناسه فقط عندما تؤكد الحالة المرجعية للمزود نجاح الدفع المُسوّى محليًا وكل معرّف ومبلغ وعملة مطابق؛ وإلا فالتناقض يذهب إلى `NeedsReview`.
- **C3 (مطابقة المبلغ أو العملة):** تُرفض النزاعات المالية الآن عبر مسار مراجعة مترابط: `MarkAttemptUnknownAsync("ReferenceMismatch")` داخل معاملة ذرية ينقل المحاولة والطلب إلى حالة مراجعة معًا، ثم يُرمى `PaymentWebhookReviewException` حاملًا معرّف المحاولة المُثبت. عامل `PaymentWebhookRetryService` يلتقط الاستثناء وينهي الحدث `NeedsReview` مرتبطًا بالمحاولة دون حلقة إعادة محاولة. الحدث الذي هويته غير مُثبتة يبقى غير مرتبط.
- **C4 (بيانات الارتباط):** تُحفظ الآن `VerifiedPaymentAttemptId` و`VerifiedOrderId` و`VerifiedIntentReference` المأخوذة من الحدث الموقّع في `PaymentWebhookEvent` كأدلة ارتباط فقط (بلا foreign key)، وتُتحقق ضد الكائن المسترجَع من المزود والمحاولة المحلية قبل أي ارتباط، ويرفض أي تعارض في المعرّفات. أُنشئ ترحيل EF Core `20261214184256_AddWebhookCorrelationMetadata` وطُبّق على قاعدة الاختبار المعزولة فقط عبر سكربت idempotent يحاكي `init-database.ps1`.

نجح بناء Release بصفر تحذيرات وصفر أخطاء، واجتازت الاختبارات الثلاثة فرديًا، ودورة الحياة الكاملة 25/25، و`SqlServerWebhookRecoveryTests` 3/3، و`SqlServerWebhookInboxTests` 1/1، و`PaymentWebhookRetryPolicyTests` 8/8، و`git diff --check` بدون أخطاء. المشروع بالكامل: 226 ناجح / 0 فاشل.

## تدفق العطل والسبب الجذري

الاختبارات الثلاثة كانت تفشل بنفس الطريقة: استثناء `PaymentWebhookReviewException` يهرب من مساعد الاستدعاء المباشر `ProcessPersistedWebhookAsync` بدل أن يُنهى الحدث `NeedsReview` كما يفعل العامل الإنتاجي:

1. **C1 (`FullWebhookProcessingIsIdempotentForDuplicateAndOutOfOrderDelivery`):** بعد تسوية `payment_intent.succeeded`، يصل `payment_intent.processing` الأقدم. الكائن المسترجَع `succeeded` بالفعل، فيفشل اقتران الحالة داخل `Event` عند `PaymentService.cs` ويرمى `ReferenceMismatch` دون سياسة استئناس.
2. **C3 (`LiveWebhookIsRejectedAndSuccessfulAmountOrCurrencyMismatchNeedsReview`):** المبلغ المستلم9999 مقابل محاولة بمبلغ 10000 (أو عملة USD مقابل EGP) كان يُرفض كـ`CorrelationMismatch` عام دون نقل ذري للمحاولة والطلب إلى مراجعة، والاستثناء يهرب من المساعد.
3. **C4 (`AmbiguousEventAndMismatchedReuseCannotSettle`):** حدث بمعرّف محاولة متعارض كان يرفض عند `SessionIntentMismatch` متأخرًا دون تحقق من بيانات الارتباط المحفوظة، والاستثناء يهرب قبل أن يُنهى الحدث `NeedsReview` غير مرتبط.

## التغييرات

### في `Shopify.Domain/Entities/PaymentWebhookEvent.cs`

- أُضيفت ثلاثة أعمدة قابلة للإلغاء: `VerifiedPaymentAttemptId` (Guid?)، و`VerifiedOrderId` (int?)، و`VerifiedIntentReference` (string?). بلا foreign key وبلا مخزن للحمّ الخام أو الأسرار: هذه أرقام ومراجع فقط تُستخدم كدليل ارتباط يُتحقق منه لاحقًا.

### في `Shopify.Infrastructure/Persistence/AppDbContext.cs`

- إعداد `HasMaxLength(128)` لـ`VerifiedIntentReference`. لا يُضاف أي ارتباط خارجي للأعمدة الجديدة.

### في `Shopify.Infrastructure/Migrations/` (جديد)

- `20261214184256_AddWebhookCorrelationMetadata.cs` + `Designer.cs` + تحديث `AppDbContextModelSnapshot.cs`: ثلاثة أعمدة nullable فقط، و`Down` يحذف الأعمدة ولا يحذف جدولًا.
- أُنشئ عبر `dotnet ef migrations add` مع مشروع التصميم في `Shopify.Infrastructure` (`DevelopmentDbContextFactory` الذي يمنع الاتصال بقواعد البيانات ولا يشغّل عمالًا)؛ كان مشروع Api مقفلًا بخادم تطوير محلي قائم ولم يُمس.
- **طُبّق على قاعدة الاختبار `GearixCheckoutIntegrationTest` فقط** عبر توليد سكربت `--idempotent` وتنفيذه بمحاكاة حرفي لوظائف `scripts/windows/init-database.ps1` (فحص هوية قاعدة البيانات قبل وبعد كل دفعة، ورفض أي سكربت يغيّر الهدف أو يحوي CREATE/DROP DATABASE أو RESTORE/BACKUP). لم تُتصل أي قاعدة إنتاجية ولم يُشغّل أي دفع.

### في `Shopify.Application/Services/StripePaymentReferenceValidator.cs`

- فُصل `Event` إلى `Identity` (هل يخص هذا الحدث هذه المحاولة؟ دون أي كلام عن الحالة) و`Event` (الهوية + اقتران الحالة المعلنة مع حالة الكائن وقت المعالجة). هذا يسمح باعتراف الحدث الأقدم بنفسه كهوية صحيحة دون التساهل في التحقق المالي.

### في `Shopify.Application/Services/PaymentContracts.cs`

- `WebhookEventClaim` يحمل الآن `VerifiedPaymentAttemptId`/`VerifiedOrderId`/`VerifiedIntentReference` (بارامترين اختياريين لاحقين حتى لا ينكسر أي منشئ قائم).
- `PaymentWebhookReviewException` خاصية `PaymentAttemptId` قابلة للضبط: تُملأ فقط عندما أُثبت ارتباط الحدث بمحاولة بعينها قبل اكتشاف التناقض؛ بدونها يبقى الحدث غير مرتبط.

### في `Shopify.Application/Services/PaymentService.cs` (`ProcessWebhookEventAsync`)

- **C4:** بعد جلب كائن المزود وقبل أي بحث محلي: `ValidateMetadataAgainstResource` يرفض `MetadataAttemptConflict`/`MetadataOrderConflict`/`MetadataReferenceConflict` عند تعارض البيانات المحفوظة مع الكائن المسترجَع، ثم `ValidateMetadataAgainstAttempt` يعيد التحقق بعد إيجاد المحاولة. `Guid.Empty` يُعامل كغياب (ليس معرّفًاreachable). البيانات الغائبة ليست تعارضًا: الارتباط يثبته الكائن المرجعي والمحاولة المحلية.
- **C3:** فحصا المبلغ والعملة على الكائن المسترجَع (جنسا `session` و`intent`) قبل أي استكمال: عند إثبات الهوية فقط يُنفَّذ `CorrelatedReviewAsync` الذي يستدعي `MarkAttemptUnknownAsync(..., "ReferenceMismatch", ...)` (معاملة ذرية تنقل المحاولة إلى `NeedsReview` والطلب إلى `RequiresReview` معًا) ثم يرمي الاستثناء حاملًا `PaymentAttemptId`. وفي النهاية، فشل اقتران الحالة مع هوية مثبتة يعطي `ProviderAmountMismatch` (إذا كان الإعلان نجاحًا بمبلغ غير مطابق) أو `ProviderStateMismatch`.
- **C1:** بعد فشل `Event`: `IsStaleAfterConfirmedSuccess` — المحاولة `Succeeded` + نوع الحدث ليس حدث نجاح + `Identity` مطابق + `ProviderConfirmsSuccess` (النيّنت والجلسة المسترجَعان كلاهما يؤكدان النجاح بمطابقة كاملة للمبلغ والعملة والمعرّفات والحالة `succeeded`/`complete`/`paid`). عندئذ `CompleteClaimAsync(Processed, attempt.Id, "StaleProviderEvent")` وإعادة الحالة؛ لا ينشأ أي انتقال مالي. أي تناقض أقل من ذلك يذهب إلى مراجعة مترابطة أو غير مرتبطة بحسب إثبات الهوية.
- `ProcessWebhookEventAsync` لا يبتلع أي استثناء: كل فشل إما retry أو review أو lease-lost كما كان.

### في `Shopify.Api/Services/PaymentWebhookRetryService.cs`

- `FinishAsync` أصبح يستقبل `attemptId` صراحة. مسار التقاط `PaymentWebhookReviewException` يُنهي `NeedsReview` بالفئة الآمنة ورابط `claim.PaymentAttemptId ?? ex.PaymentAttemptId`: مراجعة مترابطة تُربط بمحاولة مُثبتة، ودليل مبهم يُبقي الرابط الحالي (طبيعيًا null) للفرز اليدوي. مسار Retry/Exhausted كما كان. لا إعادة محاولة لأحداث المراجعة.

### في `Shopify.Infrastructure/Services/PaymentRepository.cs`

- `RegisterWebhookEventAsync` يحفظ البيانات الثلاث الموثقة في الأعمدة الجديدة (الرابط الرئيسي يبقى null حتى يُثبت المعالجة).
- كشف تعارض التكرار وسِع ليشمل تعارض البيانات المحفوظة مع الواردة (اختلاف النوع أو المرجع أو أي معرّف حاضر في الطرفين)؛ غياب البيانات على السجلات القديمة لا يرفض إعادة حدث مطابق.
- إسقاطات `ClaimDueAsync` و`ClaimEventAsync` تُمرّر البيانات الثلاث إلى `WebhookEventClaim`.

### في `Shopify.Auth.Tests/SqlServerPaymentLifecycleTests.cs`

- **C1:** اختبار التسليم المكرر/خارج التسلسل تحوّل من مجرد تغيير نتائج إلى تحقق صريح من السياسة: الحدث الأقدم `Processed` بـ`SafeDiagnosticCode = "StaleProviderEvent"`، مرتبط بـ`AttemptId`، `ProcessingAttempts = 1` (بلا حلقة إعادة)، و`ProcessedAtUtc` مملوء، مع بقاء المحاولة `Succeeded` وعملة واحدة ومخزون3.
- **C1 جديد:** `OutOfOrderEventWithoutProviderConfirmationNeedsReviewAndNeverRegressesSuccess` — بعد التسوية يصل حدث أقدم وهيئة المزود لم تعد تؤكد النجاح: الحدث ينتهي `NeedsReview` مرتبطًا بالمحاولة بفئة `ProviderStateMismatch`، والنجاح المؤكَّد لا ينعكس ولا يُكرَّر ولا يُحرَّر مخزون (و`gateway.CreateCalls == 0` أي لا استبدال جلسة).
- **C3:** الاختبار يميّز الآن ثلاث طبقات: (1) استثناء مرمى من الخدمة مباشرة (`ClaimExpectingReviewAsync`) مع تحقق الفئة و`PaymentAttemptId` وانتقال المحاولة/الطلب ذرّيًا إلى المراجعة وبقاء الحدث `Processing`؛ (2) العامل الحقيقي `PaymentWebhookRetryService` يلتقط وينهي `NeedsReview` مرتبطًا بفئة مطابقة و`ProcessingAttempts = 1` بلا إعادة محاولة؛ (3) الحالة المخزَّنة النهائية: `NeedsReview`/`RequiresReview` بلا معاملة مالية بلا إطلاق مخزون.
- **C4:** اختبار الحدث الملتبس يستخدم العامل الحقيقي للإنهاء وتحقق أن الرابط null مع بقاء البيانات الثلاث محفوظة كدليل وفئة `MetadataAttemptConflict`.
- **C4 جديد (1):** `ConflictingOrderMetadataOnSignedEventIsRejectedAndRetainedAsEvidence` — تعارض معرّف الطلب يُرفض قبل أي ارتباط، الحدث غير مرتبط وبياناته محفوظة، ولا تسوية ولا إطلاق ولا تخمين حالة محاولة.
- **C4 جديد (2):** `MissingCorrelationMetadataStillSettlesWhenProviderResourceMatches` — غياب البيانات ليس تعارضًا: التسليم الصارم لا يرمي، والحدث ينتهي `Processed` مرتبطًا بالمعرّف الذي أثبته الكائن المرجعي.
- مساعدان جديدان: `ClaimExpectingReviewAsync` (استثناء مرمى من الخدمة) و`ProcessWithRealWorkerAsync` (يشغّل `PaymentWebhookRetryService` الحقيقية بسجل DI حقيقي على قاعدة الاختبار حتى تصل الحالة ثم يوقفها). و`DeliverWebhookToReviewAsync` تُحاذي قاعدة ربط العامل `claim.PaymentAttemptId ?? review.PaymentAttemptId`.

### في `Shopify.Auth.Tests/SqlServerMigrationVerificationTests.cs`

- قائمة الترحيلات المتوقعة تضم الترحيل الجديد (الأربعة بالترتيب الزمني).
- حارس رولباك: سكربت `Down` للترحيل الجديد يحوي `DROP COLUMN` ولا يحوي `DROP TABLE`.
- تحقق مخطط: الأعمدة الثلاثة موجودة في `PaymentWebhookEvents` وعدد الـforeign keys عليها صفر.

## التحقق المنفذ

| الأمر | النتيجة الفعلية |
|---|---|
| `dotnet build Shopify-Backend-API\Shopify.sln -c Release` | PASS — صفر تحذيرات وصفر أخطاء |
| `dotnet test ... --filter "FullyQualifiedName~FullWebhookProcessingIsIdempotentForDuplicateAndOutOfOrderDelivery"` | PASS — 1/1 (كانت FAIL) |
| `dotnet test ... --filter "FullyQualifiedName~LiveWebhookIsRejectedAndSuccessfulAmountOrCurrencyMismatchNeedsReview"` | PASS — 1/1 (كانت FAIL) |
| `dotnet test ... --filter "FullyQualifiedName~AmbiguousEventAndMismatchedReuseCannotSettle"` | PASS — 1/1 (كانت FAIL) |
| `dotnet test ... --filter "FullyQualifiedName~SqlServerPaymentLifecycleTests"` | PASS — 25 passed / 0 failed (الخط الأساس كان 19/3) |
| `dotnet test ... --filter "FullyQualifiedName~SqlServerWebhookRecoveryTests"` | PASS — 3 passed / 0 failed |
| `dotnet test ... --filter "FullyQualifiedName~SqlServerWebhookInboxTests"` | PASS — 1 passed / 0 failed |
| `dotnet test ... --filter "FullyQualifiedName~PaymentWebhookRetryPolicyTests"` | PASS — 8 passed / 0 failed |
| `git diff --check` | PASS — بدون أخطاء whitespace؛ تنبيه LF/CRLF واحد لملف Flutter سابق التعديل وغير متعلق بالمهمة |
| اختبارات إضافية: `SqlServerMigrationVerificationTests` + `CheckoutModelSnapshotTests` + اختبارات الـvalidator/التوافق | PASS — 12 passed / 0 failed |
| اختبارات المشروع بالكامل `Shopify.Auth.Tests` | PASS — 226 passed / 0 failed / 0 skipped |
| فحص سجلات الاختبار المتبقية (قراءة فقط) | 0 سجل متبقٍ: أحداث ومحاولات وطلبات ومستخدمون وفئات ومنتجات ومعاملات بنطاق الاختبار = الصفر كلها |

كل اختبارات التسلسل المطلوب نُفِّذت بالترتيب المحدد بعد بناء Release. الاتصال بقاعدة الاختبار تم عبر `GEARIX_CHECKOUT_TEST_CONNECTION` من ملف الإعدادات المصرّح به دون طباعة قيمته إطلاقًا. لم تُحذف أي سجلات يدويًا (والفحص أظهر عدم وجود متبقيات أصلًا).

## الملفات

ضمن نطاق C1/C3/C4:

- عُدّل: `Shopify-Backend-API/Shopify.Application/Services/PaymentService.cs`
- عُدّل: `Shopify-Backend-API/Shopify.Application/Services/StripePaymentReferenceValidator.cs`
- عُدّل: `Shopify-Backend-API/Shopify.Application/Services/PaymentContracts.cs`
- عُدّل: `Shopify-Backend-API/Shopify.Api/Services/PaymentWebhookRetryService.cs`
- عُدّل: `Shopify-Backend-API/Shopify.Domain/Entities/PaymentWebhookEvent.cs`
- عُدّل: `Shopify-Backend-API/Shopify.Infrastructure/Persistence/AppDbContext.cs`
- عُدّل: `Shopify-Backend-API/Shopify.Infrastructure/Services/PaymentRepository.cs`
- أُنشئ: `Shopify-Backend-API/Shopify.Infrastructure/Migrations/20261214184256_AddWebhookCorrelationMetadata.cs` (+ `Designer.cs`)
- عُدّل: `Shopify-Backend-API/Shopify.Infrastructure/Migrations/AppDbContextModelSnapshot.cs`
- عُدّل: `Shopify-Backend-API/Shopify.Auth.Tests/SqlServerPaymentLifecycleTests.cs`
- عُدّل: `Shopify-Backend-API/Shopify.Auth.Tests/SqlServerMigrationVerificationTests.cs`
- أُنشئ: `docs/PHASE_2_WEBHOOK_INTEGRITY_REMEDIATION_REPORT.md`

كانت ملفات عديدة أخرى معدّلة أو غير متعقبة في مساحة العمل قبل هذه المهمة من مراحل سابقة؛ تُركت دون تنظيف أو استرجاع أو عكس. لا يدعي هذا التقرير أن القائمة أعلاه هي كامل حالة Git المتغيرة للمشروع.

## القيود والمخاطر المتبقية

- لم تُجرى أي عملية مع Stripe حيّة أو Sandbox أو حساب/بيئة مزود فعلية؛ كل التحقق عبر بوابة الاختبار `TestGateway`. لا يوجد أي اتصال Live.
- خادم التطوير المحلي `Shopify.Api` (عملية قائم) لم يُلغَ ولم يُعاد تشغيله؛ أُنشئ الترحيل عبر مشروع التصميم البديل لتجنب قفل ملفاته.
- الترحيل مطبَّق على قاعدة الاختبار فقط. قاعدة الإنتاج تمر بمسار `init-database.ps1` المعتمد عند التشغيل القادم، ولم تُلمس.
- سياسة الاستئناس في C1 متعمَّدة تحفظيًا: لا استئناس إلا باكتمال تأكيد المزود للنجاح ومطابقة كاملة؛ أي نقص يذهب إلى مراجعة قد تُبقي حدثًا قديمًا في `NeedsReview` بدل اعتماده — وهذا مقصود (أمان قبل التساهل).
- البيانات المحفوظة في C4 تقتصر على معرّفات ومراجع مُتحقَّق منها؛ لا تُخزَّن حمولات خام أو أسرار، وبلا foreign key حتى لا تُختبر البيانات غير المُتحقَّق منها كعلاقة موثوقة على مستوى قاعدة البيانات.
- حالة `NeedsReview` النهائية للأحداث المرتبطة تُسجَّل بفئة آمنة قصيرة فقط (`SafeDiagnosticCode`) دون أي تفاصيل حساسة.

## الخطوة اللازمة للإكمال

لا توجد. جميع متطلبات C1 و C3 و C4 وسلسلة التحقق المطلوبة نُفِّذت ونجحت، والحالة النهائية **COMPLETE**.
