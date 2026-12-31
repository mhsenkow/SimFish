# App Store Connect — walstad loom (iOS / iPad)

Bundle ID: `com.mhsenkow.walstadloom`  
Team: `WC44W2QVE4` · Category: **Games → Simulation** (secondary: Casual)  
Price: **$2.99** USD base (GitHub releases stay free; Steam is separate)

Shell: Godot 4.6 iOS export (`build/ios/`)

- **Play / download:** [README](../../README.md)
- **Doc map:** [docs/INDEX.md](../INDEX.md) (platform / store · operational facts through **v0.2.61**)
- **iOS path checklist:** [IOS_APP_STORE.md](../IOS_APP_STORE.md) · **Play:** [ANDROID_PLAY.md](../ANDROID_PLAY.md)

## Name
walstad loom

## Subtitle (≤30 chars)
Cozy Pixel Aquarium & Lo-Fi

## Promotional text (≤170)
One-time purchase. No ads, no subscriptions, works offline. Start a planted Walstad tank with gentle generative lo-fi and a living ecosystem.

## Description
walstad loom is a living pixel-art aquarium and quiet desktop companion. A 3D voxel aquascape becomes warm, palette-quantized pixel art backed by a real Walstad-style food web and gentle generative lo-fi.

• One-tap Living tank — ready to watch with automatic feeding and ambient lo-fi
• 46 habitat templates — planted jungles, shrimp sanctuaries, nano cubes, and saltwater reefs
• 30+ aquatic fauna species & 50+ aquatic plants — fish school, breed, shelter, and form individual routines
• Real Walstad ecosystem — plants draw substrate nutrients, shrimp and snails graze, and water chemistry balances naturally
• Photo mode & creature follow — zoom in on a favorite fish or leave it running quietly beside your work

One-time purchase. No ads, no subscriptions, no account required. Works completely offline with saves stored privately on your device.

## Keywords
fish,tank,idle,relaxing,chill,nature,plants,shrimp,reef,pet,companion,ambient,desktop,sim

## Support URL
https://github.com/mhsenkow/SimFish/issues

## Marketing URL
https://mhsenkow.github.io/SimFish/docs/

## Privacy policy URL
https://mhsenkow.github.io/SimFish/docs/privacy.html
(create if missing — declare on-device saves, no ad SDK, optional local LLM)

## Age rating
4+ (no UGC, no messaging, mild nature sim).

## App Privacy
**Data Not Collected** unless you later add analytics SDKs. No advertising ID.

## Review notes
1. Launch → Living tank (or Templates).  
2. Wait for the aquascape to build; pinch/drag camera; open Care / Feed.  
3. Optional: Settings → confirm touch controls.  

No login. Target build **0.2.61 (74)** for iOS **1.0.6** and macOS **1.0.3**.

## Build / encryption
- Binary **0.2.61**, build **74**
- `ITSAppUsesNonExemptEncryption` = false (HTTPS only; no custom crypto)

## API upload
```bash
export APPLE_API_KEY_ID=397A4HMVSU
export APPLE_API_ISSUER=69a6de78-8ab8-47e3-e053-5b8c7c11a4d1
# key: ~/.appstoreconnect/private_keys/AuthKey_397A4HMVSU.p8
xcrun altool --upload-app -f build/ios/export/WalstadLoom.ipa -t ios \
  --apiKey "$APPLE_API_KEY_ID" --apiIssuer "$APPLE_API_ISSUER"
```

## Local archive
```bash
./scripts/godot.sh --headless --path shaders-godot/godot-project \
  --export-release "iOS" ../../build/ios/WalstadLoom.ipa
# then:
cd build/ios
xcodebuild -project WalstadLoom.xcodeproj -scheme WalstadLoom \
  -destination 'generic/platform=iOS' -archivePath Archive.xcarchive \
  DEVELOPMENT_TEAM=WC44W2QVE4 CODE_SIGN_STYLE=Automatic \
  CURRENT_PROJECT_VERSION=70 -allowProvisioningUpdates archive
xcodebuild -exportArchive -archivePath Archive.xcarchive \
  -exportPath export -exportOptionsPlist ExportOptions.plist \
  -allowProvisioningUpdates
```

## Portal leftovers (Account Holder)
1. Accept updated **Apple Developer Program License Agreement**  
2. Complete **Digital Services Act** trader status (EU)  
3. **Edit Legal Entity** if offering paid apps (free app may still need entity for agreements)  
4. Apps → New App → iOS → Bundle `com.mhsenkow.walstadloom` → SKU `walstad-loom`  
5. Paste Name / Subtitle / Description / Keywords / URLs above  
6. Upload IPA → assign to 1.0 → screenshots (iPhone 6.7" + iPad 13")  
7. App Privacy → Data Not Collected  

## Release targets (2026-12-31)

iOS **1.0.5** (build 73) is live. macOS **1.0.3** was still waiting for review with build 73, so build **74** replaces it there; iOS gets a new **1.0.6** listing.

## Release targets (2026-12-26)

The live versions before this update were iOS **1.0.4** and macOS **1.0.2**. Both new listings use build **73**.

## Status (2026-12-12)

- iOS **1.0.4** created; binary **0.2.57 (70)** attached; review submission **WAITING_FOR_REVIEW**.
- Delivery UUID `e96fa98c-91d5-4688-a0b5-36f05538f174`.

## Status (2026-12-11)
- Desktop and the site ship **v0.2.57**. ASC marketing string stays **1.0.x**; binary **0.2.57 / 70** uploaded to App Store Connect.
- ASC app `6823230910` — iOS **0.2.57 (70)** uploaded; screenshot sets under `marketing/appstore/` cover iPhone 6.7", iPhone 6.1", iPad 13", iPad Pro 12.9", and macOS 2560×1600.
- Price **$2.99** USA base; categories Games → Simulation + Casual; secondary Entertainment  
- Privacy: Data Not Collected + privacy URL live  
- Still optional / Account Holder: real App Review phone (placeholder `+1 412 555 0100`), EU **DSA** trader status, Availability “Set Up” if prompted


### Mac App Store pkg (re-sign notes)
Godot’s MAS export omits top-level `LSMinimumSystemVersion` (only `LSMinimumSystemVersionByArchitecture`). Preset `macOS App Store` now injects it via `additional_plist_content`. If rebuilding by hand:

```bash
/usr/libexec/PlistBuddy -c 'Add :LSMinimumSystemVersion string 11.0' \
  build/mas/WalstadLoom.app/Contents/Info.plist
codesign --force --deep --options runtime --timestamp \
  --sign "Apple Distribution: Michael Senkow (WC44W2QVE4)" \
  --entitlements mas.entitlements build/mas/WalstadLoom.app
productbuild --component build/mas/WalstadLoom.app /Applications \
  --sign "3rd Party Mac Developer Installer: Michael Senkow (WC44W2QVE4)" \
  build/mas/WalstadLoom.pkg
xcrun altool --upload-app -f build/mas/WalstadLoom.pkg -t osx \
  --apiKey "$APPLE_API_KEY_ID" --apiIssuer "$APPLE_API_ISSUER"
```

