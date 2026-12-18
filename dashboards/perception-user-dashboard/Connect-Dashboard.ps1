#Requires -Version 7.4
[CmdletBinding()]
param(
    [Parameter(Mandatory)][guid]$TenantId,
    [Parameter(Mandatory)][guid]$ClientId
)
$ErrorActionPreference = 'Stop'
Import-Module Microsoft.Graph.Authentication -MinimumVersion 2.41.2 -ErrorAction Stop
Set-MgGraphOption -DisableLoginByWAM $false
Connect-MgGraph -TenantId $TenantId -ClientId $ClientId -Scopes 'Perception.Read.All' -ContextScope CurrentUser -NoWelcome
$context = Get-MgContext
if ($null -eq $context -or $context.AuthType -ne 'Delegated' -or
    ('Perception.Read.All' -notin @($context.Scopes) -and 'Perception.Manage.All' -notin @($context.Scopes))) {
    throw 'Sign-in did not grant the required delegated read permission.'
}
$recordPath = Join-Path ([Environment]::GetFolderPath('UserProfile')) '.mg\mg.authrecord.json'
if (-not (Test-Path -LiteralPath $recordPath)) {
    throw 'Graph sign-in succeeded but did not persist its authentication record. Verify CurrentUser token caching is available.'
}
$directory = Join-Path $PSScriptRoot 'data'
$null = New-Item -Path $directory -ItemType Directory -Force
Copy-Item -LiteralPath $recordPath -Destination (Join-Path $directory 'auth-record.json') -Force
Write-Output 'Connected. Use Pull now in the dashboard to collect live activity.'
