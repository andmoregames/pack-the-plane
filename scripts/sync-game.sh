#!/usr/bin/env bash
# sync-game.sh — refresh www/index.html from the Pack the Plane artifact
# source, applying the wrapper-only patches. The artifact source itself
# is never hand-edited; every native-shell adjustment lives here so a
# re-sync can never silently lose it.
#
# Patches applied to the www copy:
#   1. Strip Google Fonts <link> lines (offline app; no remote fonts).
#   2. Replace the prototype TEST ad overlay/flow with the native
#      AdMob interstitial glue (PlaneAds, same plugin contract as
#      Pack the Ship / School Bus / Sleigh): pre-level only, after
#      Start Boarding, never during boarding/takeoff, fail-through
#      instantly if no ad is ready. Non-personalized (npa:true,
#      child-directed tags, General rating), no ATT prompt.
#   3. Wire the real interstitial unit from scripts/admob-ids.sh and
#      propagate the App ID into ios-overlay/App/Info.plist.
#   4. Safe-area top padding so screens clear the notch / Dynamic
#      Island (the web build only pads the bottom).
#
# While scripts/admob-ids.sh still holds PLACEHOLDER slots, sync
# succeeds with a loud warning so the shell can be tested, but the
# release guards (codemagic.yaml, apply-ios-overlay.sh) fail — a
# placeholder or Google test ID can never reach a release build.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_DIR="$SCRIPT_DIR/.."
SRC="${PLANE_GAME_SRC:-$HOME/workspace/ts-spaces/pack-the-plane/index.html}"
DEST="$REPO_DIR/www/index.html"
PLIST="$REPO_DIR/ios-overlay/App/Info.plist"

# shellcheck source=admob-ids.sh
source "$SCRIPT_DIR/admob-ids.sh"

if [[ ! -f "$SRC" ]]; then
  echo "ERROR: game source not found at $SRC" >&2
  exit 1
fi
mkdir -p "$REPO_DIR/www"

python3 - "$SRC" "$DEST" "$PLIST" "$ADMOB_APP_ID" "$ADMOB_INTERSTITIAL_ID" <<'PYEOF'
import re, sys
src, dest, plist_path, app_id, unit_id = sys.argv[1:6]
html = open(src, encoding="utf-8").read()

# 1. Strip Google Fonts links (stylesheet + preconnects).
html, n_fonts = re.subn(r'\s*<link[^>]+(?:fonts\.googleapis\.com|fonts\.gstatic\.com)[^>]*>', '', html)

# 2a. Remove the prototype test-ad overlay markup entirely.
html, n_overlay = re.subn(r'\n<div id="adOverlay".*?</div></div>\n', '\n', html, flags=re.S)
if n_overlay != 1:
    print("ERROR: test ad overlay markup not found exactly once", file=sys.stderr); sys.exit(1)

# 2b. Settings copy: test ad -> real ads.
html = html.replace(
  "Advertising: a test ad opportunity appears before eligible flights (never during boarding or takeoff, never blocking progress if unavailable). Frequency is configurable in the game configuration. There is no ads-off option by design.",
  "Advertising: Pack the Plane is free and ad-supported. A non-personalized ad may appear before a flight begins (never during boarding or takeoff, never blocking progress if unavailable). There is no ads-off option by design.")
html = html.replace("Eligible Test Ad", "Eligible Ad")
html = html.replace('label:"Test Advertisement"', 'label:"Advertisement"')

# 2c. Inject PlaneAds native glue right after AD_CONFIG.
glue = '''
/* PlaneAds — native AdMob interstitial (app shell only; injected by
   the iOS wrapper's sync-game.sh, not in the web prototype).
   Pre-level only: shown from startBoardingFlow after Start Boarding,
   never during boarding/takeoff. Fail-through: if no ad is prepared,
   gameplay starts at once. Non-personalized only (npa:true +
   child-directed tags + General rating); no ATT prompt ever. */
var PlaneAds = {
  config: { appId: "__ADMOB_APP_ID__", unitId: "__ADMOB_INTERSTITIAL_ID__", NON_PERSONALIZED: true },
  _ready:false, _showing:false, _plugin:null, _started:false, _init:false, _busy:false,
  _fail:function(){},
  warmUp:function(){
    if(!window.Capacitor) return;
    if(this._plugin){ this.prepare(); return; }
    if(this._started) return; this._started=true;
    var self=this;
    try{
      var tag=document.createElement("script"); tag.src="./admob-plugin.js"; tag.async=true;
      tag.onload=function(){ try{
        var p=window.Capacitor&&window.Capacitor.Plugins&&window.Capacitor.Plugins.AdMob;
        if(!p) return; self._plugin=p;
        if(!self._init){ self._init=true;
          try{ var init=p.initialize({tagForChildDirectedTreatment:true,tagForUnderAgeOfConsent:true,maxAdContentRating:"General"});
               if(init&&init.catch) init.catch(function(){self._fail();}); }catch(e){ self._fail(); } }
        self.prepare();
      }catch(e){ self._fail(); } };
      tag.onerror=function(){ self._fail(); };
      (document.head||document.documentElement).appendChild(tag);
    }catch(e){ self._fail(); }
  },
  prepare:function(){
    if(!this._plugin||this._ready||this._busy) return;
    this._busy=true; var self=this;
    try{
      var prep=this._plugin.prepareInterstitial({ adId: this.config.unitId, npa: true });
      if(prep&&prep.then) prep.then(function(){self._ready=true;self._busy=false;},function(){self._busy=false;self._fail();});
      else { this._ready=true; this._busy=false; }
    }catch(e){ this._busy=false; this._fail(); }
  },
  show:function(done){
    var self=this, finished=false, handles=[];
    var finish=function(){ if(finished) return; finished=true; self._showing=false;
      handles.forEach(function(h){ if(h&&typeof h.remove==="function"){ try{h.remove();}catch(e){} } });
      self.prepare(); done(); };
    if(!window.Capacitor){ finish(); return; }
    if(this._showing){ finish(); return; }
    if(!this._plugin){ this.warmUp(); finish(); return; }
    if(!this._ready){ this.prepare(); finish(); return; }
    this._ready=false; this._showing=true;
    var hasDismiss=false;
    try{
      if(typeof this._plugin.addListener==="function"){
        hasDismiss=true;
        var lh=this._plugin.addListener("interstitialAdDismissed",function(){finish();});
        if(lh&&lh.then) lh.then(function(h){handles.push(h);},function(){self._fail();});
        var lf=this._plugin.addListener("interstitialAdFailedToShow",function(){finish();});
        if(lf&&lf.then) lf.then(function(h){handles.push(h);},function(){self._fail();});
      }
    }catch(e){ hasDismiss=false; }
    try{
      var shown=this._plugin.showInterstitial();
      if(shown&&shown.then) shown.then(function(){ if(!hasDismiss) finish(); },function(){ finish(); });
      else if(!hasDismiss) finish();
    }catch(e){ finish(); return; }
    setTimeout(finish, 4000); /* never wait on an ad */
  }
};
if(window.Capacitor) PlaneAds.warmUp();
'''
anchor = 'var AD_CONFIG = { enabled:true, everyNthFlight:1, exemptFlightIds:[1], durationSec:3, label:"Advertisement" };'
if anchor not in html:
    print("ERROR: AD_CONFIG anchor not found", file=sys.stderr); sys.exit(1)
html = html.replace(anchor, anchor + glue, 1)
html = html.replace("__ADMOB_APP_ID__", app_id).replace("__ADMOB_INTERSTITIAL_ID__", unit_id)

# 2d. Replace the test-ad start flow with the native pre-level flow.
new_flow = '''function startBoardingFlow(){
  $("objectivesOverlay").classList.add("hidden");
  var level=pendingLevel; if(!level) return;
  if(!adEligible(level)){ startLevel(level); return; }
  showFlightPrep(level); /* ad plays over the NEW flight's gate screen, never over the finished plane */
  PlaneAds.show(function(){ hideFlightPrep(); startLevel(level); });
}
'''
html, n_flow = re.subn(r'function startBoardingFlow\(\)\{.*?\n\}\n(?=function startLevel)', new_flow, html, flags=re.S)
if n_flow != 1:
    print("ERROR: startBoardingFlow not replaced exactly once", file=sys.stderr); sys.exit(1)
html = html.replace("eligible test ad -> gameplay", "eligible ad -> gameplay")

# 4. Safe-area top padding (wrapper only; injected once, marked).
marker = "/* pack-the-plane-ios: safe-area top padding */"
if marker not in html:
    css = ("\n      " + marker + "\n"
           "      .screen { padding-top: calc(14px + env(safe-area-inset-top, 0px)); }\n"
           "      #screen-game { padding-top: calc(6px + env(safe-area-inset-top, 0px)); }\n")
    if "</style>" not in html:
        print("ERROR: no </style> to inject safe-area CSS before", file=sys.stderr); sys.exit(1)
    html = html.replace("</style>", css + "    </style>", 1)

open(dest, "w", encoding="utf-8").write(html)
print(f"OK: www/index.html synced ({len(html)} bytes, {n_fonts} Google Fonts link(s) stripped)")

# 3b. Propagate App ID into Info.plist (slot or real).
plist = open(plist_path, encoding="utf-8").read()
plist, n_plist = re.subn(r'(<key>GADApplicationIdentifier</key>\s*<string>)[^<]*(</string>)',
                         r'\g<1>' + app_id + r'\g<2>', plist)
if n_plist != 1:
    print("ERROR: GADApplicationIdentifier not found in Info.plist", file=sys.stderr); sys.exit(1)
open(plist_path, "w", encoding="utf-8").write(plist)
print("OK: Info.plist GADApplicationIdentifier synced from scripts/admob-ids.sh")
PYEOF

# Guards — fail loudly rather than ship a broken shell.
if grep -q "3940256099942544" "$DEST" "$PLIST"; then
  echo "ERROR: Google TEST ad ID present in www/index.html or Info.plist" >&2; exit 1
fi
grep -q "pack-the-plane-save-v1" "$DEST" \
  || { echo "ERROR: save key pack-the-plane-save-v1 missing — wrong game file?" >&2; exit 1; }
grep -q "safe-area-inset-top" "$DEST" \
  || { echo "ERROR: safe-area top padding missing from www/index.html" >&2; exit 1; }
grep -q "npa: true" "$DEST" \
  || { echo "ERROR: non-personalized ads flag (npa: true) missing" >&2; exit 1; }
if grep -q "Test Advertisement\|adOverlay\|Cloudy Cola" "$DEST"; then
  echo "ERROR: prototype test-ad flow still in www/index.html" >&2; exit 1
fi
if grep -q "PLACEHOLDER" "$DEST" "$PLIST"; then
  echo "WARNING: AdMob IDs are still PLACEHOLDER slots (scripts/admob-ids.sh)." >&2
  echo "WARNING: shell is testable, but codemagic/overlay release guards will FAIL until real IDs are wired." >&2
else
  grep -Eq "ca-app-pub-1206009378507428/[0-9]+" "$DEST" \
    || { echo "ERROR: real Pack the Plane AdMob interstitial unit ID missing from www/index.html" >&2; exit 1; }
  grep -A1 "GADApplicationIdentifier" "$PLIST" | grep -Eq "ca-app-pub-1206009378507428~[0-9]+" \
    || { echo "ERROR: real Pack the Plane AdMob App ID missing from Info.plist" >&2; exit 1; }
  echo "OK: real Pack the Plane AdMob IDs present, no test/placeholder IDs."
fi

# Stage the AdMob plugin JS the game lazy-loads (app shell only).
if [[ -f "$REPO_DIR/node_modules/@capacitor-community/admob/dist/plugin.js" ]]; then
  cp "$REPO_DIR/node_modules/@capacitor-community/admob/dist/plugin.js" "$REPO_DIR/www/admob-plugin.js"
  echo "OK: www/admob-plugin.js staged from node_modules."
else
  echo "NOTE: node_modules not installed — www/admob-plugin.js not staged (CI stages it)."
fi
