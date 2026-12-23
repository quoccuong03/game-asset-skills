#!/bin/bash
# Check the tools needed for Unity → iOS. Read-only, installs nothing.
ok()   { echo "  ✅ $1"; }
miss() { echo "  ❌ $1"; }

echo "== Unity =="
if [ -d "/Applications/Unity Hub.app" ]; then ok "Unity Hub"; else miss "Unity Hub: download from https://unity.com/download"; fi
EDITORS=$(ls -d /Applications/Unity/Hub/Editor/6* 2>/dev/null)
if [ -n "$EDITORS" ]; then
  for e in $EDITORS; do
    v=$(basename "$e")
    if [ -d "$e/PlaybackEngines/iOSSupport" ]; then ok "Unity $v + iOS Build Support"
    else miss "Unity $v has no iOS Build Support module (Hub → Installs → Add modules)"; fi
  done
else
  miss "Unity 6 LTS: install it from Unity Hub with iOS Build Support"
fi

echo "== Xcode =="
if xcodebuild -version >/dev/null 2>&1; then ok "$(xcodebuild -version | head -1)"
else miss "Xcode: install the latest version from the App Store and open it once"; fi
if xcode-select -p 2>/dev/null | grep -q Xcode.app; then ok "xcode-select points to Xcode.app"
else miss "run: sudo xcode-select -s /Applications/Xcode.app"; fi

echo "== App Store Connect API key (for automatic upload) =="
CFG="$HOME/.config/unity-ios/asc.env"
if [ -f "$CFG" ]; then
  . "$CFG"
  [ -n "$ASC_KEY_ID" ] && [ -n "$ASC_ISSUER_ID" ] && [ -f "$ASC_KEY_PATH" ] && [ -n "$TEAM_ID" ] \
    && ok "asc.env has ASC_KEY_ID / ASC_ISSUER_ID / ASC_KEY_PATH / TEAM_ID" \
    || miss "asc.env is incomplete (needs ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_PATH, TEAM_ID)"
else
  miss "$CFG not found. App Store Connect → Users and Access → Integrations → App Store Connect API → create a key and download the .p8"
fi

echo "== Other =="
command -v git >/dev/null && ok "git" || miss "git"
echo "  ℹ️  Apple Developer Program membership (paid, yearly): check at https://developer.apple.com/account"
