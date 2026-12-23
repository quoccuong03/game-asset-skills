using System;
using System.IO;
using System.Linq;
using UnityEditor;
using UnityEditor.Build;
using UnityEngine;

// Google Play build: IL2CPP, ARM64 + ARMv7, Android App Bundle, signed with the upload keystore.
//   Unity -batchmode -quit -projectPath P -executeMethod BuildAndroid.Build
//         -bundleId com.x.y -outputPath Builds/Android/game.aab -versionCode N
//         -keystore path -keystorePass ... -keyAlias upload -keyPass ...
public static class BuildAndroid
{
    static string Arg(string name, string def = null)
    {
        var a = Environment.GetCommandLineArgs();
        for (int i = 0; i < a.Length - 1; i++) if (a[i] == name) return a[i + 1];
        return def;
    }

    public static void Build()
    {
        string bundle = Arg("-bundleId");
        string output = Arg("-outputPath", "Builds/Android/game.aab");
        int versionCode = int.Parse(Arg("-versionCode", "1"));

        EditorUserBuildSettings.SwitchActiveBuildTarget(BuildTargetGroup.Android, BuildTarget.Android);

        PlayerSettings.SplashScreen.show = false; PlayerSettings.SplashScreen.showUnityLogo = false; // no "Made with Unity" (allowed on Unity 6 Personal)
        var target = NamedBuildTarget.Android;
        if (!string.IsNullOrEmpty(bundle)) PlayerSettings.SetApplicationIdentifier(target, bundle);
        PlayerSettings.Android.bundleVersionCode = versionCode;
        PlayerSettings.SetScriptingBackend(target, ScriptingImplementation.IL2CPP);
        PlayerSettings.Android.targetArchitectures = AndroidArchitecture.ARM64 | AndroidArchitecture.ARMv7;
        // GLES3 first, Vulkan as fallback: Vulkan on emulator/low-end gralloc stacks stalls at startup (black launch screen)
        PlayerSettings.SetUseDefaultGraphicsAPIs(BuildTarget.Android, false);
        PlayerSettings.SetGraphicsAPIs(BuildTarget.Android, new[] { UnityEngine.Rendering.GraphicsDeviceType.OpenGLES3, UnityEngine.Rendering.GraphicsDeviceType.Vulkan });
        PlayerSettings.Android.minSdkVersion = AndroidSdkVersions.AndroidApiLevel25;   // Android 7.1 = lowest Unity 6.3 allows
        PlayerSettings.Android.targetSdkVersion = AndroidSdkVersions.AndroidApiLevel36; // pinned (Auto = highest installed SDK, may be preview 37)
        PlayerSettings.defaultInterfaceOrientation = UIOrientation.Portrait;
        PlayerSettings.Android.useCustomKeystore = true;
        PlayerSettings.Android.keystoreName = Arg("-keystore");
        PlayerSettings.Android.keystorePass = Arg("-keystorePass");
        PlayerSettings.Android.keyaliasName = Arg("-keyAlias", "upload");
        PlayerSettings.Android.keyaliasPass = Arg("-keyPass");
        EditorUserBuildSettings.buildAppBundle = true;
        EditorUserBuildSettings.androidCreateSymbols = AndroidCreateSymbols.Public;

        // Let the External Dependency Manager resolve the Google Mobile Ads Android libraries first.
        var resolver = AppDomain.CurrentDomain.GetAssemblies()
            .Select(a => a.GetType("GooglePlayServices.PlayServicesResolver")).FirstOrDefault(t => t != null);
        var resolve = resolver?.GetMethod("ResolveSync", new[] { typeof(bool) });
        if (resolve != null) { Debug.Log("[BuildAndroid] resolving Android dependencies"); resolve.Invoke(null, new object[] { true }); }
        else Debug.LogWarning("[BuildAndroid] PlayServicesResolver not found");

        Directory.CreateDirectory(Path.GetDirectoryName(output));
        var scenes = EditorBuildSettings.scenes.Where(s => s.enabled).Select(s => s.path).ToArray();
        var report = BuildPipeline.BuildPlayer(new BuildPlayerOptions
        {
            scenes = scenes, locationPathName = output, target = BuildTarget.Android, options = BuildOptions.None,
        });
        Debug.Log($"[BuildAndroid] {report.summary.result} {output} ({report.summary.totalSize / 1048576} MB)");
        if (report.summary.result != UnityEditor.Build.Reporting.BuildResult.Succeeded) EditorApplication.Exit(1);
    }
}
