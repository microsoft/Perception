#requires -Version 7.2
param([Parameter(Mandatory)][string]$SourceDirectory,[string]$DataDirectory=(Join-Path $PSScriptRoot 'data'))
$ErrorActionPreference='Stop'
$null=New-Item -ItemType Directory -Force -Path $DataDirectory
$dest=Join-Path $DataDirectory 'Threat-Workspace.json'
if (Test-Path -LiteralPath $dest) {throw 'A v3 snapshot already exists. Choose an empty destination instead.'}
$snapshot=& (Join-Path $PSScriptRoot 'Get-Workspace.ps1') -DataDirectory $SourceDirectory
$tmp="$dest.$([guid]::NewGuid()).tmp"
try {
    [IO.File]::WriteAllText($tmp,($snapshot | ConvertTo-Json -Compress -Depth 20))
    [IO.File]::Move($tmp,$dest)
} finally {if ([IO.File]::Exists($tmp)) {[IO.File]::Delete($tmp)}}
