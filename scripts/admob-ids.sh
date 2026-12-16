# admob-ids.sh — SINGLE DROP-IN SLOT for Pack the Plane's real AdMob IDs.
#
# Create the iOS app "Pack the Plane" + one interstitial unit in AdMob
# (publisher pub-1206009378507428, Andrew's account), then replace the
# two PLACEHOLDER values below with the real IDs and re-run
# scripts/sync-game.sh. Sync propagates them into www/index.html
# (interstitial unit) and ios-overlay/App/Info.plist
# (GADApplicationIdentifier). Release guards in codemagic.yaml and
# scripts/apply-ios-overlay.sh FAIL while placeholders remain, and
# Google test IDs (3940256099942544) are rejected everywhere.
ADMOB_APP_ID="ca-app-pub-1206009378507428~2382479428"
ADMOB_INTERSTITIAL_ID="ca-app-pub-1206009378507428/3963475206"
