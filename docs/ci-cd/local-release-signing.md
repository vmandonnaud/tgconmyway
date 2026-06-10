# Local release signing on a USB iPhone

## Purpose

How to run a **Release**-configuration build directly on a USB-connected iPhone
from your own machine — useful for soaking App Check verdicts, performance,
push, or deep links without going through TestFlight. This is a **local
workflow patch that must never be committed**; CI's `ios-testflight` job depends
on the committed Manual + Distribution signing config. Read this together with
[../operations/app-check.md](../operations/app-check.md).

---

## Why it's needed

Apple **Distribution** certificates are Manual-signing only — they require the
App Store Distribution provisioning profile, which can sign for *upload* but not
for direct install on a device. To install a Release build on a USB phone, the
Release configuration must temporarily use **Automatic** signing with the
**Apple Development** cert from your Mac's keychain and the development
entitlements.

---

## Apply the patch (local only — never `git add` this)

Open `ios/Runner.xcodeproj/project.pbxproj`, find the **Release** build
configuration block for the `Runner` target (search for
`CODE_SIGN_ENTITLEMENTS = Runner/Runner.Release.entitlements;`), and apply:

```diff
-				CODE_SIGN_ENTITLEMENTS = Runner/Runner.Release.entitlements;
-				"CODE_SIGN_IDENTITY[sdk=iphoneos*]" = "Apple Distribution";
-				CODE_SIGN_STYLE = Manual;
+				CODE_SIGN_ENTITLEMENTS = Runner/Runner.entitlements;
+				CODE_SIGN_STYLE = Automatic;
 				CURRENT_PROJECT_VERSION = "$(FLUTTER_BUILD_NUMBER)";
 				DEVELOPMENT_TEAM = 3D6KH36DB5;
 				ENABLE_BITCODE = NO;
...
-				PROVISIONING_PROFILE_SPECIFIER = "OMW App Store Distribution";
 				SWIFT_OBJC_BRIDGING_HEADER = "Runner/Runner-Bridging-Header.h";
```

Net effect on the Release config:

- `CODE_SIGN_ENTITLEMENTS`: `Runner.Release.entitlements` → `Runner.entitlements`
  (dev `aps-environment`, dev `appattest-environment`).
- `CODE_SIGN_IDENTITY[sdk=iphoneos*]`: `Apple Distribution` → removed (Automatic
  picks Apple Development from the keychain).
- `CODE_SIGN_STYLE`: `Manual` → `Automatic`.
- `PROVISIONING_PROFILE_SPECIFIER`: `OMW App Store Distribution` → removed.

## Verify, then run

```bash
git diff --stat ios/Runner.xcodeproj/project.pbxproj
# expected: 1 file changed, 2 insertions(+), 4 deletions(-)

flutter run --release -d <your-usb-iphone-udid>
```

## Revert before any CI-visible push (mandatory)

```bash
git checkout -- ios/Runner.xcodeproj/project.pbxproj
git diff --stat ios/Runner.xcodeproj/project.pbxproj   # expected: empty
```

Pushing a tag with this patch in place would break CI signing — the
`ios-testflight` job uses the committed Manual + Apple Distribution +
"OMW App Store Distribution" profile, which wouldn't be found in CI's keychain.

---

## Companion entitlement note (load-bearing — do not remove)

Both `Runner.entitlements` (dev) and `Runner.Release.entitlements` (release)
**must** declare `com.apple.developer.devicecheck.appattest-environment`
(`development` and `production` respectively). This was the root cause of a
chronic 100%-INVALID App Check incident — see
[../operations/app-check.md](../operations/app-check.md). Do not remove this key
from either file.

## When this patch can drift

- After regenerating the Xcode project (`flutter create .` overwrites parts of
  pbxproj) — re-apply manually.
- After changing the bundle id, team id, or distribution profile name on the
  Apple Developer portal — update the committed config first, then re-apply this
  patch on top.
- After an Xcode major upgrade — Xcode sometimes rewrites pbxproj on first open;
  diff before committing anything Xcode touched.
