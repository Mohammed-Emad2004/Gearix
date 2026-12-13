# Gearix Stripe Sandbox return pages and webhook preparation

## Result

**Browser return pages verified. Sandbox payment and webhook delivery untested.**
The local Flutter Web origin is `http://localhost:5300`. The API uses
`http://127.0.0.1:5221`. No tunnel was installed or started, no Dashboard
destination was registered, and no payment configuration or User Secrets were changed.

## Development return URLs

Copy these strings literally into the corresponding settings only during a separately
approved Sandbox configuration step. The reference belongs to the Flutter hash route.
Characters after `#` stay in the browser and are not sent to the local web server.

| Setting | Local URL |
|---|---|
| `Payments:SuccessUrl` | `http://localhost:5300/#/checkout/success?session_id={CHECKOUT_SESSION_ID}` |
| `Payments:CancelUrl` | `http://localhost:5300/#/checkout/cancel` |

Stripe substitutes the placeholder when it redirects the customer. Browser verification used
a synthetic session ID. Actual Stripe substitution and redirects require a separate Sandbox test.
These loopback addresses are for a browser on the development PC.

The existing named routes include `/checkout` and `/order-success`. The latter accepts
demo order arguments and supplies fallback order details on a direct visit. No suitable Stripe
cancel route was found. The new routes share a localized return screen and preserve the demo flow.
The success view accepts a single, syntactically plausible Sandbox Session ID, explains how
Gearix confirms payment, and gives guidance for a missing, malformed, duplicate, or unsupported
reference. The ID is never displayed or used to update payment state. The cancel view describes
an interrupted checkout. Both pages link to the catalog and use the existing theme,
English/Arabic localization, directional layout, and a scrollable width-constrained card.

## Local verification

From `C:\Users\yamim\Gearix` in PowerShell:

```powershell
flutter test --no-pub test/stripe_return_test.dart
flutter analyze --no-pub
flutter build web --no-pub
```

- Seven focused widget tests passed, covering a synthetic success reference, missing/empty,
  invalid, malformed encoding, duplicate parameters, and Arabic RTL cancel navigation on a
  320-pixel-wide viewport.
- Flutter analysis reported no issues. The web build succeeded and produced `build/web`.
- Port 5300 was available. A new local Flutter debug session was launched there. Chrome
  loaded the success URL with a synthetic ID, the success URL without an ID, and the cancel
  URL directly after reload. The expected messages appeared, and the store button navigated
  to `/#/products`. No existing process was stopped or restarted.

## HTTPS webhook delivery — prepared instructions only

Neither `cloudflared` nor `ngrok` was detected on PATH, in the common Windows install
locations checked, or in the installed-program registry entries checked. A portable binary
elsewhere on the machine cannot be ruled out. The plan below uses **one named Cloudflare
tunnel**, a hostname in a Cloudflare-managed DNS zone you control, and a default-deny
ingress configuration. The public hostname, authorized Cloudflare account, and tunnel
credentials were not verified. A quick tunnel forwarding the entire API would expose
other routes.

**Actions required before delivery testing:** install or locate the official client,
authorize it, create a named tunnel and DNS route, start the connector, then register
the Sandbox destination. These actions were not executed in this phase.

1. After approval, use PowerShell on the development PC, from any directory:

   ```powershell
   cloudflared --version
   cloudflared tunnel login
   cloudflared tunnel create gearix-stripe-sandbox
   ```

2. Record the generated tunnel UUID privately. Prepare a dedicated local file
   `%USERPROFILE%\.cloudflared\gearix-stripe.yml` **outside the repository**.
   Replace the UUID, credentials-file path, and hostname with your own values.
   Keep the tunnel credentials file private.

   ```yaml
   tunnel: <TUNNEL-UUID>
   credentials-file: 'C:\Users\yamim\.cloudflared\<TUNNEL-UUID>.json'
   ingress:
     - hostname: <SANDBOX-WEBHOOK-HOSTNAME>
       path: ^/api/webhooks/stripe$
       service: http://127.0.0.1:5221
     - service: http_status:404
   ```

3. In PowerShell, from any directory, validate routing **before** publishing the hostname.
   The webhook URL must match the first rule; Swagger and the catalog must match the
   final 404 rule. These local rule checks do not deliver webhook events.

   ```powershell
   $cfg = Join-Path $env:USERPROFILE '.cloudflared\gearix-stripe.yml'
   $webhookHost = '<SANDBOX-WEBHOOK-HOSTNAME>'
   cloudflared tunnel --config $cfg ingress validate
   cloudflared tunnel --config $cfg ingress rule "https://$webhookHost/api/webhooks/stripe"
   cloudflared tunnel --config $cfg ingress rule "https://$webhookHost/swagger/index.html"
   cloudflared tunnel --config $cfg ingress rule "https://$webhookHost/api/Product"
   cloudflared tunnel route dns gearix-stripe-sandbox $webhookHost
   cloudflared tunnel --config $cfg run gearix-stripe-sandbox
   ```

   Keep the connector terminal open only for the approved delivery window. Forward the
   request straight to the ASP.NET handler: no Worker, JSON parsing/reserialization,
   authentication interstitial, request-header rewrite, or body transformation. Preserve
   the raw body and `Stripe-Signature`. Use ordinary informational logging; avoid debug
   header logging, request capture, and payload inspection. No inbound firewall rule is
   part of this outbound tunnel setup.
   [Cloudflare ingress configuration and rule checks](https://developers.cloudflare.com/tunnel/features/locally-managed-tunnels/configuration-file/)

4. In the **Gearix Sandbox/Test Mode** Dashboard, go to **Workbench → Webhooks** and
   create an event destination for events on the Gearix account. Choose **Webhook endpoint**
   and the compatible **snapshot** event format/version for the SDK. The project documents
   `2026-11-18.endive` for Stripe.NET 53.2.0; confirm the destination version before use.
   Enter `https://<SANDBOX-WEBHOOK-HOSTNAME>/api/webhooks/stripe`. Subscribe to
   `checkout.session.completed`, `checkout.session.expired`, `payment_intent.succeeded`,
   `payment_intent.payment_failed`, and `payment_intent.processing`.

5. On **that Sandbox destination**, use **Reveal** for its signing secret. Follow the
   existing Gearix secret-rotation procedure and transfer the matching secret privately
   to `Stripe:WebhookSecret` only in an approved configuration phase. A Stripe CLI
   listener has its own signing secret. Do not put either secret in commands, tunnel
   YAML, screenshots, source, or logs. The backend validates the signature over the raw
   request and rejects live-mode events. [Stripe webhook documentation](https://docs.stripe.com/webhooks)

## Boundaries and remaining blockers

The browser landing pages do not look up a Session, reconcile an order, or initiate
Stripe Checkout. The existing Flutter demo checkout is unchanged. Payments remain disabled.
A public destination, compatible version, Sandbox account/credential verification, and
approved payment configuration are still required. No webhook, order, Session, PaymentIntent,
or charge was created, and no SQL or backend payment changes were made.

## Files changed in this phase

- `lib/navigation/app_routes.dart`, `lib/app.dart` — route names and dispatch.
- `lib/screens/checkout/stripe_return_screen.dart` — shared return view.
- `lib/l10n/app_en.arb`, `lib/l10n/app_ar.arb` and generated
  `lib/l10n/generated/app_localizations{,_en,_ar}.dart` — localized strings.
- `test/stripe_return_test.dart` — focused route, input, locale, and navigation tests.
- `GEARIX_STRIPE_RETURN_PAGES_REPORT.md` — this report.
