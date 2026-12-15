# Gearix — تقرير تنفيذ Phase 2: موثوقية Webhooks

**التاريخ:** 14 ديسمبر 2026 (Africa/Cairo)  
**النطاق:** PAY-03 وPAY-11 وPAY-15 فقط  
**القرار:** **PARTIALLY COMPLETE** — البناء واختبارات الوحدة نجحت؛ إثبات SQL Server concurrency وruntime لم يُنفذا.

## 1. الملخص التنفيذي

أُضيف durable webhook inbox worker يعتمد `PaymentWebhookEvents` والمخطط الحالي، مع atomic claims وlease قابلة للاسترداد و`RowVersion` fencing عند الإنهاء. أصبح الاستقبال يتحقق من الحدث ويحفظه قبل إقرار HTTP، وأصبحت المصالحة لا تنشئ Checkout Session بديلة عند غياب المرجع. أضيفت `System.Diagnostics.Metrics` وقياسات طابور مشتقة من SQL، إضافة إلى structured cycle logs.

نجح Release build، ونجحت 173 اختبارات Backend غير المصنفة SQL integration. لم تُشغّل اختبارات SQL Server أو التزامن لأن قاعدة التكامل المتاحة معروفة كقاعدة محلية مشتركة ولم يمكن إثبات أنها حصرية ومعزولة عن runtime. لم تُنشر النسخة ولم تُفحص الخدمات الحية. لذلك لا يثبت هذا التقرير fencing الفعلي على SQL Server أو التعافي بعد إعادة تشغيل فعلية، ولا يعلن Phase 2 مكتملة.

## 2. Git والحفاظ على مساحة العمل

- الفرع `main`، وHEAD عند بدء العمل `23385c824980c5a765c3c01e423861eea4933a50`.
- قبل التعديل: 23 ملفاً متعقباً معدلاً و25 ملفاً غير متعقب حسب الجرد الابتدائي. احتوت تغييرات وتقارير Phase 1، وحُفظت.
- لم يُنفذ `reset`, `clean`, `checkout`, `stash`, commit أو push.
- لم تُجر عمليات قاعدة بيانات أو Stripe، ولم تُوقف أو تُعد تشغيل أي خدمة.
- توجد ملفات Phase 1 سابقة التعديل ضمن الملفات المتأثرة أدناه؛ لا ينسب التقرير كل diff فيها إلى Phase 2.

## 3. بوابة Phase 1

**VERIFIED وفق تقرير الجاهزية السابق ومراجعة المصدر:** `docs/PHASE_1C_CLOSURE_AND_PHASE_2_READINESS_REPORT.md` خلص إلى `PHASE 1C COMPLETE — PHASE 2 READY` وفق بوابة الخطة لبدء التنفيذ. يميز التقرير بين بوابة البدء وبين تحقق Sandbox حي أو Flutter حي. لم يظهر دليل جديد يعيد فتح PAY-01/08 أو PAY-04/14 أو PAY-05/09/02. لم تُعد اختبارات Phase 1؛ قبول البوابة هنا يستند إلى التقرير المرجعي وليس إلى إعادة إنتاج أدلته.

## 4. البيئة والمخطط

- `.NET SDK 9.0.124`، المشروعات تستهدف `net9.0`.
- `Stripe.net 53.2.0`، `Microsoft.EntityFrameworkCore.SqlServer 9.0.0`، وASP.NET Core `9.0.21` (TestHost `9.0.23`). العامل يستخدم `BackgroundService`.
- إصدار SQL Server الفعلي **NOT VERIFIED**؛ لم يتم الاتصال بأي SQL Server.
- راجعت EF model والمهاجرات المصدرية: `PaymentWebhookEvents` يتضمن Provider/Event ID، EventType، provider resource reference، FK اختياري للمحاولة، Received/Processed timestamps، `NextAttemptAtUtc`, `ProcessingAttempts`, `ProcessingStatus`, `SafeDiagnosticCode`, `RowVersion`، unique provider/event constraint وفهرس الحالة/الموعد.
- لم تُنشأ أو تُطبق migration. المخطط المنشور في قاعدة فعلية **NOT VERIFIED**.

## 5. التدقيق الأولي

### PAY-03

قبل التعديل، كان `StripeWebhookController.Receive` يمرر الحدث إلى معالجة متزامنة، ولم يكن هناك retry worker مسجل كمضيف. كان `PaymentService.ProcessWebhookAsync` يتحقق من التوقيع ثم يبدأ reconciliation ضمن طلب الاستقبال؛ لم يوفر ذلك مستهلك inbox موثوقاً لاستعادة الحالات غير المكتملة بعد الانقطاع.

### PAY-11

كان `PaymentService.ReconcileRecordAsync` يستدعي `CreateCheckoutSessionAsync` إذا غاب مرجع Session. كما كانت إعادة POST على attempt قائم بلا مرجع تسمح بإعادة الوصول إلى الإنشاء. فقدان رد المزود لا يثبت أن Session لم تُنشأ.

### PAY-15

لم يظهر في المصدر exporter أو alert sink خارجي مهيأ. كانت هناك سجلات `ILogger` دون قياسات inbox/lease/queue المطلوبة، كما اعتمد إسكات بعض تحذيرات reconciliation على `HashSet` داخل العملية.

## 6. PAY-03 — Durable Inbox وRetry

### Ingestion

- `StripeWebhookController.Receive` يقرأ الجسم بحد أقصى 131072 بايت حتى عند غياب `Content-Length`، ويرفض الجسم الزائد أو UTF-8 غير الصالح بـ400.
- تحقق Stripe signature/version والتسامح الزمني يبقى في `StripePaymentGateway.VerifyWebhook`. التوقيع غير الصالح يرجع 400.
- الأحداث خارج allowlist لا تدخل مسار التسوية؛ تُقاس كـunsupported فقط.
- الحدث المقبول يُحفظ كـmetadata في `PaymentWebhookEvents` قبل HTTP 2xx؛ فشل الحفظ يؤدي إلى 5xx. التكرار المطابق idempotent، والتعارض في Event ID/type/reference لا يُقبل كتكرار مطابق.
- لا يخزن التطبيق Raw body أو signature. التسجيل يبدأ بـ`PaymentAttemptId = null` ولا يملأ FK إلا بعد correlation موثق.

### Atomic claim وlease fencing

- `PaymentRepository.ClaimDueAsync` يستخدم معاملة قصيرة و`UPDLOCK`, `READPAST`, `ROWLOCK`، وترتيب حتمي، وbatch محدود. يطالب Received/Retry المستحقين وProcessing ذي lease منتهية/غائبة.
- المطالبة تزيد `ProcessingAttempts` مرة واحدة وتعيد `RowVersion`. كل event يعالج ضمن scope/DbContext مستقل.
- طلبات قراءة المزود تتم خارج معاملة SQL. `CompleteClaimAsync` والكتابة النهائية يشترطان event ID والحالة Processing وRowVersion وlease غير منتهية. تُعاد قراءة الحدث تحت قفل التسوية؛ العامل القديم يفشل عند فقد الملكية.
- lease تُحسب من الأكبر بين الإعداد و`2 * RequestTimeoutSeconds + 30`، بحد أقصى 300 ثانية. عند تأخر المزود أكثر، يبقى منع stale commit معتمداً على fencing؛ قد تتكرر طلبات القراءة فقط.
- لا يُدّعى إثبات SQL concurrency: التنفيذ وSQL source موجودان، لكن لا تشغيل SQL فعلي ولا crash/restart verification.

### Retry وNeedsReview

- `PaymentWebhookRetryPolicy`: 30 ثانية أول تأخير، exponential backoff حتى 30 دقيقة، مع jitter محدود.
- بعد 8 مطالبات فاشلة ينقل الحدث إلى `NeedsReview`. التعارضات الدائمة تذهب للمراجعة بدلاً من retry غير محدود.
- الاستعادة بعد restart مبنية على الصفوف الدائمة؛ Processing يُستعاد بعد انتهاء lease. لا يعاد فتح Processed أو NeedsReview تلقائياً.
- HTTP acknowledgement أو اكتمال worker لا يعتبر إثبات دفع؛ يلزم تحقق/correlation أدلة المزود.

## 7. PAY-11 — منع Session مكررة

- `ReconcileRecordAsync` أصبح retrieval/recovery فقط؛ عند غياب Session reference لا ينشئ Session أو PaymentAttempt.
- `CreateFullPaymentAttemptAsync` يرفض attempt موجوداً بلا Session reference بدلاً من استدعاء الإنشاء مجدداً.
- عند وجود دليل webhook لـPaymentIntent مع غياب المرجع المحلي، يجري gateway بحثاً محدوداً (حتى نتيجتين) عن Checkout Session المرتبطة، ثم يمررها عبر تحقق المراجع والmetadata والمبلغ والعملة والبيئة قبل حفظها. لا ينشئ البحث Session.
- اختبار وحدة يثبت أن POST على attempt قائم unresolved لا ينادي `CreateCheckoutSessionAsync`. اختبار SQL lifecycle للاسترداد أُضيف/عُدّل لكنه **NOT RUN**.
- لم يُجر أي Stripe API call؛ provider behavior وaccount identity **NOT VERIFIED**. القرار fail-closed عند الغموض.

## 8. PAY-15 — القياس والسجلات

أضيفت `PaymentLifecycleMetrics` عبر `System.Diagnostics.Metrics`، بأسماء/labels منخفضة cardinality ولا تستخدم IDs. تغطي استقبال/تكرار/رفض/unsupported وفشل الحفظ، نتائج العامل والـlease والـretry duration، queue counts/ages من SQL، provider retrieval timings، ودورات reconciliation وreservation expiration وreview backlog. أضيفت structured cycle logs بمدد وعدادات وفئات فشل آمنة؛ لا تتضمن body أو signature أو Checkout URL أو أسراراً أو بيانات شخصية.

**قيد:** لم يُثبت exporter أو alert sink خارجي. المقاييس instruments داخل العملية ومتاحة لمستمع، لكن لا أزعم تصديرها أو وصول alerts. لم تجمع قياسات runtime لأن النسخة لم تُنشر أو تُشغّل لهذه المهمة.

## 9. الملفات المتأثرة

### ملفات معدلة ضمن Phase 2

- `Shopify.Api/Controllers/PaymentsController.cs`
- `Shopify.Api/Program.cs`
- `Shopify.Api/Services/PaymentReconciliationService.cs`
- `Shopify.Api/Services/OrderReservationExpirationService.cs`
- `Shopify.Application/Services/PaymentContracts.cs`
- `Shopify.Application/Services/PaymentService.cs`
- `Shopify.Infrastructure/Services/PaymentRepository.cs`
- `Shopify.Infrastructure/Services/StripePaymentGateway.cs`
- `Shopify.Auth.Tests/ApiSecurityTests.cs`
- `Shopify.Auth.Tests/SqlServerPaymentLifecycleTests.cs`

### ملفات جديدة

- `Shopify.Api/Services/PaymentWebhookRetryService.cs`
- `Shopify.Application/Services/PaymentLifecycleMetrics.cs`
- `Shopify.Application/Services/PaymentWebhookRetryPolicy.cs`
- `Shopify.Auth.Tests/PaymentWebhookRetryPolicyTests.cs`
- `Shopify.Auth.Tests/SqlServerWebhookInboxTests.cs` — أُضيف، لم يُشغّل.

## 10. نتائج الاختبارات والبناء

| الفحص | النتيجة |
|---|---|
| `dotnet build Shopify.sln --configuration Release --no-restore --verbosity minimal` | PASS — 0 warnings, 0 errors؛ أُعيد بعد تعديل lease |
| `dotnet test Shopify.Auth.Tests/Shopify.Auth.Tests.csproj --configuration Release --no-build --no-restore --filter "Category!=SqlServerIntegration" --logger "console;verbosity=minimal"` | PASS — 173 passed, 0 failed, 0 skipped |
| `dotnet format analyzers Shopify.sln --verify-no-changes --no-restore --severity warn --include Shopify.Api/Controllers/PaymentsController.cs Shopify.Api/Program.cs Shopify.Api/Services/PaymentReconciliationService.cs Shopify.Api/Services/OrderReservationExpirationService.cs Shopify.Api/Services/PaymentWebhookRetryService.cs Shopify.Application/Services/PaymentContracts.cs Shopify.Application/Services/PaymentService.cs Shopify.Application/Services/PaymentLifecycleMetrics.cs Shopify.Application/Services/PaymentWebhookRetryPolicy.cs Shopify.Infrastructure/Services/PaymentRepository.cs Shopify.Infrastructure/Services/StripePaymentGateway.cs Shopify.Auth.Tests/ApiSecurityTests.cs Shopify.Auth.Tests/SqlServerPaymentLifecycleTests.cs Shopify.Auth.Tests/PaymentWebhookRetryPolicyTests.cs Shopify.Auth.Tests/SqlServerWebhookInboxTests.cs` | PASS — لا diagnostics من analyzer check المحدد |
| `dotnet format Shopify.sln --verify-no-changes --no-restore --severity warn --include ...` | NOT PASS — أظهر whitespace diagnostics في ملفات كبيرة؛ لم يعدل الملفات ولم تُجر إعادة تنسيق واسعة لتجنب تغيير غير مقصود |
| `git diff --check` | PASS مع تنبيه LF/CRLF قديم على `test/hosted_checkout_widget_test.dart` خارج Phase 2 |
| SQL Server integration/C4 | NOT RUN — لم تثبت قاعدة SQL حصرية ومعزولة عن runtime |
| Stripe Sandbox/runtime deployment | NOT RUN — لا اتصال Stripe ولا نشر/إعادة تشغيل |

الاختبارات غير المتصلة بـSQL لا تثبت I2 persistence، I3 worker recovery، I8 lost provider response عبر دورة كاملة، C4 SQL lease fencing أو K5 redaction الشامل. اختبار SQL المضاف لا يُحتسب نجاحاً.

## 11. حالات القبول

| المتطلب | الحالة | الدليل والحد |
|---|---|---|
| Phase 1 transition gate | VERIFIED | تقرير الجاهزية والمصدر؛ لم تُعد اختبارات Phase 1 |
| PAY-03 ingestion/idempotency | PARTIALLY VERIFIED | مصدر + build/unit؛ لا SQL/API integration |
| PAY-03 claim/retry/fencing/recovery | PARTIALLY VERIFIED | مصدر وtest code؛ لا SQL concurrency أو restart evidence |
| PAY-11 no auto-create | PARTIALLY VERIFIED | مصدر + unit test؛ SQL lifecycle/provider recovery لم يُشغّل |
| PAY-15 instrumentation/redaction | PARTIALLY VERIFIED | instruments/logging موجودة؛ لا K5 كامل ولا exporter/runtime |
| Migration compatibility | VERIFIED على مستوى المصدر | لا migration جديدة؛ deployed schema غير مفحوص |
| Runtime deployment | NOT VERIFIED | لم يُفحص أو يُنشر Backend |
| Stripe Sandbox | NOT RUN | لم تُجر أي API calls |

## 12. السلامة والمخاطر المتبقية

لم تُنفذ SQL أو migrations أو Stripe calls أو payment/webhook triggers. لم تُعد تشغيل Backend/Flutter/ngrok، ولم تُغير إعدادات أو secrets. لم يتغير Flutter أو قرار settlement أو Shadow authority. هذه إفادة عن أفعال المهمة، وليست إثباتاً لعدم وجود نشاط خلفي مستقل.

المخاطر المفتوحة: (1) C4 والـatomic rollback وduplicate ledger تحتاج SQL Server معزولاً واتصالات مستقلة؛ (2) يلزم استكمال I2/I3/I8/K5 باختبارات integration/fake gateway وredaction؛ (3) بحث Session المرتبط بـPaymentIntent لم يُختبر مع Stripe؛ (4) لا exporter/alert integration مثبت؛ (5) لا runtime deployment evidence.

## 13. التراجع

أي rollback مستقبلي يجب أن يكون إصداراً منضبطاً متوافقاً مع المخطط، مع إبقاء inbox rows التاريخية وعدم إعادة تعيين حالات الدفع. لم يُنفذ rollback هنا. لا تستخدم أوامر Git مدمرة ولا تتراجع عن أعمال Phase 1.

## 14. الخطوات الآمنة التالية

1. توفير وإثبات هوية قاعدة SQL Server integration منفصلة وحصرية عن أي Backend/worker حي، وتسجيل schema fingerprint قبل الاختبارات.
2. تشغيل اختبارات inbox وlifecycle وC4 على تلك القاعدة باستخدام test-owned fixtures فقط، والتحقق من rollback ورفض stale owner وعدم تكرار الأثر المالي.
3. استكمال I2/I3/I8/K5 باختبارات fake gateway للـduplicate, invalid signature, persistence failure, lease/restart, lost create response, unsupported events وredaction.
4. إعادة regressions Phase 1A/1B/1C ذات الصلة بعد أي إصلاح؛ لا تستخدم قاعدة تشغيل مشتركة.
5. تحديد exporter/alert sink ضمن منصة التشغيل قبل الادعاء بمراقبة خارجية؛ لا نشر أو Phase 3 ضمن هذا التفويض.

## 15. القرار النهائي

**Phase 2: PARTIALLY COMPLETE — لا تعلن COMPLETE.** التنفيذ وRelease build و173 اختباراً معزولاً ناجحون. لكن القبول يتطلب إثبات SQL Server concurrency وlease fencing والاستعادة وقياساً تشغيلياً لم يتحقق. أصغر خطوة تالية هي تخصيص قاعدة SQL Server معزولة وحصرية موثقة ثم تنفيذ اختبارات التكامل والتزامن عليها بأمان.
