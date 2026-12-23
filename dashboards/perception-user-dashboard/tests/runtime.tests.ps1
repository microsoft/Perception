#Requires -Version 7.4
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$legacy = Get-Command powershell.exe -ErrorAction SilentlyContinue
if ($null -eq $legacy) {
    Write-Warning 'SKIP: Windows PowerShell is unavailable; cross-host runtime guards were not tested.'
    return
}
$entries = @(
    @{ Path = (Join-Path $PSScriptRoot '..\Collect-PerceptionData.ps1'); Arguments = @('-LibraryOnly') },
    @{ Path = (Join-Path $PSScriptRoot 'collector.tests.ps1'); Arguments = @() }
)
foreach ($entry in $entries) {
    $start = [Diagnostics.ProcessStartInfo]::new()
    $start.FileName = $legacy.Source
    $start.UseShellExecute = $false
    $start.RedirectStandardOutput = $true
    $start.RedirectStandardError = $true
    $start.CreateNoWindow = $true
    foreach ($argument in @('-NoLogo', '-NoProfile', '-NonInteractive', '-File', $entry.Path) + $entry.Arguments) {
        $start.ArgumentList.Add($argument)
    }
    $process = [Diagnostics.Process]::new()
    try {
        $process.StartInfo = $start
        $null = $process.Start()
        $stdout = $process.StandardOutput.ReadToEndAsync()
        $stderr = $process.StandardError.ReadToEndAsync()
        $process.WaitForExit()
        $output = $stdout.GetAwaiter().GetResult() + $stderr.GetAwaiter().GetResult()
        if ($process.ExitCode -eq 0 -or $output -notmatch 'ScriptRequiresUnmatchedPSVersion' -or
            $output -notmatch '7\.4' -or $output -match 'MethodCountCouldNotFindBest') {
            throw "Expected an early PowerShell 7.4 prerequisite failure for $($entry.Path). Exit code: $($process.ExitCode). $output"
        }
    }
    finally { $process.Dispose() }
}
Write-Output 'PASS: Windows PowerShell rejects the collector and collector tests before execution.'
