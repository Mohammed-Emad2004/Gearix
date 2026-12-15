# Gearix — تقرير اختبارات استعادة Webhook Worker

**التاريخ:** 14 ديسمبر 2026 (Africa/Cairo)  
**الحالة:** **PARTIALLY COMPLETE** — أضيفت اختبارات SQL worker lifecycle وتجميعها ناجح؛ تنفيذها على SQL Server محجوب بسبب غياب إعداد اتصال قاعدة الاختبار.

## ملخص

أُضيف [SqlServerWebhookRecoveryTests.cs](../Shopify-Backend-API/Shopify.Auth.Tests/SqlServerWebhookRecoveryTests.cs) بثلاثة اختبارات تستخدم `PaymentWebhookRetryService` الفعلي و`PaymentRepository` الحقيقي واتصالات `SqlTestDatabase` منفصلة. استُخدم `Fake IPaymentService` عند حد المعالجة فقط، مع `MutableClock` لتقديم الوقت دون انتظار انتهاء lease أو retry. كل fixture يحمل GUID و`SqlTestDatabase.RunPrefix` خاصين به، وتوجد cleanup محددة بـevent ID وprovider event ID في `finally`.

### الاختبارات المضافة

1. **Worker Restart Recovery** — يبدأ worker فعلياً، يطالب الحدث، ثم يتوقف أثناء انتظار المعالجة؛ يبقى الحدث `Processing`. بعد تقديم الساعة إلى ما بعد lease، يبدأ worker جديد بنطاق DI جديد واتصال SQL جديد، ويستعيد الحدث ويكمله. يتحقق الاختبار من زيادة claim، الحالة النهائية، وعدم تكرار event.
2. **Failed Event Recovery** — يفشل fake المعالجة مؤقتاً للحدث الأول، ثم يكمل الحدث الثاني من نفس دفعة العامل. يتحقق من `Retry` و`NextAttemptAtUtc`، ثم يقدم الوقت ويتحقق من استعادة الأول وعدم إعادة معالجة الثاني.
3. **Concurrent Worker Claim** — يستخدم عمليتي claim ومتصلين SQL مستقلين مع مزامنة حاجز، ويتحقق من claim واحد فقط و`ProcessingAttempts = 1`.

الاختبار الموجود `ExpiredLeaseCanBeReclaimedAndStaleOwnerCannotFinalize` في `SqlServerWebhookInboxTests.cs` يغطي انتهاء lease، تحديث `RowVersion`، رفض العامل القديم بـ`PaymentWebhookLeaseLostException`، وإتمام العامل الحالي. لم أكرر هذا السيناريو.

## التحقق

| الأمر | النتيجة |
|---|---|
| `$env:GEARIX_CHECKOUT_TEST_CONNECTION` presence check | **غير موجود**؛ لم تُطبع قيمة الاتصال ولم تُحاول قراءة SQL connection أخرى |
| `dotnet build .\Shopify-Backend-API\Shopify.Auth.Tests\Shopify.Auth.Tests.csproj --no-restore -c Release` | **PASS** — 0 warnings, 0 errors؛ شمل تجميع اختبارات SQL الجديدة |
| `dotnet test .\Shopify-Backend-API\Shopify.Auth.Tests\Shopify.Auth.Tests.csproj --no-restore -c Release --filter "FullyQualifiedName~PaymentWebhookRetryPolicyTests" --logger "console;verbosity=normal"` | **PASS** — 8 passed, 0 failed, 0 skipped |
| اختبارات `SqlServerWebhookRecoveryTests`, `SqlServerWebhookInboxTests`, `SqlServerPaymentLifecycleTests` | **NOT RUN** — شرط المهمة يمنع تشغيل SQL قبل ضبط `GEARIX_CHECKOUT_TEST_CONNECTION` والتحقق من قاعدة الاختبار المعزولة |
| `git diff --check` | **PASS** — تحذير LF/CRLF سابق على `test/hosted_checkout_widget_test.dart`؛ لم تظهر أخطاء whitespace جديدة |

لم تُشغّل أوامر الاختبار الخاصة بـSQL حتى لا تعتمد `SqlServerFact` على قاعدة غير محددة أو مشتركة. وبما أن هذه الاختبارات لم تُنفذ، لا يوجد سجل fixture يحتاج إلى cleanup؛ لم تُكتب قاعدة البيانات ولم يُتصل بها.

## الملفات

- **جديد:** `Shopify-Backend-API/Shopify.Auth.Tests/SqlServerWebhookRecoveryTests.cs`
- **جديد:** `docs/PHASE_2_WEBHOOK_WORKER_RECOVERY_REPORT.md`
- لم أعدّل Production Code في هذه المهمة؛ تصميم العامل الحالي أمكن استدعاؤه من اختبارات دورة الحياة كما هو.
- حُفظت جميع تغييرات Working Tree السابقة. لم تُستخدم أوامر Git مدمرة، ولم تُعدّل أو تُحذف اختبارات قائمة.

## التغطية وحدود الإثبات

| السلوك | الحالة |
|---|---|
| استعادة العامل الجديد لحدث بقي Processing بعد توقف العامل الأول | **TEST WRITTEN, NOT EXECUTED** |
| انتهاء lease وإعادة claim و`RowVersion` fencing | **EXISTING SQL TEST, NOT EXECUTED** |
| رفض stale worker وإكمال العامل الحالي | **EXISTING SQL TEST, NOT EXECUTED** |
| حصرية claim بين عاملين واتصالين | **TEST WRITTEN, NOT EXECUTED** |
| مواصلة معالجة حدث مستقل بعد transient failure واستعادة Retry | **TEST WRITTEN, NOT EXECUTED** |
| CancellationToken عند إيقاف العامل | **مغطى في مسار test الأول عند تشغيله؛ NOT EXECUTED** |
| سلامة SQL الفعلية وتنظيف fixtures | **NOT VERIFIED** |

لا تثبت نتيجة build أو اختبارات retry policy سلوك `BackgroundService` مع SQL Server. كما أن عدد الاختبارات المكتوبة ليس عدداً للاختبارات الناجحة: **المنفذ هنا 8 ناجحة، 0 فاشلة، 0 متخطاة؛ واختبارات SQL لم تُنفذ**.

## الخطوة التالية والقرار

اضبط `GEARIX_CHECKOUT_TEST_CONNECTION` على قاعدة SQL Server اختبارية مخصصة، ثم تحقق أن `SqlTestDatabase.OpenAsync()` يثبت اسم الخادم وقاعدة البيانات وحالة ONLINE والمهاجرات المتوقعة. بعد ذلك فقط شغّل اختبارات `SqlServerWebhookRecoveryTests` و`SqlServerWebhookInboxTests` و`SqlServerPaymentLifecycleTests`، وتحقق من عدم بقاء fixtures ذات `RunPrefix` الخاص بالتشغيل.

**Worker Recovery: PARTIALLY COMPLETE.** الاختبارات أُنشئت وبُنيت، لكن شروط النجاح تتطلب نتائج SQL فعلية للحياة والاستعادة والتزامن وfencing والتنظيف؛ لا يمكن إعلانها مكتملة قبل تنفيذها على قاعدة معزولة مؤكدة.
