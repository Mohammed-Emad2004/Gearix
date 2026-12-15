# Gearix — Phase 1B Financial Integrity

**IMPLEMENTED IN SHADOW MODE** · PAY-04 وPAY-14 فقط · 14 ديسمبر 2026 بتوقيت القاهرة

## 1. القرار ونطاق الإثبات

الحاسبة تعمل للمقارنة في نسخة Release التي اختُبرت. يبقى القرار الفعلي للكود السابق. في تجربة SQL بقيد USD احتسب التاريخ القديم 25000 ضمن رصيد EGP بينما عزلته الحاسبة بالكامل. بقيت استجابة API كما هي. **لم يُصحح الرصيد المعروض فعليًا في هذه المرحلة**. لا تستخدم المقارنة إذنًا للتحصيل أو الشحن.

نجح 114 من 114 اختبارًا في التشغيل النهائي. لم يُعد تشغيل الخادم القائم Shopify.Api PID 21768 أو ngrok PID 7596. لم يجرِ تفعيل النسخة الجديدة عليهما أو اختبار طلبات عبر النفق. يلزم إذن منفصل لتحميل النسخة ومراقبة سجلها التشغيلي. لم تبدأ Phase 1C.

## 2. نتيجة PAY-04

في `Shopify.Infrastructure/Services/PaymentRepository.cs` يستطيع ApplyVerifiedProviderStateAsync تسجيل قيد Succeeded مع RequiresReview عند نجاح مرتبط لكنه غير مطابق. كان GetHistoryAsync يجمع كل القيود الناجحة تحت الطلب ويطرح Refund، دون اختبار عملة كل قيد وأهليته. مسار التسوية نفسه يجمع القيود الناجحة السابقة عند حساب netPaid. وجود دليل دخول مال لا يكفي لتخصيصه.

تقيّم المقارنة كل قيد مرة واحدة. تعرض ما شوهد من نجاح لكل عملة على حدة وتفصل ما يصلح لصافي الطلب. لا تحويل، ولا حذف أو تحديث لقيد تاريخي، ولا اعتماد للأرقام التجريبية. مقارنة USD أدناه تثبت الفرق في الرصيد، ولا تثبت تنفيذ طلب خاطئ أو خصم حقيقي.

## 3. نتيجة PAY-14 والمعمارية

تستنتج OrderCheckoutRepository.ToResponse من الحالة Unpaid أو Paid أو غيرها صفرًا أو كامل الإجمالي أو null. ويخفي تاريخ الدفع القديم الفرق السالب عند الصفر. أبقينا هذه القواعد كما هي وأضفنا محركًا واحدًا للمقارنة.

- `Shopify.Application/Services/OrderPaymentBalanceCalculator.cs`، Calculate عند السطر 33. مدخلات FinancialSnapshot وFinancialAttempt وFinancialEntry سجلات بقيم ثابتة مع ImmutableArray ووقت AsOfUtc صريح. لا سياق EF أو ساعة داخلية أو HTTP أو تعديل كيانات. النتيجة OrderPaymentBalance تحتوي قرارات وأسبابًا ومجاميع عملات غير قابلة للتعديل.
- OrderTotalMinor من Money.ToMinorUnits بإجمالي decimal بدقتين. الحدود الحالية 1 إلى 99,999,999 قرشًا. EGP فقط لعملة الطلب. ترفض الدالة إجماليات غير صالحة أو زائدة الدقة أو متجاوزة للسعة. تجمع المبالغ الصحيحة باستخدام checked long مع فحص التجاوز عند الجمع. لا تُستخدم أعداد عائمة.
- NetSettledMinor = EligibleSuccessfulChargesMinor − EligibleSuccessfulRefundsMinor.
- OutstandingMinor = OrderTotalMinor − NetSettledMinor. يحتفظ بالإشارة. النجاحان المستقلان لكامل طلب 25000 يعطيان صافي 50000 وفرقًا −25000 وحالة مراجعة.
- ActiveAllocatedMinor مجموع التعرضات المميزة التي قد تكتمل. لا تكرار لمحاولة غطاها قيد مؤهل. AvailableToCollectMinor = OutstandingMinor − ActiveAllocatedMinor. عند عدم موثوقية التخصيص تُعاد null للمخصص والمتاح، حتى لو كان الصافي المؤهل معروفًا. تعرض الحاسبة الزيادة السالبة عند توفر الأرقام.
- CanInitiatePayment يشترط PendingPayment وUnpaid وحجزًا ساريًا وكامل المبلغ المتاح ولا تحصيل أو رد أو مراجعة أو تعرض مفتوح. CanFulfill يتطلب Confirmed وPaid وتسوية مؤهلة كاملة بلا رد أو مراجعة أو تخصيص. لا يمنح Delivered إذن تنفيذ جديد. لا يقرأ أي مسار كتابة هذين القرارين.

## 4. تصنيف الأدلة

| الفئة | القاعدة والأثر |
|---|---|
|Eligible|Charge من Stripe بمرجع Intent مطابق ومحاولة معروفة مرتبطة بالمالك والطلب والمزود وSession ووقت تحقق صالح والمبلغ والعملة الصحيحين. المبلغ لكل محاولة يطابق كامل الطلب. الرد الناجح يجب أن يرتبط بقيد Charge المؤهل نفسه وبمحاولته وعملته.|
|Pending|Created وRequiresCustomerAction وProcessing وUnknown وNeedsReview بالمبلغ الموثوق. الأخيران يطلبان مراجعة. القيد المؤهل يتقدم على انتظار العميل أو المعالجة المتقادمة لنفس التعرض.|
|Quarantined|عملة أجنبية أو عدم تطابق النطاق أو المبلغ أو المرجع أو تحقق ناقص أو نجاح بعد إغلاق أو رد غير مرتبط أو يتجاوز الأصل. يُحجر مجموع الردود المتجاوزة للأصل كله دون اختيار اعتباطي.|
|Duplicate|تكرار مطابق لنفس السجل والمعرف والقيم. الاحتساب مرة واحدة مع قرار للتكرار.|
|Conflicting|تعارض معرّف أو مرجع المزود أو اشتراك محاولتين في مرجع. عزل الأطراف قبل الجمع حتى لا يفوز أول صف، وإيقاف القرار.|
|Invalid|نوع أو حالة أو مبلغ أو معرف أو شكل عملة غير صالح. لا يضاف إلى الصافي.|

لكل عنصر مرفوض سبب مضبوط من داخل الحاسبة. تكرار مطابق وحده لا يمنع إثبات التحصيل. لا تدخل البيانات غير الصالحة أو المتعارضة في مجاميع المشاهدات الموثوقة. تبقى تفاصيل تصنيفها متاحة في Evidence. إذا تعذر التحقق من الطلب ذاته لا تصدر الحاسبة قرارًا، ويسجل المراقب تعذر الحساب.

## 5. مواضع المقارنة وضمان عدم التأثير

المسارات في هذا التقرير نسبة إلى `Shopify-Backend-API/`.

| المسار | التنفيذ |
|---|---|
|Summary|`Shopify.Infrastructure/Services/OrderCheckoutRepository.cs:120–141,211–220`. تمر الاستجابة الأصلية من ToResponse عبر SummaryAsync أو المقارنة المجمعة للصفحة عند جاهزية المخطط. تُحوّل قيم الملخص الفعلية إلى minor، وتظل null عند الغياب.|
|History|`Shopify.Infrastructure/Services/PaymentRepository.cs:100–124`. يحتفظ الرد بالمجاميع القديمة وبأرضية الصفر. يقارن المراقب الصافي والمتبقي الفعليين بالنتيجة الموقعة.|
|Settlement|`Shopify.Infrastructure/Services/PaymentRepository.cs:195–214,290–292`. يؤخذ netPaid الفعلي حيث يُحسب. لا تبدأ القراءة التشخيصية إلا بعد commit. للفروع التي لا تحسب netPaid يظهر LedgerReplay، أي إعادة تطبيق حساب الدفتر القديم للتشخيص فقط.|
|المراقب|`Shopify.Infrastructure/Services/PaymentBalanceShadow.cs:17– نهاية الملف`. يقرأ إسقاطًا بلا تتبع في تعليمة واحدة للطلب أو الصفحة، ويشغّل الحسابين على الأرقام نفسها. لا يستدعي SaveChanges. لا يعيد نتيجة للمتصل ولا يتواصل مع Stripe.|

تُفحص ملكية الطلب وRowVersion، ومجموعة القيود الناجحة وحقولها المالية للتاريخ، وتوافق مجاميع المسار الفعلي مع إعادة الحساب. عند تغير النسخة أو تعارض المقارنة يسجّل SnapshotChanged بدل اختلاق فرق. تقييم أهلية الدفع القديمة يعيد تطبيق شروط الطلب الجديد وحالات الحماية على اللقطة، ولا يستدعي التسجيل أو يختبر مفتاح إعادة الطلب. القراءة بعد الالتزام لا تدعي إعادة بناء كل التفاصيل العابرة قبل الالتزام.

السجل المنظم يقتصر على المسار ومصدر القيمة ومعرف الطلب والعملة والمبالغ القديمة والمقترحة وفروقها (الجديد ناقص القديم) والأهلية والمخصص والمتاح وإذن التنفيذ والمراجعة والفئات والأسباب والوقت UTC ومعرف التتبع. لا تمرر الكيانات أو اللقطة أو الاستثناء الأصلي إلى المسجل. فشل القراءة أو الحساب أو مسجل الأحداث لا يغير الرد. تتخطى المقارنة المعاملة النشطة والإلغاء وغياب المسجل. مهلة القراءة التعاونية ثانيتان. لا يوجد مفتاح أو مسار يرقّي النتيجة إلى قرار مالي.

## 6. القياسات الفعلية

| الحالة | القديم | المقترح | فرق الصافي | النتيجة |
|---|---:|---:|---:|---|
|SQL، دفع كامل 250 EGP|25000|25000|0|Agreement، لا مراجعة|
|SQL، Intent بعملة USD لطلب EGP|25000|0|−25000|ForeignCurrency، المتبقي من 0 إلى 25000 في الظل فقط|
|وحدة، Charge متكرر مطابق|50000|25000|−25000|RepeatedEvidence، قيد مؤهل واحد|
|وحدة، تحصيلان مستقلان|50000|50000|0|الرصيد الموقّع −25000 ومراجعة. الحالة اختبرت الحاسبة، وقيمة القديم هنا ناتج قاعدة جمع القيود لا قياس SQL.|

في اختباري SQL تمت مقارنة JSON لناتج المستودع مع المسجل وبدونه للتاريخ والملخص والصفحة، وفحص عدم حصول غير المالك على التاريخ. نجح التطابق حتى عند تعطل مسجل التشخيص أو فشل إسقاط الظل. لم تسجل حراسة القراءة أي كتابة، وبقيت حالة الطلب والمحاولة والدفتر نفسها قبل القراءة وبعدها. حصلت كتابة إنشاء وتجهيز وتسوية وتنظيف **لبيانات الاختبار فقط** خارج مرحلة القراءة. اختُبر الاستدعاء بعد الالتزام عبر سجل Settlement نفسه.

## 7. السجلات المحلية السابقة

فحص ExistingOrderHistoryReadOnlySurvey التاريخ المحلي بقراءات مباشرة عبر EF مع حاجز قراءة وبدون API خارجي. لم تُنقل بيانات أصحاب الطلبات إلى التقرير.

| الطلب | الحالة عند الفحص | فرق المدفوع | فرق المتبقي | المقارنة |
|---|---|---:|---:|---|
|1|Expired / Unpaid|0|0|UnprovenAttemptOutcome، مراجعة مقترحة|
|2|Expired / Unpaid|0|0|UnprovenAttemptOutcome، مراجعة مقترحة|
|3|Confirmed / Paid|0|0|Agreement، بلا مراجعة|

لا اختلاف عددي في الطلبات الثلاثة. لم تستوفِ محاولتا الطلبين 1 و2 كل شروط دليل الإغلاق الجديد. لا يثبت ذلك استمرار جلسة أو حجز، ولا ينقض إثبات انتهاء سابقًا ولا يجيز تصحيحًا آليًا. لم نغيّر حالات الطلبات أو نفحص Stripe. لا يُستنتج من تطابق الطلب 3 وصول Webhook بعينه.

## 8. SQL Server والتوافق

اتصال محلي صريح إلى localhost عبر shared memory مع Windows Integrated Authentication والتشفير والثقة المحلية. عاد الخادم AmirMohamed والقاعدة GearixCheckoutIntegrationTest وحالتها ONLINE. تحققت بوابة التشغيل قبل اختبارات SQL من الخادم والمضيف المحلي واسم القاعدة وحالتها والنقل. متغير الاختبار مؤقت لعملية PowerShell المنفذة فقط. لا تغيير في إعدادات الخدمات.

استخدمت الاختبارات معرفات تشغيل منفصلة ونطاق المالك والتنظيف المقيد. بقيت بصمات SHA-256 المحسوبة داخل SQL للصفوف مرتبة بمفاتيحها وأعداد الصفوف مطابقة قبل الاختبارات وبعد آخر تشغيل عند 2026-12-13 23:53:00 UTC.

| الجدول | قبل | بعد |
|---|---:|---:|
|AspNetUsers|2|2|
|AspNetRoles|1|1|
|AspNetUserRoles|1|1|
|Categories|13|13|
|Products|50|50|
|Orders|3|3|
|OrderItems|3|3|
|PaymentAttempts|3|3|
|PaymentTransactions|1|1|
|PaymentWebhookEvents|6|6|
|__EFMigrationsHistory|3|3|

لم يبقَ مستخدم ببادئة التشغيل. تتحرك مولدات identity وrowversion طبيعيًا عند تجهيز البيانات ولم تُصفّر. لا تحديث لقيود تاريخية أو تطبيق migrations أو تغيير مخطط. الاختبار القائم يفحص نص الرجوع في الذاكرة فقط. تأكدت مطابقة EF والـ snapshot وسجل الترحيلات الثلاثة.

## 9. الاختبارات والنتائج

| المجموعة | نجاح | فشل | تخطٍّ |
|---|---:|---:|---:|
|OrderPaymentBalanceCalculatorTests|45|0|0|
|OrderCheckoutServiceTests|7|0|0|
|CheckoutModelSnapshotTests|1|0|0|
|InventoryReservationPolicyTests|22|0|0|
|CheckoutReturnHistoryTests|1|0|0|
|SqlServerCheckoutBusinessLogicTests|16|0|0|
|SqlServerMigrationVerificationTests|1|0|0|
|SqlServerPaymentBalanceShadowTests|3|0|0|
|SqlServerPaymentFoundationTests|3|0|0|
|SqlServerPaymentLifecycleTests|15|0|0|
|الإجمالي|114|0|0|

**PASS** للبناء Release مع 0 أخطاء و0 تحذيرات، ولتحليل الملفات الستة عند مستوى warn وgit diff --check. شملت إعادة الاختبار جميع المجموعات الثماني المطلوبة من Phase 1A، حتى اختبار الهوية في SqlServerCheckoutBusinessLogicTests. استخدمت SQL Server حقيقيًا للتزامن مع بوابات وهمية محلية. لا تتضمن النتائج اختبار Flutter أو HTTP مباشرًا أو مزودًا حيًا.

في أول تشغيل لاختبارات الظل على SQL نجح الاستطلاع وفشلت حالتان لأسباب في التجهيز. اعترض حاجز القراءة أمر فحص الترحيلات قبل المقارنة، واستخدمت حالة ثانية وقت تحقق مستقبليًا رفضته الحاسبة. عُزل حاجز القراءة عن فحص الترحيلات واستُعمل UTC حقيقي للتحقق مع تأخير موعد العامل التجريبي فقط. بقيت المقارنات التاريخية مطابقة بعد التنظيف. نجحت إعادة الاختبار ثم المجموعة النهائية. الأعداد أعلاه من آخر تشغيل فقط.

### تغطية السيناريوهات المطلوبة

| الأرقام | الاختبار أو عائلة الاختبارات | النتيجة |
|---|---|---|
|1–3، 7|UnpaidIsCollectibleOnlyDuringReservation، FullPaymentExcludesSettledAttemptFromAllocation، TwoRealChargesPreserveSignedOverpayment|PASS، طلب غير مدفوع وتحصيل واحد وتحصيلان ورصيد سالب|
|4–6، 28|LinkedRefundsAreOrderIndependentAndDoNotReopenCollection، ExcessRefundGroupIsQuarantinedInFull، RefundMustLinkToOriginalCharge|PASS، رد 100 وردان 200+300 ورد كامل وتجاوز الأصل ومرجع مفقود. حساب فقط|
|8–12، 15–16|ForeignCurrencyIsObservedSeparately وInconsistentEvidenceNeverCounts|PASS، اختلاف العملة والمالك والمبلغ والطلب والمحاولة والمزود والمرجع ونوع غير صالح وحالة فشل ووقت مجهول|
|13–14، 29|IdenticalEvidenceAndAttemptsCountOnce وConflictingRowsCannotWinByOrdering|PASS، تكرار مطابق وتعارض المعرف أو المرجع في كلا الترتيبين|
|16–18|RejectsUnsupportedCurrencyPrecisionLimitsAndOverflow|PASS، عملة طلب غير مدعومة ودقة زائدة وصفر وسقف وتجاوز decimal|
|19–22، 25|UnresolvedAmountIsAllocatedOnce، UnknownAmountIsNotZero، ConcurrentExposuresAndSharedReferences|PASS، حالات نشطة ومجهولة بقيمة وبدون قيمة، ومتاح سالب ومرجع مشترك|
|23–24، 26|FullPaymentExcludesSettledAttemptFromAllocation وWaitingDoesNotUndoSettledEvidence|PASS، لا تكرار للمخصص ولا إلغاء للتحصيل بسبب حالة انتظار|
|27–29|ClosedOrderPaymentIsIsolated، PaidDisplayAloneCannotFulfill، OnlyProvenClosedAttemptAllowsFreshPaymentOnOpenOrder|PASS، عزل التأخر وحظر إعادة التحصيل دون إثبات|
|30–36|ShadowReportsDifferenceWithoutReferences، ShadowSkipsChangedLegacySnapshot، FullPaymentAgreementKeepsApiAndLedgerUnchanged، ForeignEvidenceProducesDiagnosticOnly، ExistingOrderHistoryReadOnlySurvey|PASS، ردود ثابتة وفروق مقاسة وفشل آمن وتنقيح السجل وعدم الكتابة|

### أوامر التحقق

PowerShell من `C:\Users\yamim\Gearix\Shopify-Backend-API` باستخدام SDK 9.0.124. يتطلب أمر SQL بوابة الهوية ومتغير الاختبار المؤقت GEARIX_CHECKOUT_TEST_CONNECTION المحدد أعلاه. لا تضع قيمته في السجلات. اختصرت مخرجات التشغيل إلى النتائج والحقول الآمنة.

~~~powershell
dotnet build Shopify.sln -c Release --no-restore -v:q
dotnet test Shopify.Auth.Tests -c Release --no-restore --filter "FullyQualifiedName~OrderPaymentBalanceCalculatorTests" --logger "console;verbosity=minimal"
dotnet test Shopify.Auth.Tests -c Release --no-build --no-restore --filter "FullyQualifiedName~SqlServerPaymentLifecycleTests|FullyQualifiedName~SqlServerPaymentFoundationTests|FullyQualifiedName~SqlServerCheckoutBusinessLogicTests|FullyQualifiedName~SqlServerMigrationVerificationTests|FullyQualifiedName~CheckoutModelSnapshotTests|FullyQualifiedName~InventoryReservationPolicyTests|FullyQualifiedName~OrderCheckoutServiceTests|FullyQualifiedName~CheckoutReturnHistoryTests|FullyQualifiedName~OrderPaymentBalanceCalculatorTests|FullyQualifiedName~SqlServerPaymentBalanceShadowTests" --logger "console;verbosity=detailed"
dotnet format analyzers Shopify.sln --verify-no-changes --no-restore --severity warn --include Shopify.Application/Services/OrderPaymentBalanceCalculator.cs Shopify.Infrastructure/Services/PaymentBalanceShadow.cs Shopify.Infrastructure/Services/OrderCheckoutRepository.cs Shopify.Infrastructure/Services/PaymentRepository.cs Shopify.Auth.Tests/OrderPaymentBalanceCalculatorTests.cs Shopify.Auth.Tests/SqlServerPaymentBalanceShadowTests.cs
git diff --check
git diff --cached --stat
git --no-optional-locks status --short -uall
~~~

## 10. الملفات

أُنشئت داخل Backend ملفات `Shopify.Application/Services/OrderPaymentBalanceCalculator.cs` و`Shopify.Infrastructure/Services/PaymentBalanceShadow.cs` و`Shopify.Auth.Tests/OrderPaymentBalanceCalculatorTests.cs` و`Shopify.Auth.Tests/SqlServerPaymentBalanceShadowTests.cs`. عُدّل فقط `Shopify.Infrastructure/Services/OrderCheckoutRepository.cs` و`Shopify.Infrastructure/Services/PaymentRepository.cs` فوق تعديلات Phase 1A الموجودة. أُنشئ هذا التقرير في docs. لم تتغير DTOs أو مسارات المصادقة أو Flutter أو البوابة أو تعريفات EF. لم تُجهّز ملفات للالتزام ولم تُمس ملفات الخطة والتقارير السابقة أو theultimateplan.md.

## 11. القيود والتوصية

- لا يثبت المخطط الحالي مصدر تحقق كل صف أو وقت التحصيل أو ترتيب كل استجابة قديمة. VerifiedAtUtc قرينة محلية، ولا يعيد بناء PaymentIntent الأصلي أو كل metadata. نجاح آخر بعد إغلاق الطلب يُعزل بحكم حالة الطلب دون استنتاج توقيت غير مسجل. لا يوجد AllocationStatus أو EvidenceSource. لم نُضف M1 أو نملأ بيانات قديمة.
- حالة انتظار مع قيد مؤهل لا تضاعف التعرض. لا يمكن استنتاج ترتيب كل الملاحظات من عمود الحالة الحالي. تحتاج حالات التعارض مراجعة مستقلة. لا يدعم التصميم الحالي تحصيل مبالغ جزئية. الردود المفترضة مدخلات دفترية لا إجراءات مالية.
- القراءة المقارنة الواحدة قد تزيد زمن الطلب وحجم نتيجة الربط عند كثرة القيود والمحاولات. حدود الإلغاء تعاونية، ولا توجد قياسات حمل من الخدمة الجارية. المقارنة على نسخة متغيرة قد تُتخطى، ولا تعادل ضمان Snapshot Isolation. لا تدخل قراراتها في القفل المالي.
- **التالي المقترح بعد إذن منفصل** تحميل النسخة في بيئة التطوير وقياس زمن المقارنة وعدد SnapshotChanged وSnapshotUnavailable والفروق بحسب المسار. راجع إثبات الإغلاق التاريخي للطلبين 1 و2 دون إعادة تخصيص. لا تفعيل لقرار الصافي أو الشحن أو التحصيل قبل اعتماد التوافق والتعامل مع البيانات غير القابلة للإثبات. لا تغيير في آلية Stripe أو المخزون ولا بدء للمرحلة التالية.
