<#
.SYNOPSIS
Compares static-graph restore between two builds of NuGet on real solutions.

.DESCRIPTION
For each solution, both SDKs generate the restore graph with GenerateRestoreGraphFile. This is the complete input of a restore, and
generating it doesn't change the solution. The patched SDK runs with multithreading on and off. A solution passes when every run gives
the same graph and the same warnings as the baseline. Solutions that the baseline can't load are skipped, not counted as passed.

.PARAMETER BaselineSdk
Folder with dotnet.exe of an SDK that contains NuGet without the change, built from the same commit of the dev branch.

.PARAMETER PatchedSdk
Folder with dotnet.exe of a copy of the same SDK that contains NuGet with the change.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)] [string] $BaselineSdk,
    [Parameter(Mandatory = $true)] [string] $PatchedSdk,
    [Parameter(Mandatory = $true)] [string[]] $Solutions,
    [int] $Runs = 3,
    [string] $WorkDir = (Join-Path ([IO.Path]::GetTempPath()) "static-graph-compare")
)

$ErrorActionPreference = 'Stop'
New-Item -ItemType Directory -Force $WorkDir | Out-Null

$variables = 'MSBUILDUSESERVER', 'MSBUILDENABLEMULTITHREADED', 'MSBUILDNOINPROCNODE', 'NUGET_RESTORE_STATIC_GRAPH_MULTITHREADED', 'DOTNET_ROOT', 'DOTNET_HOST_PATH'
$saved = @{}
$variables | ForEach-Object { $saved[$_] = [Environment]::GetEnvironmentVariable($_) }

function Get-RestoreGraph([string] $Sdk, [string] $Solution, [string[]] $Properties) {
    $Sdk = (Resolve-Path $Sdk).Path.TrimEnd('\', '/')
    $variables | ForEach-Object { [Environment]::SetEnvironmentVariable($_, $null) }
    $env:MSBUILDUSESERVER = '0'
    $env:DOTNET_ROOT = $Sdk
    $dotnet = (Get-ChildItem $Sdk -File | Where-Object { $_.BaseName -eq 'dotnet' } | Select-Object -First 1).FullName
    $env:DOTNET_HOST_PATH = $dotnet
    $msbuild = Get-ChildItem (Join-Path $Sdk 'sdk') -Directory | Select-Object -First 1 | ForEach-Object { Join-Path $_.FullName 'MSBuild.dll' }
    $file = Join-Path $WorkDir 'graph.json'
    Remove-Item $file -ErrorAction SilentlyContinue

    Push-Location (Split-Path $Solution)
    try {
        $output = & $dotnet $msbuild (Split-Path $Solution -Leaf) -t:GenerateRestoreGraphFile -p:RestoreUseStaticGraphEvaluation=true "-p:RestoreGraphOutputPath=$file" -nr:false -nologo -v:normal @Properties 2>&1 | Out-String
    }
    finally {
        Pop-Location
    }

    $summary = [regex]::Match($output, 'Evaluated (\d+) project\(s\) in (\d+)ms \((\d+) builds, (\d+) failures\)')
    $graph = if (Test-Path $file) { [IO.File]::ReadAllText($file).Replace($Sdk.Replace('\', '\\'), 'SDK').Replace($Sdk, 'SDK') }
    $warnings = ($output -split 'Build (?:succeeded|FAILED)\.')[-1] -split "`n" |
        Where-Object { $_ -match '(warning|error) [A-Z]*\d+' } |
        ForEach-Object { $_.Trim().Replace($Sdk, 'SDK') } | Sort-Object

    [pscustomobject]@{
        Loaded = $summary.Success -and [int]$summary.Groups[3].Value -gt 0
        Builds = $summary.Groups[3].Value
        Ms     = $summary.Groups[2].Value
        Result = "$LASTEXITCODE`n$graph`n$($warnings -join "`n")"
    }
}

try {
    $failed = 0
    foreach ($solution in $Solutions) {
        $name = Split-Path $solution -Leaf
        $baseline = Get-RestoreGraph $BaselineSdk $solution @()
        if (-not $baseline.Loaded) { "SKIP  $name (the baseline can't load it)"; continue }

        $on = 1..$Runs | ForEach-Object { Get-RestoreGraph $PatchedSdk $solution @() }
        $off = Get-RestoreGraph $PatchedSdk $solution @('-p:RestoreStaticGraphEnableMultiThreaded=false')
        $different = @(@($on) + $off | Where-Object { $_.Result -cne $baseline.Result }).Count
        if ($different) { $failed++ }
        '{0}  {1}: {2} builds, {3} ms -> {4} ms (off: {5} ms){6}' -f $(if ($different) { 'FAIL' } else { 'PASS' }), $name, $baseline.Builds, $baseline.Ms, ($on.Ms -join '/'), $off.Ms, $(if ($different) { ", $different run(s) differ from the baseline" })
    }

    if ($failed) { throw "$failed solution(s) differ from the baseline." }
}
finally {
    $saved.Keys | ForEach-Object { [Environment]::SetEnvironmentVariable($_, $saved[$_]) }
}
