#!/bin/bash
# Unity → Xcode project → archive → upload App Store Connect (TestFlight).
# Usage: build_ios.sh <project path> [--compile-only] [--no-upload]
# Needs ~/.config/unity-ios/asc.env: ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_PATH (.p8), TEAM_ID
set -euo pipefail
PROJ="$(cd "${1:?project path missing}" && pwd)"; shift
MODE="full"; UPLOAD=1
for a in "$@"; do
  case "$a" in --compile-only) MODE="compile";; --no-upload) UPLOAD=0;; esac
done

UNITY=$(ls -d /Applications/Unity/Hub/Editor/6*/Unity.app/Contents/MacOS/Unity 2>/dev/null | sort -V | tail -1)
LOGDIR="$PROJ/Logs/build"; mkdir -p "$LOGDIR"

# An open Editor holds Temp/UnityLockfile; a file left over from a crash has no holder
if lsof "$PROJ/Temp/UnityLockfile" >/dev/null 2>&1; then
  echo "⚠️  The Unity Editor has this project open. Close it and run again."; exit 1
fi

if [ "$MODE" = "compile" ]; then
  "$UNITY" -batchmode -quit -nographics -projectPath "$PROJ" \
    -buildTarget iOS -executeMethod BuildIOS.CompileCheck -logFile "$LOGDIR/compile.log" \
    && echo "✅ Compiles cleanly" \
    || { grep -E "error CS|Exception" "$LOGDIR/compile.log" | head -30; exit 1; }
  exit 0
fi

. "$HOME/.config/unity-ios/asc.env"
export TEAM_ID

# Build number = current time, so it always increases
BUILD_NUM=$(date +%y%m%d%H%M)
OUT="$PROJ/Builds/iOS"
rm -rf "$OUT"

echo "→ Unity exports the Xcode project (build $BUILD_NUM)"
# -buildTarget iOS is REQUIRED: plugins guard their iOS post-processors with #if UNITY_IOS, so if the
# editor last ran as Android (e.g. right after an Android build) the AdMob plist step silently does not
# run → Info.plist lacks GADApplicationIdentifier → app crashes at launch.
"$UNITY" -batchmode -quit -nographics -projectPath "$PROJ" -buildTarget iOS \
  -executeMethod BuildIOS.Build -outputPath "$OUT" -buildNumber "$BUILD_NUM" \
  -logFile "$LOGDIR/unity.log" \
  || { grep -E "error|Error|FAILED" "$LOGDIR/unity.log" | head -40; exit 1; }

# Guard: an app linking Google Mobile Ads without GADApplicationIdentifier crashes on launch.
if grep -q "com.google.ads.mobile" "$PROJ/Packages/manifest.json" 2>/dev/null; then
  /usr/libexec/PlistBuddy -c "Print :GADApplicationIdentifier" "$OUT/Info.plist" >/dev/null 2>&1 \
    || { echo "⛔ Info.plist has no GADApplicationIdentifier: the app would crash at launch. Stopping."; exit 1; }
  /usr/libexec/PlistBuddy -c "Print :SKAdNetworkItems" "$OUT/Info.plist" >/dev/null 2>&1 \
    || { echo "⛔ Info.plist has no SKAdNetworkItems: the AdMob post-process step did not run. Stopping."; exit 1; }
fi

# Ad SDKs (AdMob, LevelPlay…) come in through CocoaPods. Unity's External Dependency Manager runs
# `pod install` with a stripped PATH where git is missing, so install the pods here when it didn't.
if [ -f "$OUT/Podfile" ] && [ ! -d "$OUT/Unity-iPhone.xcworkspace" ]; then
  echo "→ pod install"
  (cd "$OUT" && pod install --repo-update > "$LOGDIR/pods.log" 2>&1) \
    || { tail -20 "$LOGDIR/pods.log"; exit 1; }
fi

AUTH=(-authenticationKeyPath "$ASC_KEY_PATH" -authenticationKeyID "$ASC_KEY_ID" -authenticationKeyIssuerID "$ASC_ISSUER_ID")
WS="$OUT/Unity-iPhone.xcworkspace"; [ -d "$WS" ] && SRC=(-workspace "$WS") || SRC=(-project "$OUT/Unity-iPhone.xcodeproj")
ARCHIVE="$PROJ/Builds/app.xcarchive"

echo "→ xcodebuild archive"
xcodebuild "${SRC[@]}" -scheme Unity-iPhone -configuration Release \
  -destination 'generic/platform=iOS' -archivePath "$ARCHIVE" \
  DEVELOPMENT_TEAM="$TEAM_ID" CODE_SIGN_STYLE=Automatic \
  -allowProvisioningUpdates "${AUTH[@]}" archive > "$LOGDIR/archive.log" 2>&1 \
  || { grep -E "error:" "$LOGDIR/archive.log" | head -30; exit 1; }

# Guard again on the archived app (what actually ships)
APPPL=$(ls -d "$ARCHIVE"/Products/Applications/*.app | head -1)/Info.plist
if grep -q "com.google.ads.mobile" "$PROJ/Packages/manifest.json" 2>/dev/null; then
  /usr/libexec/PlistBuddy -c "Print :GADApplicationIdentifier" "$APPPL" >/dev/null 2>&1 \
    || { echo "⛔ The archive has no GADApplicationIdentifier. Stopping."; exit 1; }
fi

DEST=$([ $UPLOAD = 1 ] && echo upload || echo export)
cat > "$PROJ/Builds/ExportOptions.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>method</key><string>app-store-connect</string>
  <key>destination</key><string>$DEST</string>
  <key>teamID</key><string>$TEAM_ID</string>
  <key>signingStyle</key><string>automatic</string>
  <key>uploadSymbols</key><true/>
</dict></plist>
EOF

echo "→ export ($DEST)"
xcodebuild -exportArchive -archivePath "$ARCHIVE" -exportPath "$PROJ/Builds/ipa" \
  -exportOptionsPlist "$PROJ/Builds/ExportOptions.plist" -allowProvisioningUpdates "${AUTH[@]}" \
  > "$LOGDIR/export.log" 2>&1 \
  || { grep -E "error" "$LOGDIR/export.log" | head -30; exit 1; }

if [ $UPLOAD = 1 ]; then
  echo "✅ Uploaded build $BUILD_NUM. It appears in App Store Connect → TestFlight after processing"
else
  echo "✅ IPA in $PROJ/Builds/ipa"
fi
