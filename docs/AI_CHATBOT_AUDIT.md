# Gearix AI chatbot audit

Audit date: 2026-11-02, Africa/Cairo. The chatbot is a direct Gemini client for
general hardware conversation. It is not connected to Gearix's database or
recommendation API. The confirmed client defects were fixed; this is not a claim
of production readiness or verified product recommendations.

The user selected **minimal client fixes**, with a protected .NET provider proxy
documented as follow-up. No new chatbot backend, catalog retrieval, recommendation
integration, or ranking changes were implemented.

## A. Git synchronization

| Item | Verified result |
| --- | --- |
| Requested repository | `https://github.com/Mohammed-Emad2004/Gearix` |
| Original running folder | `E:/Projects/Gearix-main`; no Git metadata |
| Existing development clone | `C:/Users/moham/Gearix`; local `lib/app.dart` change and untracked route regression test preserved |
| Checkout used for this audit | `C:/Users/moham/Gearix-mapping-audit`; initially clean |
| Active tracked branch | `main`, tracking `origin/main` |
| Commands | `git status --short --branch`, `git fetch origin`, `git pull --ff-only` |
| Pull result | `Already up to date.` |
| Latest verified commit | `74c31e838d62f025ab42d43315badf6b9ec0b8fc` |
| Publication | No commits or pushes performed |

The two original chatbot files in the running E: folder matched the synchronized
commit before editing. The resulting chatbot files and tests were copied back to
that folder after checking for independent changes. Unrelated local work,
including the earlier recommendation mapping fix, was preserved.

The parent repository records `Shopify-Backend-API` as Git tree mode `160000` at
commit `b1ff9b3bac9294b09cd7fd61ea249ef6b22501ac`, but has no `.gitmodules` URL.
`git submodule status` fails with `no submodule mapping found in .gitmodules`.
Consequently its upstream source cannot be synchronized from this checkout.
Backend observations below use the separate E: backend as local supplemental
evidence and do not claim a verified latest backend commit.

## B. Actual architecture and contracts

```mermaid
flowchart LR
    Home[Home chat button] --> Screen[ChatScreen]
    Screen --> Service[ChatService: bounded per-screen context]
    Service --> Config{Development provider configured?}
    Config -- no --> Error[Typed configuration error and Retry]
    Config -- yes --> SDK[google_generative_ai SDK]
    SDK --> Gemini[Google Gemini generateContent]
    Gemini --> Decode[SDK JSON parser and chatResponseText]
    Decode --> Service
    Service --> Screen
    Screen --> Text[Plain Flutter Text]
```

The home entry point is `lib/screens/home/home_screen.dart:389`.
[ChatScreen](../lib/features/chat/chat_screen.dart) owns display state and a default
[ChatService](../lib/features/chat/chat_service.dart). Before this change the
service sent a fresh `Content.text(userMessage)` list on every call. It now sends
bounded, successful user/model turn pairs followed by the current user message.
There are no conversation IDs, backend sessions, tools, retrieval, or persistent
chat records. Each default screen creates a separate service instance.

No ASP.NET chat endpoint, application chat DTO, Python chatbot, intent router,
product query, or recommendation invocation exists in this request path. There
is therefore no Python-to-.NET-to-chatbot mapping to repair. The separate local
recommendation mapping audit must not be mistaken for chatbot integration.

The Flutter store imports `lib/data/mock_products.dart` and defaults to
`mockProducts` at `lib/state/app_store.dart:7,17`. Its `Product` has string IDs,
brand, price, stock count, and specification maps (`lib/models/product.dart:34-68`).
Chat never receives that store. Even those demonstration records are not sent to
the model. They are not evidence of real Gearix inventory or data freshness.

The local backend exposes Product and Recommendations controllers but no chat
controller. Its product DTO has integer ID, name, decimal price, nullable
description, stock quantity, and category ID; it has no normalized brand or
hardware specification contract. DR/PA routes exist locally, but chat does not
call them. IDs, similarity scores, compatibility status, warnings, evidence, and
availability therefore do not flow from that service into chat. No compatibility
rule is bypassed by a chat tool; no such tool is present.

Provider request/response mapping was traced through the retained SDK:

- The SDK sends `POST https://generativelanguage.googleapis.com/v1beta/models/{model}:generateContent`
  with the credential in `x-goog-api-key`. No new Gearix HTTP route was added.
  SDK HTTP/parser failures cross the client boundary as sanitized typed errors.
- Requests use `contents[].role` and `parts[].text`. The trusted policy is sent
  separately as `systemInstruction`, not concatenated with untrusted user text.
- Raw responses use `candidates[].content.parts[].text`, `finishReason`,
  `promptFeedback`, and `usageMetadata`. The SDK parses these camelCase fields.
  There is no snake_case naming policy or .NET numeric conversion in this path.
- The primary candidate's text parts are preserved, including Unicode and
  newlines. Other candidates are alternatives rather than text to concatenate.
  Usage counts and citation metadata are not presented as store evidence.
- Missing/empty text is a typed error. Safety/recitation blocks are rejected.
  A primary candidate must finish with `STOP`; truncated, missing, unspecified,
  or abnormal finish reasons are not accepted as complete answers.
- Malformed JSON, invalid field types, or unsupported SDK enums become sanitized
  errors. They are not ordinary assistant messages or fabricated default data.

The original `gemini-pro` setting referred to a retired model generation. Google's
[shutdown FAQ](https://firebase.google.com/docs/ai-logic/faq-and-troubleshooting)
lists Gemini 1.0 Pro shutdown on April 21, 2025. A replacement model is now explicit
configuration rather than another hardcoded default; current availability must be
checked against the [provider schedule](https://ai.google.dev/gemini-api/docs/deprecations).
The retained Dart SDK is
[not actively maintained](https://ai.google.dev/gemini-api/docs/libraries).
No dependency migration was introduced during this audit.

## C. Findings, evidence, and impact

Original locations below refer to the verified Git commit before these changes.
Credential contents are deliberately omitted.

| ID / severity | Component and original evidence | Root cause / impact | Disposition |
| --- | --- | --- | --- |
| C1 / P0 | `chat_service.dart:4-5,10` contained a provider credential literal passed from client code | Anyone able to inspect source or client bundles could recover it; validity was not tested | Removed the literal and default credential use. Existing exposure/history needs owner revocation or rotation; production proxy remains required |
| C2 / P1 | `chat_service.dart:10` hardcoded `gemini-pro` | Retired dependency can reject every valid question | Removed obsolete default; explicit provider/model configuration required |
| C3 / P1 | `chat_service.dart:15-16` sent only unrestricted user text; no catalog/recommendation access | Product, price, stock, compatibility, and recommendation claims were ungrounded | Added truthful UI scope and separate system policy. Verified grounding remains absent and cannot be guaranteed by a prompt |
| C4 / P2 | `chat_service.dart:15-16`; `chat_screen.dart:15` held display-only history | Follow-ups did not receive earlier turns | Successful bounded context added per service instance; failed turns roll back |
| C5 / P2 | `chat_screen.dart:20-22,104,109` gated only the send button | Enter could submit another request while awaiting a reply; replies could reorder | Handler, field, button, and service now guard overlapping requests |
| C6 / P2 | `chat_screen.dart:31-35` called `setState` after awaiting without checking `mounted` | Navigating away during a request could cause a lifecycle error | Mounted checks, controller disposal, and owned service disposal added |
| C7 / P2 | `chat_service.dart:13-19` had no application timeout or size bounds | Waiting and resource usage were insufficiently bounded | 30-second UI timeout; one underlying request; bounded input, output, history, and transcript |
| C8 / P2 | `chat_service.dart:18-19` returned `e.toString()` as assistant text | Provider diagnostics or raw response data could reach users; failures looked like answers | Fixed typed error messages, explicit visible error state and retry |
| C9 / P3 | `chat_screen.dart:15,50` rendered an empty list with no introduction | The supplied screenshot's blank pane is consistent with the initial state, not evidence of a connected backend | Truthful welcome/scope state added |
| C10 / P3 | `chat_screen.dart:50` had no scroll controller; composer used fixed white/dark styles | New replies could remain out of view; theme contrast was inconsistent | Automatic scroll and explicit theme-aware composer/message colors |
| C11 / P2 | Backend Git entry lacks `.gitmodules` mapping | Backend synchronization cannot be independently established | Documented; no URL or latest backend version invented |

The screenshot's duplicate/ghosted hint was not established as a separate Flutter
engine defect. The original pane/contrast issues are source-confirmed. The revised
field has one hint, no floating label, and no hint fade; widget/browser observations
must not be stretched into proof of a specific browser compositor root cause.

Safe behavior preserved: messages render through Flutter `Text`, not HTML or
JavaScript. No model-generated commands, links, or tool calls are executed. No
chat persistence or shared singleton was introduced, and no existing cross-user
conversation leakage was demonstrated.

## D. Implemented fixes and changed files

| File | Exact behavior changed |
| --- | --- |
| `lib/features/chat/chat_service.dart` | Removed embedded credential/retired default; added injectable provider/client boundary, fixed error contract, bounded successful context, timeout and concurrency guards, reset/dispose, separate grounding policy, complete-response validation |
| `lib/features/chat/chat_screen.dart` | Added safe lifecycle handling, all-path duplicate prevention, loading/errors/retry, input restoration, scope-aware empty state, reset, transcript bound, scroll, theme-aware composer |
| `.gitignore` | Added `chat.local.json` to prevent committing optional local development credentials |
| `test/chat_service_test.dart` | 31 deterministic service regressions |
| `test/chat_response_contract_test.dart` | 18 actual retained-SDK parser/request contract regressions |
| `test/chat_screen_test.dart` | 10 widget regressions |
| `docs/AI_CHATBOT_AUDIT.md` | This report |
| `docs/chatbot-audit/after-response.json` | Captured deterministic service/SDK replay, explicitly not live AI |
| `docs/chatbot-audit/*.png` | Isolated browser observations of the real running screen |

Production changes preserve the public `sendMessage(String)` success return type,
home entry point, and existing application/backend routes. Errors are now errors
instead of fabricated assistant replies. The provider adapter remains an actual
Gemini call when deliberately configured; production was not replaced by fixtures.

Default builds contain no provider credential and make no AI network call without
configuration. Local direct-provider development requires all of:

```json
{
  "GEARIX_ALLOW_DIRECT_AI": "true",
  "GEMINI_API_KEY": "<your-local-development-key>",
  "GEMINI_MODEL": "<a-model-enabled-for-your-provider-project>"
}
```

Keep that file outside source control, for example as ignored `chat.local.json`,
and pass it with `flutter run --dart-define-from-file=chat.local.json`. No such
credential file was created during this audit. These flags are **not secret
storage**: any configured key remains recoverable from client artifacts. Do not
publish a credential-bearing client build. A protected backend proxy is the
required production follow-up selected for deferral by the user.

The service accepts at most 2000 UTF-16 code units per message and 16000 per reply.
It keeps 10 successful turn pairs by default, configurable only within 1-20.
The UI keeps at most 40 visible messages. Provider output generation is capped at
2048 tokens. Client bounds are not server-enforced per-user quotas.

`Future.timeout` cannot cancel the retained SDK's HTTP operation. After a timeout,
the UI recovers and a late reply cannot enter history; the service refuses another
provider call until the underlying operation settles. Reset/dispose invalidates
old results. The SDK has no model-level close/cancel API, so transport cancellation
is still a limitation rather than a claimed fix.

## E. Before/after evidence

The user-provided before screenshot shows a blank transcript. The original source
initialized an empty list and rendered it directly. The updated running app has
an explicit explanation of general hardware help and the absence of live Gearix
facts. Submitting without credentials produces a visible configuration error with
retry and restored input, rather than attempting the embedded credential.

The following is an **actual deterministic replay** through the changed
`ChatService`, the retained SDK JSON parser, and the production response extractor.
It is a contract/history test, not evidence of live model intelligence. The full
capture is [after-response.json](chatbot-audit/after-response.json).

```json
{
  "firstUserMessage": "What is a GPU?",
  "fixtureReply": "A GPU renders graphics.",
  "followupRequestContents": [
    {"role": "user", "parts": [{"text": "What is a GPU?"}]},
    {"role": "model", "parts": [{"text": "A GPU renders graphics."}]},
    {"role": "user", "parts": [{"text": "What does it connect to?"}]}
  ],
  "followupFixtureReply": "A GPU usually connects through PCIe. Exact compatibility needs verified component models.",
  "configurationError": {
    "code": "notConfigured",
    "message": "AI chat is not configured for this app. Please try again later."
  }
}
```

Before, source analysis proves the follow-up request contained only the latest
user turn. No live before reply was collected or invented. The original embedded
credential was neither validated nor sent to a provider during this audit.

Raw JSON regression examples include `finishReason: "MAX_TOKENS"` with partial
compatibility text: it now raises `unavailable` and does not enter context.
`SAFETY`/`RECITATION` and blocked `promptFeedback` become `blocked`; malformed
JSON/types and unknown enums become sanitized errors. Text parts with Arabic and
newlines round-trip without truncation on valid `STOP` responses.

## F. Tests and verification

Commands run in the synchronized audit checkout:

| Command | Actual result |
| --- | --- |
| Existing `flutter test` baseline before service/UI changes | 155 passed, 0 failed |
| `flutter test test/chat_service_test.dart --no-pub` | 31 passed |
| `flutter test test/chat_response_contract_test.dart --no-pub` | 18 passed |
| `flutter test test/chat_screen_test.dart --no-pub --reporter expanded` | 10 passed |
| Final `flutter test --no-pub --reporter expanded` | 214 passed, 0 failed |
| Final `flutter analyze --no-pub` | No issues found |
| `git diff --check` | Passed |

The final full test log is
`C:/Users/moham/AppData/Local/Temp/gearix-chat-final-flutter-tests.log`.
An early analysis overlapped in-progress edits and reported missing interfaces;
the final analysis above supersedes that intermediate result.

Coverage against the requested scenarios:

| Scenario | What was actually exercised / limitation |
| --- | --- |
| Normal product question | User text/roles survive transport; real product factual accuracy is unverified because no catalog is attached |
| Recommendation request | Transport and policy boundary tested; live DR/PA integration absent |
| Compatibility question | Transport and incomplete-response rejection tested; no real build compatibility verification |
| Nonexistent product | Unknown-product wording remains user content; no database lookup exists to establish absence |
| Ambiguous message | Role/transport tested; clarifying behavior is instructed but not live-evaluated |
| Multi-turn / follow-up | Prior successful user/model turns included, correctly ordered and bounded |
| Missing/incomplete product data | No fabricated local data injection; actual retrieval unavailable; model grounding remains unresolved |
| AI unavailable | Sanitized provider exceptions, empty/blocked/malformed output, timeout, configuration error, and retry tested |
| Database/recommendation unavailable | Not exercised through chat: those dependencies are not integrated; no fallback simulates their data |
| Invalid API request | Empty/oversized client input rejected; no chat HTTP endpoint exists to claim backend API validation |
| JSON mapping | Actual SDK parser plus production response handling/request serialization, Unicode, malformed types and unknown enums tested |
| Concurrent users/conversations | Independent concurrent service instances do not share history; there is no server user/session binding to test |
| Prompt injection | Injection-looking JSON stays a user-role text part and is separate from trusted instructions; model resistance/factual grounding not proven |
| Frontend errors | Loading, all submission paths, failure/retry order, lifecycle, reset, scrolling, bounds, 320px light/dark layout tested |

No live Gemini request, authenticated response-quality benchmark, SQL chat query,
or DR/PA-through-chat call was made. No passing mock response is presented as
proof of chatbot intelligence or real product correctness. The SDK parser tests
use its non-public parser only in test code; production still uses the public SDK.

The running E: web app was rebuilt at `http://127.0.0.1:8080`. A redacted scan
confirmed the old credential is absent from current Dart sources and from served
`main.dart.js`; this does not erase Git history, cached old bundles, or the prior
credential's permissions. Isolated Chrome browser checks confirmed the welcome
state, a single readable focused hint, and an actual configuration error with
restored input and Retry; no fake assistant response was added. Screenshots:
[welcome](chatbot-audit/chat-welcome-desktop.png),
[focused composer](chatbot-audit/chat-composer-focused-desktop.png),
[configuration failure](chatbot-audit/chat-unconfigured-desktop.png), and
[320px screen](chatbot-audit/chat-unconfigured-mobile.png).
The browser flow also verified Retry, with zero page JavaScript errors and zero
Google provider requests. The isolated profile was closed without touching the
user's browser. Machine-readable observations are in
[browser-observations.json](chatbot-audit/browser-observations.json).

## G. Remaining limitations and required follow-up

1. Revoke or rotate the previously committed credential in its provider account.
   This external action was not performed. Git history and existing artifacts may
   retain it; removing the source literal is not revocation.
2. Implement a protected server-side provider proxy before production. It needs
   server-managed credentials, application authentication, authorization,
   per-user quotas, request cancellation, safe diagnostics, and validated DTOs.
3. Connect a canonical real product source and resolve Flutter string IDs versus
   backend integer IDs before product grounding. Do not infer live stock, prices,
   technical specifications, or product existence from the demonstration catalog.
4. If recommendations are integrated, call the existing DR/PA API with real IDs
   and preserve track, scores, warnings, evidence, status, and availability. Keep
   those facts structured and separate from model prose; do not alter ranking or
   compatibility rules.
5. The new system policy is a mitigation, not a guarantee against prompt injection
   or hallucination. No factual claim from an enabled development model becomes
   verified merely because that policy exists. Live scenario evaluations and
   structured factual validation are still needed.
6. Replace the unmaintained SDK in a separate justified migration and verify the
   selected model against the provider/project. No supported live model or key
   was supplied or validated in this run.
7. Restore the missing backend submodule URL/mapping to make backend Git
   synchronization reproducible. Do not infer its source repository from a hash.
8. Chat labels remain English, as before; this audit did not expand localization.
   Actual model language behavior was not benchmarked. Browser compositor-specific
   ghosting and all accessibility/keyboard variants are not comprehensively tested.

No historical evaluation dataset, reviewer annotation, recommendation ranking,
compatibility rule, or unrelated user work was modified.

## H. Final assessment

These statuses evaluate the actual capability, not just test-suite success.

| Area | Status | Evidence |
| --- | --- | --- |
| API Integration | Not Tested | SDK wire-contract fixtures pass; live Gemini access unconfigured/unverified; no backend chat API exists |
| Product Data Accuracy | Fail | No real product retrieval or factual grounding exists |
| Recommendation Integration | Fail | No DR/PA call or metadata flow exists in chat |
| Conversation Context | Pass | Bounded successful turns, follow-ups, reset, rollback and concurrent instance isolation tested |
| Response Quality | Not Tested | No live model evaluation; deterministic reply wording is not quality evidence |
| Security | Fail | Embedded default removed and errors sanitized, but prior credential exposure and production proxy/grounding requirements remain |
| Error Handling | Pass | Typed configuration, invalid input, busy, timeout, provider/JSON, block, incomplete-response, and lifecycle failures tested |
| Frontend Integration | Pass | Widget tests and isolated desktop/320px browser smoke pass; live grounded/provider answers remain unverified |

The client is more reliable and fails clearly when unconfigured. The chatbot is
not production-ready as a factual Gearix shopping or compatibility assistant.

## Later local runtime verification

After the audit, on 2026-11-02, the user supplied a provider credential through the
ignored local configuration file. A live isolated-browser check then verified a
real Gemini response through the Flutter chat screen: HTTP 200, finish reason
`STOP`, the answer rendered, no configuration/service/timeout error, and zero page
JavaScript errors. The question compared NVIDIA GTX and RTX in general terms.

The configured `gemini-3.8-flash` model returned HTTP 503 during diagnosis, so the
local development setting was changed to `gemini-3.1-flash-lite` after verifying
that model with the user's provider project. No model name was hardcoded into the
application, and no credential or local configuration file is included in Git.

This later smoke check establishes working local provider connectivity and answer
rendering. It is not a comprehensive response-quality evaluation and does not
change the findings about absent database/recommendation grounding, production
credential protection, or the missing backend submodule mapping. The test results
and unconfigured screenshots above describe the original audit run.
