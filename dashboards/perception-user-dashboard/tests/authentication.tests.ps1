#Requires -Version 7.4
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
Import-Module Microsoft.Graph.Authentication -MinimumVersion 2.41.2
$null = Get-MgContext
. (Join-Path $PSScriptRoot '..\Graph-Authentication.ps1')
$testRoot = Join-Path ([IO.Path]::GetTempPath()) "perception-auth-test-$([guid]::NewGuid().ToString('N'))"
try {
    $null = New-Item -Path $testRoot -ItemType Directory
    @{
        version = '1.0'; authority = 'https://login.microsoftonline.com'
        clientId = '11111111-1111-1111-1111-111111111111'
        tenantId = '22222222-2222-2222-2222-222222222222'
        homeAccountId = '33333333-3333-3333-3333-333333333333.22222222-2222-2222-2222-222222222222'
        username = 'fixture@example.invalid'
    } | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $testRoot 'auth-record.json') -Encoding utf8
    $script:tokenRequests = 0
    $script:connections = 0
    $script:failRefresh = $false
    function Get-MgContext { return $null }
    function Connect-MgGraph {
        param([securestring]$AccessToken, [switch]$NoWelcome, $ErrorAction)
        if ($null -eq $AccessToken) { throw 'Expected an in-memory secure access token.' }
        $script:connections++
    }
    function New-PerceptionSilentCredential {
        param($Libraries, $Options)
        if (-not $Options.DisableAutomaticAuthentication) { throw 'Interactive authentication must be disabled.' }
        if ($Options.ClientId -ne '11111111-1111-1111-1111-111111111111') { throw 'Wrong application restored.' }
        if ($null -eq $Options.AuthenticationRecord -or $Options.TokenCachePersistenceOptions.Name -ne 'mg.msal.cache') {
            throw 'Persisted authentication/cache settings were not restored.'
        }
        $credential = [pscustomobject]@{}
        $credential | Add-Member -MemberType ScriptMethod -Name GetToken -Value {
            param($Request, $Cancellation)
            if ($script:failRefresh) { throw 'Interaction required (fixture)' }
            if ('https://graph.microsoft.com/Perception.Read.All' -notin $Request.Scopes) { throw 'Wrong token audience/scope.' }
            $script:tokenRequests++
            @{ Token = 'synthetic-test-token'; ExpiresOn = [DateTimeOffset]::UtcNow.AddHours(1) }
        }
        return $credential
    }
    $context = Initialize-PerceptionGraphAuthentication -DataDirectory $testRoot
    if ($context.Account -ne 'fixture@example.invalid' -or $context.AuthType -ne 'Delegated') { throw 'Wrong restored context.' }
    if ($script:connections -ne 1 -or $script:tokenRequests -ne 1) { throw 'Fresh-process authentication did not run.' }
    Update-PerceptionAccessToken
    if ($script:tokenRequests -ne 1) { throw 'An unexpired token was unnecessarily refreshed.' }
    $script:PerceptionTokenExpiry = [DateTimeOffset]::UtcNow.AddMinutes(1)
    Update-PerceptionAccessToken
    if ($script:connections -ne 2 -or $script:tokenRequests -ne 2) { throw 'Expiring token was not refreshed.' }
    $script:PerceptionTokenExpiry = [DateTimeOffset]::UtcNow.AddMinutes(1)
    $script:failRefresh = $true
    try { Update-PerceptionAccessToken; throw 'Expected silent refresh failure.' }
    catch {
        if ($_.Exception.Message -notmatch 'Run Connect-Dashboard.ps1 again') { throw }
    }
    Write-Output 'PASS: fresh-process restore, silent-only credential, token reuse/refresh, actionable interaction-required failure.'
}
finally {
    if (Test-Path -LiteralPath $testRoot) { Remove-Item -LiteralPath $testRoot -Recurse -Force }
}
