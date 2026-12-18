$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot
$temp=Join-Path ([IO.Path]::GetTempPath()) "perception-history-probe-$([guid]::NewGuid())"
$null=New-Item -ItemType Directory -Path $temp
$tenant=[guid]::NewGuid()
$token=ConvertTo-SecureString 'synthetic-only' -AsPlainText -Force
$old=[guid]::NewGuid().ToString()
$oldSucceeded=[guid]::NewGuid().ToString()
$recent=[guid]::NewGuid().ToString()
$live=[guid]::NewGuid().ToString()
$twoDay=[guid]::NewGuid().ToString()
$now=[datetimeoffset]::UtcNow
$calls=[Collections.Generic.List[string]]::new()
$historyProbeFixture=@{token=$token;calls=$calls;live=$live;old=$old;oldSucceeded=$oldSucceeded;recent=$recent;twoDay=$twoDay;now=$now;mode='saved';discoveryCalls=0}
function Invoke-WebRequest {
    param($Uri,$Authentication,$Token,$MaximumRedirection,$TimeoutSec,$MaximumRetryCount,[switch]$SkipHttpErrorCheck)
    if ($Authentication -ne 'Bearer' -or ![object]::ReferenceEquals($Token,$historyProbeFixture.token)) {throw 'Diagnostic did not use the authenticated worker token.'}
    if ($MaximumRetryCount -ne 0) {throw 'Diagnostic must not automatically retry service failures.'}
    $historyProbeFixture.calls.Add([string]$Uri)
    if ($Uri -match '/sessions\?' -and $Uri -match '\$(filter|skiptoken)=') {
        $historyProbeFixture.discoveryCalls++
        $matching=$historyProbeFixture.mode -eq 'two-day' -and $historyProbeFixture.discoveryCalls -eq 2
        $created=if ($matching) {$historyProbeFixture.now.UtcDateTime.Date.AddDays(-2).AddHours(12)} else {$historyProbeFixture.now.UtcDateTime.Date.AddDays(-1)}
        $page=@{value=@(@{id=$historyProbeFixture.twoDay;createdDateTime=$created.ToString('o');status='succeeded'})}
        if (!$matching) {$page['@odata.nextLink']='https://graph.microsoft.com/beta/security/agenticSecurity/sessions?$skiptoken=synthetic%2B%2F%3D'+$historyProbeFixture.discoveryCalls}
        return @{StatusCode=200;Content=($page | ConvertTo-Json -Depth 5)}
    }
    if ($Uri -match '/sessions\?') {
        return @{StatusCode=200;Content=(@{value=@(@{id=$historyProbeFixture.live;createdDateTime=$historyProbeFixture.now.ToString('o');status='running'})}|ConvertTo-Json -Depth 5)}
    }
    $id=([uri]$Uri).Segments[-1]
    if ($id -eq $historyProbeFixture.oldSucceeded) {return @{StatusCode=403;Content='{"error":{"code":"accessDenied","message":"Synthetic denial"}}'}}
    $days=if ($id -eq $historyProbeFixture.old) {10} elseif ($id -eq $historyProbeFixture.recent) {3} elseif ($id -eq $historyProbeFixture.live) {0} elseif ($id -eq $historyProbeFixture.twoDay) {2} else {throw 'Unexpected diagnostic session request.'}
    @{StatusCode=200;Content=(@{id=$id;createdDateTime=$historyProbeFixture.now.AddDays(-$days).ToString('o');lastModifiedDateTime=$historyProbeFixture.now.AddDays(-$days).ToString('o');status='succeeded'}|ConvertTo-Json)}
}
try {
    $sessions=@(
        @{id=$old;createdAt=$now.AddDays(-10).ToString('o');state='running';sessionCollected=$true},
        @{id=$oldSucceeded;createdAt=$now.AddDays(-9).ToString('o');state='succeeded';sessionCollected=$true},
        @{id=$recent;createdAt=$now.AddDays(-3).ToString('o');state='succeeded';sessionCollected=$true}
    )
    $path=Join-Path $temp 'Threat-Workspace.json'
    @{tenantId=$tenant.ToString();evidence=@{sessions=$sessions}} | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $path
    $before=(Get-FileHash -LiteralPath $path).Hash
    $result=& (Join-Path $root 'collection\Update-ThreatWorkspace.ps1') -TenantId $tenant -AccessToken $token -Workspace @{tenantId=$tenant.ToString()} -DataDirectory $temp -ProbePerceptionHistory
    if ($calls.Count -ne 5 -or $result.results.Count -ne 5) {throw 'Expected one listing, three saved-session reads and a current-session control only.'}
    $historical=@($result.results | Where-Object id -eq $old)
    $denied=@($result.results | Where-Object id -eq $oldSucceeded)
    $control=@($result.results | Where-Object kind -eq 'live-session-control')
    if ($historical.Count -ne 1 -or $historical[0].httpStatus -ne 200 -or $historical[0].ageDays -lt 9.9) {throw 'Older-than-seven-day response was not preserved.'}
    if ($denied.Count -ne 1 -or $denied[0].httpStatus -ne 403 -or !$denied[0].failure -or $control[0].httpStatus -ne 200) {throw 'A denied session must stay an explicit failure without preventing the recent control.'}
    if ($result.savedFilesChanged -ne $false -or (Get-FileHash -LiteralPath $path).Hash -cne $before -or @(Get-ChildItem -LiteralPath $temp -Force).Count -ne 1) {throw 'Read-only diagnostic changed saved files.'}
    $rejected=$false
    try {& (Join-Path $root 'collection\Update-ThreatWorkspace.ps1') -TenantId ([guid]::NewGuid()) -AccessToken $token -Workspace @{} -DataDirectory $temp -ProbePerceptionHistory} catch {
        if ($_.Exception.Message -notmatch 'another tenant') {throw}
        $rejected=$true
    }
    if (!$rejected -or $calls.Count -ne 5) {throw 'Cross-tenant diagnostics must fail before network access.'}
    $historyProbeFixture.mode='two-day'
    $calls.Clear()
    $result=& (Join-Path $root 'collection\Update-ThreatWorkspace.ps1') -TenantId $tenant -AccessToken $token -Workspace @{tenantId=$tenant.ToString()} -DataDirectory $temp -ProbePerceptionHistory -HistoryProbeDays 2
    $historical=@($result.results | Where-Object kind -eq 'historical-session')
    if ($result.discovery.pages -ne 2 -or $result.discovery.matched -ne 1 -or !$result.discovery.complete -or
        $historical.Count -ne 1 -or $historical[0].id -cne $twoDay -or $historical[0].httpStatus -ne 200 -or
        $calls[1] -cne 'https://graph.microsoft.com/beta/security/agenticSecurity/sessions?$skiptoken=synthetic%2B%2F%3D1') {throw 'Two-day discovery did not follow the exact continuation or directly read the dated match.'}
    $historyProbeFixture.mode='capped'
    $historyProbeFixture.discoveryCalls=0
    $calls.Clear()
    $result=& (Join-Path $root 'collection\Update-ThreatWorkspace.ps1') -TenantId $tenant -AccessToken $token -Workspace @{tenantId=$tenant.ToString()} -DataDirectory $temp -ProbePerceptionHistory -HistoryProbeDays 2
    if ($result.discovery.pages -ne 10 -or $result.discovery.complete -or $result.discovery.matched -ne 0 -or $calls.Count -ne 12) {throw 'A no-match search must stop after exactly ten pages and retain explicit partial coverage with current controls.'}
    if ((Get-FileHash -LiteralPath $path).Hash -cne $before) {throw 'Date-targeted diagnostics changed saved evidence.'}
    'Passed: bounded historical reads, same worker token, explicit 403 results, live-session control, unchanged saved files and tenant isolation. All Graph requests mocked.'
} finally {
    $token.Dispose()
    Remove-Item -LiteralPath $temp -Recurse -Force
}
