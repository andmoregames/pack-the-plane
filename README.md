# Pack the Plane — iOS wrapper

Capacitor wrapper around the Pack the Plane web game (airline boarding
puzzle, 125 flights across 5 airports). Publisher: AndMore Games.
Bundle ID `com.andmore.packtheplane`, SKU `packtheplane1`,
save key `pack-the-plane-save-v1`.

## Layout

- `www/index.html` — the game, **checked in**. Refresh it after every
  game change with `npm run sync:game` (copies the artifact source and
  applies the wrapper patches: Google Fonts stripped, prototype test
  ad replaced with native AdMob pre-level interstitial, `npa: true`
  non-personalized ads, safe-area top padding) and commit.
- `scripts/admob-ids.sh` — **single drop-in slot** for the real AdMob
  App ID + interstitial unit ID. Fill in, re-run sync, commit.
- `ios-overlay/` — hand-written native files (Info.plist, AppDelegate
  with SceneDelegate, AppIcon set). `ios/` itself is generated per
  build (`npx cap add ios`) and gitignored.
- `scripts/apply-ios-overlay.sh` — copies the overlay in and verifies
  the launch-critical guards (scene lifecycle, `UIMainStoryboardFile`,
  deployment target 15.0, no `NSUserTrackingUsageDescription`, real
  AdMob App ID, iPad 167px icon).
- `scripts/pin-ump-pod.sh` — pins GoogleUserMessagingPlatform to 2.x
  (admob plugin 6.2.0 needs the old type names) and raises every
  deployment target to 15.0 before pod install.
- `assets/` — app icon source (`AppIcon.svg`, plane art: white
  fuselage, blue cheatline, big wing, no wheels) and rendered PNG
  sizes. 1024×1024 opaque.
- `codemagic.yaml` — workflow `ios-testflight`: guards, `cap add ios`,
  overlay, UMP pin, `cap sync`, signing, IPA, TestFlight upload.
  Builds start manually from the Codemagic UI.

## Ads

AdMob publisher `pub-1206009378507428`. App ID + interstitial unit
live in `scripts/admob-ids.sh` (slots until the AdMob app is created;
release guards fail on placeholders/test IDs). Non-personalized only,
pre-level (Select Flight → Objectives → Start Boarding → ad →
gameplay), never during boarding or takeoff, no Ads Off / Remove Ads,
no ATT prompt. If no ad is ready, gameplay starts immediately.

## Codemagic setup (one time)

Create the app from this repo, then add the **`pack-the-plane`**
variable group (groups are scoped per app) with the same 4 secure
variables as the other AndMore games:
`APP_STORE_CONNECT_KEY_IDENTIFIER`, `APP_STORE_CONNECT_PRIVATE_KEY`,
`APP_STORE_CONNECT_ISSUER_ID`, `CERTIFICATE_PRIVATE_KEY`.

## Versioning

`CFBundleShortVersionString` 1.0, `CFBundleVersion` 1 (in the overlay
Info.plist). Bump the build number before every upload.

## App Store notes

- Marketing URL `https://andmoregames.github.io/pack-the-plane-site/`
  must be entered on the **first** listing version — the field locks
  after release (lesson from Pack the Sleigh / School Bus) and AdMob
  app verification needs the developer website on the listing.
- Age 4+, **not** Kids Category. Free, Puzzle / Strategy.
- App Privacy mirrors the other AndMore games (six data types,
  Third-Party Advertising, linked Yes, tracking No).
