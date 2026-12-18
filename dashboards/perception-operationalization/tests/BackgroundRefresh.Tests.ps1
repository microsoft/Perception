# Uses an isolated local port. No browser, tenant, or credentials are used.
$ErrorActionPreference='Stop'
$dir=New-TemporaryFile
Remove-Item -LiteralPath $dir.FullName
$root=(New-Item -ItemType Directory -Path $dir.FullName).FullName
$job=$null
try {
    Copy-Item (Join-Path $PSScriptRoot '..\Start-App.ps1') $root
    Copy-Item (Join-Path $PSScriptRoot '..\FoundrySettings.ps1') $root
    Copy-Item (Join-Path $PSScriptRoot '..\CollectionSettings.ps1') $root
    $null=New-Item -Type Directory (Join-Path $root 'behavior')
    Copy-Item (Join-Path $PSScriptRoot '..\behavior\Get-PerceptionConfiguration.ps1') (Join-Path $root 'behavior')
    Copy-Item (Join-Path $PSScriptRoot '..\behavior\Invoke-LocalBehaviorAnalysis.ps1') (Join-Path $root 'behavior')
    Copy-Item (Join-Path $PSScriptRoot '..\behavior\Get-SavedOutcomeAnalysis.ps1') (Join-Path $root 'behavior')
    Copy-Item (Join-Path $PSScriptRoot '..\behavior\Get-AgentReview.ps1') (Join-Path $root 'behavior')
    foreach ($sub in 'dist\assets','collection','data') {$null=New-Item -Type Directory (Join-Path $root $sub) -Force}
    Copy-Item (Join-Path $PSScriptRoot '..\collection\Get-PerceptionListingDirectory.ps1') (Join-Path $root 'collection')
    Copy-Item (Join-Path $PSScriptRoot '..\collection\Write-SyncCheckpoint.ps1') (Join-Path $root 'collection')
    Copy-Item (Join-Path $PSScriptRoot '..\assets\perception-logo.png') (Join-Path $root 'dist\assets\logo.png')
    'Fixture' | Set-Content (Join-Path $root 'dist\index.html')
    'Synthetic secret' | Set-Content (Join-Path $root 'fixture.secret')
    '@{tenantId="00000000-0000-0000-0000-000000000001";version="old"}' | Set-Content (Join-Path $root 'Get-Workspace.ps1')
    @'
function Start-PerceptionWebProbe {param($t,$c,$p,[switch]$IncludeDefender,$Port);if(!$IncludeDefender){throw 'Expected combined scopes'};@{redirect="http://localhost:$Port/auth/callback";state='fixture';deadline=[datetime]::UtcNow.AddMinutes(1)}}
function Complete-PerceptionWebProbe {param($p,$r,[switch]$ForRefresh);$p.accountKey='fixture';$p.authentication=@{accessToken=(ConvertTo-SecureString 'fixture' -AsPlainText -Force);refreshToken=(ConvertTo-SecureString 'fixture-refresh' -AsPlainText -Force)};$p.authentication.accessToken}
function Get-CollectorAccessToken {param($Authentication,[switch]$ForceRefresh);if(!$ForceRefresh){throw 'Expected forced provider renewal in fixture'};$Authentication.accessToken}
function Clear-CollectorAuthentication {param($Authentication);$Authentication.accessToken.Dispose();$Authentication.refreshToken.Dispose()}
'@ | Set-Content (Join-Path $root 'Test-PerceptionWebAccess.ps1')
    @'
param($DataDirectory,$CheckpointDirectory,[switch]$SinceLatest,[switch]$FullWindow,[switch]$RecentSessions,[securestring]$AccessToken,[scriptblock]$AccessTokenProvider,[switch]$RecoverNonFailedSessions,[switch]$ProbePerceptionHistory)
if ($ProbePerceptionHistory) {return @{results=@(@{kind='saved-session';httpStatus=200;ageDays=10});savedFilesChanged=$false}}
$progressInfo.stage='Synthetic collection'
Start-Sleep 4
if (!$DataDirectory) {throw 'Collector must receive its output directory.'}
if (!$AccessTokenProvider -or (& $AccessTokenProvider -ForceRefresh) -isnot [securestring]) {throw 'Collector did not receive the renewable sign-in provider.'}
$result=@{version='new';tenantId='00000000-0000-0000-0000-000000000001';latest=[bool]$SinceLatest;fullWindow=[bool]$FullWindow;history=!$RecentSessions;renewable=$true}
if ($RecoverNonFailedSessions) {
    $null=& (Join-Path $PSScriptRoot 'Get-PerceptionListingDirectory.ps1') -CheckpointDirectory $CheckpointDirectory -SavedOnly
    $result.recoveredNonFailed=$true
    $result.collectionComplete=$false
    $result.perceptionCoverage=@{partial=$true;scope='non-failed-recovery';lastFailure='Failed-session inventory remains incomplete.'
        statusRecovery=@{succeeded=@{complete=$true;listed=3};running=@{complete=$true;listed=1};notStarted=@{complete=$true;listed=0}}}
    $result.collectionCoverage=@{defender=@{complete=$true};perception=@{complete=$false;failure=$result.perceptionCoverage.lastFailure}}
}
if ([IO.File]::Exists((Join-Path $DataDirectory 'listing-failure.fixture'))) {
    [IO.File]::WriteAllText((Join-Path $CheckpointDirectory 'page-1.json'),'{"value":[]}')
    $result.collectionComplete=$false
    $result.perceptionCoverage=@{partial=$true;lastFailure='HTTP 400 listing sessions on page 2'}
    $result.collectionCoverage=@{defender=@{complete=$true};perception=@{complete=$false;failure=$result.perceptionCoverage.lastFailure}}
}
if ([IO.File]::Exists((Join-Path $DataDirectory 'partial.fixture'))) {
    $result.collectionComplete=$false
    $result.collectionCoverage=@{defender=@{complete=$false;failure='Synthetic Defender renewal failure'};perception=@{complete=$true}}
}
[IO.File]::WriteAllText((Join-Path $DataDirectory 'Threat-Workspace.json'),($result|ConvertTo-Json -Depth 10))
$result
'@ | Set-Content (Join-Path $root 'collection\Update-ThreatWorkspace.ps1')
    $socket=[Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback,0)
    $socket.Start();$port=$socket.LocalEndpoint.Port;$socket.Stop()
    $job=Start-Process (Join-Path $PSHOME 'pwsh.exe') -PassThru -NoNewWindow -ArgumentList "-NoProfile -File `"$root\Start-App.ps1`" -Port $port -NoOpen -RefreshThreatData -WebClientId $([guid]::NewGuid()) -WebTenantId 00000000-0000-0000-0000-000000000001 -WebSecretPath `"$root\fixture.secret`""
    $url="http://localhost:$port"
    $ready=$false
    for($i=0;$i -lt 20 -and !$ready;$i++) {
        if ($job.HasExited) {throw 'Fixture listener exited during startup.'}
        try {$ready=(Invoke-WebRequest "$url/" -NoProxy -TimeoutSec 1).Content.Trim() -eq 'Fixture'} catch [Net.Http.HttpRequestException],[OperationCanceledException] {Start-Sleep -Milliseconds 200}
    }
    if (!$ready) {throw 'Fixture listener not ready.'}
    $logo=Invoke-WebRequest "$url/assets/logo.png" -NoProxy
    if ($logo.StatusCode -ne 200 -or ($logo.Headers['Content-Type'] -join '') -ne 'image/png' -or
        [Convert]::ToBase64String($logo.Content) -cne [Convert]::ToBase64String([IO.File]::ReadAllBytes((Join-Path $root 'dist\assets\logo.png')))) {
        throw 'PNG logo assets must be served intact with the correct image content type.'
    }
    $settings="$url/api/foundry-settings"
    $model=Invoke-RestMethod $settings -NoProxy
    $model.endpoint='https://fixture.openai.azure.com/openai/v1/responses'
    $model.deployment='fixture'
    $save=@{Uri=$settings;Method='Post';NoProxy=$true;ContentType='application/json';Headers=@{Origin=$url;'X-Workspace-Settings'='1'};Body=($model | ConvertTo-Json)}
    if ((Invoke-RestMethod @save).deployment -ne 'fixture' -or (Invoke-RestMethod $settings -NoProxy).endpoint -ne $model.endpoint) {throw 'Foundry settings round trip failed.'}
    $save.Body='{"apiKey":"fixture"}'
    if ((Invoke-WebRequest @save -SkipHttpErrorCheck).StatusCode -ne 400 -or (Invoke-RestMethod $settings -NoProxy).deployment -ne 'fixture') {throw 'Invalid Foundry write did not preserve the previous settings.'}
    $post=@{Uri="$url/api/reload-local";Method='Post';NoProxy=$true;SkipHttpErrorCheck=$true;Headers=@{Origin=$url;'X-Workspace-Sync'='1'}}
    if ((Invoke-WebRequest "$url/api/reload-local" -Method Post -SkipHttpErrorCheck -NoProxy).StatusCode -ne 403) {throw 'Untrusted reload accepted.'}
    if ((Invoke-WebRequest @post).StatusCode -ne 409) {throw 'Reload accepted during explicit sign-in.'}
    $r=Invoke-WebRequest "$url/auth/callback?state=fixture" -NoProxy -TimeoutSec 15
    if($r.StatusCode -ne 202 -or (Invoke-WebRequest "$url/" -NoProxy -TimeoutSec 2).StatusCode -ne 200 -or (Invoke-RestMethod "$url/api/workspace" -NoProxy -TimeoutSec 2).version -ne 'old' -or (Invoke-RestMethod "$url/api/refresh-status" -NoProxy).state -ne 'running') {throw 'Listener unavailable or published early.'}
    $deadline=[datetime]::UtcNow.AddSeconds(20)
    do {Start-Sleep -Milliseconds 200;$status=Invoke-RestMethod "$url/api/refresh-status" -NoProxy} while ($status.state -eq 'running' -and [datetime]::UtcNow -lt $deadline)
    $current=Invoke-RestMethod "$url/api/workspace" -NoProxy
    if ($status.state -ne 'complete' -or $current.version -ne 'new' -or !$current.latest -or $current.fullWindow -or !$current.renewable) {throw "Default latest refresh did not publish with renewable credentials: $($status.stage)"}
    '@{version="local-only";tenantId="00000000-0000-0000-0000-000000000001"}' | Set-Content (Join-Path $root 'Get-Workspace.ps1')
    if ((Invoke-WebRequest @post).StatusCode -ne 202) {throw 'Local reload rejected.'}
    $deadline=[datetime]::UtcNow.AddSeconds(20)
    do {Start-Sleep -Milliseconds 200;$status=Invoke-RestMethod "$url/api/refresh-status" -NoProxy} while ($status.state -eq 'running' -and [datetime]::UtcNow -lt $deadline)
    if ($status.state -ne 'complete' -or (Invoke-RestMethod "$url/api/workspace" -NoProxy).version -ne 'local-only' -or (Get-Content -Raw (Join-Path $root 'data\Threat-Workspace.json')|ConvertFrom-Json).version -ne 'new') {throw 'Reload must serve local evidence without sign-in, collection, or overwriting saved data.'}
    $config=$status.settings | ConvertTo-Json | ConvertFrom-Json -AsHashtable
    $collect=@{Uri="$url/api/collection";Method='Post';NoProxy=$true;SkipHttpErrorCheck=$true;ContentType='application/json';Headers=@{Origin=$url;'X-Workspace-Sync'='1'}}
    $collect.Body=@{action='recover-nonfailed';settings=$config}|ConvertTo-Json
    if ((Invoke-WebRequest @collect).StatusCode -ne 409) {throw 'Listing recovery was accepted without a listing failure.'}
    if ((Invoke-WebRequest "$url/api/collection" -Method Post -NoProxy -SkipHttpErrorCheck).StatusCode -ne 403) {throw 'Untrusted collection accepted.'}
    $invalid=@{}+$config;$invalid.tenantId=[guid]::NewGuid().ToString()
    $collect.Body=@{action='collect';settings=$invalid}|ConvertTo-Json
    if ((Invoke-WebRequest @collect).StatusCode -ne 400) {throw 'Cross-tenant collection accepted.'}
    $invalid=@{}+$config;$invalid.clientSecret='must-not-be-saved'
    $collect.Body=@{action='save-settings';settings=$invalid}|ConvertTo-Json
    if ((Invoke-WebRequest @collect).StatusCode -ne 400) {throw 'A literal secret setting was accepted.'}
    $config.mode='window'
    $collect.Body=@{action='save-settings';settings=$config}|ConvertTo-Json
    $hash=(Get-FileHash (Join-Path $root 'data\Threat-Workspace.json')).Hash
    if ((Invoke-WebRequest @collect).StatusCode -ne 200 -or (Invoke-RestMethod "$url/api/refresh-status" -NoProxy).state -ne 'complete' -or
        (Get-FileHash (Join-Path $root 'data\Threat-Workspace.json')).Hash -ne $hash) {throw 'Saving registration must not collect or replace evidence.'}
    $collect.Body=@{action='collect';settings=$config}|ConvertTo-Json
    if ((Invoke-WebRequest @collect).StatusCode -ne 202 -or (Invoke-WebRequest @post).StatusCode -ne 409 -or (Invoke-WebRequest @collect).StatusCode -ne 409) {throw 'UX collection did not start sign-in or exclude concurrent operations.'}
    $cancel=@{}+$collect;$cancel.Body=@{action='cancel-signin'}|ConvertTo-Json
    if ((Invoke-WebRequest @cancel).StatusCode -ne 200 -or
        (Invoke-WebRequest "$url/auth/callback?state=fixture" -NoProxy -SkipHttpErrorCheck).StatusCode -ne 400) {throw 'Cancelled sign-in callback was accepted.'}
    if ((Invoke-WebRequest @collect).StatusCode -ne 202 -or (Invoke-WebRequest "$url/auth/callback?state=fixture" -NoProxy).StatusCode -ne 202) {throw 'UX web sign-in retry failed.'}
    $deadline=[datetime]::UtcNow.AddSeconds(20)
    do {Start-Sleep -Milliseconds 200;$status=Invoke-RestMethod "$url/api/refresh-status" -NoProxy} while ($status.state -eq 'running' -and [datetime]::UtcNow -lt $deadline)
    $current=Invoke-RestMethod "$url/api/workspace" -NoProxy
    if ($status.state -ne 'complete' -or !$current.fullWindow -or $current.latest) {throw 'Recollect-window choice did not reach the single collector.'}
    $config.mode='history'
    $collect.Body=@{action='collect';settings=$config}|ConvertTo-Json
    if ((Invoke-WebRequest @collect).StatusCode -ne 202 -or (Invoke-WebRequest "$url/auth/callback?state=fixture" -NoProxy).StatusCode -ne 202) {throw 'All-history collection did not use the existing sign-in flow.'}
    $deadline=[datetime]::UtcNow.AddSeconds(20)
    do {Start-Sleep -Milliseconds 200;$status=Invoke-RestMethod "$url/api/refresh-status" -NoProxy} while ($status.state -eq 'running' -and [datetime]::UtcNow -lt $deadline)
    $current=Invoke-RestMethod "$url/api/workspace" -NoProxy
    if ($status.state -ne 'complete' -or !$current.history -or $current.latest -or $current.fullWindow -or
        $null -eq $current.outcomeAnalysis.availableReports) {throw 'All-history report backfill or post-collection outcome projection failed.'}
    $marker=Join-Path $root 'data\partial.fixture'
    [IO.File]::WriteAllText($marker,'Synthetic source failure')
    if ((Invoke-WebRequest @collect).StatusCode -ne 202 -or (Invoke-WebRequest "$url/auth/callback?state=fixture" -NoProxy).StatusCode -ne 202) {throw 'Partial fixture collection did not start.'}
    $deadline=[datetime]::UtcNow.AddSeconds(20)
    do {Start-Sleep -Milliseconds 200;$status=Invoke-RestMethod "$url/api/refresh-status" -NoProxy} while ($status.state -eq 'running' -and [datetime]::UtcNow -lt $deadline)
    $current=Invoke-RestMethod "$url/api/workspace" -NoProxy
    if ($status.state -ne 'partial' -or $status.stage -notmatch 'Defender renewal failure' -or $current.collectionComplete -or
        @((Get-ChildItem -LiteralPath (Join-Path $root 'data') -Directory -Filter 'sync-v1-*')).Count -ne 1) {throw 'Independent-source publication reported success or deleted its resumable checkpoint.'}
    [IO.File]::Delete($marker)
    if ((Invoke-WebRequest @collect).StatusCode -ne 202 -or (Invoke-WebRequest "$url/auth/callback?state=fixture" -NoProxy).StatusCode -ne 202) {throw 'Partial retry did not start.'}
    $deadline=[datetime]::UtcNow.AddSeconds(20)
    do {Start-Sleep -Milliseconds 200;$status=Invoke-RestMethod "$url/api/refresh-status" -NoProxy} while ($status.state -eq 'running' -and [datetime]::UtcNow -lt $deadline)
    if ($status.state -ne 'complete' -or @((Get-ChildItem -LiteralPath (Join-Path $root 'data') -Directory -Filter 'sync-v1-*')).Count) {throw 'Completed source retry did not finish and clean its checkpoint.'}
    $listingMarker=Join-Path $root 'data\listing-failure.fixture'
    [IO.File]::WriteAllText($listingMarker,'Synthetic listing failure')
    if ((Invoke-WebRequest @collect).StatusCode -ne 202 -or (Invoke-WebRequest "$url/auth/callback?state=fixture" -NoProxy).StatusCode -ne 202) {throw 'Listing failure fixture did not start.'}
    $deadline=[datetime]::UtcNow.AddSeconds(20)
    do {Start-Sleep -Milliseconds 200;$status=Invoke-RestMethod "$url/api/refresh-status" -NoProxy} while ($status.state -eq 'running' -and [datetime]::UtcNow -lt $deadline)
    if (!$status.canRecoverNonFailedSessions -or $status.state -ne 'partial') {throw 'Targeted recovery was not offered after HTTP 400.'}
    $changed=@{}+$config;$changed.mode='latest'
    $collect.Body=@{action='recover-nonfailed';settings=$changed}|ConvertTo-Json
    if ((Invoke-WebRequest @collect).StatusCode -ne 409) {throw 'Listing recovery accepted a changed collection scope.'}
    $collect.Body=@{action='recover-nonfailed';settings=$config}|ConvertTo-Json
    if ((Invoke-WebRequest @collect).StatusCode -ne 202) {throw 'Listing recovery did not require web sign-in.'}
    $checkpoint=Get-ChildItem -LiteralPath (Join-Path $root 'data') -Directory -Filter 'sync-v1-*'
    if (Test-Path (Join-Path $checkpoint.FullName 'listing-generation.json')) {throw 'Recovery changed pagination before sign-in.'}
    [IO.File]::Delete($listingMarker)
    if ((Invoke-WebRequest "$url/auth/callback?state=fixture" -NoProxy).StatusCode -ne 202) {throw 'Listing recovery callback failed.'}
    $deadline=[datetime]::UtcNow.AddSeconds(20)
    do {Start-Sleep -Milliseconds 200;$status=Invoke-RestMethod "$url/api/refresh-status" -NoProxy} while ($status.state -eq 'running' -and [datetime]::UtcNow -lt $deadline)
    if ($status.state -ne 'partial' -or !(Invoke-RestMethod "$url/api/workspace" -NoProxy).recoveredNonFailed -or
        !$status.canRecoverNonFailedSessions -or $status.stage -notmatch 'unfiltered listing was not restarted' -or
        !$status.statusRecovery.succeeded.complete -or $status.statusRecovery.succeeded.listed -ne 3 -or
        (Test-Path (Join-Path $checkpoint.FullName 'listing-generation.json'))) {throw "Targeted recovery was not routed to the worker or lost status coverage: $($status.stage)"}
    Stop-Process -Id $job.Id -Force;$job.WaitForExit()
    $job=Start-Process (Join-Path $PSHOME 'pwsh.exe') -PassThru -NoNewWindow -ArgumentList "-NoProfile -File `"$root\Start-App.ps1`" -Port $port -NoOpen"
    $ready=$false
    for($i=0;$i -lt 30 -and !$ready;$i++) {
        if ($job.HasExited) {throw 'Restarted fixture server exited.'}
        try {$ready=(Invoke-WebRequest "$url/" -NoProxy -TimeoutSec 1).StatusCode -eq 200} catch [Net.Http.HttpRequestException],[OperationCanceledException] {Start-Sleep -Milliseconds 150}
    }
    if (!$ready) {throw 'Restarted fixture server not ready.'}
    $restored=Invoke-RestMethod "$url/api/refresh-status" -NoProxy
    if ($restored.state -ne 'idle' -or $restored.settings.mode -ne 'history' -or $restored.settings.clientId -ne $config.clientId -or $restored.settings.secretPath -ne $config.secretPath) {throw 'Saved registration did not survive an offline server restart.'}
    Stop-Process -Id $job.Id -Force;$job.WaitForExit()
    $hash=(Get-FileHash (Join-Path $root 'data\Threat-Workspace.json')).Hash
    $job=Start-Process (Join-Path $PSHOME 'pwsh.exe') -PassThru -NoNewWindow -ArgumentList "-NoProfile -File `"$root\Start-App.ps1`" -Port $port -NoOpen -ProbePerceptionHistory"
    $ready=$false
    $deadline=[datetime]::UtcNow.AddSeconds(45)
    do {
        if ($job.HasExited) {throw 'History diagnostic fixture exited.'}
        try {$ready=(Invoke-RestMethod "$url/api/refresh-status" -NoProxy -TimeoutSec 1).state -eq 'signIn'} catch [Net.Http.HttpRequestException],[OperationCanceledException] {Start-Sleep -Milliseconds 200}
    } while (!$ready -and [datetime]::UtcNow -lt $deadline)
    if (!$ready -or (Invoke-WebRequest "$url/auth/callback?state=fixture" -NoProxy).StatusCode -ne 202) {throw 'History diagnostic did not use the existing web callback.'}
    $deadline=[datetime]::UtcNow.AddSeconds(15)
    do {Start-Sleep -Milliseconds 200;$status=Invoke-RestMethod "$url/api/refresh-status" -NoProxy} while ($status.state -eq 'running' -and [datetime]::UtcNow -lt $deadline)
    if ($status.state -ne 'complete' -or $status.historyProbe.results[0].ageDays -ne 10 -or
        $status.historyProbe.savedFilesChanged -ne $false -or (Get-FileHash (Join-Path $root 'data\Threat-Workspace.json')).Hash -cne $hash) {throw 'In-process history diagnostic failed or changed saved evidence.'}
    'Passed: existing callback, responsive background collection, offline reload, UX registration without evidence access, tenant/secret rejection, sign-in cancellation/retry, latest/window routing, operation exclusion and settings persistence. No real sign-in or external requests.'
} finally {
    if ($job -and !$job.HasExited) {Stop-Process -Id $job.Id -Force;$job.WaitForExit()}
    Remove-Item -LiteralPath $root -Recurse -Force
}
