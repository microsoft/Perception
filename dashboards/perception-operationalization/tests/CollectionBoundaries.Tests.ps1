$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot
$files=@(Get-ChildItem -LiteralPath $root -File -Filter '*.ps1')
$files+=@(Get-ChildItem -LiteralPath (Join-Path $root 'collection'),(Join-Path $root 'behavior') -File -Recurse -Filter '*.ps1')
$networkFiles=@{
    'collection\Get-PerceptionDefenderIncidents.ps1'='Invoke-WebRequest'
    'collection\Get-GraphPerceptionEvidence.ps1'='Invoke-WebRequest'
    'Test-PerceptionWebAccess.ps1'='Invoke-RestMethod'
    'behavior\Get-PerceptionAgentBehaviorAnalysis.ps1'='Invoke-RestMethod'
}
foreach ($file in $files) {
    $relative=[IO.Path]::GetRelativePath($root,$file.FullName)
    $tokens=$null;$errors=$null
    $ast=[Management.Automation.Language.Parser]::ParseFile($file.FullName,[ref]$tokens,[ref]$errors)
    if ($errors.Count) {throw "PowerShell parse errors in ${relative}: $($errors.Message -join '; ')"}
    $commands=$ast.FindAll({param($node) $node -is [Management.Automation.Language.CommandAst]},$true)
    foreach ($command in $commands) {
        $name=$command.GetCommandName()
        if ($name -match '^(Invoke-(WebRequest|RestMethod|MgGraphRequest)|curl(\.exe)?|wget(\.exe)?|iwr|irm|Start-BitsTransfer)$') {
            if ($networkFiles[$relative] -cne $name) {throw "Evidence collection boundary violated by $name in ${relative}:$($command.Extent.StartLineNumber)"}
            if ($relative -eq 'Test-PerceptionWebAccess.ps1') {
                $elements=$command.CommandElements
                $uri=@(for ($i=0;$i -lt $elements.Count-1;$i++) {
                    if ($elements[$i] -is [Management.Automation.Language.CommandParameterAst] -and $elements[$i].ParameterName -eq 'Uri') {$elements[$i+1].Extent.Text}
                })
                if ($uri.Count -ne 1 -or $uri[0] -cnotin '"$($probe.authority)/token"',"'https://graph.microsoft.com/oidc/userinfo'") {throw 'Web authentication must not probe evidence APIs.'}
            }
        }
        if ($name -eq 'Get-PerceptionDefenderIncidents' -and $relative -ne 'collection\Update-ThreatWorkspace.ps1') {throw 'Only the combined collector may invoke the Defender reader.'}
    }
    $scriptPaths=$ast.FindAll({param($node) $node -is [Management.Automation.Language.StringConstantExpressionAst] -and $node.Value -like '*Get-GraphPerceptionEvidence.ps1'},$true)
    if ($scriptPaths.Count -and $relative -ne 'collection\Update-ThreatWorkspace.ps1') {throw 'Only the combined collector may invoke the Perception reader.'}
}
$scripts=@(Get-ChildItem -LiteralPath $root -File | Where-Object Extension -in '.js','.jsx')
$scripts+=Get-Item (Join-Path $root 'behavior\sankey.js'),(Join-Path $root 'collection\export-saved-view.mjs')
foreach ($file in $scripts) {
    $text=[IO.File]::ReadAllText($file.FullName)
    if ($text -match '\b(XMLHttpRequest|WebSocket|EventSource|axios|sendBeacon)\b') {throw "Unexpected network transport in $($file.Name)."}
    foreach ($call in [regex]::Matches($text,'\bfetch\s*\(\s*([^,\r\n)]+)')) {
        if ($call.Groups[1].Value -cnotmatch '^[''"]/api/[a-z-]+[''"]$') {throw "Frontend evidence access must go through local APIs: $($file.Name)."}
    }
}
. (Join-Path $root 'behavior\Get-PerceptionAgentBehaviorAnalysis.ps1')
function Invoke-RestMethod {throw 'A non-model request must be rejected before network access.'}
try {
    Invoke-AnalysisResponsesJson -Endpoint 'https://graph.microsoft.com/beta/security/agenticSecurity/sessions' -Model 'fixture' -AccessToken 'fixture' -SystemInstruction 'fixture' -InputObject @{}
    throw 'Model adapter accepted an evidence API.'
} catch {if ($_.Exception.Message -notlike 'Model endpoint must be*') {throw}}
. (Join-Path $root 'Test-PerceptionWebAccess.ps1')
$fixture=[IO.Directory]::CreateTempSubdirectory('web-auth-boundary-')
try {
    $secret=Join-Path $fixture.FullName 'fixture.secret'
    [IO.File]::WriteAllText($secret,'Synthetic test secret')
    $authCalls=[Collections.Generic.List[string]]::new()
    $renewalBodies=[Collections.Generic.List[object]]::new()
    $renewDenied=$false;$reducedScopes=$false;$tokenLifetime=3600;$renewTransportState=@{remaining=0};$unexpectedRenewalFailure=$false
    function Invoke-RestMethod {
        param($Method,$Uri,$Body,$Headers,$TimeoutSec,$MaximumRedirection,[switch]$SkipHttpErrorCheck,$StatusCodeVariable)
        Set-Variable -Name $StatusCodeVariable -Value 200 -Scope 1
        $authCalls.Add($Uri)
        if ($Uri -eq 'https://login.microsoftonline.com/fixture/oauth2/v2.0/token') {
            if ($Body.grant_type -eq 'refresh_token') {
                $renewalBodies.Add($Body)
                if ($renewTransportState.remaining -gt 0) {
                    $renewTransportState.remaining--
                    throw [Net.Http.HttpRequestException]::new('synthetic-token-sensitive-message')
                }
                if ($unexpectedRenewalFailure) {throw [InvalidOperationException]::new('synthetic-token-sensitive-message')}
                if ($renewDenied) {Set-Variable -Name $StatusCodeVariable -Value 400 -Scope 1;return @{error_description='AADSTS700082 private-error-marker'}}
                return @{access_token='renewed-token';refresh_token='rotated-refresh';expires_in=$tokenLifetime
                    scope=if ($reducedScopes) {'Perception.Read.All'} else {'Perception.Read.All SecurityIncident.Read.All openid'}}
            }
            return @{access_token='synthetic-token';refresh_token='synthetic-refresh';expires_in=$tokenLifetime;scope='https://graph.microsoft.com/Perception.Read.All SecurityIncident.Read.All openid'}
        }
        if ($Uri -eq 'https://graph.microsoft.com/oidc/userinfo') {return @{sub='synthetic-account'}}
        throw 'Authentication attempted evidence collection.'
    }
    $probe=@{authority='https://login.microsoftonline.com/fixture/oauth2/v2.0';client=[guid]::NewGuid();redirect='http://localhost:8766/auth/callback'
        secretPath=$secret;verifier='fixture';scope='https://graph.microsoft.com/Perception.Read.All https://graph.microsoft.com/SecurityIncident.Read.All openid'}
    $request=@{QueryString=@{code='fixture'}}
    $result=Complete-PerceptionWebProbe $probe $request
    if ($authCalls.Count -ne 1 -or $result -notlike 'Delegated sign-in succeeded. No evidence was collected*') {throw 'Sign-in probe must only exchange the token.'}
    $authCalls.Clear()
    $token=Complete-PerceptionWebProbe $probe $request -ForRefresh
    try {
        if ($token -isnot [securestring] -or $authCalls.Count -ne 2 -or $probe.accountKey.Length -ne 64) {throw 'Combined web sign-in did not preserve its token/identity contract.'}
    } finally {if ($token -is [securestring]) {$token.Dispose()}}
    $launches=[Collections.Generic.List[string]]::new()
    function Start-Process {param($FilePath);$launches.Add($FilePath)}
    $started=Start-PerceptionWebProbe -TenantId ([guid]::NewGuid()) -ClientId $probe.client -SecretPath $secret -IncludeDefender
    if ('offline_access' -notin ($started.scope -split '\s+') -or $launches.Count -ne 1) {throw 'Collection sign-in did not request renewable credentials.'}
    $probe.scope+=' offline_access'
    $token=Complete-PerceptionWebProbe $probe $request -ForRefresh
    $authentication=$probe.authentication
    $progressInfo=@{stage='Synthetic collection';requestDetail=$null}
    function Start-Sleep {param($Seconds)}
    try {
        $authCalls.Clear()
        $null=Get-CollectorAccessToken -Authentication $authentication
        if ($authCalls.Count) {throw 'A fresh collection token was renewed unnecessarily.'}
        $authentication.expiresAt=[datetimeoffset]::UtcNow.AddMinutes(1)
        $null=Get-CollectorAccessToken -Authentication $authentication
        if ($authCalls.Count -ne 1 -or $renewalBodies[0].grant_type -ne 'refresh_token' -or
            $renewalBodies[0].refresh_token -ne 'synthetic-refresh' -or
            [Net.NetworkCredential]::new('',$authentication.refreshToken).Password -ne 'rotated-refresh' -or
            $authentication.expiresAt -lt [datetimeoffset]::UtcNow.AddMinutes(50)) {throw 'Token expiry did not renew and rotate credentials with a new lifetime.'}
        $authCalls.Clear()
        $null=& {Set-StrictMode -Version Latest; Get-CollectorAccessToken -Authentication $authentication -ForceRefresh}
        if ($authCalls.Count -ne 1 -or $renewalBodies[-1].refresh_token -ne 'rotated-refresh') {throw 'HTTP 401 renewal did not use the rotated refresh credential.'}
        $before=$authentication.accessToken
        $renewDenied=$true;$authCalls.Clear()
        try {$null=Get-CollectorAccessToken -Authentication $authentication -ForceRefresh;throw 'Expected renewal rejection.'}
        catch {if ($_.Exception.Message -notmatch 'renewal unsuccessful \(HTTP 400\).*AADSTS700082' -or $_.Exception.Message -match 'private-error-marker') {throw}}
        if ($authCalls.Count -ne 1 -or $authentication.accessToken -ne $before -or $progressInfo.requestDetail -notmatch 'HTTP 400.*Sign in again' -or
            $progressInfo.requestDetail -match 'private-error-marker') {throw 'Failed renewal retried indefinitely, replaced valid credentials or hid/leaked the actionable error.'}
        $renewDenied=$false;$reducedScopes=$true
        try {$null=Get-CollectorAccessToken -Authentication $authentication -ForceRefresh;throw 'Expected reduced-scope rejection.'}
        catch {if ($_.Exception.Message -notmatch 'Defender incident read scope') {throw}}
        if ($authentication.accessToken -ne $before) {throw 'Reduced-scope renewal replaced collection credentials.'}
        $reducedScopes=$false;$renewTransportState.remaining=2;$authCalls.Clear()
        $null=Get-CollectorAccessToken -Authentication $authentication -ForceRefresh
        if ($authCalls.Count -ne 3) {throw 'Transient sign-in renewal failures were not retried with a bounded successful result.'}
        $renewTransportState.remaining=3;$authCalls.Clear()
        try {$null=Get-CollectorAccessToken -Authentication $authentication -ForceRefresh;throw 'Expected transport failure.'}
        catch {if ($_.Exception.Message -notmatch 'HttpRequestException' -or $_.Exception.Message -match 'synthetic-token-sensitive-message') {throw}}
        if ($authCalls.Count -ne 3 -or $progressInfo.requestDetail -notmatch 'HttpRequestException.*Sign in again') {throw 'Renewal transport failure was not bounded and visible.'}
        $unexpectedRenewalFailure=$true
        try {$null=Get-CollectorAccessToken -Authentication $authentication -ForceRefresh;throw 'Expected unexpected renewal failure.'}
        catch {if ($_.Exception.Message -notmatch 'InvalidOperationException' -or $_.Exception.Message -match 'synthetic-token-sensitive-message') {throw}}
        if ($progressInfo.requestDetail -notmatch 'InvalidOperationException') {throw 'Unexpected renewal failures remain hidden behind an in-progress message.'}
        $unexpectedRenewalFailure=$false
        $reducedScopes=$false;$tokenLifetime=0
        try {$null=Complete-PerceptionWebProbe $probe $request -ForRefresh;throw 'Expected invalid-lifetime rejection.'}
        catch {if ($_.Exception.Message -notmatch 'valid lifetime') {throw}}
    } finally {Clear-CollectorAuthentication $authentication}
    if ($authentication.ContainsKey('accessToken') -or $authentication.ContainsKey('refreshToken')) {throw 'Completed worker authentication retained credentials.'}
} finally {$fixture.Delete($true)}
"Passed: parsed $($files.Count) production PowerShell scripts and checked $($scripts.Count) frontend/export scripts; evidence HTTP is confined to private collector readers. Web authentication was exercised with token/identity mocks only, and the model adapter rejects evidence endpoints."
