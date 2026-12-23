using System;
using System.IO;
using System.Linq;
using UnityEditor;
using UnityEditor.Build.Reporting;
using UnityEditor.Callbacks;
using UnityEditor.iOS.Xcode;
using UnityEngine;

// Export the Xcode project from the command line:
// Unity -batchmode -quit -projectPath P -executeMethod BuildIOS.Build -outputPath Builds/iOS -buildNumber 7
public static class BuildIOS
{
    public static void Build()
    {
        string output = Arg("-outputPath") ?? "Builds/iOS";
        string buildNumber = Arg("-buildNumber");
        if (!string.IsNullOrEmpty(buildNumber)) PlayerSettings.iOS.buildNumber = buildNumber;
        PlayerSettings.SplashScreen.show = false; PlayerSettings.SplashScreen.showUnityLogo = false; // no "Made with Unity" (allowed on Unity 6 Personal)

        string[] scenes = EditorBuildSettings.scenes.Where(s => s.enabled).Select(s => s.path).ToArray();
        if (scenes.Length == 0)
            throw new Exception("Build Settings has no enabled scene.");

        var report = BuildPipeline.BuildPlayer(new BuildPlayerOptions
        {
            scenes = scenes,
            locationPathName = output,
            target = BuildTarget.iOS,
            options = BuildOptions.None,
        });
        if (report.summary.result != BuildResult.Succeeded)
        {
            Debug.LogError($"[BuildIOS] FAILED: {report.summary.totalErrors} errors");
            EditorApplication.Exit(1);
        }
        Debug.Log($"[BuildIOS] OK → {output} (build {PlayerSettings.iOS.buildNumber})");
    }

    // Simulator build for the pre-release smoke test (smoke_test.sh): same scenes, same plist
    // post-processing, but linked for iphonesimulator so it can be launched on this Mac.
    public static void BuildSimulator()
    {
        string output = Arg("-outputPath") ?? "Builds/iOSSim";
        var sdk = PlayerSettings.iOS.sdkVersion;
        PlayerSettings.iOS.sdkVersion = iOSSdkVersion.SimulatorSDK;
        try
        {
            string[] scenes = EditorBuildSettings.scenes.Where(s => s.enabled).Select(s => s.path).ToArray();
            var report = BuildPipeline.BuildPlayer(new BuildPlayerOptions { scenes = scenes, locationPathName = output, target = BuildTarget.iOS, options = BuildOptions.None });
            if (report.summary.result != BuildResult.Succeeded) { Debug.LogError("[BuildIOS] simulator FAILED"); EditorApplication.Exit(1); }
            Debug.Log($"[BuildIOS] simulator OK → {output}");
        }
        finally { PlayerSettings.iOS.sdkVersion = sdk; AssetDatabase.SaveAssets(); }
    }

    // Compile only, no build: a quick C# error check.
    public static void CompileCheck()
    {
        Debug.Log("[BuildIOS] Compile OK");
    }

    // Edit Info.plist after Unity exports the Xcode project.
    [PostProcessBuild(100)]
    public static void OnPostBuild(BuildTarget target, string path)
    {
        if (target != BuildTarget.iOS) return;
        string plistPath = Path.Combine(path, "Info.plist");
        var plist = new PlistDocument();
        plist.ReadFromFile(plistPath);
        var root = plist.root;
        // Declares that the app uses no non-exempt encryption. Remove this line if yours does.
        root.SetBoolean("ITSAppUsesNonExemptEncryption", false);
        // No App Tracking Transparency prompt: strip the key the AdMob post-processor (order 0) writes.
        // Remove this line if your game asks for tracking permission.
        root.values.Remove("NSUserTrackingUsageDescription");
        plist.WriteToFile(plistPath);
    }

    static string Arg(string name)
    {
        var args = Environment.GetCommandLineArgs();
        for (int i = 0; i < args.Length - 1; i++)
            if (args[i] == name) return args[i + 1];
        return null;
    }
}
