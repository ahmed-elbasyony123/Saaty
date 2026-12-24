# Desktop Google Calendar sign-in (Windows)

Saaty connects to Google Calendar on Windows with the OAuth 2.0 flow that
RFC 8252 prescribes for native apps: an **authorization code with PKCE `S256`**
delivered to a **loopback redirect** (`http://127.0.0.1:<ephemeral port>`), with
consent taken in the user's **default browser**. No embedded web view, no
`googleapis_auth`, no Android-style `GoogleSignIn`.

Implementation: `lib/platform/desktop/desktop_google_calendar_auth_adapter.dart`,
with the two system boundaries in `google_oauth_client.dart` (Google's token,
revoke and userinfo endpoints) and `system_browser_launcher.dart`.

## Build-time configuration

| `--dart-define` | Meaning |
| --- | --- |
| `GOOGLE_DESKTOP_CLIENT_ID` | Client id of a Google Cloud OAuth client of type **Desktop app**. Empty means the feature stays dark: `isConfigured` is false, no socket is bound, and the Settings screen says the feature is not configured. |
| `GOOGLE_DESKTOP_CLIENT_SECRET` | The matching client secret. Sent only when non-empty. |

Scopes requested: `email` and
`https://www.googleapis.com/auth/calendar.events`. `access_type=offline` and
`prompt=consent` are sent so Google issues a refresh token.

## What is stored, and where

`SecureSecretStore` (key `saaty_google_oauth_tokens`, Windows Credential
Manager) holds one JSON object: `refresh_token`, `access_token`, `expires_at`,
`email`, `scopes`. Access tokens are refreshed 60 seconds before expiry; a
refresh answered with `invalid_grant` clears the stored session and the app asks
the user to connect again. Signing out revokes the token at
`oauth2.googleapis.com/revoke` before clearing local state.

## Where the credentials come from

The release workflow supplies both values from repository secrets, so a build
from CI is configured without anyone passing flags by hand:

- `secrets.GOOGLE_DESKTOP_CLIENT_ID` -> `--dart-define=GOOGLE_DESKTOP_CLIENT_ID`
- `secrets.GOOGLE_DESKTOP_CLIENT_SECRET` -> `--dart-define=GOOGLE_DESKTOP_CLIENT_SECRET`

Neither is echoed or logged. They are wired into every build step that produces
a runnable app: the Android release build today, and the Windows job described
at the foot of `.github/workflows/release.yml` once `windows/` lands. A local
`flutter run` needs the same two `--dart-define`s passed explicitly.

## Empirical verification checklist

1. **Client credentials are wired in CI - done.** The repository secrets
   `GOOGLE_DESKTOP_CLIENT_ID` and `GOOGLE_DESKTOP_CLIENT_SECRET` exist and are
   passed as the two defines above, so a CI build is configured.
2. **Is the OAuth consent screen `In Production`?** - *not verifiable from the
   code, and not yet checked.* With an *External* app left in **Testing**,
   Google expires refresh tokens after 7 days, which surfaces as the
   `invalid_grant` reconnect path a week after a successful connect. Confirm the
   publishing status in Google Cloud console -> *APIs & Services* -> *OAuth
   consent screen*, and record the answer here.

Related, and also only observable against the real endpoint: the adapter sends
`client_secret` when `GOOGLE_DESKTOP_CLIENT_SECRET` is non-empty and omits it
when empty, so it works whether or not Google requires the secret alongside the
PKCE `code_verifier` for a Desktop-app client. If a real exchange is ever
rejected with `invalid_client`, that is the answer, and the fix is the secret
being present.
