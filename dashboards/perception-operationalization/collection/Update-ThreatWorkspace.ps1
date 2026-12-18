param([Parameter(Mandatory)][guid]$TenantId,[Parameter(Mandatory)][securestring]$AccessToken,[scriptblock]$AccessTokenProvider,
    [Parameter(Mandatory)]$Workspace,[Parameter(Mandatory)][string]$DataDirectory,
    [ValidateRange(1,7)][int]$Days=7,[string]$CheckpointDirectory,[switch]$RecentSessions,[switch]$UseSavedSessions,
    [switch]$SinceLatest,[switch]$FullWindow,[switch]$ContinueSavedListing,[switch]$RecoverNonFailedSessions,[switch]$ProbePerceptionHistory,[ValidateRange(1,180)][int]$HistoryProbeDays)
$ErrorActionPreference='Stop'
$RecentSessions=$true
if ($ProbePerceptionHistory) {throw 'Historical content requests are disabled in this seven-day test build.'}
if ($RecoverNonFailedSessions) {$ContinueSavedListing=$true}
if ($ContinueSavedListing -and (!$CheckpointDirectory -or $UseSavedSessions -or
    ![IO.File]::Exists((Join-Path $CheckpointDirectory 'baseline.json')) -or
    ![IO.File]::Exists((Join-Path $CheckpointDirectory 'collection-request.json')))) {
    throw 'Continuing saved collection requires the existing checkpoint and Defender baseline. Use the same account and collection scope.'
}
if ($SinceLatest -and (!$RecentSessions -or $FullWindow)) {throw 'SinceLatest requires the recent-session collector and cannot be combined with FullWindow.'}
if (![IO.Directory]::Exists($DataDirectory)) {throw 'The collection output directory does not exist.'}
$publishedPath=Join-Path $DataDirectory 'Threat-Workspace.json'
$previousEvidence=@{}
if ([IO.File]::Exists($publishedPath)) {
    $previous=[IO.File]::ReadAllText($publishedPath) | ConvertFrom-Json -AsHashtable -Depth 50
    if ([guid]$previous.tenantId -ne $TenantId) {throw 'Saved collector output belongs to another tenant.'}
    if ($previous['evidence'] -and $previous.evidence['sessions'] -is [array]) {
        foreach ($session in $previous.evidence.sessions) {$previousEvidence[$session.id]=$session}
    }
}
if ($ProbePerceptionHistory) {
    if ($Workspace['tenantId'] -and [guid]$Workspace.tenantId -ne $TenantId) {throw 'Workspace and diagnostic tenants differ.'}
    if ($HistoryProbeDays) {
        return (& (Join-Path $PSScriptRoot 'Get-GraphPerceptionEvidence.ps1') -TenantId $TenantId -WebAccessToken $AccessToken -AccessTokenProvider $AccessTokenProvider -HistoryProbeDays $HistoryProbeDays)
    }
    $dated=@($previousEvidence.Values | Where-Object {$_['sessionCollected'] -and $_['createdAt']} | Sort-Object {[datetimeoffset]$_.createdAt})
    if (!$dated.Count) {throw 'No previously downloaded dated Graph sessions are available for the history diagnostic.'}
    $succeeded=@($dated | Where-Object state -eq 'succeeded')
    $targets=@($dated[0].id)
    if ($succeeded.Count) {$targets+=@($succeeded[0].id,$succeeded[-1].id)}
    return (& (Join-Path $PSScriptRoot 'Get-GraphPerceptionEvidence.ps1') -TenantId $TenantId -WebAccessToken $AccessToken -AccessTokenProvider $AccessTokenProvider -HistorySessionIds @($targets | Select-Object -Unique))
}
. (Join-Path $PSScriptRoot 'Get-PerceptionDefenderIncidents.ps1')
function Merge-DefenderIncidents($Rows,$Incidents,[datetimeoffset]$Cutoff) {
    foreach ($i in $Incidents) {
        if (!$i.createdDateTime) {throw 'Missing Defender incident creation timestamp.'}
        $created=[datetimeoffset]$i.createdDateTime
        $Rows[[string]$i.id]=@{id=[string]$i.id;title=$i.displayName;severity=$i.severity;status=$i.status;classification=$i.classification;determination=$i.determination;createdDateTime=$created.ToString('o');sessions=@()
            alerts=@(foreach ($a in $i.alerts) {@{id=$a.id;title=$a.title;severity=$a.severity;status=$a.status;category=$a.category;mitreTechniques=$a.mitreTechniques}})}
    }
}
$end=[DateTimeOffset]::UtcNow
$refreshEnd=$end
$cutoff=$end.AddDays(-$Days)
if ($Workspace['tenantId'] -and [guid]$Workspace.tenantId -ne $TenantId) {throw 'Workspace and refresh tenants differ.'}
$since=$cutoff
$field='lastUpdateDateTime'
$rows=@{}
foreach ($old in $Workspace['incidents']) {$row=@{}+$old;$row.sessions=@();$rows[[string]$row.id]=$row}
$defenderComplete=$false
$defenderFailure=$null
$generatedAt=$Workspace['asOf']
$baseline=if ($CheckpointDirectory) {Join-Path $CheckpointDirectory 'baseline.json'}
if ($baseline -and [IO.File]::Exists($baseline)) {
    $saved=[IO.File]::ReadAllText($baseline) | ConvertFrom-Json -AsHashtable
    $rows=$saved.rows;$field=$saved.field;$end=[datetimeoffset]$saved.until;$generatedAt=$saved.generatedAt
    $defenderComplete=$true
} else {
if ($UseSavedSessions) {throw 'Saved Defender baseline missing for this account and workspace. No collection started.'}
$sync=$Workspace['defenderSync']
if (!$FullWindow -and $sync -and $sync.days -eq $Days -and $Workspace.tenantId -eq $TenantId.ToString()) {
    $cursor=[datetimeoffset]$sync.until
    if ($cursor -ge $end) {throw 'Saved Defender checkpoint is not in the past.'}
    if ($cursor -gt $cutoff) {
        $field='lastUpdateDateTime'
        $since=$cursor.AddMinutes(-5)
        if ($since -lt $cutoff) {$since=$cutoff}
    }
}
}
$requestFile=if ($CheckpointDirectory) {Join-Path $CheckpointDirectory 'collection-request.json'}
if ($requestFile -and [IO.File]::Exists($requestFile)) {
    $request=[IO.File]::ReadAllText($requestFile) | ConvertFrom-Json -AsHashtable
    if ($request.tenantId -cne $TenantId.ToString() -or $request.days -ne $Days -or $request.dateField -cne $field) {
        throw 'Collection checkpoint belongs to another tenant or Defender window.'
    }
    $since=[datetimeoffset]$request.since;$end=[datetimeoffset]$request.until
    if ($field -ne 'lastUpdateDateTime' -or $end -le $cutoff -or (!$defenderComplete -and $since -lt $cutoff)) {throw 'Expired or legacy collection window. Start a fresh collection; saved data is unchanged.'}
    $cutoff=$end.AddDays(-$Days)
} elseif ($requestFile) {
    & (Join-Path $PSScriptRoot 'Write-SyncCheckpoint.ps1') $requestFile @{
        tenantId=$TenantId.ToString();days=$Days;dateField=$field;since=$since.ToString('o');until=$end.ToString('o')
    }
}
$window=@{since=$refreshEnd.AddDays(-$Days);until=$end;listed=0;checked=0;undated=0}
$perceptionSync=$Workspace['perceptionSync']
if ($SinceLatest -and $perceptionSync -and $perceptionSync['until']) {
    $cursor=[datetimeoffset]$perceptionSync.until
    if ($cursor -ge $end) {throw 'Saved Perception checkpoint is not in the past.'}
    if ($cursor.AddMinutes(-5) -gt $window.since) {$window.since=$cursor.AddMinutes(-5)}
}
$checkedIds=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
$coverage=@{partial=$false;rejectedRequests=0;lastFailure='';skippedFailedSessions=0}
$evidence=@{sessions=@{};collectedAt=$end.ToString('o')}
try {
$null=& (Join-Path $PSScriptRoot 'Get-GraphPerceptionEvidence.ps1') -TenantId $TenantId -WebAccessToken $AccessToken `
    -AccessTokenProvider $AccessTokenProvider `
    -CheckpointDirectory $CheckpointDirectory -SessionWindow $window -CheckedIds $checkedIds -UseSavedSessions:$UseSavedSessions `
    -LinkCoverage $coverage -Evidence $evidence -PreviousEvidence $previousEvidence -ForceRefresh:($FullWindow -and !$ContinueSavedListing) -ContinueSavedListing:$ContinueSavedListing -RecoverNonFailedSessions:$RecoverNonFailedSessions
} catch {
    if (!$_.Exception.Data['RecoverableCollectionFailure']) {throw}
    $coverage.partial=$true;$coverage.lastFailure=$_.Exception.Message
    Write-Warning "Perception collection incomplete: $($coverage.lastFailure) Continuing the independent Defender collection."
}
$perceptionComplete=!$coverage.partial
if (!$defenderComplete) {
    try {
        $inventory=Get-PerceptionDefenderIncidents -ExpectedTenantId $TenantId.ToString() -Since $since -Until $end -DateField $field `
            -ExpandAlerts -WebAccessToken $AccessToken -AccessTokenProvider $AccessTokenProvider -CheckpointDirectory $CheckpointDirectory
        if (!$inventory.collectionComplete) {throw 'Defender inventory is incomplete.'}
        Merge-DefenderIncidents $rows $inventory.incidents $cutoff
        $generatedAt=$inventory.generatedAt;$defenderComplete=$true
        if ($baseline) {
            & (Join-Path $PSScriptRoot 'Write-SyncCheckpoint.ps1') $baseline @{rows=$rows;field=$field;until=$end.ToString('o');generatedAt=$generatedAt}
        }
    } catch {
        if (!$_.Exception.Data['RecoverableCollectionFailure']) {throw}
        $defenderFailure=$_.Exception.Message
        Write-Warning "Defender collection incomplete: $defenderFailure Saved Perception evidence is retained independently."
        $rows=@{}
        foreach ($old in $Workspace['incidents']) {
            $row=@{}+$old;$row.sessions=@()
            $rows[[string]$old.id]=$row
        }
    }
}
$defenderEnd=$end
$defenderField=$field
$defenderHasBaseline=$defenderComplete
if ($defenderHasBaseline) {
    $currentPath=if ($CheckpointDirectory) {Join-Path $CheckpointDirectory 'defender-current.json'}
    if ($Workspace['defenderSync'] -and $Workspace.defenderSync.days -eq $Days -and
        [datetimeoffset]$Workspace.defenderSync.until -gt $defenderEnd) {
        $defenderEnd=[datetimeoffset]$Workspace.defenderSync.until
        $defenderField=$Workspace.defenderSync.dateField
        $generatedAt=$Workspace.asOf
        $rows=@{}
        foreach ($old in $Workspace.incidents) {
            $row=@{}+$old;$row.sessions=@()
            $rows[[string]$row.id]=$row
        }
    }
    if ($currentPath -and [IO.File]::Exists($currentPath)) {
        $current=[IO.File]::ReadAllText($currentPath) | ConvertFrom-Json -AsHashtable
        if ($current['schemaVersion'] -ne 1 -or $current['tenantId'] -cne $TenantId.ToString() -or
            $current['days'] -ne $Days -or $current['rows'] -isnot [hashtable] -or
            $current['dateField'] -cnotin 'createdDateTime','lastUpdateDateTime' -or !$current['until'] -or !$current['generatedAt']) {
            throw 'Current Defender checkpoint belongs to another tenant/window or is invalid.'
        }
        if ([datetimeoffset]$current.until -gt $defenderEnd) {
            $rows=$current.rows;$defenderEnd=[datetimeoffset]$current.until
            $defenderField=$current.dateField;$generatedAt=$current.generatedAt
        }
    }
    if ($defenderEnd -gt $refreshEnd) {throw 'Current Defender checkpoint is in the future.'}
    for ($pass=0; !$UseSavedSessions -and $defenderEnd -lt $refreshEnd -and $pass -lt 2; $pass++) {
        $currentCutoff=$refreshEnd.AddDays(-$Days)
        $currentField='lastUpdateDateTime'
        $currentSince=$defenderEnd.AddMinutes(-5)
        if ($currentSince -lt $currentCutoff) {$currentSince=$currentCutoff}
        $currentEnd=$refreshEnd
        $currentDirectory=$null
        if ($CheckpointDirectory) {
            $identity="$($defenderEnd.ToUniversalTime().ToString('o'))|$Days"
            $hash=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($identity)))
            $currentDirectory=[IO.Directory]::CreateDirectory((Join-Path $CheckpointDirectory "defender-updates-$hash")).FullName
            $currentRequestPath=Join-Path $currentDirectory 'request.json'
            if ([IO.File]::Exists($currentRequestPath)) {
                $currentRequest=[IO.File]::ReadAllText($currentRequestPath) | ConvertFrom-Json -AsHashtable
                if ($currentRequest['tenantId'] -cne $TenantId.ToString() -or $currentRequest['days'] -ne $Days -or
                    $currentRequest['dateField'] -cne $currentField -or !$currentRequest['since'] -or !$currentRequest['until'] -or
                    [datetimeoffset]$currentRequest.since -ne $currentSince -or [datetimeoffset]$currentRequest.until -gt $refreshEnd -or
                    [datetimeoffset]$currentRequest.until -le $defenderEnd) {
                    throw 'Defender catch-up checkpoint does not match this tenant, cursor or window.'
                }
                $currentEnd=[datetimeoffset]$currentRequest.until
            } else {
                & (Join-Path $PSScriptRoot 'Write-SyncCheckpoint.ps1') $currentRequestPath @{
                    tenantId=$TenantId.ToString();days=$Days;dateField=$currentField;since=$currentSince.ToString('o');until=$currentEnd.ToString('o')
                }
            }
        }
        try {
            $inventory=Get-PerceptionDefenderIncidents -ExpectedTenantId $TenantId.ToString() -Since $currentSince -Until $currentEnd -DateField $currentField `
                -ExpandAlerts -WebAccessToken $AccessToken -AccessTokenProvider $AccessTokenProvider -CheckpointDirectory $currentDirectory
            if (!$inventory.collectionComplete) {throw 'Defender catch-up inventory is incomplete.'}
            $updatedRows=@{}
            if ($currentField -eq 'lastUpdateDateTime') {
                foreach ($old in $rows.Values) {
                    $updatedRows[[string]$old.id]=@{}+$old
                }
            }
            Merge-DefenderIncidents $updatedRows $inventory.incidents $currentCutoff
            $rows=$updatedRows;$defenderEnd=$currentEnd;$defenderField=$currentField;$generatedAt=$inventory.generatedAt
            if ($currentPath) {
                & (Join-Path $PSScriptRoot 'Write-SyncCheckpoint.ps1') $currentPath @{
                    schemaVersion=1;tenantId=$TenantId.ToString();days=$Days;rows=$rows;until=$defenderEnd.ToString('o');dateField=$defenderField;generatedAt=$generatedAt
                }
            }
            if ($currentDirectory) {
                try {[IO.Directory]::Delete($currentDirectory,$true)} catch [IO.IOException],[UnauthorizedAccessException] {Write-Warning 'Defender catch-up saved; its completed page checkpoint could not be removed.'}
            }
        } catch {
            if (!$_.Exception.Data['RecoverableCollectionFailure']) {throw}
            $defenderComplete=$false;$defenderFailure=$_.Exception.Message
            Write-Warning "Defender catch-up incomplete: $defenderFailure Last complete Defender inventory is retained."
            break
        }
    }
}
if (!$perceptionComplete -and !$defenderComplete) {
    if (Get-Variable progressInfo -ValueOnly -ErrorAction SilentlyContinue) {
        $progressInfo.requestDetail="Perception: $($coverage.lastFailure) Defender: $defenderFailure"
    }
    if (!$defenderHasBaseline) {throw 'Both source collections are incomplete. Completed pages and session phases are checkpointed; previous snapshot retained.'}
}
$incidents=@($rows.Values | Sort-Object { [datetimeoffset]$_.createdDateTime }, { $_.id })
$listedCount=$evidence.sessions.Count
$comparisons=@()
if ($window -and $window.undated) {
    $coverage.partial=$true
    $coverage.lastFailure="$($window.undated) sessions have no usable modification timestamp; their content was not rechecked"
}
$perceptionComplete=!$coverage.partial
foreach ($id in @($evidence.sessions.Keys)) {
    $current=$evidence.sessions[$id]
    if (!$current.linkCheckComplete -and !$current['collectionSkippedReason'] -and $previousEvidence.ContainsKey($id)) {
        $retained=@{}+$previousEvidence[$id]
        foreach ($name in 'displayName','state','updatedAt') {$retained[$name]=$current[$name]}
        $retained.linkCheckComplete=$false
        $retained.retainedFromPreviousPull=$true
        $evidence.sessions[$id]=$retained
    }
}
foreach ($id in $previousEvidence.Keys) {
    if (!$evidence.sessions.ContainsKey($id)) {
        $retained=@{}+$previousEvidence[$id]
        $retained.retainedFromPreviousPull=$true;$retained.linkCheckComplete=$false
        $evidence.sessions[$id]=$retained
    }
}
if ($RecentSessions -or $UseSavedSessions -or $coverage.partial -or !$defenderComplete) {
    foreach ($old in $Workspace['incidents']) {
        if (!$rows.ContainsKey([string]$old.id)) {continue}
        $rows[[string]$old.id].sessions+=@($old.sessions | Where-Object {$_ -and !$checkedIds.Contains($_.id)})
    }
    $comparisons+=@(foreach ($old in $Workspace['comparisons']) {
        if ($rows.ContainsKey([string]$old.incidentId) -and !$checkedIds.Contains($old.sessionId)) {$old}
    })
}
$snapshot=@{asOf=[datetimeoffset]::UtcNow.ToString('o');tenantId=$TenantId.ToString();incidents=$incidents;comparisons=$comparisons;runs=$Workspace.runs;behaviorAnalysis=$Workspace['behaviorAnalysis'];sessionWindow=$window
  collectionComplete=($perceptionComplete -and $defenderComplete -and !$UseSavedSessions)
  collectionCoverage=@{defender=@{complete=$defenderComplete;failure=$defenderFailure;asOf=$generatedAt};perception=@{complete=$perceptionComplete;failure=$coverage.lastFailure;asOf=$end.ToString('o')}}
  evidence=@{schemaVersion=1;tenantId=$TenantId.ToString();generatedAt=$end.ToString('o');source='Microsoft Graph combined collector'
    partial=($coverage.partial -or $UseSavedSessions -or ($checkedIds.Count + $coverage.skippedFailedSessions) -lt $evidence.sessions.Count)
    sessions=@($evidence.sessions.Values)
    coverage=@{listedSessions=$listedCount;verifiedSessions=$checkedIds.Count;skippedFailedSessions=$coverage.skippedFailedSessions;runMessagesCollected=$false
      description='Failed sessions retain listed identity, title, status and modification time only; detail and report requests are skipped and their reports are excluded from outcome extraction. Other selected sessions retain full supported Graph records, inputs, agent-run/output metadata and complete output bytes, independent of Defender links or workflow titles. Readable UTF-8 text is retained for local analysis. Unchanged complete payloads may be reused. Conversation messages are not available through the verified Graph APIs and are not collected.'}}
  perceptionCoverage=if ($coverage.partial) {$coverage} elseif ($UseSavedSessions) {@{partial=$true;scope='saved-pages';checked=$checkedIds.Count}}
  defenderSync=if ($defenderHasBaseline) {@{days=$Days;until=$defenderEnd.ToString('o');dateField=$defenderField}} else {$Workspace['defenderSync']}
  perceptionSync=if ($perceptionComplete -and $defenderComplete -and !$UseSavedSessions) {@{until=$end.ToString('o')}} else {$Workspace['perceptionSync']}
  notes=@("Defender refresh uses last update time (maximum $Days days). Older saved incidents remain available. Perception joins use exact incident inputs in the same tenant.",
    'Comparisons use Graph summary and text artifact outputs, not conversation transcripts. Agent behavior uses the last separately generated analysis.'
    "Failed Perception sessions: $($coverage.skippedFailedSessions) retained as listing metadata only, without detail/report requests or report outcome extraction."
    if (!$defenderComplete) {"Defender refresh incomplete: $defenderFailure Earlier saved Defender rows are shown; new Perception reports were saved independently. Retry the same collection to resume checkpointed Defender pages."}
    if ($coverage.partial) {"Partial Perception coverage: $($coverage.rejectedRequests) rejected requests; last: $($coverage.lastFailure). Earlier links and comparisons for unchecked sessions were retained where available."}
    if ($UseSavedSessions) {"Partial tenant coverage: checked all $($checkedIds.Count) unique sessions on saved pages, across all dates. Other retained links and comparisons were not reverified."}
    if ($window) {"Refreshed $($window.checked) Perception sessions modified since $($window.since.ToString('u')); $($window.listed) listed, $($window.undated) without usable timestamps. Other saved links, comparisons and raw content on retained sessions are historical, not reverified."})}
$linksBySession=@{}
foreach ($row in $incidents) {
    foreach ($session in $row.sessions) {
        if (!$linksBySession.ContainsKey($session.id)) {$linksBySession[$session.id]=[Collections.Generic.List[string]]::new()}
        $linksBySession[$session.id].Add($row.id)
    }
}
$snapshot.savedSessions=@(foreach ($session in $evidence.sessions.Values) {
    @{id=$session.id;title=$session.displayName;status=$session.state;modified=$session.updatedAt
      incidentIds=@($linksBySession[$session.id] | Where-Object {$_})}
})
if (Get-Variable progressInfo -ValueOnly -ErrorAction SilentlyContinue) {
    $progressInfo.stage='Joining saved Perception and Defender evidence (local only)';$progressInfo.updatedAt=[datetimeoffset]::UtcNow
}
$snapshot=& (Join-Path $PSScriptRoot 'Join-PerceptionDefender.ps1') -Workspace $snapshot
if (Get-Variable progressInfo -ValueOnly -ErrorAction SilentlyContinue) {
    $progressInfo.stage='Publishing collected Defender and Perception evidence';$progressInfo.updatedAt=[datetimeoffset]::UtcNow
}
& (Join-Path $PSScriptRoot 'Write-SyncCheckpoint.ps1') $publishedPath $snapshot
$snapshot
