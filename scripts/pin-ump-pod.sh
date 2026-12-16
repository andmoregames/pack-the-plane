#!/usr/bin/env bash
# pin-ump-pod.sh — make the generated Podfile buildable with the pinned
# plugin/SDK combination, before `npx cap sync ios` runs pod install.
#
# Two fixes, both learned the hard way on the earlier AndMore games:
#   1. Pin GoogleUserMessagingPlatform to ~> 2.0. @capacitor-community/
#      admob 6.2.0 compiles against the UMP 2.x type names; UMP 3.x
#      renamed them and the plugin's Swift build fails.
#   2. Raise the iOS deployment target to 15.0 everywhere. Capacitor 6
#      generates platform 13.0, but current Xcode only supports
#      15.0+, so the archive fails on the App and Pods targets.
# Stale Podfile.lock / Pods are removed so resolution happens fresh
# with the pin in place (a stale lockfile silently defeats the pin).
set -euo pipefail

PODFILE="ios/App/Podfile"
test -f "$PODFILE" || { echo "ERROR: $PODFILE not found — run 'npx cap add ios' first" >&2; exit 1; }

python3 - "$PODFILE" <<'PYEOF'
import sys
path = sys.argv[1]
text = open(path).read()
changed = []

pin = "  pod 'GoogleUserMessagingPlatform', '~> 2.0'"
if "GoogleUserMessagingPlatform" not in text:
    anchor = "  capacitor_pods\n"
    if anchor not in text:
        print("ERROR: 'capacitor_pods' line not found in Podfile", file=sys.stderr)
        sys.exit(1)
    text = text.replace(anchor, anchor + pin + "\n", 1)
    changed.append("pinned GoogleUserMessagingPlatform ~> 2.0")

if "platform :ios, '13.0'" in text:
    text = text.replace("platform :ios, '13.0'", "platform :ios, '15.0'", 1)
    changed.append("raised Podfile platform to 15.0")

# Force every Pods target to 15.0 by extending the existing
# post_install block (a second block would replace the first).
walk = ("  installer.pods_project.targets.each do |target|\n"
        "    target.build_configurations.each do |config|\n"
        "      config.build_settings['IPHONEOS_DEPLOYMENT_TARGET'] = '15.0'\n"
        "    end\n"
        "  end")
if "config.build_settings['IPHONEOS_DEPLOYMENT_TARGET'] = '15.0'" not in text:
    anchor = "  assertDeploymentTarget(installer)\n"
    if anchor not in text:
        print("ERROR: 'assertDeploymentTarget(installer)' not found in Podfile", file=sys.stderr)
        sys.exit(1)
    text = text.replace(anchor, anchor + walk + "\n", 1)
    changed.append("forced all Pods targets to 15.0 in post_install")

open(path, "w").write(text)
print("OK: " + ("; ".join(changed) if changed else "Podfile already pinned/raised"))
PYEOF

grep -q "GoogleUserMessagingPlatform" "$PODFILE" \
  || { echo "ERROR: UMP pin not in Podfile" >&2; exit 1; }
grep -q "platform :ios, '15.0'" "$PODFILE" \
  || { echo "ERROR: Podfile platform is not 15.0" >&2; exit 1; }

if [[ -e ios/App/Podfile.lock || -e ios/App/Pods ]]; then
  rm -f ios/App/Podfile.lock
  rm -rf ios/App/Pods
  echo "OK: removed stale Podfile.lock / Pods (fresh resolve will use the pin)"
fi
