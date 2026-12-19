# Gearix Authentication Configuration

This implementation uses the existing ASP.NET Core API as the sole application authentication backend. Provider credentials are validated by ASP.NET Core; Flutter stores only the Gearix JWT.

## ASP.NET Core settings

Provide the following values through ASP.NET Core User Secrets locally or the deployment secret manager. Do not put provider secrets in `appsettings.json` or Flutter:

```powershell
dotnet user-secrets set "Authentication:Google:ClientId" "<GOOGLE_WEB_CLIENT_ID>" --project Shopify-Backend-API/Shopify.Api
dotnet user-secrets set "Authentication:Facebook:AppId" "<FACEBOOK_APP_ID>" --project Shopify-Backend-API/Shopify.Api
dotnet user-secrets set "Authentication:Facebook:AppSecret" "<FACEBOOK_APP_SECRET>" --project Shopify-Backend-API/Shopify.Api
dotnet user-secrets set "Authentication:Facebook:GraphApiVersion" "<SUPPORTED_GRAPH_API_VERSION>" --project Shopify-Backend-API/Shopify.Api
```

Keep the existing `Jwt:SecretKey`, issuer, audience, and SQL connection configuration in their current server-side secret/configuration sources. Google `ClientId` must be the same Web/server OAuth client ID used as the Google ID token audience. Facebook's App Secret is server-only. The Flutter app sends provider tokens only to `POST /api/Auth/ExternalLogin`.

## Google Android

1. Create a Google Cloud OAuth client for Android using the app package and signing SHA-1/SHA-256 fingerprints. The current Android application ID is `com.example.hardware_app`; replace it with the registered production application ID before release.
2. Create a Web application OAuth client in the same project. Use its public client ID for both the backend `Authentication:Google:ClientId` setting and Flutter's `GOOGLE_SERVER_CLIENT_ID` define.
3. Include debug, local release, and Play App Signing fingerprints as appropriate. No Google client secret belongs in the app.

Example Android run:

```powershell
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:5221 --dart-define=GOOGLE_SERVER_CLIENT_ID=<GOOGLE_WEB_CLIENT_ID>
```

## Google iOS

Create an iOS OAuth client for the Xcode bundle identifier, set `GOOGLE_CLIENT_ID` to that public ID and `GOOGLE_SERVER_CLIENT_ID` to the Web/server client ID. Add the reversed iOS client ID URL scheme required by Google's iOS SDK to the iOS Runner URL types. Current Xcode bundle identifier: `com.example.hardwareApp`.

Example:

```sh
flutter run --dart-define=API_BASE_URL=https://<trusted-api-host> --dart-define=GOOGLE_CLIENT_ID=<GOOGLE_IOS_CLIENT_ID> --dart-define=GOOGLE_SERVER_CLIENT_ID=<GOOGLE_WEB_CLIENT_ID>
```

Google sign-in through the app-rendered button is currently Android/iOS only; Flutter Web requires Google's provider-rendered web button and is not enabled here.

## Facebook Android

1. Add the Facebook Login product to a Meta developer application.
2. Register the current package name (`com.example.hardware_app`) and Base64 SHA-1 key hashes in the Meta dashboard. Register the debug and release/Play App Signing hashes.
3. Supply the public App ID and public Client Token as Gradle project properties when building. The App Secret remains only in ASP.NET Core User Secrets/deployment secrets.

For a PowerShell session, set the two Gradle properties in the environment before invoking Flutter:

```powershell
$env:ORG_GRADLE_PROJECT_FACEBOOK_APP_ID = "<FACEBOOK_APP_ID>"
$env:ORG_GRADLE_PROJECT_FACEBOOK_CLIENT_TOKEN = "<FACEBOOK_CLIENT_TOKEN>"
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:5221
```

The Android manifest reads those values through Gradle placeholders. Defaults are deliberately unusable (`0`); the SDK must fail closed when credentials are absent. Do not commit real values in Gradle properties or source.

## Facebook iOS and Web

For iOS, register the Runner bundle identifier in Meta, add the `fb<APP_ID>` URL scheme, `FacebookAppID`, `FacebookClientToken`, and display name to the Runner `Info.plist`, and configure the required key hashes/provider settings. The current provider implementation requests classic Facebook access tokens. If iOS returns a Limited Login OIDC token, it is rejected because the backend currently validates Facebook access tokens through Meta's token-debugging and `/me` APIs. Do not treat Limited Login as a successful Gearix sign-in.

Facebook Web sign-in is not enabled. It needs the Facebook JavaScript SDK initialization, HTTPS/localhost, approved domains, and an app ID; the current UI must report it as unavailable rather than pretend success.

## Account and session behavior

- `POST /api/Auth/Register` creates the Identity user and returns `201 Created` without a token; the UI returns to login.
- Login and external login return the existing PascalCase `Token` and `Expiration` fields. JWT lifetime is three hours.
- Flutter stores the Gearix token only with `flutter_secure_storage`, and considers the local session expired using the earlier of the response expiration and JWT `exp` claim.
- No refresh-token, profile validation, or server-side logout/revocation endpoint exists. Logout removes the local token; it cannot revoke a previously issued JWT. A protected API response of `401` clears the local session when the request is explicitly marked authenticated.
- Email addresses already present in Gearix are not automatically linked to a provider login. The user must use the existing account; no account-linking endpoint exists.
- ASP.NET Identity's existing `AspNetUserLogins` table stores external provider IDs. No migration is required for this implementation.
