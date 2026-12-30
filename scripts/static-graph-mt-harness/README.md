# Checks for multithreaded static-graph restore

Scripts used to check [NuGet/NuGet.Client#7912](https://github.com/NuGet/NuGet.Client/pull/7912).

## Compare-WithBaseline.ps1

Generates the restore graph of real solutions with two SDKs, one with and one without the change, and compares the results. The SDK with the change runs with multithreading on (3 times) and off.

```powershell
.\Compare-WithBaseline.ps1 -BaselineSdk <SDK without the change> -PatchedSdk <SDK with the change> -Solutions C:\repos\roslyn\Roslyn.slnx
```

To prepare the SDKs, make two copies of a .NET SDK. Build `NuGet.Build.Tasks.Console` once from the `dev` branch and once with the change merged into the same commit, and copy the `NuGet.*.dll`, `NuGet.targets` and `NuGet.RestoreEx.targets` files over those in the SDKs.

Last result: commit 7c070d308 of the pull request merged with `dev` at c818110d3, .NET SDK 11.0.200-preview.26630.103, Windows, 16 cores. All 19 solutions that load gave the same result as `dev`:

```text
PASS  OrchardCore.slnx: 454 builds, 5645 ms -> 2883/3220/3164 ms (off: 5330 ms)
PASS  Roslyn.slnx: 504 builds, 6873 ms -> 4557/4404/4700 ms (off: 6836 ms)
PASS  sdk.slnx: 333 builds, 4837 ms -> 2757/2817/2411 ms (off: 5016 ms)
PASS  MSBuild.slnx: 104 builds, 1849 ms -> 1285/1291/1355 ms (off: 2055 ms)
PASS  TestFx.slnx: 211 builds, 3342 ms -> 1653/1948/1572 ms (off: 2996 ms)
PASS  ProjectSystem.slnx: 45 builds, 1057 ms -> 1030/831/959 ms (off: 1098 ms)
PASS  Arcade.slnx: 89 builds, 2198 ms -> 1345/1303/1371 ms (off: 2068 ms)
PASS  Mono.Cecil.sln: 10 builds, 1021 ms -> 947/927/930 ms (off: 967 ms)
PASS  EFCore.slnx: 65 builds, 1550 ms -> 1125/1233/1071 ms (off: 1556 ms)
PASS  FSharp.slnx: 52 builds, 1298 ms -> 865/1034/825 ms (off: 1263 ms)
PASS  VisualFSharp.slnx: 97 builds, 1826 ms -> 1011/1389/1197 ms (off: 1479 ms)
PASS  TestPlatform.slnx: 236 builds, 2981 ms -> 2286/2031/1650 ms (off: 2913 ms)
PASS  Winforms.sln: 77 builds, 1878 ms -> 1259/1364/1223 ms (off: 1778 ms)
PASS  WindowsDesktop.sln: 8 builds, 14610 ms -> 15523/14381/13922 ms (off: 14536 ms)
PASS  System.CommandLine.slnx: 19 builds, 890 ms -> 720/778/741 ms (off: 874 ms)
PASS  sourcelink.slnx: 74 builds, 1573 ms -> 1036/1214/1085 ms (off: 1549 ms)
PASS  symreader.slnx: 6 builds, 941 ms -> 992/922/935 ms (off: 941 ms)
PASS  xdt.sln: 4 builds, 664 ms -> 608/619/671 ms (off: 675 ms)
PASS  scenario-tests.sln: 1 builds, 1114 ms -> 1048/1055/1047 ms (off: 1035 ms)
SKIP  AspNetCore.slnx (the baseline can't load it)
SKIP  Microsoft.Dotnet.Wpf.sln (the baseline can't load it)
```

## Run-StaticGraphMtParityHarness.ps1

Runs small projects with edge cases (tasks that aren't multithreadable, nested builds, duplicate items, failing targets and others) and compares multithreading on and off **within the same build of NuGet**. It can't find a change that affects both, so use it in addition to `Compare-WithBaseline.ps1`.

It last ran on the first commit of the pull request. Its scenario for MSBuild 18.8 no longer applies, because the pull request doesn't check the MSBuild version anymore.

## Run-StaticGraphMtBenchmarks.ps1

Measures restore with multithreading on and off, also within the same build of NuGet.
