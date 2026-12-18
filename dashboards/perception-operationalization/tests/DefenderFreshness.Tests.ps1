$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot
$folder=[IO.Directory]::CreateTempSubdirectory('defender-current-test-')
$token=ConvertTo-SecureString 'synthetic-only' -AsPlainText -Force
$tenant=[guid]::NewGuid()
$now=[datetimeoffset]::UtcNow
$pinned=$now.AddDays(-3)
$calls=[Collections.Generic.List[string]]::new()
$fixture=@{tenant=$tenant.ToString();now=$now;calls=$calls;phase='fresh';pendingUntil=$null}
function New-FixtureIncident($Id,$Until) {
    @{id=$Id;tenantId=$fixture.tenant;displayName="Updated $Id";severity='high';status='resolved';classification='truePositive';determination='malware'
        createdDateTime=$fixture.now.AddDays(-1).ToString('o');lastUpdateDateTime=([datetimeoffset]$Until).AddTicks(-1).ToString('o')
        alerts=@(@{id="alert-$Id";incidentId=$Id;tenantId=$fixture.tenant;title='Updated alert';severity='high';status='resolved';category='Execution';mitreTechniques=@('T1059')})}
}
function Invoke-WebRequest {
    param($Uri)
    $fixture.calls.Add([string]$Uri)
    if ($Uri -match '/sessions\?') {return @{StatusCode=400;Headers=@{}}}
    if ($Uri -eq 'https://graph.microsoft.com/v1.0/security/incidents?cursor=delta-next') {
        if ($fixture.phase -eq 'fail') {return @{StatusCode=401;Headers=@{}}}
        $body=@{value=@(New-FixtureIncident '6' $fixture.pendingUntil)}
    } elseif ($Uri -match '/security/incidents\?') {
        $decoded=[uri]::UnescapeDataString([string]$Uri)
        $until=[datetimeoffset][regex]::Match($decoded,'lastUpdateDateTime lt ([^& ]+)').Groups[1].Value
        if ($fixture.phase -eq 'fail') {
            $fixture.pendingUntil=$until
            $body=@{value=@(New-FixtureIncident '5' $until);'@odata.nextLink'='https://graph.microsoft.com/v1.0/security/incidents?cursor=delta-next'}
        } elseif ($fixture.phase -eq 'resume') {$body=@{value=@()}}
        else {$body=@{value=@((New-FixtureIncident '1' $until),(New-FixtureIncident '4' $until))}}
    } else {throw "Unexpected fixture request: $Uri"}
    @{StatusCode=200;Content=($body | ConvertTo-Json -Depth 10)}
}
try {
    $checkpoint=[IO.Directory]::CreateDirectory((Join-Path $folder.FullName 'checkpoint')).FullName
    $rows=@{}
    foreach ($id in '1','2','3') {
        $age=if ($id -eq '3') {31} else {5}
        $rows[$id]=@{id=$id;title="Saved $id";severity='medium';status='active';classification='unknown';determination='notAvailable'
            createdDateTime=$now.AddDays(-$age).ToString('o');alerts=@();sessions=@()}
    }
    $rows['1'].sessions=@(@{id='historical-link';title='Retained session';state='succeeded'})
    $workspace=@{tenantId=$tenant.ToString();asOf=$pinned.ToString('o');runs=@();incidents=@($rows.Values);comparisons=@();defenderSync=@{days=30;until=$pinned.ToString('o');dateField='createdDateTime'}}
    $write=Join-Path $root 'collection\Write-SyncCheckpoint.ps1'
    $baseline=Join-Path $checkpoint 'baseline.json'
    $request=Join-Path $checkpoint 'collection-request.json'
    $page=Join-Path $checkpoint 'page-1.json'
    & $write $baseline @{rows=$rows;field='createdDateTime';until=$pinned.ToString('o');generatedAt=$pinned.ToString('o')}
    & $write $request @{tenantId=$tenant.ToString();days=30;dateField='createdDateTime';since=$pinned.AddDays(-30).ToString('o');until=$pinned.ToString('o')}
    & $write $page @{value=@();'@odata.nextLink'='https://graph.microsoft.com/beta/security/agenticSecurity/sessions?cursor=broken'}
    & $write (Join-Path $folder.FullName 'Threat-Workspace.json') $workspace
    $hashes=@($baseline,$request,$page | ForEach-Object {(Get-FileHash -LiteralPath $_).Hash})
    $args=@{TenantId=$tenant;AccessToken=$token;Workspace=$workspace;DataDirectory=$folder.FullName;CheckpointDirectory=$checkpoint;RecentSessions=$true;SinceLatest=$true}
    $collector=Join-Path $root 'collection\Update-ThreatWorkspace.ps1'
    $started=[datetimeoffset]::UtcNow
    $fresh=& $collector @args
    $defenderCalls=@($calls | Where-Object {$_ -match '/security/incidents\?'})
    if ($defenderCalls.Count -ne 1 -or [datetimeoffset]$fresh.defenderSync.until -lt $started -or
        [datetimeoffset]$fresh.sessionWindow.until -ne $pinned -or !$fresh.perceptionCoverage.partial -or
        !$fresh.collectionCoverage.defender.complete -or $fresh.perceptionSync -or $fresh.collectionComplete) {throw 'Pinned Perception recovery must not pin the independently completed Defender cursor or claim complete Perception coverage.'}
    if ('3' -in $fresh.incidents.id -or '4' -notin $fresh.incidents.id -or '2' -notin $fresh.incidents.id) {throw 'Catch-up must add new incidents, retain unchanged incidents and expire incidents outside the current creation window.'}
    $updated=@($fresh.incidents | Where-Object id -eq '1')[0]
    if ($updated.title -ne 'Updated 1' -or $updated.status -ne 'resolved' -or $updated.alerts[0].category -ne 'Execution' -or $updated.sessions[0].id -ne 'historical-link') {throw 'Defender changes or retained Perception links were lost.'}
    $args.Workspace=$fresh
    $fixture.phase='fail';$calls.Clear()
    $failed=& $collector @args
    if ($failed.collectionCoverage.defender.complete -or [datetimeoffset]$failed.defenderSync.until -ne [datetimeoffset]$fresh.defenderSync.until -or
        '5' -in $failed.incidents.id -or $failed.collectionComplete) {throw 'Incomplete catch-up must retain the last complete rows and cursor with explicit partial coverage.'}
    $pending=@(Get-ChildItem -LiteralPath $checkpoint -Directory -Filter 'defender-updates-*')
    if ($pending.Count -ne 1 -or !(Test-Path -LiteralPath (Join-Path $pending[0].FullName 'defender-page-1.json'))) {throw 'Interrupted Defender catch-up pages were not checkpointed.'}
    $args.Workspace=$failed
    $fixture.phase='resume';$calls.Clear()
    $started=[datetimeoffset]::UtcNow
    $resumed=& $collector @args
    $defenderCalls=@($calls | Where-Object {$_ -match '/security/incidents\?'})
    if ($defenderCalls.Count -ne 2 -or $defenderCalls[0] -cne 'https://graph.microsoft.com/v1.0/security/incidents?cursor=delta-next' -or
        [datetimeoffset]$resumed.defenderSync.until -lt $started -or !$resumed.collectionCoverage.defender.complete -or
        '5' -notin $resumed.incidents.id -or '6' -notin $resumed.incidents.id) {throw 'Retry must reuse the saved page, finish its pinned update window, then catch up through the new refresh start.'}
    $after=@($baseline,$request,$page | ForEach-Object {(Get-FileHash -LiteralPath $_).Hash})
    if (@(Compare-Object $hashes $after).Count) {throw 'Independent Defender refresh changed the original Perception checkpoint or baseline.'}
    'Passed: Defender catches up independently of pinned Perception recovery, merges changes and expiry, preserves links, resumes failed pages and advances only complete Defender cursors.'
} finally {
    $token.Dispose()
    $folder.Delete($true)
}
