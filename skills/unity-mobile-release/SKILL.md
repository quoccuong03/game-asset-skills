---
name: unity-mobile-release
description: Build a Unity 6 game for iOS and Android from the command line, smoke-test the real app on a simulator and an emulator, and upload to TestFlight. Use when building Unity for iOS or Android, preparing an App Store or Google Play submission, or when a Unity app crashes at launch although it works in the Editor.
license: MIT
---

# Unity mobile release

Everything runs in batch mode, so an agent can do it without seeing the Editor. macOS only. Close the Unity Editor first: batch mode cannot open a project the Editor has open.

## Steps

1. **Check the machine:** `bash scripts/check_env.sh`. It only reads. Signing in to Unity and Apple is the person's job.
2. **Set up the project:** `bash scripts/new_project.sh <GameName> <bundle.id>` adds the Editor scripts and default iOS settings, then commits everything in the project folder to git. Read `templates/Editor/ProjectSetup.cs` first: it sets portrait, iPhone only and version 1.0.0, so do not run it on a game that is already live.
3. **Compile often:** `bash scripts/build_ios.sh <project> --compile-only`. Do not say code works before this passes.
4. **Build Android:** call `BuildAndroid.Build` with the arguments listed at the top of `templates/Editor/BuildAndroid.cs`.
5. **Smoke test:** `bash scripts/smoke_test.sh <project> <bundle.id> all`. Look at `Logs/smoke/ios.png` and `android.png` yourself. If it fails, do not submit.
6. **Upload:** `bash scripts/build_ios.sh <project>` archives and uploads to TestFlight. Ask the person before you upload. Use `--no-upload` to get only the IPA.
7. **Submit:** follow [references/release-checklist.md](references/release-checklist.md). The person presses Submit.

## Credentials

The scripts read these files and never print them. Keep them outside the project and out of git.

- `~/.config/unity-ios/asc.env`: `ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_KEY_PATH`, `TEAM_ID`
- `~/.config/unity-android/keystore.env`: `KEYSTORE`, `KEYSTORE_PASS`, `KEY_ALIAS`, `KEY_PASS`

`python3 -I scripts/asc.py GET /v1/apps` checks the App Store Connect key.

## Traps

- **The app works in the Editor and crashes at launch.** With AdMob, an iOS build made right after an Android build can lack `GADApplicationIdentifier`, because the plugin's iOS step is skipped. The build script always passes `-buildTarget iOS` and stops when the key is missing.
- **Alive does not mean working.** An error dialog, or Unity never finishing its start, also counts as a failure in the smoke test.
- **Black screen on Android emulators.** Vulkan can stall at launch. The Android build puts OpenGL ES 3 first.
- **The first emulator run says there is not enough storage.** Use an AVD with 16 GB. Set `SMOKE_AVD` to choose one.
- **Permission to track.** `BuildIOS.cs` removes `NSUserTrackingUsageDescription`. Remove that line if the game shows the tracking prompt.
