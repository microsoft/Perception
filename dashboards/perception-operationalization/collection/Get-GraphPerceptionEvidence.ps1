#requires -Version 7.2
param([Parameter(Mandatory)][guid]$TenantId,[Parameter(Mandatory)][securestring]$WebAccessToken,[hashtable]$LinkCoverage,[string]$CheckpointDirectory,[hashtable]$SessionWindow,[Collections.Generic.HashSet[string]]$CheckedIds,[switch]$UseSavedSessions,[hashtable]$Evidence,[hashtable]$PreviousEvidence,[switch]$ForceRefresh,[scriptblock]$AccessTokenProvider,[switch]$ContinueSavedListing,[switch]$RecoverNonFailedSessions,[ValidateCount(1,3)][guid[]]$HistorySessionIds,[ValidateRange(1,180)][int]$HistoryProbeDays)
$ErrorActionPreference = 'Stop'
if ($RecoverNonFailedSessions) {$ContinueSavedListing=$true}
if ($ContinueSavedListing -and (!$CheckpointDirectory -or $UseSavedSessions -or $null -eq $LinkCoverage)) {throw 'Continuing saved collection requires a checkpoint and explicit partial coverage.'}
$listingDirectory=if ($CheckpointDirectory) {& (Join-Path $PSScriptRoot 'Get-PerceptionListingDirectory.ps1') -CheckpointDirectory $CheckpointDirectory -SavedOnly:($ContinueSavedListing -or $UseSavedSessions)}
$base = 'https://graph.microsoft.com/beta/security/agenticSecurity'
function Get-GraphCodeDetail($reply) {
    $content=if ($reply -is [Collections.IDictionary]) {$reply['Content']} elseif ($reply.PSObject.Properties['Content']) {$reply.Content}
    if ($content -isnot [string] -or !$content.TrimStart().StartsWith('{')) {return}
    try {$body=$content | ConvertFrom-Json -AsHashtable -Depth 20 -ErrorAction Stop}
    catch [ArgumentException] {return 'unparseable Graph error body'}
    if ($body['error'] -is [Collections.IDictionary] -and $body['error']['code'] -is [string] -and
        $body['error']['code'] -cmatch '\A[A-Za-z][A-Za-z0-9_.-]{0,79}\z') {return "Graph code $($body.error.code)"}
}
function Get-PerceptionResponse($Url,$Operation,[int]$MaximumRetryCount=3) {
    if ($hasProgress) {$progressInfo.requestDetail="Graph GET $Operation (no HTTP response)"}
    for ($attempt=0;$attempt -lt 2;$attempt++) {
        $access=if ($AccessTokenProvider) {& $AccessTokenProvider -ForceRefresh:($attempt -gt 0)} else {$WebAccessToken}
        try {
            $reply=Invoke-WebRequest -Uri $Url -Authentication Bearer -Token $access -MaximumRedirection 0 -TimeoutSec 60 -MaximumRetryCount $MaximumRetryCount -SkipHttpErrorCheck
        } catch [Net.Http.HttpRequestException],[OperationCanceledException] {
            $failure=[InvalidOperationException]::new("Perception $Operation request failed ($($_.Exception.GetType().Name)). Saved phases retained; retry collection to resume.")
            $failure.Data['RecoverableCollectionFailure']=$true
            throw $failure
        }
        if ($reply.StatusCode -ne 401 -or !$AccessTokenProvider -or $attempt -gt 0) {break}
    }
    if ($hasProgress) {
        $progressInfo.requestDetail=if ($reply.StatusCode -ne 200) {"Graph GET $Operation (HTTP $([int]$reply.StatusCode))"} else {$null}
    }
    if ($reply.StatusCode -in 401,403,429,500,502,503,504) {
        $diagnostics=[Collections.Generic.List[string]]::new()
        $sessionMatch=[regex]::Match(([uri]$Url).AbsolutePath,'/sessions/([^/]+)')
        $sessionId=[guid]::Empty
        if ($sessionMatch.Success -and [guid]::TryParse($sessionMatch.Groups[1].Value,[ref]$sessionId)) {$diagnostics.Add("session $sessionId")}
        $requestId=[guid]::Empty
        $errorHeaders=if ($reply -is [Collections.IDictionary]) {$reply['Headers']} elseif ($reply.PSObject.Properties['Headers']) {$reply.Headers}
        if ($errorHeaders -and [guid]::TryParse([string]($errorHeaders['request-id'] -join ''),[ref]$requestId)) {$diagnostics.Add("request $requestId")}
        $codeDetail=Get-GraphCodeDetail $reply
        if ($codeDetail) {$diagnostics.Add($codeDetail)}
        $detail=if ($diagnostics.Count) {"; $($diagnostics -join '; ')"} else {''}
        $failure=[InvalidOperationException]::new("Perception $Operation request failed (HTTP $($reply.StatusCode)$detail). Saved phases retained; retry collection to resume.")
        if ($hasProgress) {$progressInfo.requestDetail=$failure.Message}
        $failure.Data['RecoverableCollectionFailure']=$true
        $failure.Data['HttpStatusCode']=[int]$reply.StatusCode
        throw $failure
    }
    $reply
}
if ($HistorySessionIds -or $HistoryProbeDays) {
    throw 'Historical session probes are disabled in the seven-day test build.'
    $testedAt=[datetimeoffset]::UtcNow
    $probeIds=@($HistorySessionIds)
    $discovery=$null
    if ($HistoryProbeDays) {
        $from=[datetimeoffset]$testedAt.UtcDateTime.Date.AddDays(-$HistoryProbeDays)
        $until=$from.AddDays(1)
        $discovery=@{from=$from.ToString('o');until=$until.ToString('o');statusFilter='succeeded';pages=0;listed=0;matched=0;complete=$false}
        $url=$base+'/sessions?$filter=status%20eq%20%27succeeded%27&$top=15&$select=id,createdDateTime,lastModifiedDateTime,status'
        $seen=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
        $candidates=[Collections.Generic.List[hashtable]]::new()
        $dates=[Collections.Generic.List[datetimeoffset]]::new()
        do {
            $uri=[uri]$url
            if ($uri.Scheme -cne 'https' -or $uri.Host -cne 'graph.microsoft.com' -or $uri.Port -ne 443 -or
                $uri.AbsolutePath -cne '/beta/security/agenticSecurity/sessions' -or $uri.UserInfo -or $uri.Fragment -or !$seen.Add($url)) {
                throw 'Invalid or repeated history diagnostic continuation URL.'
            }
            try {
                $reply=Get-PerceptionResponse $url 'history discovery' -MaximumRetryCount 0
                $discovery.httpStatus=[int]$reply.StatusCode
                if ($reply.StatusCode -ne 200) {$discovery.failure="History discovery returned HTTP $($reply.StatusCode).";break}
            } catch {
                if (!$_.Exception.Data['RecoverableCollectionFailure']) {throw}
                $discovery.httpStatus=$_.Exception.Data['HttpStatusCode']
                $discovery.failure=$_.Exception.Message
                break
            }
            $page=$reply.Content | ConvertFrom-Json -AsHashtable
            if ($page.value -isnot [array]) {throw 'Invalid history discovery response.'}
            $discovery.pages++
            $discovery.listed+=$page.value.Count
            foreach ($session in $page.value) {
                if ($session.createdDateTime) {
                    $created=[datetimeoffset]$session.createdDateTime
                    $dates.Add($created)
                    if ($created -ge $from -and $created -lt $until) {$candidates.Add($session)}
                }
            }
            $url=$page['@odata.nextLink']
            $discovery.complete=!$url
        } while ($url -and $discovery.pages -lt 10 -and !$candidates.Count)
        $discovery.matched=$candidates.Count
        if ($dates.Count) {
            $sortedDates=@($dates | Sort-Object)
            $discovery.earliestCreated=$sortedDates[0].ToString('o')
            $discovery.latestCreated=$sortedDates[-1].ToString('o')
        }
        $probeIds=@($candidates | Select-Object -First 2 | ForEach-Object {[guid]$_.id})
    }
    $requests=[Collections.Generic.List[hashtable]]::new()
    $requests.Add(@{kind='listing-control';path='sessions?$top=1&$select=id,createdDateTime,lastModifiedDateTime,status'})
    foreach ($id in $probeIds) {$requests.Add(@{kind=if ($HistoryProbeDays) {'historical-session'} else {'saved-session'};path="sessions/$id";id=$id.ToString()})}
    $results=[Collections.Generic.List[hashtable]]::new()
    for ($index=0;$index -lt $requests.Count;$index++) {
        $request=$requests[$index]
        $result=@{kind=$request.kind;request="$base/$($request.path)";id=$request.id}
        try {
            $reply=Get-PerceptionResponse $result.request 'history diagnostic' -MaximumRetryCount 0
            $result.httpStatus=[int]$reply.StatusCode
            $body=$reply.Content | ConvertFrom-Json -AsHashtable
            if ($reply.StatusCode -eq 200) {
                if ($request.kind -eq 'listing-control') {
                    if ($body.value -isnot [array] -or $body.value.Count -gt 1) {throw 'Invalid history diagnostic listing response.'}
                    $item=if ($body.value.Count) {$body.value[0]} else {$null}
                    if ($item) {
                        $liveId=[guid]$item.id
                        $requests.Add(@{kind='live-session-control';path="sessions/$liveId";id=$liveId.ToString()})
                    }
                } else {
                    $item=$body
                    if ($item.id -cne $request.id) {throw 'History diagnostic session identity mismatch.'}
                }
                if ($item) {
                    foreach ($field in 'id','createdDateTime','lastModifiedDateTime','status') {$result[$field]=$item[$field]}
                    if ($item.createdDateTime) {$result.ageDays=($testedAt-[datetimeoffset]$item.createdDateTime).TotalDays}
                }
            } else {
                $result.failure="Graph history diagnostic returned HTTP $($reply.StatusCode)."
            }
        } catch {
            if (!$_.Exception.Data['RecoverableCollectionFailure']) {throw}
            $result.httpStatus=$_.Exception.Data['HttpStatusCode']
            $result.failure=$_.Exception.Message
        }
        $results.Add($result)
    }
    return @{testedAt=$testedAt.ToString('o');discovery=$discovery;results=@($results.ToArray());savedFilesChanged=$false}
}
function Test-SessionBeforeWindow($Session) {
    $stamp=$Session['lastModifiedDateTime']
    if (!$stamp -or !$SessionWindow) {return $false}
    $modified=$stamp -as [datetimeoffset]
    return ($null -ne $modified -and $modified -lt $SessionWindow.since)
}
function Read-GraphCollection([string]$Path,[string]$Query,[string]$PageDirectory=$listingDirectory,[string]$StatusFilter) {
    $url = "$base/$Path$Query"
    $expectedPath = ([uri]$url).AbsolutePath
    $operation=($Path -split '/')[-1]
    $requestOperation=if ($StatusFilter) {"$StatusFilter sessions"} else {$operation}
    $visited = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    $pageNumber=0
    $previousRequest=$null
    while ($url) {
        $uri = [uri]$url
        if (!$uri.IsAbsoluteUri -or $uri.Scheme -ne 'https' -or $uri.Host -ne 'graph.microsoft.com' -or $uri.Port -ne 443 -or
            $uri.UserInfo -or $uri.Fragment -or $uri.AbsolutePath -cne $expectedPath -or !$visited.Add($url)) {
            throw 'Invalid or repeated Microsoft Graph continuation URL.'
        }
        $pageNumber++
        $acceptedRequest=$url
        $pageFile=if ($PageDirectory -and $operation -eq 'sessions') {Join-Path $PageDirectory "page-$pageNumber.json"}
        if ($pageFile -and [IO.File]::Exists($pageFile)) {
            $page=[IO.File]::ReadAllText($pageFile) | ConvertFrom-Json -AsHashtable
        } elseif ($WebAccessToken) {
            if ($StatusFilter -and $pageNumber -eq 1) {
                $LinkCoverage.statusRecovery[$StatusFilter].pageSizesAttempted=@(15)
                try {
                    $reply=Get-PerceptionResponse $url $requestOperation -MaximumRetryCount 0
                } catch {
                    if ($_.Exception.Data['HttpStatusCode'] -ne 504) {throw}
                    # Rebuild only the initial query; never modify a returned continuation.
                    $smallQuery=$Query -replace '([?&]\$top=)15(?=&|$)','${1}2'
                    if ($smallQuery -ceq $Query) {throw 'Cannot reduce the status-recovery first-page query.'}
                    $smallUrl="$base/$Path$smallQuery"
                    $null=$visited.Add($smallUrl)
                    $LinkCoverage.statusRecovery[$StatusFilter].pageSizesAttempted+=2
                    Write-Warning "Graph timed out listing $StatusFilter with 15 items. Trying the first page once with 2 items."
                    $reply=Get-PerceptionResponse $smallUrl $requestOperation -MaximumRetryCount 0
                }
            } else {$reply=Get-PerceptionResponse $url $requestOperation}
            $blocked=$null
            if ($reply.StatusCode -eq 400 -and $pageFile -and $previousRequest -and !$StatusFilter -and $operation -eq 'sessions' -and $null -ne $LinkCoverage) {
                $prior=$pageNumber-1
                $again=Get-PerceptionResponse $previousRequest "rechecking sessions page $prior" -MaximumRetryCount 0
                if ($again.StatusCode -ne 200) {$blocked="Re-reading page $prior returned HTTP $($again.StatusCode)."}
                else {
                    $fresh=$again.Content | ConvertFrom-Json -AsHashtable
                    $same=$fresh.value -is [array] -and $fresh.value.Count -eq $page.value.Count
                    for ($i=0;$same -and $i -lt $page.value.Count;$i++) {
                        $same=$page.value[$i].id -and $page.value[$i].id -ceq $fresh.value[$i].id
                    }
                    $next=$fresh['@odata.nextLink']
                    if (!$same) {$blocked="Page $prior no longer has the same sessions in the same order."}
                    elseif (!$next) {$blocked="Page $prior no longer supplies a continuation."}
                    else {
                        $candidate=$null
                        if (![uri]::TryCreate($next,[UriKind]::Absolute,[ref]$candidate) -or $candidate.Scheme -cne 'https' -or
                            $candidate.Host -cne 'graph.microsoft.com' -or $candidate.Port -ne 443 -or $candidate.UserInfo -or
                            $candidate.Fragment -or $candidate.AbsolutePath -cne $expectedPath -or ($next -cne $url -and !$visited.Add($next))) {
                            $blocked="Page $prior returned an invalid or repeated continuation."
                        } else {
                            $trial=Get-PerceptionResponse $next "rechecking sessions page $pageNumber" -MaximumRetryCount 0
                            if ($trial.StatusCode -eq 200) {$reply=$trial;$acceptedRequest=$next}
                            else {
                                $blocked="The reissued continuation returned HTTP $($trial.StatusCode)."
                                $trialId=[guid]::Empty
                                if ($trial.Headers -and [guid]::TryParse([string]($trial.Headers['request-id'] -join ''),[ref]$trialId)) {$blocked+=" Replay request $trialId."}
                            }
                        }
                    }
                }
            }
            if ($reply.StatusCode -eq 400 -and $pageFile -and $pageNumber -gt 1 -and $null -eq $LinkCoverage) {
                $listingFailure.page=$pageNumber
                return
            }
            if ($reply.StatusCode -eq 400 -and $null -ne $LinkCoverage) {
                $LinkCoverage.partial=$true
                $LinkCoverage.rejectedRequests++
                $LinkCoverage.lastFailure="HTTP 400 listing $requestOperation on page $pageNumber"
                $rid=[guid]::Empty
                if ($reply.Headers -and [guid]::TryParse([string]($reply.Headers['request-id'] -join ''),[ref]$rid)) {$LinkCoverage.lastFailure+=" (request $rid)"}
                $codeDetail=Get-GraphCodeDetail $reply
                if ($codeDetail) {$LinkCoverage.lastFailure+="; $codeDetail"}
                if ($blocked) {$LinkCoverage.lastFailure+=". $prior pages saved; page $pageNumber blocked. $blocked Keep the checkpoint for support."}
                return
            }
            if ($reply.StatusCode -ne 200) {throw "Perception collection failed (HTTP $($reply.StatusCode)). Saved data was not replaced."}
            $page = $reply.Content | ConvertFrom-Json -AsHashtable
            if ($pageFile -and $page.value -is [array]) {& $writeCheckpoint $pageFile $page}
        }
        if ($page.value -isnot [array]) {throw 'Microsoft Graph returned an invalid collection.'}
        if ($hasProgress -and $operation -eq 'sessions') {
            $progressInfo.stage=if ($StatusFilter) {"Listing $StatusFilter Perception sessions (targeted recovery; failed sessions excluded)"} else {'Listing Perception sessions'}
            $progressInfo.records+=$page.value.Count;$progressInfo.updatedAt=[datetimeoffset]::UtcNow
        }
        $pastWindow=$false
        foreach ($item in $page.value) {
            $item
            if (!$pastWindow -and $operation -eq 'sessions' -and (Test-SessionBeforeWindow $item)) {$pastWindow=$true}
        }
        if ($pastWindow) {return}
        $previousRequest=$acceptedRequest
        $url = $page['@odata.nextLink']
    }
}
$hasProgress=$null -ne (Get-Variable progressInfo -ValueOnly -ErrorAction SilentlyContinue)
if ($hasProgress) {$progressInfo.stage='Listing Perception sessions';$progressInfo.records=0;$progressInfo.updatedAt=[datetimeoffset]::UtcNow}
function Test-EngineerWorkflow($session) {
    [string]$session['displayName'] -match '^(Protect against a threat|Detect emerging threats|Investigate and Remediate Agent Posture Risk|Investigate & Remediate AI posture risk|Plan for posture remediation|Reduce exposures risk|Assess Exposure and Reduce Risk|Assess agent access to sensitive data|Assess identity risks|Identify attack paths|Threat-Informed Posture Hardening|prioritize-posture|analyze-article|extract-threat-intelligence)(?:\s+[-\u2013:]\s+|:\s|\s*$)'
}
function Save-SessionCheckpoint([string]$Path,$Item) {
    if ($Path) {& $writeCheckpoint $Path @{schemaVersion=2;id=$Item.id;evidence=$Item}}
}
function Set-FailedSessionPolicy($Item) {
    $Item.collectionSkippedReason='failed-session'
    $Item.collectionComplete=$false;$Item.linkCheckComplete=$false;$Item.outcomeReportCandidate=$false
    $Item.inputsCollected=$false;$Item.agentRunsCollected=$false;$Item.outputMetadataCollected=$false;$Item.outputsCollected=$false
    foreach ($name in 'inputs','outputs','agentRuns','runs','markdownOutputs','outputContents') {$Item[$name]=@()}
}
function Read-FullSession($item,[string]$ResultFile) {
    $id=[uri]::EscapeDataString($item.id)
    if (!$item['sessionCollected']) {
        $reply=Get-PerceptionResponse "$base/sessions/$id" 'session detail'
        if ($reply.StatusCode -eq 400 -and $null -ne $LinkCoverage) {
            $LinkCoverage.partial=$true;$LinkCoverage.rejectedRequests++;$LinkCoverage.lastFailure='HTTP 400 reading session detail'
            return
        }
        if ($reply.StatusCode -ne 200) {throw "Perception session detail failed (HTTP $($reply.StatusCode))."}
        $record=$reply.Content | ConvertFrom-Json -AsHashtable -Depth 50
        if ($record -isnot [hashtable] -or $record['id'] -cne $item.id) {throw 'Graph returned a different session identity.'}
        $item.session=$record
        $item.displayName=$record['displayName'];$item.state=$record['status'];$item.createdAt=$record['createdDateTime']
        $item.updatedAt=$record['lastModifiedDateTime'] ?? $item.updatedAt
        $item.sessionCollected=$true
        Save-SessionCheckpoint $ResultFile $item
    }
    if ($item.state -eq 'failed') {
        Set-FailedSessionPolicy $item
        Save-SessionCheckpoint $ResultFile $item
        return
    }
    foreach ($phase in @(
        @{path='inputs';flag='inputsCollected';property='inputs'},
        @{path='agentRuns';flag='agentRunsCollected';property='agentRuns'},
        @{path='outputs';flag='outputMetadataCollected';property='outputs'}
    )) {
        if ($item[$phase.flag]) {continue}
        $before=if ($null -ne $LinkCoverage) {$LinkCoverage.rejectedRequests}
        $values=@(Read-GraphCollection "sessions/$id/$($phase.path)" '')
        if ($null -ne $LinkCoverage -and $before -ne $LinkCoverage.rejectedRequests) {return}
        foreach ($value in $values) {
            if ($value -isnot [hashtable]) {throw "Invalid Graph $($phase.path) record."}
            if ($phase.path -ne 'inputs' -and (!$value['id'] -or $value.id -in '.','..')) {throw "Invalid Graph $($phase.path) identity."}
        }
        $item[$phase.property]=$values;$item[$phase.flag]=$true
        Save-SessionCheckpoint $ResultFile $item
    }
    foreach ($out in $item.outputs) {
        if ($out.id -cin @($item.outputContents | ForEach-Object {$_.outputId})) {continue}
        $oid=[uri]::EscapeDataString($out.id)
        $reply=Get-PerceptionResponse "$base/sessions/$id/outputs/$oid/content" 'output content'
        if ($reply.StatusCode -eq 400 -and $null -ne $LinkCoverage) {
            $LinkCoverage.partial=$true;$LinkCoverage.rejectedRequests++;$LinkCoverage.lastFailure='HTTP 400 reading output content'
            return
        }
        if ($reply.StatusCode -ne 200) {throw "Perception output content failed (HTTP $($reply.StatusCode))."}
        $stream=$reply.PSObject.Properties['RawContentStream']
        [byte[]]$bytes=[byte[]]::new(0)
        if ($stream -and $stream.Value -is [IO.MemoryStream]) {$bytes=$stream.Value.ToArray()}
        elseif ($reply.Content -is [byte[]]) {$bytes=$reply.Content}
        else {$bytes=[Text.Encoding]::UTF8.GetBytes([string]$reply.Content)}
        $contentType=[string]$reply.Headers['Content-Type']
        $receipt=@{outputId=$out.id;contentType=$contentType;contentBase64=[Convert]::ToBase64String($bytes);textAvailable=$false;textUnavailableReason='Non-text content type'}
        $item.outputContents+=$receipt
        $item.markdownOutputs=@($item.markdownOutputs | Where-Object {$_.path -cne $out.id})
        $text=$null
        if ($contentType -match '^(text/|application/(octet-stream|json|yaml)(?:;|$))') {
            $receipt.textUnavailableReason='Binary control characters'
            try {$text=[Text.UTF8Encoding]::new($false,$true).GetString($bytes)} catch [Text.DecoderFallbackException] {
                $receipt.textUnavailableReason='Non-UTF-8 content; original bytes retained'
            }
        }
        if ($null -ne $text -and $text -notmatch '[\x00-\x08\x0B\x0C\x0E-\x1F]') {
            $receipt.textAvailable=$true;$receipt.textUnavailableReason=$null
            $item.markdownOutputs+=@{path=$out.id;content=$text;contentType=$contentType;error=$null}
        }
        Save-SessionCheckpoint $ResultFile $item
    }
    $item.runs=@(foreach ($run in $item.agentRuns) {
        $agent=if ($run['agent'] -is [hashtable]) {$run.agent} else {@{}}
        @{id=$run.id;state=$run['status'];createdAt=$run['createdDateTime'];startedAt=$run['startedDateTime'];completedAt=$run['completedDateTime']
          durationMs=$run['durationInMilliseconds'];agent=@{agentDefinitionName=($agent['definitionName'] ?? $agent['key']);displayName=$agent['displayName']}
          messages=@();messagesTruncated=$true}
    })
    $item.outcomeReportCandidate=(Test-EngineerWorkflow @{displayName=$item.displayName}) -or
        @($item.agentRuns | Where-Object {$_['agent'] -and ($_.agent['definitionName'] ?? $_.agent['key']) -match '(?:^|\.)(DetectionAuthoringAgent|PosturePrioritizationAgent)$'}).Count -gt 0
    $item.outputsCollected=$true;$item.collectionComplete=$true;$item.linkCheckComplete=$true
    $item.contentAsOf=if ($Evidence) {$Evidence.collectedAt} else {[datetimeoffset]::UtcNow.ToString('o')}
    Save-SessionCheckpoint $ResultFile $item
}
$writeCheckpoint=Join-Path $PSScriptRoot 'Write-SyncCheckpoint.ps1'
$listingFailure=@{page=0}
$floor=[datetimeoffset]::UtcNow.AddDays(-7)
if (!$SessionWindow) {$SessionWindow=@{since=$floor;until=$floor.AddDays(7);listed=0;checked=0;undated=0}}
if ($SessionWindow.since -lt $floor) {$SessionWindow.since=$floor}
$query='?$select=id,displayName,status,lastModifiedDateTime'
$listed=if ($UseSavedSessions -or $ContinueSavedListing) {
    if (!$CheckpointDirectory) {throw 'Saved-session recovery requires cached pages.'}
    if ($ContinueSavedListing) {
        $LinkCoverage.partial=$true
        $LinkCoverage.scope='saved-pages'
        $LinkCoverage.lastFailure='Session listing was not retried; additional sessions may be missing beyond the saved pages.'
    }
    $pages=@(Get-ChildItem -LiteralPath $listingDirectory -File -Filter 'page-*.json')
    if (!$pages.Count) {throw 'No saved session pages.'}
    $seen=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    for ($n=1;$n -le $pages.Count;$n++) {
        $page=[IO.File]::ReadAllText((Join-Path $listingDirectory "page-$n.json")) | ConvertFrom-Json -AsHashtable
        if ($page.value -isnot [array]) {throw "Invalid saved page $n."}
        $pastWindow=$false
        foreach ($item in $page.value) {
            if (!$item.id) {throw "Missing session ID on saved page $n."}
            if ($seen.Add($item.id)) {$item}
            if (!$pastWindow -and (Test-SessionBeforeWindow $item)) {$pastWindow=$true}
        }
        if ($hasProgress) {$progressInfo.stage="Loading saved session pages ($n of $($pages.Count))";$progressInfo.records=$seen.Count}
        if ($pastWindow) {break}
    }
} else {Read-GraphCollection 'sessions' $query}
$listed=@($listed | Where-Object {$null -ne $_})
if ($RecoverNonFailedSessions) {
    $LinkCoverage.scope='non-failed-recovery'
    $LinkCoverage.lastFailure='Targeted recovery does not establish a complete failed-session inventory.'
    $LinkCoverage.statusRecovery=@{}
    $discoveryFailures=[Collections.Generic.List[string]]::new()
    $merged=@{}
    foreach ($session in $listed) {$merged[$session.id]=$session}
    foreach ($status in 'succeeded','running','notStarted') {
        $LinkCoverage.statusRecovery[$status]=@{complete=$false;listed=0;failure=$null;pageSizesAttempted=@()}
    }
    foreach ($status in 'succeeded','running','notStarted') {
        if ($hasProgress) {
            $progressInfo.stage="Discovering $status sessions (targeted recovery; failed sessions excluded)"
            $progressInfo.records=0;$progressInfo.requestDetail=$null
        }
        $statusDirectory=[IO.Directory]::CreateDirectory((Join-Path $CheckpointDirectory "recovery-$status")).FullName
        $statusQuery=$query+'&$filter='+[uri]::EscapeDataString("status eq '$status'")+'&$top=15'
        $before=$LinkCoverage.rejectedRequests
        $fresh=[Collections.Generic.List[object]]::new()
        $failure=$null
        try {
            Read-GraphCollection 'sessions' $statusQuery -PageDirectory $statusDirectory -StatusFilter $status |
                ForEach-Object {$fresh.Add($_)}
        } catch {
            if (!$_.Exception.Data['RecoverableCollectionFailure']) {throw}
            $failure=$_.Exception.Message
        }
        if (!$failure -and $before -ne $LinkCoverage.rejectedRequests) {$failure=$LinkCoverage.lastFailure}
        if ($failure) {
            $discoveryFailures.Add("${status}: $failure")
            Write-Warning "Targeted $status listing incomplete: $failure Continuing the other status chains and saved evidence."
        }
        foreach ($session in $fresh) {
            if (!$session.id) {throw 'Missing session identity in status-filtered recovery.'}
            $merged[$session.id]=$session
        }
        $LinkCoverage.statusRecovery[$status].complete=(!$failure)
        $LinkCoverage.statusRecovery[$status].listed=$fresh.Count
        $LinkCoverage.statusRecovery[$status].failure=$failure
    }
    $LinkCoverage.lastFailure=if ($discoveryFailures.Count) {
        "$($discoveryFailures -join ' ') Failed-session inventory also remains incomplete."
    } else {'Targeted recovery does not establish a complete failed-session inventory.'}
    $listed=@($merged.Values)
}
if ($null -ne $Evidence) {
    foreach ($session in $listed) {
        $Evidence.sessions[$session.id]=@{id=$session.id;displayName=$session['displayName'];state=$session['status']
            updatedAt=$session['lastModifiedDateTime'];runs=@();inputs=@();outputs=@();markdownOutputs=@();linkCheckComplete=$false;outputsCollected=$false
            outcomeReportCandidate=(Test-EngineerWorkflow $session)}
    }
}
$scope="$($listed.Count) listed"
if ($listingFailure.page) {$scope+="; incomplete list, page $($listingFailure.page) returned HTTP 400"}
if ($SessionWindow) {
    $SessionWindow.listed=$listed.Count
    $listed=@(foreach ($item in $listed) {
        $stamp=$item['lastModifiedDateTime']
        if (!$stamp) {$SessionWindow.undated++;continue}
        try {$modified=[datetimeoffset]$stamp} catch [System.Management.Automation.RuntimeException] {$SessionWindow.undated++;continue}
        if ($modified -ge $SessionWindow.since -and $modified -le $SessionWindow.until) {$item}
    })
    $scope="$($listed.Count) modified since $($SessionWindow.since.ToString('u')); $scope"
}
$checked=0
$skippedFailed=0
$savedChecks=@{}
if ($ContinueSavedListing) {
    foreach ($file in Get-ChildItem -LiteralPath $CheckpointDirectory -File -Filter 'checked-*.json' | Sort-Object Name) {
        $saved=[IO.File]::ReadAllText($file.FullName) | ConvertFrom-Json -AsHashtable -Depth 50
        if (!$saved.id -or $saved.evidence.id -cne $saved.id) {throw 'Invalid saved Perception session identity.'}
        $savedChecks[$saved.id]=$saved
    }
}
if ($null -ne $LinkCoverage) {$LinkCoverage.skippedFailedSessions=0}
if ($hasProgress) {
    $progressInfo.stage=if ($RecoverNonFailedSessions) {"Checking saved and recovered Perception sessions (0 of $scope)"} elseif ($ContinueSavedListing) {"Checking saved Perception sessions (0 of $scope; no listing requests)"} else {"Collecting full Perception sessions and reports (0 of $scope)"}
    $progressInfo.records=0
}
foreach ($session in $listed) {
    if (!$session.id -or $session.id -in '.','..') {throw 'Invalid Graph session identity.'}
    if ($session['status'] -eq 'failed') {
        # The saved listing already checkpoints this metadata; no per-session request or file is needed.
        $item=@{id=$session.id;displayName=$session['displayName'];state=$session['status'];updatedAt=$session['lastModifiedDateTime']
            listedUpdatedAt=[string]$session['lastModifiedDateTime'];collectionVersion=2;sessionCollected=$false;runMessagesCollected=$false}
        Set-FailedSessionPolicy $item
    } else {
    $resultFile=if ($CheckpointDirectory) {Join-Path $CheckpointDirectory "checked-$checked.json"}
    if ($UseSavedSessions) {$resultFile=Join-Path $CheckpointDirectory "saved-check-$checked.json"}
    if ($ContinueSavedListing -or ($listingDirectory -and $listingDirectory -ne $CheckpointDirectory)) {
        $hash=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes([string]$session.id)))
        $prefix=if ($UseSavedSessions) {'saved-check'} else {'checked'}
        $resultFile=Join-Path $CheckpointDirectory "$prefix-session-$hash.json"
    }
    $item=$null
    $saved=if ($ContinueSavedListing -and $savedChecks.ContainsKey($session.id)) {$savedChecks[$session.id]}
        elseif ($resultFile -and [IO.File]::Exists($resultFile)) {[IO.File]::ReadAllText($resultFile) | ConvertFrom-Json -AsHashtable -Depth 50}
    if ($saved) {
        if ($saved.id -cne $session.id) {throw 'Inconsistent Perception session checkpoint.'}
        if ($saved['evidence'] -is [hashtable] -and
            ((!$ContinueSavedListing -and $listingDirectory -eq $CheckpointDirectory) -or $saved.evidence['listedUpdatedAt'] -ceq [string]$session['lastModifiedDateTime'])) {
            $item=@{}+$saved.evidence
        }
    } elseif (!$ForceRefresh -and $PreviousEvidence -and $PreviousEvidence.ContainsKey($session.id)) {
        $prior=$PreviousEvidence[$session.id]
        if ($session['lastModifiedDateTime'] -and $prior['listedUpdatedAt'] -ceq [string]$session.lastModifiedDateTime -and $prior['collectionComplete']) {
            $item=@{}+$prior;$item.retainedFromPreviousPull=$true
        }
    }
    if (!$item) {$item=@{id=$session.id;displayName=$session['displayName'];state=$session['status'];updatedAt=$session['lastModifiedDateTime']}}
    if ($item['collectionSkippedReason'] -eq 'failed-session' -and $item['listedUpdatedAt'] -cne [string]$session['lastModifiedDateTime']) {
        $item=@{id=$session.id;displayName=$session['displayName'];state=$session['status'];updatedAt=$session['lastModifiedDateTime']}
    }
    if ($item['id'] -cne $session.id) {throw 'Saved Perception evidence has a different session identity.'}
    if ($item['collectionVersion'] -ne 2) {
        $item.inputsCollected=[bool]$item['linkCheckComplete']
        $item.outputMetadataCollected=[bool]$item['outputsCollected']
        $item.outputsCollected=$false;$item.collectionComplete=$false;$item.linkCheckComplete=$false
        $item.sessionCollected=$false;$item.agentRunsCollected=$false
    }
    $item.collectionVersion=2;$item.listedUpdatedAt=[string]$session['lastModifiedDateTime']
    $item.runMessagesCollected=$false
    foreach ($name in 'inputs','outputs','agentRuns','runs','markdownOutputs','outputContents') {
        if (!$item.ContainsKey($name)) {$item[$name]=@()}
        if ($item[$name] -isnot [array]) {throw "Saved Perception evidence has invalid $name data."}
    }
    if ($null -ne $Evidence) {$Evidence.sessions[$session.id]=$item}
    if (!$item['collectionComplete']) {Read-FullSession $item $resultFile}
    }
    if ($null -ne $Evidence) {$Evidence.sessions[$session.id]=$item}
    if ($item['collectionSkippedReason'] -eq 'failed-session') {$skippedFailed++}
    if ($null -ne $LinkCoverage) {$LinkCoverage.skippedFailedSessions=$skippedFailed}
    $checked++
    if ($item['collectionComplete'] -and $null -ne $CheckedIds) {$null=$CheckedIds.Add($session.id)}
    if ($SessionWindow) {$SessionWindow.checked=$CheckedIds.Count}
    if ($hasProgress) {
        $progressInfo.stage=if ($RecoverNonFailedSessions) {"Checking saved and recovered Perception sessions ($checked of $scope; $skippedFailed failed sessions metadata-only)"} elseif ($ContinueSavedListing) {"Checking saved Perception sessions ($checked of $scope; $skippedFailed failed sessions metadata-only; no listing requests)"} else {"Collecting Perception sessions and reports ($checked of $scope; $skippedFailed failed sessions metadata-only)"}
        $progressInfo.records=$checked;$progressInfo.updatedAt=[datetimeoffset]::UtcNow
    }
}
if ($listingFailure.page) {
    $detail="Graph GET sessions page $($listingFailure.page) (HTTP 400); $checked eligible session checks saved. Session list incomplete"
    if ($hasProgress) {$progressInfo.stage='Finishing Perception checks';$progressInfo.requestDetail=$detail}
    throw $detail
}
