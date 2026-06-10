# Firebase App Check

## Purpose

App Check attests app integrity in front of Firestore and Identity Toolkit. This
runbook captures the root cause of a chronic 100%-INVALID incident, the
two-second verification that diagnoses it, and the REST playbooks for verdict
metrics, debug tokens, and the enforcement flip. Read before debugging "App
Check INVALID" verdicts or before flipping enforcement.

---

## The durable lesson: capability on the profile ≠ entitlement in the binary

If an Apple capability works via an entitlement (App Attest / DeviceCheck,
keychain-access-groups, associated-domains, …), the key must be in **both**
places:

- **Apple Developer portal → App ID → Capabilities** — enables it so Apple's
  infrastructure will sign profiles that grant it.
- **The Xcode `*.entitlements` file** — what `codesign` actually embeds into the
  binary.

Having the capability only on the App ID / provisioning profile is a **silent
no-op**: the binary is not entitled, and every runtime call into that capability
fails at the OS level.

---

## The incident (resolved) and its evidence chain

**Symptom:** 100% INVALID App Check verdicts; Cloud Functions logging
`FirebaseAppCheckError: Decoding App Check token failed. Make sure you passed the
entire string JWT` on every callable.

**Root cause:** `Runner.entitlements` and `Runner.Release.entitlements` did
**not** declare `com.apple.developer.devicecheck.appattest-environment`, so the
signed `Runner.app` was not entitled to use App Attest — even though the
provisioning profile *did* carry the capability. Without the entitlement,
`DCAppAttestService` calls failed at the iOS OS level
(`devicecheckd(AppAttestInternal) <Error>`, 60+/min), Firebase's
attest-with-DeviceCheck-fallback provider got stuck in a retry loop, and every
request shipped the SDK's hardcoded placeholder (base64 of
`{"error":"UNKNOWN_ERROR"}` — not a JWT) in the `X-Firebase-AppCheck` header,
which backends rejected as INVALID.

**Fix:** add the entitlement to both files —
`<key>com.apple.developer.devicecheck.appattest-environment</key><string>development</string>`
in `Runner.entitlements` and `<string>production</string>` in
`Runner.Release.entitlements`. Rebuild, reinstall.

**Result:** verdicts flipped to 100% VALID within minutes; zero
`devicecheckd(AppAttestInternal) <Error>` lines; zero "Decoding App Check token
failed" entries.

**Provider note:** on the success path the iOS SDK chose classic **DeviceCheck**
(`DCDevice.generateToken`), not App Attest. So the DeviceCheck key (Key ID +
`.p8`, **stored in the team secret vault, not in git**) remains load-bearing —
do not revoke it. The entitlement fix didn't make App Attest the active provider;
it unstuck the fallback probe so DeviceCheck could run cleanly.

---

## The two-second diagnosis

```bash
codesign -d --entitlements :- build/ios/Release-iphoneos/Runner.app
```

If `com.apple.developer.devicecheck.appattest-environment` is **not** listed, the
entitlement didn't make it into the binary — that's the bug, regardless of what
the provisioning profile says.

Capture OS-level attestation failures from a USB device:

```bash
brew install libimobiledevice
idevicesyslog -u <UDID> > /tmp/idevice.log 2>&1 &
# exercise the app, then:
pkill idevicesyslog
grep -E "Runner\(DeviceCheck\)|AppAttestInternal|devicecheckd|GACAppAttest" /tmp/idevice.log
```

---

## REST playbooks

All `firebaseappcheck.googleapis.com` config calls require the quota header
`X-Goog-User-Project: omw-ec087` (ADC tokens carry no default quota project). Get
a bearer with `gcloud auth print-access-token` (authenticate as the project Owner
Google account). The iOS App ID is `1:508192487940:ios:4fdad85b910f6e1cc15351`.

**Verdict counts (Cloud Monitoring):**

```bash
TOKEN=$(gcloud auth print-access-token)
FILTER='metric.type="firebaseappcheck.googleapis.com/services/verdict_count"'
/usr/bin/curl -s -G \
  -H "Authorization: Bearer $TOKEN" \
  --data-urlencode "filter=$FILTER" \
  --data-urlencode "interval.startTime=<ISO-8601-UTC>" \
  --data-urlencode "interval.endTime=<ISO-8601-UTC>" \
  --data-urlencode "aggregation.alignmentPeriod=60s" \
  --data-urlencode "aggregation.perSeriesAligner=ALIGN_SUM" \
  "https://monitoring.googleapis.com/v3/projects/omw-ec087/timeSeries" -o /tmp/appcheck.json
```

Labels: `metric.labels.security ∈ {VALID, INVALID, UNKNOWN}`,
`metric.labels.result ∈ {ALLOW, DENY}`, `resource.labels.service_id ∈
{firestore.googleapis.com, identitytoolkit.googleapis.com, …}`.
`monitoring.googleapis.com` accepts a default-quota-project token; only the
`firebaseappcheck.googleapis.com` config endpoints need the
`X-Goog-User-Project` override. See [observability.md](observability.md) for the
parse-with-python3 pattern.

**Register a debug token:**

```bash
APP="1:508192487940:ios:4fdad85b910f6e1cc15351"
/usr/bin/curl -X POST \
  "https://firebaseappcheck.googleapis.com/v1beta/projects/omw-ec087/apps/${APP}/debugTokens" \
  -H "Authorization: Bearer $(gcloud auth print-access-token)" \
  -H "X-Goog-User-Project: omw-ec087" \
  -H "Content-Type: application/json" \
  -d '{"displayName":"<label>","token":"<UUID-from-app-log>"}'
```

**Flip enforcement (dangerous; reversible):** gate is ≥99% VALID sustained for
48h.

```bash
/usr/bin/curl -X PATCH \
  "https://firebaseappcheck.googleapis.com/v1/projects/omw-ec087/services/firestore.googleapis.com?updateMask=enforcementMode" \
  -H "Authorization: Bearer $(gcloud auth print-access-token)" \
  -H "X-Goog-User-Project: omw-ec087" \
  -H "Content-Type: application/json" \
  -d '{"enforcementMode":"ENFORCED"}'
```

Repeat for `identitytoolkit.googleapis.com`. Reverse by setting `enforcementMode`
back to `UNENFORCED`. **Do not flip** until the soak establishes sustained VALID
≥99%.

> The DeviceCheck `.p8` key rotation (PATCH `deviceCheckConfig`) follows the same
> REST shape; the key id and key material are in the team vault — not
> reproduced here.
