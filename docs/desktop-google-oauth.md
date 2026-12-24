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

## Empirical verification checklist (needs a real client id)

Two facts cannot be settled by unit tests and have to be confirmed once against
a real Google Cloud project. Record the answer here when it is done.

1. **Does `oauth2.googleapis.com/token` require `client_secret` alongside the
   PKCE `code_verifier` for a Desktop-app client?**
   The adapter sends the secret when `GOOGLE_DESKTOP_CLIENT_SECRET` is
   non-empty and omits it when empty, so either answer works, but the release
   build needs the right one. Confirm with a real code exchange: build once with
   the secret and once without, and note which one the token endpoint accepts
   (and whether it answers `invalid_client` without it).
2. **Is the OAuth consent screen `In Production`?**
   With an *External* app left in **Testing**, Google expires refresh tokens
   after 7 days, which shows up as `invalid_grant` recovery a week after a
   successful connect. Confirm the publishing status in Google Cloud console →
   *APIs & Services* → *OAuth consent screen*.

Status: **not yet verified** — both need credentials this change did not have.
