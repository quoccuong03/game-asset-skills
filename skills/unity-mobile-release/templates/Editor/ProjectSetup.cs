using System;
using UnityEditor;
using UnityEngine;

// Default Player Settings for an iOS mobile game. Call with:
// Unity -batchmode -executeMethod ProjectSetup.ApplyIOSDefaults -bundleId com.x.y -productName Name
public static class ProjectSetup
{
    [MenuItem("Tools/Apply iOS Defaults")]
    public static void ApplyIOSDefaults()
    {
        string bundleId = Arg("-bundleId") ?? PlayerSettings.GetApplicationIdentifier(UnityEditor.Build.NamedBuildTarget.iOS);
        string productName = Arg("-productName") ?? PlayerSettings.productName;

        EditorUserBuildSettings.SwitchActiveBuildTarget(BuildTargetGroup.iOS, BuildTarget.iOS);
        PlayerSettings.productName = productName;
        PlayerSettings.SetApplicationIdentifier(UnityEditor.Build.NamedBuildTarget.iOS, bundleId);
        PlayerSettings.bundleVersion = "1.0.0";
        PlayerSettings.iOS.buildNumber = "1";
        PlayerSettings.SplashScreen.show = false; PlayerSettings.SplashScreen.showUnityLogo = false;

        PlayerSettings.iOS.targetDevice = iOSTargetDevice.iPhoneOnly; // no iPad screenshots needed
        PlayerSettings.iOS.targetOSVersionString = "15.0";
        PlayerSettings.iOS.appleEnableAutomaticSigning = true;
        PlayerSettings.defaultInterfaceOrientation = UIOrientation.Portrait;
        PlayerSettings.SetScriptingBackend(UnityEditor.Build.NamedBuildTarget.iOS, ScriptingImplementation.IL2CPP);
        PlayerSettings.SetManagedStrippingLevel(UnityEditor.Build.NamedBuildTarget.iOS, ManagedStrippingLevel.Medium);
        PlayerSettings.stripEngineCode = true;
        PlayerSettings.iOS.requiresPersistentWiFi = false;
        PlayerSettings.iOS.hideHomeButton = false;

        string teamId = Environment.GetEnvironmentVariable("TEAM_ID");
        if (!string.IsNullOrEmpty(teamId)) PlayerSettings.iOS.appleDeveloperTeamID = teamId;

        AssetDatabase.SaveAssets();
        Debug.Log($"[ProjectSetup] iOS defaults applied: {productName} / {bundleId}");
    }

    static string Arg(string name)
    {
        var args = Environment.GetCommandLineArgs();
        for (int i = 0; i < args.Length - 1; i++)
            if (args[i] == name) return args[i + 1];
        return null;
    }
}
