# Standalone synthetic contract test; no tenant sign-in or network.
$ErrorActionPreference='Stop'
$publication=[IO.Directory]::CreateTempSubdirectory('combined-collector-output-')
try {
$tenant=[guid]::NewGuid()
$requests=[Collections.Generic.List[string]]::new()
$renewalCase=$false
$denied=[Collections.Generic.HashSet[string]]::new()
$permanentUnauthorizedEndpoint=''
$unauthorizedRequests=[Collections.Generic.List[string]]::new()
$incident=@{id='10';tenantId="$tenant";displayName='Synthetic';status='active';severity='high';classification='truePositive';determination='malware'
    createdDateTime=[datetimeoffset]::UtcNow.AddDays(-1).ToString('o');alerts=@(@{id='a';tenantId="$tenant";incidentId='10';title='Test alert';severity='high';status='active';category='test';mitreTechniques=@('T1059.006')})}
function Get-EmptySessionPayload($Uri) {
    if ($Uri -match '/sessions/([^/?]+)$') {
        return @{id=[uri]::UnescapeDataString($Matches[1]);displayName="Saved $($Matches[1])";status='succeeded'
            lastModifiedDateTime='2026-01-01T00:00:00Z';createdDateTime='2025-12-31T00:00:00Z';statusDetail='Complete';customMetadata=@{preserved=$true}}
    }
    if ($Uri -match '/(agentRuns|outputs)$') {return @{value=@()}}
    throw "Unexpected Graph route: $Uri"
}
function Invoke-WebRequest {
    param($Uri,$Authentication,$Token,$Method,$MaximumRedirection,[switch]$SkipHttpErrorCheck,$TimeoutSec,$MaximumRetryCount,$ErrorAction)
    if ($permanentUnauthorizedEndpoint -and $Uri -like $permanentUnauthorizedEndpoint) {$unauthorizedRequests.Add($Uri);return @{StatusCode=401;Headers=@{}}}
    if ($renewalCase -and ($Uri -like '*security/incidents?*' -or $Uri -match '/sessions/s$') -and $denied.Add($Uri)) {return @{StatusCode=401;Headers=@{}}}
    $payload=if($Uri -like '*security/incidents?*') {
        $requests.Add([uri]::UnescapeDataString($Uri))
        @{value=@($incident)}
    }
        elseif ($Uri -match '/sessions\?') {@{value=@(@{id='s';displayName='Test';status='succeeded'})}}
        elseif ($Uri -like '*/inputs') {@{value=@(@{kind='defenderIncidentId';value='10'})}}
        elseif ($Uri -like '*/outputs') {@{value=@(@{kind='summary';id='o'})}}
        elseif ($Uri -like '*/content') {
            $bytes=[Text.Encoding]::UTF8.GetBytes("Final Classification: True Positive`nFinal Determination: malware`nSeverity: High")
            return [pscustomobject]@{Content='Do not substitute decoded Content for original bytes';RawContentStream=[IO.MemoryStream]::new($bytes)
                Headers=@{'Content-Type'='application/octet-stream'};StatusCode=200}
        }
        else {Get-EmptySessionPayload $Uri}
    @{Content=($payload | ConvertTo-Json -Depth 10);StatusCode=200}
}
$w=& (Join-Path $PSScriptRoot '..\collection\Update-ThreatWorkspace.ps1') -TenantId $tenant -AccessToken (ConvertTo-SecureString 'mock' -AsPlainText -Force) -Workspace @{runs=@()} -DataDirectory $publication.FullName
if ($w.comparisons.Count -ne 1 -or $w.comparisons[0].verdict -ne 'Agree' -or $w.incidents[0].alerts.Count -ne 1) {throw 'Unexpected comparison or alert result.'}
if ($w.incidents[0].alerts[0].mitreTechniques.Count -ne 1 -or $w.incidents[0].alerts[0].mitreTechniques[0] -ne 'T1059.006') {throw 'Collector dropped recorded ATT&CK technique metadata.'}
$published=Join-Path $publication.FullName 'Threat-Workspace.json'
$saved=Get-Content -LiteralPath $published -Raw | ConvertFrom-Json -AsHashtable
if ($saved.evidence.sessions.Count -ne 1 -or $saved.evidence.sessions[0].inputs[0].value -ne '10' -or
    $saved.evidence.sessions[0].markdownOutputs[0].content -notmatch 'Final Classification' -or
    !$saved.evidence.sessions[0].linkCheckComplete -or !$saved.evidence.sessions[0].outputsCollected -or
    !$saved.evidence.sessions[0].session.customMetadata.preserved -or !$saved.evidence.sessions[0].agentRunsCollected -or
    !$saved.evidence.sessions[0].outputContents[0].contentBase64 -or
    $saved.evidence.coverage.runMessagesCollected -or $saved.savedSessions[0].id -ne 's') {throw 'Collector did not publish full session records, reusable inputs/output bytes and truthful run-message coverage.'}
'Passed: expanded Defender alert, exact Perception session link, and output-based comparison.'
$renewalCase=$true
$providerCalls=[Collections.Generic.List[bool]]::new()
$provider={param([switch]$ForceRefresh);$providerCalls.Add([bool]$ForceRefresh);$syncToken}
$syncToken=ConvertTo-SecureString 'synthetic-renewable-token' -AsPlainText -Force
try {
    $renewed=& (Join-Path $PSScriptRoot '..\collection\Update-ThreatWorkspace.ps1') -TenantId $tenant -AccessToken $syncToken -AccessTokenProvider $provider -Workspace @{runs=@()} -DataDirectory $publication.FullName
    if ($denied.Count -ne 2 -or @($providerCalls | Where-Object {$_}).Count -ne 2 -or $renewed.comparisons[0].verdict -ne 'Agree') {throw 'Both Graph readers must renew once on HTTP 401 and complete the same collection.'}
    $renewalCase=$false
    $incident.lastUpdateDateTime=[datetimeoffset]::UtcNow.AddSeconds(-1)
    foreach ($endpoint in '*security/incidents?*','*/sessions/s') {
        $permanentUnauthorizedEndpoint=$endpoint;$unauthorizedRequests.Clear();$providerCalls.Clear()
        $partial=& (Join-Path $PSScriptRoot '..\collection\Update-ThreatWorkspace.ps1') -TenantId $tenant -AccessToken $syncToken -AccessTokenProvider $provider -Workspace $w -DataDirectory $publication.FullName
        $failedSource=if ($endpoint -like '*security*') {'defender'} else {'perception'}
        $succeededSource=if ($failedSource -eq 'defender') {'perception'} else {'defender'}
        if ($unauthorizedRequests.Count -ne 2 -or @($providerCalls | Where-Object {$_}).Count -ne 1 -or
            $partial.collectionComplete -or $partial.collectionCoverage[$failedSource].complete -or
            !$partial.collectionCoverage[$succeededSource].complete -or $partial.collectionCoverage[$failedSource].failure -notmatch 'HTTP 401') {
            throw 'Repeated HTTP 401 must stop after one renewal while publishing the other source with explicit partial coverage.'
        }
    }
} finally {$syncToken.Dispose();$renewalCase=$false;$permanentUnauthorizedEndpoint=''}
$w=($w | ConvertTo-Json -Depth 20 | ConvertFrom-Json -AsHashtable)
$unchanged=@{}+$w.incidents[0];$unchanged.id='11';$unchanged.sessions=@()
$expired=@{}+$unchanged;$expired.id='12';$expired.createdDateTime=[datetimeoffset]::UtcNow.AddDays(-31)
$w.incidents+=@($unchanged,$expired)
$incident.lastUpdateDateTime=[datetimeoffset]::UtcNow.AddSeconds(-1)
$incident.status='resolved';$incident.alerts=@()
$w2=& (Join-Path $PSScriptRoot '..\collection\Update-ThreatWorkspace.ps1') -TenantId $tenant -AccessToken (ConvertTo-SecureString 'mock' -AsPlainText -Force) -Workspace $w -DataDirectory $publication.FullName
$from=([datetimeoffset]$w.defenderSync.until).AddMinutes(-5).UtcDateTime.ToString("yyyy-MM-ddTHH:mm:ss.fffffff'Z'")
if (!$requests[-1].Contains("lastUpdateDateTime ge $from and lastUpdateDateTime lt ") -or $w2.incidents.Count -ne 2 -or '11' -notin $w2.incidents.id -or '12' -in $w2.incidents.id) {throw 'Incremental query or rolling retention failed.'}
$changed=$w2.incidents.Where({$_.id -eq '10'})[0]
if ($changed.status -ne 'resolved' -or $changed.alerts.Count -or $w2.comparisons[0].defenderStatus -ne 'resolved') {throw 'Incremental replacement or comparison failed.'}
'Passed: checkpointed incremental query, update by ID, unchanged incident retention and window expiry.'

$folder=[IO.Directory]::CreateTempSubdirectory('perception-links-')
try {
    $fixture=@{tenantId="$tenant";notes=@();runs=@();comparisons=@();incidents=@(@{id='10';sessions=@(@{id='old';title='Earlier';state='unknown'})})}
    $path=Join-Path $folder.FullName 'Threat-Workspace.json'
    [IO.File]::WriteAllText($path,($fixture | ConvertTo-Json -Depth 10))
    function Invoke-WebRequest {throw 'The workspace reader must not collect evidence.'}
    function Invoke-RestMethod {throw 'The workspace reader must not collect evidence.'}
    function Invoke-MgGraphRequest {throw 'The workspace reader must not collect evidence.'}
    $loaded=& (Join-Path $PSScriptRoot '..\Get-Workspace.ps1') -DataDirectory $folder.FullName
    if ($loaded.incidents[0].sessions[0].id -ne 'old') {throw 'Offline reader lost saved evidence.'}
    $legacy=Join-Path $folder.FullName 'legacy'
    $null=[IO.Directory]::CreateDirectory($legacy)
    $inventory=@{source=@{tenantId="$tenant"};incidents=@(@{id='10';tenantId="$tenant";displayName='Legacy fixture'
        alerts=@(@{id='legacy-alert';tenantId="$tenant";incidentId='10';category='Execution';mitreTechniques=@('T1059.006')},
            @{id='legacy-missing';tenantId="$tenant";incidentId='10';category='Execution'})})}
    [IO.File]::WriteAllText((Join-Path $legacy 'Perception-Defender-Incidents.json'),($inventory | ConvertTo-Json -Depth 20))
    $legacyView=& (Join-Path $PSScriptRoot '..\Get-Workspace.ps1') -DataDirectory $legacy
    if ($legacyView.incidents[0].alerts[0].mitreTechniques[0] -ne 'T1059.006' -or
        $null -ne $legacyView.incidents[0].alerts[1].mitreTechniques) {throw 'Legacy projection lost recorded technique IDs or invented absent metadata.'}
    $fixture.incidents[0].classification='falsePositive'
    $fixture.incidents[0].determination='malware';$fixture.incidents[0].severity='high'
    $fixture.savedSessions=@(@{id='s';incidentIds=@()})
    $fixture.evidence=@{sessions=@(@{id='s';displayName='Saved session';state='succeeded';inputsCollected=$true;collectionComplete=$true
        inputs=@(@{kind='defenderIncidentId';value='10'},@{kind='defenderIncidentId';value='10'})
        markdownOutputs=@(@{path='report';content="Final Classification: True Positive`nFinal Determination: malware`nSeverity: High"})})}
    [IO.File]::WriteAllText($path,($fixture | ConvertTo-Json -Depth 20))
    $before=(Get-FileHash $path).Hash
    $loaded=& (Join-Path $PSScriptRoot '..\Get-Workspace.ps1') -DataDirectory $folder.FullName
    if ($loaded.comparisons.Count -ne 1 -or $loaded.comparisons[0].verdict -ne 'Conflict' -or
        @($loaded.incidents[0].sessions | Where-Object id -eq 's').Count -ne 1 -or
        $loaded.savedSessions[0].incidentIds[0] -ne '10' -or $loaded.ContainsKey('evidence') -or
        (Get-FileHash $path).Hash -ne $before) {throw 'Offline join failed to recompute the exact saved-input comparison without network or evidence writes.'}
    $interrupted=$fixture | ConvertTo-Json -Depth 20 | ConvertFrom-Json -AsHashtable
    $interrupted.comparisons=$loaded.comparisons
    $interrupted.evidence.sessions[0].markdownOutputs=@()
    $interrupted.evidence.sessions[0].collectionComplete=$false
    $interrupted.evidence.sessions[0].outputsCollected=$false
    $interrupted=& (Join-Path $PSScriptRoot '..\collection\Join-PerceptionDefender.ps1') -Workspace $interrupted
    if ($interrupted.comparisons.Count -ne 1 -or $interrupted.comparisons[0].verdict -ne 'Conflict' -or
        !$interrupted.comparisons[0].perceptionEvidenceRetained -or $interrupted.comparisons[0].perceptionEvidenceComplete) {
        throw 'Incomplete saved reports discarded the previous comparison or presented it as fresh complete evidence.'
    }
    $interrupted.evidence.tenantId=[guid]::NewGuid().ToString()
    try {
        $null=& (Join-Path $PSScriptRoot '..\collection\Join-PerceptionDefender.ps1') -Workspace $interrupted
        throw 'Expected a cross-tenant join rejection.'
    } catch {if ($_.Exception.Message -notmatch 'different tenants') {throw}}
    $fixture.incidents=$loaded.incidents;$fixture.comparisons=$loaded.comparisons
    $fixture.evidence.sessions[0].inputs=@(@{kind='defenderIncidentId';value='999'})
    [IO.File]::WriteAllText($path,($fixture | ConvertTo-Json -Depth 20))
    $loaded=& (Join-Path $PSScriptRoot '..\Get-Workspace.ps1') -DataDirectory $folder.FullName
    if ($loaded.comparisons.Count -or 's' -in $loaded.incidents[0].sessions.id -or $loaded.savedSessions[0].incidentIds.Count) {throw 'Changed saved inputs left a stale or title-inferred join.'}
    'Passed: workspace reader reuses the saved collector output without any evidence requests.'
} finally {
    if ($legacy -and [IO.Directory]::Exists($legacy)) {
        [IO.File]::Delete((Join-Path $legacy 'Perception-Defender-Incidents.json'))
        [IO.Directory]::Delete($legacy)
    }
    [IO.File]::Delete($path);$folder.Delete()
}

$folder=[IO.Directory]::CreateTempSubdirectory('perception-resume-')
try {
    $calls=[Collections.Generic.List[string]]::new()
    $progressInfo=@{}
    $fail=$true
    function Invoke-WebRequest {
        param($Uri)
        $calls.Add($Uri)
        $payload=if ($Uri -like '*security/incidents?*') {@{value=@($incident)}}
        elseif ($Uri -match '/sessions\?') {@{value=@(@{id='one';displayName='First';status='succeeded'},@{id='two';displayName='Second';status='succeeded'})}}
        elseif ($Uri -like '*/two/inputs' -and $fail) {return @{StatusCode=401}}
        elseif ($Uri -like '*/one/inputs') {@{value=@(@{kind='defenderIncidentId';value='10'})}}
        elseif ($Uri -like '*/one/outputs' -or $Uri -like '*/two/inputs') {@{value=@()}}
        else {Get-EmptySessionPayload $Uri}
        @{Content=($payload | ConvertTo-Json -Depth 10);StatusCode=200}
    }
    $syncArgs=@{TenantId=$tenant;AccessToken=(ConvertTo-SecureString 'mock' -AsPlainText -Force);Workspace=@{runs=@()};CheckpointDirectory=$folder.FullName;DataDirectory=$publication.FullName}
    $collect=Join-Path $PSScriptRoot '..\collection\Update-ThreatWorkspace.ps1'
    $partial=& $collect @syncArgs
    if ($partial.collectionComplete -or !$partial.perceptionCoverage.partial -or
        $partial.perceptionCoverage.lastFailure -notmatch 'inputs.*HTTP 401' -or !$partial.collectionCoverage.defender.complete -or
        @($partial.evidence.sessions | Where-Object id -eq 'one').Count -ne 1 -or
        ![IO.File]::Exists((Join-Path $folder.FullName 'baseline.json'))) {throw 'Perception failure blocked Defender collection or lost source-specific partial coverage and saved phases.'}
    $fail=$false;$calls.Clear()
    $resumed=& $collect @syncArgs
    if ($calls.Count -ne 4 -or $calls[0] -notlike '*/two/inputs' -or
        @($calls | Where-Object {$_ -like '*security/incidents?*'}).Count -ne 1 -or
        @($calls | Where-Object {$_ -like '*/sessions/two' -or $_ -like '*/one/*'}).Count -or
        'one' -notin $resumed.incidents[0].sessions.id -or
        @($resumed.comparisons | Where-Object sessionId -eq 'one').Count -ne 1 -or
        's' -notin $resumed.evidence.sessions.id) {throw 'Resume repeated completed session phases, lost saved links or discarded earlier raw evidence.'}
    $view=@{}+$resumed;$view.Remove('evidence')
    $requestsBeforeView=$calls.Count
    $view=& (Join-Path $PSScriptRoot '..\collection\Get-CheckpointView.ps1') -Workspace $view -Checkpoint $folder.FullName
    if ($calls.Count -ne $requestsBeforeView -or $view.ContainsKey('evidence') -or
        @($view.comparisons | Where-Object sessionId -eq 'one').Count -ne 1 -or
        @($view.savedSessions | Where-Object id -eq 'one')[0].incidentIds[0] -ne '10') {throw 'Checkpoint display did not join new saved evidence locally.'}
    'Passed: retry after HTTP 401 reused inventory, session list and completed comparison.'
} finally {$folder.Delete($true)}

$contentCalls=[Collections.Generic.List[string]]::new()
function Invoke-WebRequest {
    param($Uri)
    $payload=if ($Uri -like '*security/incidents?*') {@{value=@($incident)}}
    elseif ($Uri -like '*lastModifiedDateTime') {@{value=@(@{id='old';lastModifiedDateTime=[datetimeoffset]::UtcNow.AddDays(-8)},@{id='unknown'});'@odata.nextLink'='https://graph.microsoft.com/beta/security/agenticSecurity/sessions?cursor=next'}}
    elseif ($Uri -like '*cursor=next') {@{value=@(@{id='recent';lastModifiedDateTime=[datetimeoffset]::UtcNow.AddDays(-6)})}}
    elseif ($Uri -like '*/recent/inputs') {$contentCalls.Add($Uri);@{value=@()}}
    else {Get-EmptySessionPayload $Uri}
    @{Content=($payload | ConvertTo-Json -Depth 10);StatusCode=200}
}
$previous=@{tenantId="$tenant";runs=@();incidents=@(@{id='10';sessions=@(@{id='old'},@{id='recent'})});comparisons=@(@{incidentId='10';sessionId='old'},@{incidentId='10';sessionId='recent'})}
[IO.File]::WriteAllText($published,($previous | ConvertTo-Json -Depth 20))
$recent=& $collect -TenantId $tenant -AccessToken $syncArgs.AccessToken -Workspace $previous -RecentSessions -DataDirectory $publication.FullName
if ($contentCalls.Count -ne 1 -or $recent.sessionWindow.checked -ne 1 -or $recent.sessionWindow.listed -ne 3 -or $recent.sessionWindow.undated -ne 1 -or ($recent.incidents[0].sessions.id -join ',') -ne 'old' -or ($recent.comparisons.sessionId -join ',') -ne 'old') {throw 'Seven-day refresh coverage or historical retention failed.'}
'Passed: seven-day refresh checked only recent content across pages and preserved historical evidence.'

$deltaCalls=[Collections.Generic.List[string]]::new()
$incident.lastUpdateDateTime=[datetimeoffset]::UtcNow.AddSeconds(-1).ToString('o')
$prior=@{}+$recent
$prior.perceptionSync=@{until=[datetimeoffset]::UtcNow.AddDays(-2).ToString('o')}
$prior.defenderSync=@{days=30;until=$prior.perceptionSync.until}
$raw=Get-Content -LiteralPath $published -Raw | ConvertFrom-Json -AsHashtable
$retained=$raw.evidence.sessions.Where({$_.id -eq 'old'})[0]
$retained.markdownOutputs=@(@{content='Earlier collected summary';path='saved';error=$null})
[IO.File]::WriteAllText($published,($raw|ConvertTo-Json -Depth 50))
$rejectChanged=$false
function Invoke-WebRequest {
    param($Uri)
    $deltaCalls.Add([uri]::UnescapeDataString($Uri))
    if ($Uri -like '*/changed/inputs' -and $rejectChanged) {return @{StatusCode=400;Headers=@{}}}
    $payload=if ($Uri -like '*security/incidents?*') {@{value=@($incident)}}
    elseif ($Uri -match '/sessions\?') {@{value=@(
        @{id='old';displayName='Old';status='succeeded';lastModifiedDateTime=[datetimeoffset]::UtcNow.AddDays(-3).ToString('o')},
        @{id='changed';displayName='Changed';status='succeeded';lastModifiedDateTime=if ($rejectChanged) {[datetimeoffset]::UtcNow.AddSeconds(-1).ToString('o')} else {[datetimeoffset]::UtcNow.AddDays(-1).ToString('o')}})}}
    elseif ($Uri -match '/(old|changed)/inputs$') {@{value=@()}}
    else {Get-EmptySessionPayload $Uri}
    @{StatusCode=200;Content=($payload|ConvertTo-Json -Depth 10)}
}
$delta=& $collect -TenantId $tenant -AccessToken $syncArgs.AccessToken -Workspace $prior -RecentSessions -SinceLatest -DataDirectory $publication.FullName
$cursor=([datetimeoffset]$prior.perceptionSync.until).AddMinutes(-5)
$raw=Get-Content -LiteralPath $published -Raw | ConvertFrom-Json -AsHashtable
$retained=$raw.evidence.sessions.Where({$_.id -eq 'old'})[0]
if ($delta.sessionWindow.since -ne $cursor -or $delta.sessionWindow.checked -ne 1 -or
    @($deltaCalls | Where-Object {$_ -like '*/old/inputs'}).Count -or
    !$retained.retainedFromPreviousPull -or $retained.markdownOutputs[0].content -ne 'Earlier collected summary' -or
    [datetimeoffset]$delta.perceptionSync.until -le [datetimeoffset]$prior.perceptionSync.until) {throw 'Latest refresh reread unchanged content, lost saved raw content or failed to advance its cursor.'}
$deltaCalls.Clear()
$full=& $collect -TenantId $tenant -AccessToken $syncArgs.AccessToken -Workspace $delta -RecentSessions -FullWindow -DataDirectory $publication.FullName
if ($full.defenderSync.dateField -ne 'createdDateTime' -or $full.sessionWindow.checked -ne 2 -or
    @($deltaCalls|Where-Object {$_ -like '*/old/inputs'}).Count -ne 1) {throw 'Explicit full-window refresh did not bypass the delta cursors.'}
$rejectChanged=$true
$partial=& $collect -TenantId $tenant -AccessToken $syncArgs.AccessToken -Workspace $delta -RecentSessions -SinceLatest -DataDirectory $publication.FullName
if (!$partial.perceptionCoverage.partial -or $partial.perceptionSync.until -ne $delta.perceptionSync.until) {throw 'Partial coverage advanced the successful Perception cursor.'}
'Passed: latest-pull overlap, unchanged content reuse, full-window refresh and no cursor advancement after partial collection.'

$folder=[IO.Directory]::CreateTempSubdirectory('perception-page400-')
try {
    $calls=[Collections.Generic.List[string]]::new()
    $reject=$true
    function Invoke-WebRequest {
        param($Uri)
        $calls.Add($Uri)
        if ($Uri -like '*cursor=next' -and $reject) {return @{StatusCode=400;Content='{"error":{"code":"InvalidRequest","message":"private cursor=next"}}'}}
        $payload=if ($Uri -match '/sessions\?\$select') {@{value=@(@{id='saved'});'@odata.nextLink'='https://graph.microsoft.com/beta/security/agenticSecurity/sessions?cursor=next'}}
        elseif ($Uri -like '*/saved/inputs' -or $Uri -like '*cursor=next') {@{value=@()}}
        else {Get-EmptySessionPayload $Uri}
        @{StatusCode=200;Content=($payload | ConvertTo-Json -Depth 5)}
    }
    $params=@{TenantId=$tenant;WebAccessToken=$syncArgs.AccessToken;CheckpointDirectory=$folder.FullName}
    $collector=Join-Path $PSScriptRoot '..\collection\Get-GraphPerceptionEvidence.ps1'
    try {& $collector @params;throw 'Incomplete list reported success.'} catch {if ($_.Exception.Message -notlike '*page 2 (HTTP 400); 1 eligible session checks saved*') {throw}}
    if (!(Test-Path (Join-Path $folder.FullName 'checked-0.json'))) {throw 'No durable check after rejected continuation.'}
    $coverage=@{partial=$false;rejectedRequests=0;lastFailure=''}
    & $collector @params -LinkCoverage $coverage
    if (!$coverage.partial -or $coverage.lastFailure -cne 'HTTP 400 listing sessions on page 2; Graph code InvalidRequest') {throw 'Expected only the page failure and sanitized Graph code.'}
    $reject=$false;$calls.Clear()
    & $collector @params
    if ($calls.Count -ne 1 -or $calls[0] -notlike '*cursor=next') {throw 'Retry repeated saved work.'}
    'Passed: rejected continuation preserves completed checks without reporting success; retry fetches only the missing page.'
    $cachePage=@{value=@(@{id='saved'},@{id='older';lastModifiedDateTime='2020-01-01T00:00:00Z'});'@odata.nextLink'='https://graph.microsoft.com/beta/security/agenticSecurity/sessions?cursor=unavailable'}
    [IO.File]::WriteAllText((Join-Path $folder.FullName 'page-2.json'),($cachePage|ConvertTo-Json -Depth 5))
    function Invoke-WebRequest {
        param($Uri)
        if ($Uri -notmatch '/sessions/(saved|older)(/|$)') {throw 'Recovery requested data outside the saved set.'}
        $calls.Add($Uri)
        $payload=if ($Uri -like '*/inputs') {@{value=@()}} else {Get-EmptySessionPayload $Uri}
        @{StatusCode=200;Content=($payload | ConvertTo-Json -Depth 10)}
    }
    $calls.Clear();$ids=[Collections.Generic.HashSet[string]]::new()
    & $collector @params -UseSavedSessions -CheckedIds $ids
    if ($ids.Count -ne 2 -or $calls.Count -ne 8 -or !$ids.Contains('older')) {throw 'Saved-set recovery missed or repeated a full session.'}
    $calls.Clear()
    & $collector @params -UseSavedSessions -CheckedIds $ids
    if ($calls.Count) {throw 'Saved-set recovery repeated completed checks.'}
    'Passed: saved-only mode checks every distinct cached ID across dates, without fetching another page.'
} finally {$folder.Delete($true)}
$folder=[IO.Directory]::CreateTempSubdirectory('perception-saved-continuation-')
try {
    $calls=[Collections.Generic.List[string]]::new()
    $failInput=$true;$stamp=[datetimeoffset]::UtcNow.AddDays(-1).ToString('o')
    function Invoke-WebRequest {
        param($Uri)
        $calls.Add($Uri)
        if ($Uri -like '*cursor=expired') {return @{StatusCode=400;Headers=@{}}}
        if ($Uri -like '*/second/inputs' -and $failInput) {return @{StatusCode=400;Headers=@{}}}
        $payload=if ($Uri -like '*security/incidents?*') {@{value=@($incident)}}
        elseif ($Uri -match '/sessions\?\$select') {@{value=@(
            @{id='first';status='succeeded';lastModifiedDateTime=$stamp},
            @{id='second';status='succeeded';lastModifiedDateTime=$stamp},
            @{id='failed';status='failed';lastModifiedDateTime=$stamp})
            '@odata.nextLink'='https://graph.microsoft.com/beta/security/agenticSecurity/sessions?cursor=expired'}}
        elseif ($Uri -like '*/inputs') {@{value=@()}}
        else {Get-EmptySessionPayload $Uri}
        @{StatusCode=200;Content=($payload | ConvertTo-Json -Depth 10)}
    }
    $params=@{TenantId=$tenant;AccessToken=$syncArgs.AccessToken;CheckpointDirectory=$folder.FullName;DataDirectory=$publication.FullName;RecentSessions=$true}
    $initial=& $collect @params -Workspace @{runs=@()}
    if (!$initial.perceptionCoverage.partial -or @($initial.evidence.sessions | Where-Object {$_.id -eq 'first' -and $_.collectionComplete}).Count -ne 1) {throw 'Saved continuation fixture did not preserve completed and interrupted phases.'}
    $pageFile=Join-Path $folder.FullName 'page-1.json'
    $page=Get-Content -LiteralPath $pageFile -Raw | ConvertFrom-Json -AsHashtable
    $page.value=@($page.value[1],$page.value[0],$page.value[2])
    & (Join-Path $PSScriptRoot '..\collection\Write-SyncCheckpoint.ps1') $pageFile $page
    $oldPage=(Get-FileHash $pageFile).Hash
    $baselineHash=(Get-FileHash (Join-Path $folder.FullName 'baseline.json')).Hash
    $requestHash=(Get-FileHash (Join-Path $folder.FullName 'collection-request.json')).Hash
    $generation="listing-$([guid]::NewGuid().ToString('N'))"
    $null=[IO.Directory]::CreateDirectory((Join-Path $folder.FullName $generation))
    $pointerPath=Join-Path $folder.FullName 'listing-generation.json'
    & (Join-Path $PSScriptRoot '..\collection\Write-SyncCheckpoint.ps1') $pointerPath @{directory=$generation}
    $pointer=Get-Content -LiteralPath $pointerPath -Raw
    $failInput=$false;$calls.Clear()
    $continued=& $collect @params -Workspace $initial -ContinueSavedListing
    if ($continued.collectionComplete -or $continued.perceptionSync -or $continued.perceptionCoverage.scope -ne 'saved-pages' -or
        $continued.sessionWindow.checked -ne 2 -or $continued.sessionWindow.listed -ne 3 -or
        $continued.sessionWindow.since -ne $initial.sessionWindow.since -or $continued.sessionWindow.until -ne $initial.sessionWindow.until -or
        $calls.Count -ne 4 -or $calls[0] -notlike '*/second/inputs' -or
        @($calls | Where-Object {$_ -notmatch '/second/(inputs|agentRuns|outputs)$' -and $_ -notlike '*security/incidents?*'}).Count -or
        (Get-FileHash $pageFile).Hash -ne $oldPage -or
        (Get-FileHash (Join-Path $folder.FullName 'baseline.json')).Hash -ne $baselineHash -or
        (Get-FileHash (Join-Path $folder.FullName 'collection-request.json')).Hash -ne $requestHash -or
        (Get-Content -LiteralPath $pointerPath -Raw) -cne $pointer) {
        throw 'Saved continuation listed sessions, repeated completed phases, lost the original listing, advanced coverage or changed the pinned window.'
    }
    $calls.Clear()
    $again=& $collect @params -Workspace $continued -ContinueSavedListing
    if ($calls.Count -ne 1 -or $calls[0] -notlike '*security/incidents?*' -or $again.collectionComplete -or $again.perceptionSync -or !$again.perceptionCoverage.partial) {
        throw 'Repeated saved continuation must reuse completed Perception phases while independently refreshing Defender, without claiming complete Perception coverage.'
    }
    $calls.Clear();$rejectRunning=$true;$timeoutSucceeded=$false;$smallPageCase='none'
    $probeRequests=[Collections.Generic.List[object]]::new()
    function Invoke-WebRequest {
        param($Uri,$MaximumRetryCount)
        $calls.Add($Uri)
        $decoded=[uri]::UnescapeDataString([string]$Uri)
        $payload=if ($Uri -like '*security/incidents?*') {@{value=@()}}
        elseif ($decoded.Contains("`$filter=status eq 'succeeded'")) {
            if ($smallPageCase -ne 'none') {
                $size=[int][regex]::Match($decoded,'(?:\?|&)\$top=(\d+)').Groups[1].Value
                $probeRequests.Add(@{size=$size;retries=$MaximumRetryCount})
                if ($size -eq 15 -or $smallPageCase -eq 'both-timeout') {return @{StatusCode=504;Headers=@{}}}
            }
            @{value=@(@{id='first';status='succeeded';lastModifiedDateTime=$stamp},@{id='second';status='succeeded';lastModifiedDateTime=$stamp})
                '@odata.nextLink'='https://graph.microsoft.com/beta/security/agenticSecurity/sessions?cursor=recovery-next'}
        }
        elseif ($Uri -ceq 'https://graph.microsoft.com/beta/security/agenticSecurity/sessions?cursor=recovery-next') {
            if ($timeoutSucceeded) {return @{StatusCode=504;Headers=@{}}}
            @{value=@(@{id='recovered';status='succeeded';lastModifiedDateTime=$stamp},@{id='first';status='succeeded';lastModifiedDateTime=$stamp})}
        }
        elseif ($decoded.Contains("`$filter=status eq 'running'")) {
            if ($rejectRunning) {return @{StatusCode=400;Headers=@{}}}
            @{value=@()}
        }
        elseif ($decoded.Contains("`$filter=status eq 'notStarted'")) {@{value=@(@{id='pending';status='notStarted';lastModifiedDateTime=$stamp})}}
        elseif ($Uri -match '/sessions\?') {throw 'Recovery restarted unfiltered Perception listing.'}
        elseif ($Uri -like '*/inputs') {@{value=@()}}
        else {Get-EmptySessionPayload $Uri}
        @{StatusCode=200;Content=($payload | ConvertTo-Json -Depth 10)}
    }
    $recovery=& $collect @params -Workspace $again -RecoverNonFailedSessions
    if ($calls.Count -ne 13 -or @($calls | Where-Object {$_ -match '/sessions/(first|second|failed)(/|$)'}).Count -or
        $recovery.sessionWindow.checked -ne 4 -or $recovery.sessionWindow.listed -ne 5 -or
        $recovery.perceptionCoverage.scope -ne 'non-failed-recovery' -or
        !$recovery.perceptionCoverage.statusRecovery.succeeded.complete -or $recovery.perceptionCoverage.statusRecovery.running.complete -or
        !$recovery.perceptionCoverage.statusRecovery.notStarted.complete -or $recovery.collectionComplete -or $recovery.perceptionSync -or
        (Get-FileHash $pageFile).Hash -ne $oldPage -or (Get-Content -LiteralPath $pointerPath -Raw) -cne $pointer) {
        throw 'Status-filtered recovery did not discover new work, reuse completed phases, deduplicate sessions, isolate a failed status chain or retain partial coverage.'
    }
    $calls.Clear();$rejectRunning=$false
    $retried=& $collect @params -Workspace $recovery -RecoverNonFailedSessions
    if ($calls.Count -ne 2 -or !([uri]::UnescapeDataString($calls[0])).Contains("`$filter=status eq 'running'") -or
        !$retried.perceptionCoverage.statusRecovery.running.complete -or $retried.collectionComplete -or $retried.perceptionSync) {
        throw 'Targeted retry did not reuse completed status pages and phases or incorrectly advanced full-inventory coverage.'
    }
    $calls.Clear()
    $null=& $collect @params -Workspace $retried -RecoverNonFailedSessions
    if ($calls.Count -ne 1 -or $calls[0] -notlike '*security/incidents?*' -or (Get-FileHash (Join-Path $folder.FullName 'baseline.json')).Hash -ne $baselineHash -or
        (Get-FileHash (Join-Path $folder.FullName 'collection-request.json')).Hash -ne $requestHash) {
        throw 'Completed targeted recovery repeated requests or changed its pinned collection baseline/window.'
    }
    $statusPage=Join-Path $folder.FullName 'recovery-succeeded\page-1.json'
    $partialPage=Get-Content -LiteralPath $statusPage -Raw | ConvertFrom-Json -AsHashtable
    $partialPage.value+=@{id='before-timeout';status='succeeded';lastModifiedDateTime=$stamp}
    & (Join-Path $PSScriptRoot '..\collection\Write-SyncCheckpoint.ps1') $statusPage $partialPage
    foreach ($relative in 'recovery-succeeded\page-2.json','recovery-running\page-1.json','recovery-notStarted\page-1.json') {
        [IO.File]::Delete((Join-Path $folder.FullName $relative))
    }
    $timeoutSucceeded=$true;$calls.Clear()
    $timedOut=& $collect @params -Workspace $retried -RecoverNonFailedSessions
    if ($timedOut.perceptionCoverage.statusRecovery.succeeded.complete -or
        $timedOut.perceptionCoverage.statusRecovery.succeeded.listed -ne 3 -or
        $timedOut.perceptionCoverage.statusRecovery.succeeded.pageSizesAttempted.Count -ne 0 -or
        $timedOut.perceptionCoverage.statusRecovery.succeeded.failure -notmatch 'HTTP 504' -or
        !$timedOut.perceptionCoverage.statusRecovery.running.complete -or !$timedOut.perceptionCoverage.statusRecovery.notStarted.complete -or
        @($timedOut.evidence.sessions | Where-Object {$_.id -eq 'before-timeout' -and $_.collectionComplete}).Count -ne 1 -or
        @($calls | Where-Object {([uri]::UnescapeDataString($_)).Contains("`$filter=status eq 'running'")}).Count -ne 1 -or
        @($calls | Where-Object {([uri]::UnescapeDataString($_)).Contains("`$filter=status eq 'notStarted'")}).Count -ne 1 -or
        $timedOut.collectionComplete -or $timedOut.perceptionSync) {
        throw 'HTTP 504 blocked independent status chains, discarded already-listed sessions or reported complete coverage.'
    }
    $timeoutSucceeded=$false;$calls.Clear()
    $afterTimeout=& $collect @params -Workspace $timedOut -RecoverNonFailedSessions
    if ($calls.Count -ne 2 -or $calls[0] -cne 'https://graph.microsoft.com/beta/security/agenticSecurity/sessions?cursor=recovery-next' -or
        !$afterTimeout.perceptionCoverage.statusRecovery.succeeded.complete) {
        throw 'Retry after a status timeout repeated completed chains or session phases.'
    }
    foreach ($relative in 'recovery-succeeded\page-1.json','recovery-succeeded\page-2.json') {
        [IO.File]::Delete((Join-Path $folder.FullName $relative))
    }
    $smallPageCase='fallback';$calls.Clear();$probeRequests.Clear()
    $smallPageRecovered=& $collect @params -Workspace $afterTimeout -RecoverNonFailedSessions
    if (!$smallPageRecovered.perceptionCoverage.statusRecovery.succeeded.complete -or
        ($smallPageRecovered.perceptionCoverage.statusRecovery.succeeded.pageSizesAttempted -join ',') -ne '15,2' -or
        $probeRequests.Count -ne 2 -or ($probeRequests.size -join ',') -ne '15,2' -or
        @($probeRequests | Where-Object retries -ne 0).Count -or
        $calls.Count -ne 4 -or $calls[2] -cne 'https://graph.microsoft.com/beta/security/agenticSecurity/sessions?cursor=recovery-next' -or
        ![IO.File]::Exists((Join-Path $folder.FullName 'recovery-succeeded\page-2.json')) -or
        $smallPageRecovered.collectionComplete -or $smallPageRecovered.perceptionSync) {
        throw 'First-page HTTP 504 fallback did not make exactly two size probes, disabled retries incorrectly, altered a continuation or misnumbered saved pages.'
    }
    foreach ($relative in 'recovery-succeeded\page-1.json','recovery-succeeded\page-2.json') {
        [IO.File]::Delete((Join-Path $folder.FullName $relative))
    }
    $smallPageCase='both-timeout';$calls.Clear();$probeRequests.Clear()
    $bothTimedOut=& $collect @params -Workspace $smallPageRecovered -RecoverNonFailedSessions
    if ($calls.Count -ne 3 -or $probeRequests.Count -ne 2 -or ($probeRequests.size -join ',') -ne '15,2' -or
        $bothTimedOut.perceptionCoverage.statusRecovery.succeeded.complete -or
        $bothTimedOut.perceptionCoverage.statusRecovery.succeeded.failure -notmatch 'HTTP 504' -or
        !$bothTimedOut.perceptionCoverage.statusRecovery.running.complete -or
        !$bothTimedOut.perceptionCoverage.statusRecovery.notStarted.complete -or
        $bothTimedOut.collectionComplete -or $bothTimedOut.perceptionSync) {
        throw 'Both page-size failures caused unbounded retries, blocked other statuses or reported success.'
    }
    $smallPageCase='none'
    $badStatusPage=Join-Path $folder.FullName 'recovery-running\page-1.json'
    & (Join-Path $PSScriptRoot '..\collection\Write-SyncCheckpoint.ps1') $badStatusPage @{
        value=@();'@odata.nextLink'='https://invalid.example/sessions?cursor=untrusted'
    }
    try {& $collect @params -Workspace $afterTimeout -RecoverNonFailedSessions;throw 'Untrusted status continuation was accepted.'}
    catch {if ($_.Exception.Message -notmatch 'Invalid or repeated Microsoft Graph continuation URL') {throw}}
    [IO.File]::WriteAllText($pointerPath,'{"directory":"..\\outside"}')
    try {& $collect @params -Workspace $continued -ContinueSavedListing;throw 'Invalid generation was accepted.'}
    catch {if ($_.Exception.Message -notmatch 'Invalid Perception listing checkpoint generation') {throw}}
    'Passed: saved continuation makes no Perception listing requests, reuses phases by identity and preserves the original Perception window while Defender independently refreshes.'
    'Passed: targeted recovery discovers non-failed sessions through independent status chains, follows opaque links unchanged, isolates HTTP 400, reuses downloads and resumes only missing work.'
    'Passed: HTTP 504 preserves earlier status pages, processes their sessions, continues other statuses and retries only missing work; untrusted continuations still fail closed.'
    'Passed: first-page timeout tries 15 then 2 rows without automatic HTTP retries; continuations remain opaque, page checkpoints stay contiguous, and two failures stop that status.'
} finally {$folder.Delete($true)}
$folder=[IO.Directory]::CreateTempSubdirectory('engineer-reports-')
try {
    $calls=[Collections.Generic.List[string]]::new()
    $reject=$false;$failOutput=$false;$catalogStamp='2026-01-01T00:00:00Z'
    function Invoke-WebRequest {
        param($Uri)
        $calls.Add($Uri)
        if ($reject -and $Uri -like '*/outputs') {return @{StatusCode=400;Headers=@{}}}
        if ($failOutput -and $Uri -like '*/engineer/outputs/binary/content') {return @{StatusCode=401}}
        $payload=if ($Uri -match '/sessions\?') {@{value=@(
            @{id='engineer';displayName='Protect against a threat - Tool Profile: Test';status='succeeded';lastModifiedDateTime=$catalogStamp},
            @{id='posture';displayName='Plan for posture remediation';status='succeeded';lastModifiedDateTime=$catalogStamp},
            @{id='other';displayName='Unrelated saved session';status='succeeded';lastModifiedDateTime=$catalogStamp})}}
        elseif ($Uri -like '*/inputs') {@{value=@()}}
        elseif ($Uri -like '*/other/agentRuns') {@{value=@(@{id='r';status='succeeded';agent=@{key='00000000-0000-0000-0000-000000000001';definitionName='Global.Microsoft.Defender.DetectionAuthoringAgent';displayName='Detection Authoring'};customMetadata=@{preserved=$true}})
            '@odata.nextLink'='https://graph.microsoft.com/beta/security/agenticSecurity/sessions/other/agentRuns?cursor=next'}}
        elseif ($Uri -like '*/other/agentRuns?cursor=next') {@{value=@(@{id='failed';status='failed';failureInfo=@{code='SyntheticFailure'}})}}
        elseif ($Uri -like '*/outputs') {@{value=@(@{id='report';kind='artifact'},@{id='binary';kind='other'},@{id='empty';kind='artifact'})}}
        elseif ($Uri -like '*/binary/content') {return @{StatusCode=200;Headers=@{'Content-Type'='image/png'};Content=[byte[]]@(0,255,1,2)}}
        elseif ($Uri -like '*/empty/content') {return @{StatusCode=200;Headers=@{'Content-Type'='application/octet-stream'};Content=[byte[]]::new(0)}}
        elseif ($Uri -like '*/content') {return @{StatusCode=200;Headers=@{'Content-Type'='application/octet-stream'};Content=[Text.Encoding]::UTF8.GetBytes("# Engineer report`nProposed detection rule A")}}
        else {Get-EmptySessionPayload $Uri}
        @{StatusCode=200;Content=($payload | ConvertTo-Json -Depth 10)}
    }
    $collector=Join-Path $PSScriptRoot '..\collection\Get-GraphPerceptionEvidence.ps1'
    $params=@{TenantId=$tenant;WebAccessToken=$syncArgs.AccessToken;CheckpointDirectory=$folder.FullName}
    $evidence=@{sessions=@{}}
    $null=@(& $collector @params -Evidence $evidence)
    if ($evidence.sessions.engineer.markdownOutputs[0].content -notmatch 'Proposed detection rule A' -or
        !$evidence.sessions.posture.outputsCollected -or !$evidence.sessions.other.outputsCollected -or
        $evidence.sessions.other.outputContents.Count -ne 3 -or
        @($evidence.sessions.other.markdownOutputs | Where-Object content).Count -ne 1 -or
        !$evidence.sessions.other.agentRuns[0].customMetadata.preserved -or $evidence.sessions.other.agentRuns.Count -ne 2 -or
        $evidence.sessions.other.runs[0].agent.agentDefinitionName -ne 'Global.Microsoft.Defender.DetectionAuthoringAgent' -or
        !$evidence.sessions.other.runs[0].messagesTruncated -or $evidence.sessions.other.runs[0].messages.Count -or
        !$evidence.sessions.other.outcomeReportCandidate -or
        $evidence.sessions.other.outputContents[2].contentBase64 -cne '' -or
        $evidence.sessions.other.outputContents[1].contentBase64 -cne [Convert]::ToBase64String([byte[]]@(0,255,1,2)) -or
        @($calls | Where-Object {$_ -like '*/other/outputs'}).Count -ne 1) {throw 'Complete outputs were not collected for every session independently of Defender or workflow titles.'}
    $calls.Clear()
    $null=@(& $collector @params -Evidence @{sessions=@{}})
    if ($calls.Count) {throw 'Report retry repeated completed evidence requests.'}
    $priorEvidence=$evidence.sessions
    $calls.Clear()
    $reused=@{sessions=@{}}
    $null=@(& $collector -TenantId $tenant -WebAccessToken $syncArgs.AccessToken -Evidence $reused -PreviousEvidence $priorEvidence)
    if ($calls.Count -ne 1 -or $calls[0] -notmatch '/sessions\?' -or !$reused.sessions.other.retainedFromPreviousPull) {
        throw 'A new pull redownloaded unchanged full session/report payloads.'
    }
    $calls.Clear()
    $null=@(& $collector -TenantId $tenant -WebAccessToken $syncArgs.AccessToken -Evidence @{sessions=@{}} -PreviousEvidence $priorEvidence -ForceRefresh)
    if (@($calls | Where-Object {$_ -like '*/other/outputs/report/content'}).Count -ne 1) {throw 'Explicit full refresh incorrectly reused an unchanged published payload.'}
    $catalogStamp='2026-01-02T00:00:00Z';$calls.Clear()
    $null=@(& $collector -TenantId $tenant -WebAccessToken $syncArgs.AccessToken -Evidence @{sessions=@{}} -PreviousEvidence $priorEvidence)
    if (@($calls | Where-Object {$_ -like '*/other/outputs'}).Count -ne 1) {throw 'Changed session timestamps did not invalidate saved payload reuse.'}
    $check=Join-Path $folder.FullName 'checked-0.json'
    [IO.File]::Delete($check)
    $failOutput=$true
    try {$null=@(& $collector @params -Evidence @{sessions=@{}});throw 'Expected output download failure.'}
    catch {if ($_.Exception.Message -notmatch 'HTTP 401') {throw}}
    $partial=[IO.File]::ReadAllText($check) | ConvertFrom-Json -AsHashtable
    if ($partial.evidence.outputContents.Count -ne 1 -or $partial.evidence['collectionComplete']) {throw 'Interrupted output collection did not retain its completed report download.'}
    $failOutput=$false;$calls.Clear()
    $null=@(& $collector @params -Evidence @{sessions=@{}})
    if ($calls.Count -ne 2 -or @($calls | Where-Object {$_ -like '*/report/content'}).Count) {throw 'Retry redownloaded a completed report or repeated completed session phases.'}
    $calls.Clear()
    $check=Join-Path $folder.FullName 'checked-0.json'
    $legacy=@{id='engineer';links=@();evidence=@{id='engineer';displayName='Legacy';state='succeeded';inputs=@();outputs=@();markdownOutputs=@();linkCheckComplete=$true;outputsCollected=$false}}
    [IO.File]::WriteAllText($check,($legacy | ConvertTo-Json -Depth 20))
    $null=@(& $collector @params -Evidence @{sessions=@{}})
    if (@($calls | Where-Object {$_ -like '*/engineer/outputs'}).Count -ne 1) {throw 'Legacy checkpoints suppressed newly supported Engineer report downloads.'}
    [IO.File]::Delete($check)
    $reject=$true
    $coverage=@{partial=$false;rejectedRequests=0;lastFailure=''}
    $evidence=@{sessions=@{}}
    $null=@(& $collector @params -Evidence $evidence -LinkCoverage $coverage)
    $incomplete=[IO.File]::ReadAllText($check) | ConvertFrom-Json -AsHashtable
    if (!$coverage.partial -or $evidence.sessions.engineer.outputsCollected -or $evidence.sessions.engineer.linkCheckComplete -or
        $incomplete.evidence['collectionComplete'] -or !$incomplete.evidence['agentRunsCollected']) {throw 'Rejected report listing was cached as complete or discarded its successful earlier phases.'}
    'Passed: full sessions and all output bytes, octet-stream Markdown, binary preservation, workflow-independent downloads, phased reuse, legacy upgrade and truthful partial coverage.'
} finally {$folder.Delete($true)}
$folder=[IO.Directory]::CreateTempSubdirectory('independent-source-pages-')
try {
    $calls=[Collections.Generic.List[string]]::new()
    $failDefender=$true;$failPerception=$false
    $first=@{}+$incident;$first.id='201';$first.alerts=@()
    $second=@{}+$first;$second.id='202'
    $old=@{}+$first;$old.id='200';$old.sessions=@();$old.createdDateTime=[datetimeoffset]::UtcNow.AddDays(-2).ToString('o')
    $prior=@{tenantId="$tenant";runs=@();incidents=@($old);comparisons=@();asOf='2026-01-01T00:00:00Z'}
    $isolated=Join-Path $folder.FullName 'Threat-Workspace.json'
    [IO.File]::WriteAllText($isolated,($prior | ConvertTo-Json -Depth 20))
    $checkpoint=Join-Path $folder.FullName 'checkpoint'
    $null=[IO.Directory]::CreateDirectory($checkpoint)
    function Invoke-WebRequest {
        param($Uri)
        $calls.Add($Uri)
        if ($failPerception -and $Uri -match '/sessions\?') {throw [Net.Http.HttpRequestException]::new('Synthetic transport failure')}
        if ($Uri -like '*security/incidents?cursor=second') {
            if ($failDefender) {return @{StatusCode=401;Headers=@{}}}
            $payload=@{value=@($second)}
        } elseif ($Uri -like '*security/incidents?*') {
            $payload=if ([uri]::UnescapeDataString($Uri) -match 'lastUpdateDateTime ge ') {@{value=@()}}
                else {@{value=@($first);'@odata.nextLink'='https://graph.microsoft.com/v1.0/security/incidents?cursor=second'}}
        } elseif ($Uri -match '/sessions\?') {
            $payload=@{value=@(@{id='independent';displayName='Saved source';status='succeeded'})}
        } elseif ($Uri -like '*/outputs') {
            $payload=@{value=@(@{id='report';kind='artifact'})}
        } elseif ($Uri -like '*/report/content') {
            return @{StatusCode=200;Headers=@{'Content-Type'='application/octet-stream'};Content=[Text.Encoding]::UTF8.GetBytes('# Independent saved report')}
        } elseif ($Uri -like '*/inputs') {$payload=@{value=@()}}
        else {$payload=Get-EmptySessionPayload $Uri}
        @{Content=($payload | ConvertTo-Json -Depth 20);StatusCode=200}
    }
    $args=@{TenantId=$tenant;AccessToken=$syncArgs.AccessToken;Workspace=$prior;DataDirectory=$folder.FullName;CheckpointDirectory=$checkpoint}
    $partial=& $collect @args
    $pageFile=Join-Path $checkpoint 'defender-page-1.json'
    $requestFile=Join-Path $checkpoint 'collection-request.json'
    $pageHash=(Get-FileHash $pageFile).Hash
    $pinned=[IO.File]::ReadAllText($requestFile) | ConvertFrom-Json -AsHashtable
    if ($partial.collectionComplete -or !$partial.collectionCoverage.perception.complete -or $partial.collectionCoverage.defender.complete -or
        $partial.incidents[0].id -ne '200' -or $partial.defenderSync -or $partial.perceptionSync -or
        $partial.evidence.sessions[0].markdownOutputs[0].content -notmatch 'Independent saved report' -or
        $calls[0] -notmatch '/sessions\?' -or [IO.File]::Exists((Join-Path $checkpoint 'baseline.json'))) {
        throw 'Defender failure blocked durable Perception report publication, exposed partial Defender inventory or advanced a failed cursor.'
    }
    $args.Workspace=$partial;$failDefender=$false;$calls.Clear()
    $resumed=& $collect @args
    if (!$resumed.collectionComplete -or $calls.Count -ne 2 -or $calls[0] -notlike '*incidents?cursor=second' -or
        @($resumed.incidents).Count -ne 2 -or '201' -notin $resumed.incidents.id -or '202' -notin $resumed.incidents.id -or
        (Get-FileHash $pageFile).Hash -ne $pageHash -or [datetimeoffset]$resumed.defenderSync.until -le [datetimeoffset]$pinned.until -or
        [datetimeoffset]$resumed.perceptionSync.until -ne [datetimeoffset]$pinned.until) {throw 'Resume must reuse saved pages, advance Defender independently and preserve the pinned Perception window.'}
    $request=@{}+$pinned;$request.tenantId=[guid]::NewGuid().ToString()
    [IO.File]::WriteAllText($requestFile,($request | ConvertTo-Json -Depth 10));$calls.Clear()
    try {$null=& $collect @args;throw 'Expected mismatched checkpoint rejection.'}
    catch {if ($_.Exception.Message -notmatch 'another tenant') {throw}}
    if ($calls.Count) {throw 'An untrusted checkpoint triggered a network request.'}
    [IO.File]::WriteAllText($requestFile,($pinned | ConvertTo-Json -Depth 10))
    $cached=[IO.File]::ReadAllText($pageFile) | ConvertFrom-Json -AsHashtable
    $cached.tenantId=[guid]::NewGuid().ToString()
    [IO.File]::WriteAllText($pageFile,($cached | ConvertTo-Json -Depth 50))
    [IO.File]::Delete((Join-Path $checkpoint 'baseline.json'))
    try {$null=& $collect @args;throw 'Expected mismatched page provenance rejection.'}
    catch {if ($_.Exception.Message -notmatch 'does not match this tenant') {throw}}
    $both=Join-Path $folder.FullName 'both-failed'
    $null=[IO.Directory]::CreateDirectory($both)
    $args.CheckpointDirectory=$both;$args.Workspace=$prior
    $failPerception=$true;$failDefender=$true
    $before=(Get-FileHash $isolated).Hash;$calls.Clear()
    try {$null=& $collect @args;throw 'Expected both-source failure.'}
    catch {if ($_.Exception.Message -notmatch 'Both source collections are incomplete') {throw}}
    if ((Get-FileHash $isolated).Hash -ne $before -or
        ![IO.File]::Exists((Join-Path $both 'defender-page-1.json')) -or
        @($calls | Where-Object {$_ -like '*security/incidents?*'}).Count -ne 2) {throw 'Both-source failure erased saved pages, blocked Defender after Perception failure or replaced published data.'}
    'Passed: Perception reports publish independently, Defender resumes validated pages in a pinned window, provenance fails closed, and both-source failures preserve disk evidence.'
} finally {$folder.Delete($true)}
$folder=[IO.Directory]::CreateTempSubdirectory('failed-session-policy-')
try {
    $checkpoint=Join-Path $folder.FullName 'checkpoint'
    $null=[IO.Directory]::CreateDirectory($checkpoint)
    $calls=[Collections.Generic.List[string]]::new()
    $listed=@(
        @{id='failed';displayName='Protect against a threat';status='failed';lastModifiedDateTime='2026-01-01T00:00:00Z'},
        @{id='detail-failed';displayName='Protect against a threat';status='succeeded';lastModifiedDateTime='2026-01-01T00:00:00Z'},
        @{id='mixed';displayName='Protect against a threat';status='succeeded';lastModifiedDateTime='2026-01-01T00:00:00Z'})
    function Invoke-WebRequest {
        param($Uri)
        $calls.Add($Uri)
        $payload=if ($Uri -like '*security/incidents?*') {@{value=@($incident)}}
        elseif ($Uri -match '/sessions\?') {@{value=$listed}}
        elseif ($Uri -like '*/detail-failed') {@{id='detail-failed';displayName='Protect against a threat';status='failed'}}
        elseif ($Uri -like '*/mixed/agentRuns') {@{value=@(
            @{id='failed-run';status='failed';agent=@{key='DetectionAuthoringAgent'}},
            @{id='successful-run';status='succeeded';agent=@{key='PosturePrioritizationAgent'}})}}
        elseif ($Uri -like '*/mixed/inputs') {@{value=@(@{kind='defenderIncidentId';value='10'})}}
        elseif ($Uri -like '*/mixed/outputs') {@{value=@(@{id='report';kind='artifact'})}}
        elseif ($Uri -like '*/mixed/outputs/report/content') {
            return @{StatusCode=200;Headers=@{'Content-Type'='text/markdown'};Content='# Successful mixed-session report'}
        }
        elseif ($Uri -like '*/mixed') {Get-EmptySessionPayload $Uri}
        else {throw "Failed sessions must not trigger detail, input, run or report requests: $Uri"}
        @{Content=($payload | ConvertTo-Json -Depth 20);StatusCode=200}
    }
    $prior=@{tenantId="$tenant";runs=@();incidents=@();comparisons=@();evidence=@{sessions=@(
        @{id='failed';state='failed';collectionComplete=$true;markdownOutputs=@(@{path='old';content='Old failed report'})})}}
    [IO.File]::WriteAllText((Join-Path $folder.FullName 'Threat-Workspace.json'),($prior | ConvertTo-Json -Depth 20))
    $args=@{TenantId=$tenant;AccessToken=$syncArgs.AccessToken;Workspace=$prior;DataDirectory=$folder.FullName;CheckpointDirectory=$checkpoint}
    $result=& $collect @args
    $failed=@($result.evidence.sessions | Where-Object state -eq 'failed')
    $mixed=@($result.evidence.sessions | Where-Object id -eq 'mixed')[0]
    if (!$result.collectionComplete -or $result.evidence.partial -or $result.evidence.coverage.skippedFailedSessions -ne 2 -or
        $result.evidence.coverage.verifiedSessions -ne 1 -or $failed.Count -ne 2 -or
        @($failed | Where-Object {$_.collectionComplete -or $_.outcomeReportCandidate -or $_.markdownOutputs.Count -or $_.inputsCollected}).Count -or
        !$mixed.collectionComplete -or $mixed.agentRuns.Count -ne 2 -or $mixed.markdownOutputs.Count -ne 1 -or
        @($calls | Where-Object {$_ -match '/sessions/failed(?:/|$)'}).Count -or
        @($calls | Where-Object {$_ -match '/sessions/detail-failed/'}).Count -or
        [IO.File]::Exists((Join-Path $checkpoint 'checked-0.json'))) {
        throw 'Failed-session policy must skip all detail/report calls, retain metadata without old outcomes, preserve mixed successful work and report intentional coverage truthfully.'
    }
    $calls.Clear();$args.Workspace=$result
    $resumed=& $collect @args
    if ($calls.Count -ne 1 -or $calls[0] -notlike '*security/incidents?*' -or !$resumed.collectionComplete -or $resumed.evidence.coverage.skippedFailedSessions -ne 2) {
        throw 'Failed-session policy retry repeated metadata/detail/report requests instead of reusing saved pages and completed phases.'
    }
    'Passed: failed sessions require zero detail/report requests, status discovered in detail stops later phases, mixed successful work remains complete, and retry refreshes only Defender.'
    $deniedId=[guid]::NewGuid().ToString()
    $requestId=[guid]::NewGuid().ToString()
    $calls.Clear()
    function Invoke-WebRequest {
        param($Uri)
        $calls.Add($Uri)
        if ($Uri -like '*security/incidents?*') {return @{StatusCode=200;Content=(@{value=@($incident)} | ConvertTo-Json -Depth 20)}}
        if ($Uri -match '/sessions\?') {return @{StatusCode=200;Content=(@{value=@(@{id=$deniedId;status='succeeded'})} | ConvertTo-Json)}}
        return @{StatusCode=403;Headers=@{'request-id'=$requestId};Content='{"error":{"code":"Authorization_RequestDenied","message":"Sensitive provider text must not be exposed"}}'}
    }
    $deniedCheckpoint=Join-Path $folder.FullName 'denied'
    $null=[IO.Directory]::CreateDirectory($deniedCheckpoint)
    $args.CheckpointDirectory=$deniedCheckpoint
    $deniedResult=& $collect @args
    $failure=$deniedResult.collectionCoverage.perception.failure
    if ($deniedResult.collectionComplete -or $deniedResult.collectionCoverage.perception.complete -or
        !$deniedResult.collectionCoverage.defender.complete -or $failure -notmatch 'HTTP 403' -or
        !$failure.Contains("session $deniedId") -or !$failure.Contains("request $requestId") -or
        $failure -notmatch 'Graph code Authorization_RequestDenied' -or $failure -match 'Sensitive provider text' -or
        @($calls | Where-Object {$_ -match "/sessions/$deniedId$"}).Count -ne 1) {
        throw 'HTTP 403 must preserve partial coverage, report safe correlation diagnostics and not retry or expose provider messages.'
    }
    'Passed: HTTP 403 reports safe session/request/error-code diagnostics, stops Perception without token retries and retains independent Defender coverage.'
} finally {$folder.Delete($true)}
} finally {$publication.Delete($true)}
