#requires -Version 7.2
[CmdletBinding()]
param(
    [Parameter(Mandatory)][guid]$TenantId,
    [string]$DataDirectory = (Join-Path $PSScriptRoot 'data')
)
$ErrorActionPreference='Stop'
if ($TenantId -eq [guid]::Empty) {throw 'Enter your own non-empty Microsoft Entra tenant GUID.'}
$directory=$ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($DataDirectory)
$path=Join-Path $directory 'Threat-Workspace.json'
if (Test-Path -LiteralPath $path) {throw 'A workspace already exists. Initialization never replaces saved evidence; use a different data directory for another tenant.'}
$workspace=@{
    tenantId=$TenantId.ToString();asOf=$null
    incidents=@();comparisons=@();runs=@();savedSessions=@()
    collectionComplete=$false
    evidence=@{tenantId=$TenantId.ToString();sessions=@();coverage=@{runMessagesCollected=$false}}
    notes=@('No evidence has been collected. Expand Workspace data to configure your existing registration and explicitly collect data.')
}
[void][IO.Directory]::CreateDirectory($directory)
$temp=Join-Path $directory "$([guid]::NewGuid()).workspace.tmp"
try {
    [IO.File]::WriteAllText($temp,($workspace|ConvertTo-Json -Depth 6),[Text.UTF8Encoding]::new($false))
    [IO.File]::Move($temp,$path,$false)
} finally {
    if ([IO.File]::Exists($temp)) {[IO.File]::Delete($temp)}
}
[pscustomobject]@{SnapshotPath=$path;TenantId=$TenantId.ToString();EvidenceCollected=$false}
