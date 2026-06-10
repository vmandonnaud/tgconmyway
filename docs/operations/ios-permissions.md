# iOS permissions — the TCC purpose-string contract

## Purpose

A rule that will reject your TestFlight upload if you break it: adding any
Flutter plugin that links a TCC-protected iOS framework requires the matching
`NS*UsageDescription` in `ios/Runner/Info.plist` **in the same commit** — even if
your code never calls the API at runtime. Read before adding any
permission-touching plugin to `pubspec.yaml`.

---

## The contract

Apple's App Store Connect static analyzer scans **linked Mach-O symbols** at
upload time. Any reference to a TCC-protected framework (EventKit, Photos,
Camera, Microphone, Contacts, HealthKit, Speech, Bluetooth, Motion, FaceID, …)
demands a purpose string in the **host bundle's** `Info.plist` — symbol presence
is the trigger; the runtime call path is irrelevant. Apple's own message says so:
*"While your app might not use these APIs, a purpose string is still required."*

Concrete failure that motivated this note: a calendar plugin that links
EventKit/EventKitUI shipped without `NSCalendarsUsageDescription`; ASC rejected
the upload with `ITMS-90683`. Adding the three calendar keys cleared it.

Two more facts that bite:

- **ASC does not re-scan a rejected build.** Increment the tag (`v1.0.0-rc.N+1`)
  and re-upload. `$CI_PIPELINE_IID` auto-bumps `CFBundleVersion`, so no
  `pubspec.yaml` edit is needed for the rebuild.
- **A green `ios-testflight` job does NOT prove the build will clear ASC.** The
  rejection email arrives 10–30 minutes after upload, separate from the pipeline
  status.
- The plugin's own `*-Info.plist` under `ios/Pods/Target Support Files/` is a
  generic framework plist and never carries usage strings — only the host
  bundle's `Runner/Info.plist` is what ASC scans.

---

## How to apply

1. When `pubspec.yaml` gains a new iOS-permission-touching plugin, grep the
   plugin's source for framework imports to identify the TCC framework:
   `grep -rl "import " ~/.pub-cache/hosted/pub.dev/<plugin>-*/ios/Classes/*.swift`.
2. Add the corresponding `NS*UsageDescription` (and any iOS 17+ split keys) to
   `ios/Runner/Info.plist` in the **same commit** as the plugin.

---

## Framework → plugin → Info.plist key mapping

| iOS framework | Example triggering plugins | `Info.plist` keys |
|---|---|---|
| EventKit / EventKitUI | `add_2_calendar`, `device_calendar` | `NSCalendarsUsageDescription` + iOS 17 `NSCalendarsWriteOnlyAccessUsageDescription`, `NSCalendarsFullAccessUsageDescription` |
| Photos | `image_picker` (gallery), `photo_manager`, `wechat_assets_picker` | `NSPhotoLibraryUsageDescription` (read), `NSPhotoLibraryAddUsageDescription` (save-only) |
| AVCapture / Camera | `image_picker` (camera), `camera`, `mobile_scanner` | `NSCameraUsageDescription` |
| AVAudioSession (mic) | `record`, `flutter_sound`, `agora_rtc_engine` | `NSMicrophoneUsageDescription` |
| Core Location | `geolocator`, `location`, `google_maps_flutter` (already present) | `NSLocationWhenInUseUsageDescription` (+ `NSLocationAlwaysAndWhenInUseUsageDescription` for background) |
| Contacts | `flutter_contacts`, `contacts_service` | `NSContactsUsageDescription` |
| HealthKit | `health` | `NSHealthShareUsageDescription`, `NSHealthUpdateUsageDescription` |
| Speech | `speech_to_text` | `NSSpeechRecognitionUsageDescription`, `NSMicrophoneUsageDescription` |
| Core Bluetooth | `flutter_blue_plus`, `flutter_reactive_ble` | `NSBluetoothAlwaysUsageDescription` |
| LocalAuthentication / FaceID | `local_auth` | `NSFaceIDUsageDescription` |
| Core Motion | `pedometer`, `sensors_plus` (motion) | `NSMotionUsageDescription` |
| MediaPlayer / AppleMusic | `audio_session`, `just_audio` w/ MediaPlayer | `NSAppleMusicUsageDescription` |
| AppTrackingTransparency | `app_tracking_transparency` | `NSUserTrackingUsageDescription` (currently NOT present — an inert one was removed) |

**Plugins that do NOT need a purpose string** (verified in OMW): `share_plus`,
`app_links`, `url_launcher`, `firebase_*`, `package_info_plus`, and
`permission_handler` itself (the underlying permission triggers the requirement,
not the orchestrator).

If `ios-testflight` goes green but ASC rejects with a fresh `ITMS-906xx` pointing
at a different key, repeat the flow: identify the new plugin's framework, add the
key, tag `rc.N+1`.
