#!/bin/bash
# PRE-RELEASE SMOKE TEST: run before every App Store / Google Play submission.
# Opens the real app on an iPhone simulator and an Android emulator, waits, then checks that it is
# still alive with no crash log. Written after a release passed every Editor test and crashed at launch.
#
# Usage: smoke_test.sh <project> <bundleId> [ios|android|all] [seconds to wait, default 30]
#   iOS     : Unity Simulator build → xcodebuild iphonesimulator → install and open on a simulator
#   Android : bundletool turns Builds/Android/*.aab (the file you will submit) into an APK → install and open on an AVD
# Results and screenshots: <project>/Logs/smoke/. Exit 0 = pass, anything else = do not submit.
# Android signing: ~/.config/unity-android/keystore.env with KEYSTORE, KEYSTORE_PASS, KEY_ALIAS, KEY_PASS.
set -uo pipefail
PROJ="$(cd "${1:?project}" && pwd)"; BUNDLE="${2:?bundleId}"; WHICH="${3:-all}"; WAIT="${4:-30}"
OUT="$PROJ/Logs/smoke"; mkdir -p "$OUT"
UNITY=$(ls -d /Applications/Unity/Hub/Editor/6*/Unity.app/Contents/MacOS/Unity | sort -V | tail -1)
UROOT=$(dirname "$(dirname "$(dirname "$(dirname "$UNITY")")")")
FAIL=0
say() { echo "[$(date +%H:%M:%S)] $*" | tee -a "$OUT/result.txt"; }
: > "$OUT/result.txt"

ios() {
  say "iOS: Unity → Xcode project (Simulator SDK)"
  if lsof "$PROJ/Temp/UnityLockfile" >/dev/null 2>&1; then say "⛔ Unity has the project open"; return 1; fi
  rm -rf "$PROJ/Builds/iOSSim"
  "$UNITY" -batchmode -quit -nographics -projectPath "$PROJ" -buildTarget iOS \
    -executeMethod BuildIOS.BuildSimulator -outputPath "$PROJ/Builds/iOSSim" -logFile "$OUT/ios_unity.log" \
    || { say "⛔ Unity simulator build failed (see ios_unity.log)"; return 1; }
  local S="$PROJ/Builds/iOSSim"
  if [ -f "$S/Podfile" ] && [ ! -d "$S/Unity-iPhone.xcworkspace" ]; then (cd "$S" && pod install > "$OUT/ios_pods.log" 2>&1) || { say "⛔ pod install failed"; return 1; }; fi
  local SRC; [ -d "$S/Unity-iPhone.xcworkspace" ] && SRC=(-workspace "$S/Unity-iPhone.xcworkspace") || SRC=(-project "$S/Unity-iPhone.xcodeproj")
  say "iOS: xcodebuild iphonesimulator"
  xcodebuild "${SRC[@]}" -scheme Unity-iPhone -configuration Release -sdk iphonesimulator \
    -destination 'generic/platform=iOS Simulator' -derivedDataPath "$S/dd" CODE_SIGNING_ALLOWED=NO build > "$OUT/ios_xcode.log" 2>&1 \
    || { grep -E "error:" "$OUT/ios_xcode.log" | head -5; say "⛔ xcodebuild for the simulator failed"; return 1; }
  local APP; APP=$(ls -d "$S"/dd/Build/Products/Release-iphonesimulator/*.app | head -1)
  # static checks on the exact plist that ships (same post-processing as the device build)
  if grep -q "com.google.ads.mobile" "$PROJ/Packages/manifest.json" 2>/dev/null; then
    /usr/libexec/PlistBuddy -c "Print :GADApplicationIdentifier" "$APP/Info.plist" >/dev/null 2>&1 || { say "⛔ GADApplicationIdentifier is missing"; return 1; }
  fi
  local DEV; DEV=$(xcrun simctl list devices available | grep -E "iPhone 1[5-9]( Pro)? \(" | head -1 | grep -oE "[0-9A-F-]{36}")
  xcrun simctl boot "$DEV" 2>/dev/null; xcrun simctl bootstatus "$DEV" -b >/dev/null 2>&1
  xcrun simctl uninstall "$DEV" "$BUNDLE" 2>/dev/null
  xcrun simctl install "$DEV" "$APP" || { say "⛔ install on the simulator failed"; return 1; }
  # --console-pty streams the app's stdout/stderr (Unity's Debug.Log/LogError + native errors)
  xcrun simctl launch --console-pty "$DEV" "$BUNDLE" > "$OUT/ios_console.txt" 2>&1 &
  local LPID=$!
  sleep "$WAIT"
  xcrun simctl io "$DEV" screenshot "$OUT/ios.png" >/dev/null 2>&1
  # Unity error lines are followed by a C# stack; keep the first line of each error block
  grep -E "Can't add component|Exception|RenderPass|Renderpass|NullReference|doesn't exist|Shader error|is not supported by this GPU|MissingReference" "$OUT/ios_console.txt" \
    | grep -v "^UnityEngine\." | sort | uniq -c | sort -rn > "$OUT/ios_unity_errors.txt"
  if [ -s "$OUT/ios_unity_errors.txt" ]; then say "⛔ iOS: Unity logged errors at runtime:"; head -5 "$OUT/ios_unity_errors.txt" | tee -a "$OUT/result.txt"; return 1; fi
  # write to a file first: with pipefail, `launchctl list | grep -q` can fail via SIGPIPE even when
  # the app is alive (a false "crashed"). Simulator apps are host processes too: check both.
  xcrun simctl spawn "$DEV" launchctl list > "$OUT/ios_launchctl.txt" 2>/dev/null
  if ! grep -q "$BUNDLE" "$OUT/ios_launchctl.txt" && ! pgrep -f "$(basename "$APP")/$(basename "$APP" .app)" >/dev/null; then
    say "⛔ iOS: the app died within $WAIT s. Crash logs:"; ls -t ~/Library/Logs/DiagnosticReports/ 2>/dev/null | grep -i "$(basename "$APP" .app)" | head -2 | tee -a "$OUT/result.txt"; return 1
  fi
  say "✅ iOS: app alive after $WAIT s (screenshot: $OUT/ios.png)"
  xcrun simctl terminate "$DEV" "$BUNDLE" 2>/dev/null; kill $LPID 2>/dev/null; xcrun simctl shutdown "$DEV" 2>/dev/null
}

android() {
  local SDK=~/Library/Android/sdk ADB=~/Library/Android/sdk/platform-tools/adb
  local JAVA="$UROOT/PlaybackEngines/AndroidPlayer/OpenJDK/bin/java"
  local BT; BT=$(ls "$UROOT"/PlaybackEngines/AndroidPlayer/Tools/bundletool-all-*.jar | head -1)
  local AAB; AAB=$(ls -t "$PROJ"/Builds/Android/*.aab | head -1)
  [ -f "$AAB" ] || { say "⛔ no AAB found"; return 1; }
  say "Android: $AAB → APK (universal)"
  . "$HOME/.config/unity-android/keystore.env"
  rm -f "$OUT/app.apks"
  "$JAVA" -jar "$BT" build-apks --bundle="$AAB" --output="$OUT/app.apks" --mode=universal \
    --ks="$KEYSTORE" --ks-pass="pass:$KEYSTORE_PASS" --ks-key-alias="$KEY_ALIAS" --key-pass="pass:$KEY_PASS" > "$OUT/android_bt.log" 2>&1 \
    || { say "⛔ bundletool failed"; return 1; }
  (cd "$OUT" && rm -rf apk && mkdir apk && unzip -q -o app.apks -d apk)
  # Dedicated 16 GB AVD "Smoke_Pixel" (a 6 GB AVD ran out of space → INSTALL_FAILED_INSUFFICIENT_STORAGE)
  local AVD; AVD=${SMOKE_AVD:-$("$SDK/emulator/emulator" -list-avds | grep -x Smoke_Pixel || "$SDK/emulator/emulator" -list-avds | head -1)}
  if ! "$ADB" devices | grep -q "emulator-"; then
    say "Android: starting emulator $AVD"
    nohup "$SDK/emulator/emulator" -avd "$AVD" -no-window -no-audio -no-snapshot-save -gpu swiftshader_indirect > "$OUT/emulator.log" 2>&1 &
  fi
  "$ADB" wait-for-device
  for i in $(seq 1 90); do [ "$("$ADB" shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && break; sleep 2; done
  # the system "Viewing full screen" tip steals focus and Unity pauses behind it (black screen)
  "$ADB" shell settings put secure immersive_mode_confirmations confirmed >/dev/null 2>&1
  "$ADB" uninstall "$BUNDLE" >/dev/null 2>&1
  "$ADB" install -r "$OUT/apk/universal.apk" > "$OUT/android_install.log" 2>&1 || { say "⛔ APK install failed"; cat "$OUT/android_install.log"; return 1; }
  # leftover Android/data of an older uid blocks il2cpp extraction ("Not enough storage space…" dialog) → wipe it
  "$ADB" shell pm clear "$BUNDLE" >/dev/null 2>&1
  "$ADB" logcat -c
  # monkey exits -5 on a fresh AVD (launcher not ready) and never starts the app → resolve the launcher activity and am start it
  sleep 8
  ACT="$("$ADB" shell cmd package resolve-activity --brief -c android.intent.category.LAUNCHER "$BUNDLE" | tr -d '\r' | tail -1)"
  "$ADB" shell am start -W -n "$ACT" > "$OUT/android_start.log" 2>&1
  grep -q "Complete" "$OUT/android_start.log" || { say "⛔ could not open the app ($ACT)"; cat "$OUT/android_start.log"; }
  sleep "$WAIT"
  "$ADB" exec-out screencap -p > "$OUT/android.png" 2>/dev/null
  "$ADB" logcat -d > "$OUT/android_logcat.txt"
  grep " E Unity" "$OUT/android_logcat.txt" | sed 's/.*E Unity   : //' | grep -E "^[A-Za-z]" | grep -vE "^(UnityEngine|System)" | sort | uniq -c | sort -rn > "$OUT/android_unity_errors.txt"
  if [ -s "$OUT/android_unity_errors.txt" ]; then say "⛔ Android: Unity logged errors at runtime:"; head -5 "$OUT/android_unity_errors.txt" | tee -a "$OUT/result.txt"; return 1; fi
  local CRASH; CRASH=$(grep -E "FATAL EXCEPTION|Fatal signal|AndroidRuntime: FATAL|CRASH:.*$BUNDLE|ANR in $BUNDLE" "$OUT/android_logcat.txt" | head -5)
  if [ -z "$("$ADB" shell pidof "$BUNDLE" | tr -d '\r')" ] || [ -n "$CRASH" ]; then
    say "⛔ Android: the app crashed or stopped responding:"; echo "$CRASH" | tee -a "$OUT/result.txt"; return 1
  fi
  # alive ≠ working: an error dialog on screen or Unity never reaching "Product Name:" means the game didn't start
  "$ADB" shell uiautomator dump /sdcard/smoke_ui.xml >/dev/null 2>&1
  if "$ADB" shell cat /sdcard/smoke_ui.xml 2>/dev/null | grep -qE 'text="Error"|Not enough storage|has stopped|isn.t responding'; then
    say "⛔ Android: an error dialog is on screen (see $OUT/android.png)"; return 1
  fi
  if grep -q " Unity " "$OUT/android_logcat.txt" && ! grep -q "Product Name:" "$OUT/android_logcat.txt"; then
    say "⛔ Android: Unity did not finish starting (no 'Product Name:' in logcat)"; return 1
  fi
  say "✅ Android: app alive after $WAIT s (screenshot: $OUT/android.png)"
  "$ADB" shell am force-stop "$BUNDLE"
}

case "$WHICH" in
  ios) ios || FAIL=1 ;;
  android) android || FAIL=1 ;;
  *) ios || FAIL=1; android || FAIL=1 ;;
esac
[ $FAIL = 0 ] && say "✅ SMOKE TEST PASSED" || say "⛔ SMOKE TEST FAILED: do not submit"
exit $FAIL
