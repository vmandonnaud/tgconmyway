# Firebase Auth provider toggles

## Purpose

How to flip Firebase Auth sign-in providers (email/password, anonymous, phone,
Google, Apple, …) on or off via the Identity Toolkit Admin REST API. Read this
the moment a correct client call returns `operation-not-allowed` — that error
almost always means the provider is disabled on the project, not that your code
is wrong.

---

## Why this exists

Sign-in providers are **project-level state, not app-level state.** The client
SDK can call `createUserWithEmailAndPassword` perfectly correctly and still get
`FirebaseAuthException(code: 'operation-not-allowed')` if the email provider
isn't enabled in the project's Identity Platform config. There is no warning at
SDK init and no banner in the console — just a runtime error on the first sign-up
attempt.

This bit OMW once: the project shipped anonymous-only; when the client was
rewired to email/password without first enabling the provider, every
`createAccountWithEmail` returned `operation-not-allowed`. The fix is a one-line
PATCH below.

Because provider state is per-project, **re-spinning a new Firebase project (e.g.
a staging environment) requires re-flipping every provider you depend on** —
there is no `firebase init`-style copy-from-template for this.

---

## The endpoint

```
PATCH https://identitytoolkit.googleapis.com/admin/v2/projects/omw-ec087/config?updateMask=<fields>
```

Auth: `gcloud auth print-access-token` (authenticate as the project Owner Google
account). The header `X-Goog-User-Project: omw-ec087` is **required** — ADC
tokens carry no default quota project.

`updateMask` quirks:

- Comma-separated dotted paths into the `signIn` block, no spaces.
- The body must include the full parent path even though `updateMask` does the
  field selection.
- **Without `updateMask`, the PATCH replaces the entire `signIn` block** —
  dropping other providers and the `hashConfig`. Always include it.

---

## Inspect current state

```bash
TOKEN=$(gcloud auth print-access-token)
/usr/bin/curl -s -H "Authorization: Bearer $TOKEN" -H "X-Goog-User-Project: omw-ec087" \
  "https://identitytoolkit.googleapis.com/admin/v2/projects/omw-ec087/config" \
  -o /tmp/idtk-config.json
python3 -c "import json; print(json.dumps(json.load(open('/tmp/idtk-config.json')).get('signIn',{}), indent=2))"
```

The `signIn` block looks like
`{"email": {"enabled": …, "passwordRequired": …}, "anonymous": {"enabled": …},
"phoneNumber": {"enabled": …}, "hashConfig": {…}}`. A `null`/missing provider
means disabled.

---

## Common toggles

**Enable email/password:**

```bash
TOKEN=$(gcloud auth print-access-token)
/usr/bin/curl -s -X PATCH \
  -H "Authorization: Bearer $TOKEN" -H "X-Goog-User-Project: omw-ec087" \
  -H "Content-Type: application/json" \
  "https://identitytoolkit.googleapis.com/admin/v2/projects/omw-ec087/config?updateMask=signIn.email.enabled,signIn.email.passwordRequired" \
  -d '{"signIn":{"email":{"enabled":true,"passwordRequired":true}}}'
```

`passwordRequired: false` means email-link only (no password sign-up); `true` is
the standard combo.

**Disable anonymous:**

```bash
/usr/bin/curl -s -X PATCH \
  -H "Authorization: Bearer $(gcloud auth print-access-token)" -H "X-Goog-User-Project: omw-ec087" \
  -H "Content-Type: application/json" \
  "https://identitytoolkit.googleapis.com/admin/v2/projects/omw-ec087/config?updateMask=signIn.anonymous.enabled" \
  -d '{"signIn":{"anonymous":{"enabled":false}}}'
```

Existing anonymous sessions keep working until they sign out (their refresh
tokens stay valid for the lifetime of the keychain entry); new
`signInAnonymously()` calls then return `admin-restricted-operation`. Reversible.

**Phone / federated:** phone is `signIn.phoneNumber.enabled`. Federated providers
(Google, Apple, GitHub, …) are **not** in the `signIn` block — they live under
`oauthIdpConfigs` and need separate per-IDP calls with client id/secret. Docs:
<https://firebase.google.com/docs/reference/identity-platform/rest/v2/projects/updateConfig>.

---

## Gotchas

1. **Without `updateMask` the PATCH wipes the whole `signIn` block** — always
   include it.
2. **`hashConfig` is project scrypt-secret state. Never include it in a PATCH
   body** — writing it would destroy existing password hashes. Reading via GET is
   fine.
3. **`X-Goog-User-Project: omw-ec087` is required** on every call.
4. **Long JSON responses get auto-summarised by some terminal tooling** — redirect
   curl to `/tmp/*.json` and parse with `python3`.
5. **Provider toggles don't propagate to app build artifacts** — the binary just
   calls SDK methods and gets `operation-not-allowed` if the project disallows.
   A build produced before the toggle works identically after, as long as its
   call shape matches an enabled provider.
6. **Changes are immediate** at Firebase's end — no CDN propagation delay.
