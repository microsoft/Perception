#Requires -Version 7.4
[CmdletBinding()]
param(
    [string]$DataDirectory = (Join-Path $PSScriptRoot 'data'),
    [switch]$FullRefresh,
    [switch]$LibraryOnly
)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$apiRoot = 'https://graph.microsoft.com/beta/security/agenticSecurity'
. (Join-Path $PSScriptRoot 'Graph-Authentication.ps1')
. (Join-Path $PSScriptRoot 'Collection-Sync.ps1')
$script:PerceptionCredential = $null
$script:PerceptionTokenExpiry = $null
$script:PerceptionTokenRequest = $null

function Get-PerceptionGraphFailure {
    param([Parameter(Mandatory)][Exception]$Exception)
    $pending = [Collections.Generic.Queue[Exception]]::new()
    $pending.Enqueue($Exception)
    $code = 0
    $retryDelay = 0.0
    $messages = [Collections.Generic.List[string]]::new()
    while ($pending.Count) {
        $current = $pending.Dequeue()
        $messages.Add($current.Message)
        $response = $current.PSObject.Properties['Response']
        $status = $current.PSObject.Properties['StatusCode']
        if ($null -ne $response -and $null -ne $response.Value) {
            $responseStatus = $response.Value.PSObject.Properties['StatusCode']
            if ($null -ne $responseStatus) { $status = $responseStatus }
            $headers = $response.Value.PSObject.Properties['Headers']
            if ($null -ne $headers -and $headers.Value -is [Net.Http.Headers.HttpResponseHeaders]) {
                $retry = $headers.Value.RetryAfter
                if ($null -ne $retry -and $null -ne $retry.Delta) {
                    $retryDelay = [Math]::Max($retryDelay, $retry.Delta.TotalSeconds)
                }
                elseif ($null -ne $retry -and $null -ne $retry.Date) {
                    $retryDelay = [Math]::Max($retryDelay, ($retry.Date - [DateTimeOffset]::UtcNow).TotalSeconds)
                }
            }
        }
        if ($null -ne $status -and $null -ne $status.Value -and [int]$status.Value -gt 0) {
            $code = [int]$status.Value
            if ($code -ne 429 -and $code -lt 500) {
                return @{ StatusCode = $code; RetryDelay = $retryDelay }
            }
        }
        # SDK retry exhaustion aggregates the individual HTTP failures.
        if ($current -is [AggregateException]) {
            foreach ($inner in $current.InnerExceptions) { $pending.Enqueue($inner) }
        }
        elseif ($null -ne $current.InnerException) { $pending.Enqueue($current.InnerException) }
    }
    if ($code -eq 0) {
        # Some SDK retry failures retain HTTP status only in their message.
        foreach ($message in $messages) {
            foreach ($match in [regex]::Matches($message,
                '\bHTTP request failed with status code:\s*(?<status>[A-Za-z]+|[1-5]\d{2})(?=[\s.{(]|$)')) {
                $text = $match.Groups['status'].Value
                $messageCode = 0
                if ($text -match '^[1-5]\d{2}$') { $messageCode = [int]$text }
                elseif ([Enum]::GetNames([Net.HttpStatusCode]) -contains $text) {
                    $messageCode = [int][Net.HttpStatusCode]$text
                }
                if ($messageCode -gt 0) {
                    $code = $messageCode
                    if ($code -ne 429 -and $code -lt 500) {
                        return @{ StatusCode = $code; RetryDelay = $retryDelay }
                    }
                }
            }
        }
    }
    return @{ StatusCode = $code; RetryDelay = $retryDelay }
}

function Invoke-PerceptionGet {
    param([Parameter(Mandatory)][string]$Uri)
    $target = [uri]$Uri
    if ($target.Scheme -ne 'https' -or $target.Host -ne 'graph.microsoft.com' -or
        $target.Port -ne 443 -or -not $target.AbsolutePath.StartsWith('/beta/security/agenticSecurity/')) {
        throw "Unexpected Graph URL: $Uri"
    }
    for ($attempt = 0; $attempt -le 4; $attempt++) {
        try {
            Update-PerceptionAccessToken
            return Invoke-MgGraphRequest -Method GET -Uri $Uri -OutputType Hashtable
        }
        catch {
            $failure = Get-PerceptionGraphFailure -Exception $_.Exception
            $code = $failure.StatusCode
            if ($attempt -eq 4 -or ($code -ne 429 -and $code -lt 500)) {
                $statusText = if ($code) { " (HTTP $code)" } else { '' }
                throw [InvalidOperationException]::new(
                    "Graph GET failed for $Uri$statusText after $($attempt + 1) collector attempt(s). $($_.Exception.Message)",
                    $_.Exception)
            }
            $delay = [Math]::Max([Math]::Pow(2, $attempt + 1), $failure.RetryDelay)
            Write-Warning "Graph HTTP $code for $Uri; collector retry $($attempt + 1)/4 in $delay seconds (after SDK retries)."
            Start-Sleep -Seconds $delay
        }
    }
}
function Get-PerceptionCollection {
    param([Parameter(Mandatory)][string]$Uri)
    $seen = [Collections.Generic.HashSet[string]]::new()
    while ($Uri) {
        if (-not $seen.Add($Uri)) { throw 'Graph returned a repeated pagination link.' }
        $page = Invoke-PerceptionGet -Uri $Uri
        if (-not $page.ContainsKey('value') -or $page.value -isnot [array]) {
            throw "Invalid Graph collection response for $Uri"
        }
        foreach ($item in $page.value) { $item }
        $Uri = [string]$page['@odata.nextLink']
    }
}
function Get-PerceptionSessionDetails {
    param([Parameter(Mandatory)][string]$SessionId)
    $id = [uri]::EscapeDataString($SessionId)
    $sessionUri = "$apiRoot/sessions/$id"
    $resource = 'playbookDefinition'
    try {
        $definition = Invoke-PerceptionGet -Uri "$sessionUri/playbookDefinition"
        $resource = 'agentRuns'
        $runs = @(Get-PerceptionCollection -Uri "$sessionUri/agentRuns")
        return @{ unavailable = $false; playbookDefinition = $definition; agentRuns = $runs }
    }
    catch {
        if ((Get-PerceptionGraphFailure -Exception $_.Exception).StatusCode -ne 404) { throw }
        $parent = $null
        try {
            $parent = Invoke-PerceptionGet -Uri $sessionUri
            if ($parent -isnot [Collections.IDictionary] -or [string]$parent['id'] -ne $SessionId) {
                throw "Invalid Graph session response for $sessionUri"
            }
        }
        catch {
            if ((Get-PerceptionGraphFailure -Exception $_.Exception).StatusCode -ne 404) { throw }
        }
        return @{ unavailable = $true; missingResource = $resource; parent = $parent }
    }
}
function Write-PerceptionJson {
    param([string]$Path, [object]$Value)
    $temporary = "$Path.$([guid]::NewGuid().ToString('N')).tmp"
    try {
        $Value | ConvertTo-Json -Depth 60 | Set-Content -LiteralPath $temporary -Encoding utf8
        [IO.File]::Move($temporary, $Path, $true)
    }
    finally { if (Test-Path -LiteralPath $temporary) { Remove-Item -LiteralPath $temporary } }
}
function Invoke-PerceptionCollection {
    param([switch]$ForceFullRefresh)
    $null = New-Item -Path $DataDirectory -ItemType Directory -Force
    $lock = $null
    try {
        try { $lock = [IO.File]::Open((Join-Path $DataDirectory 'collection.lock'), 'OpenOrCreate', 'ReadWrite', 'None') }
        catch [IO.IOException] { throw 'Another data pull is already running.' }
        $statePath = Join-Path $DataDirectory 'state.json'
        $storePath = Join-Path $DataDirectory 'store.json'
        $started = [DateTimeOffset]::UtcNow.ToString('o')
        Write-PerceptionJson $statePath @{ running = $true; started = $started; error = $null }
        $skipped = [Collections.Generic.List[object]]::new()
        try {
            $hasStore = Test-Path -LiteralPath $storePath
            $config = Get-PerceptionCollectionConfig -Directory $DataDirectory -HasStore $hasStore
            $old = if ($hasStore) {
                $jsonOptions = @{ AsHashtable = $true }
                if ((Get-Command ConvertFrom-Json).Parameters.ContainsKey('DateKind')) { $jsonOptions.DateKind = 'String' }
                Get-Content -LiteralPath $storePath -Raw | ConvertFrom-Json @jsonOptions
            } else { @{ sessions = @() } }
            Import-Module Microsoft.Graph.Authentication -MinimumVersion 2.41.2 -ErrorAction Stop
            $context = Initialize-PerceptionGraphAuthentication -DataDirectory $DataDirectory
            $scope = "$($context.TenantId)|$($context.Account)|$($context.ClientId)"
            if ($old.ContainsKey('scope') -and $old.scope -ne $scope) {
                throw 'The cached tenant/account/application changed. Use a separate data folder rather than combining identities.'
            }
            $now = [DateTimeOffset]::UtcNow
            $previousSync = if ($old.ContainsKey('sync')) { $old.sync } else { @{} }
            $settingsChanged = if ($previousSync.Count) {
                $previousSync.historyMode -ne $config.historyMode -or
                    [string]$previousSync.startDate -ne [string]$config.startDate
            } else { $config.historyMode -ne 'all' }
            $cutoff = if (-not $settingsChanged -and $previousSync.ContainsKey('historyStartDateTime')) {
                Get-PerceptionTimestamp $previousSync.historyStartDateTime
            } else {
                switch ($config.historyMode) {
                    '30days' { $now.AddDays(-30) }
                    '90days' { $now.AddDays(-90) }
                    'custom' { Get-PerceptionTimestamp "$($config.startDate)T00:00:00Z" }
                    default { $null }
                }
            }
            # Version 1 stores were complete detail refreshes, so their last success is a valid baseline.
            $lastFull = if ($previousSync.ContainsKey('lastFullReconciliationDateTime')) {
                Get-PerceptionTimestamp $previousSync.lastFullReconciliationDateTime
            } elseif ($old.ContainsKey('lastSuccess')) { Get-PerceptionTimestamp $old.lastSuccess } else { $null }
            $full = $ForceFullRefresh -or -not $hasStore -or $settingsChanged -or
                $previousSync['fullReconciliationPending'] -or $null -eq $lastFull -or $now -ge $lastFull.AddDays(7)
            $merged = @{}
            foreach ($session in @($old.sessions)) { $merged[[string]$session.id] = $session }
            $listed = @{}
            foreach ($session in @(Get-PerceptionCollection -Uri "$apiRoot/sessions")) {
                if (-not $session.id) { throw 'Graph returned a session without an ID.' }
                $listed[[string]$session.id] = $session
            }
            $stats = @{
                listedSessions = $listed.Count; newSessions = 0; refreshedSessions = 0
                reusedSessions = 0; outsideWindow = 0; undatedIncluded = 0
                fullReconciliation = [bool]$full; reasons = @{}; skippedSessions = 0; skippedItems = @()
            }
            $completed = 0
            $processed = 0
            foreach ($session in $listed.Values) {
                $key = [string]$session.id
                $previous = if ($merged.ContainsKey($key)) { $merged[$key] } else { $null }
                $created = Get-PerceptionTimestamp $session['createdDateTime']
                if ($null -eq $previous -and $null -ne $cutoff -and $null -ne $created -and $created -lt $cutoff) {
                    $stats.outsideWindow++
                    continue
                }
                if ($null -eq $created) { $stats.undatedIncluded++ }
                $reason = Get-PerceptionRefreshReason -Current $session -Previous $previous -Full $full
                if (-not $stats.reasons.ContainsKey($reason)) { $stats.reasons[$reason] = 0 }
                $stats.reasons[$reason]++
                if ($reason -eq 'new') { $stats.newSessions++ }
                if ($reason -eq 'unchanged') {
                    $session['playbookDefinition'] = $previous.playbookDefinition
                    $session['agentRuns'] = $previous.agentRuns
                    $session['detailsObservedDateTime'] = if ($previous.Contains('detailsObservedDateTime')) {
                        $previous.detailsObservedDateTime
                    } else { $previous['lastObservedDateTime'] }
                    $stats.reusedSessions++
                    $completed++
                    $session['lastObservedDateTime'] = [DateTimeOffset]::UtcNow.ToString('o')
                    $merged[$key] = $session
                } else {
                    $details = Get-PerceptionSessionDetails -SessionId $key
                    $observed = [DateTimeOffset]::UtcNow.ToString('o')
                    if ($details.unavailable) {
                        $issue = @{
                            sessionId = $key; displayName = [string]$session['displayName']; statusCode = 404
                            resource = $details.missingResource; sessionUnavailable = ($null -eq $details.parent)
                            retainedCachedData = ($null -ne $previous); lastCheckedDateTime = $observed
                        }
                        $skipped.Add($issue)
                        if ($issue.sessionUnavailable) {
                            if ($null -ne $previous) { $previous['collectionIssue'] = $issue }
                        } else {
                            $session = $details.parent
                            $session['playbookDefinition'] = if ($null -ne $previous) { $previous['playbookDefinition'] } else { $null }
                            $session['agentRuns'] = @()
                            if ($null -ne $previous -and $null -ne $previous['agentRuns']) {
                                $session['agentRuns'] = @($previous['agentRuns'])
                            }
                            $session['detailsObservedDateTime'] = if ($null -ne $previous) {
                                if ($previous.Contains('detailsObservedDateTime')) { $previous.detailsObservedDateTime }
                                else { $previous['lastObservedDateTime'] }
                            } else { $null }
                            $session['lastObservedDateTime'] = $observed
                            $session['collectionIssue'] = $issue
                            $merged[$key] = $session
                        }
                        $availability = if ($issue.sessionUnavailable) { 'parent session is also unavailable' } else { 'parent session still exists' }
                        Write-Warning "Skipped session '$key': HTTP 404 for $($issue.resource); $availability. Cached data retained: $($issue.retainedCachedData)."
                    } else {
                        $session['playbookDefinition'] = $details.playbookDefinition
                        $session['agentRuns'] = $details.agentRuns
                        $session['detailsObservedDateTime'] = $observed
                        $session['lastObservedDateTime'] = $observed
                        $merged[$key] = $session
                        $stats.refreshedSessions++
                        $completed++
                    }
                }
                $processed++
                Write-PerceptionJson $statePath @{
                    running = $true; started = $started; error = $null
                    skippedItems = @($skipped.ToArray())
                    progress = @{ processed = $processed; listed = $listed.Count; refreshed = $stats.refreshedSessions; reused = $stats.reusedSessions; skipped = $skipped.Count }
                }
            }
            $finished = [DateTimeOffset]::UtcNow.ToString('o')
            $stats.skippedSessions = $skipped.Count
            $stats.skippedItems = @($skipped.ToArray())
            $stats.outcome = if ($skipped.Count) { 'completedWithWarnings' } else { 'completed' }
            $stats.fullReconciliationCompleted = [bool]($full -and $skipped.Count -eq 0)
            $lastSuccess = if ($skipped.Count -eq 0) { $finished } else { $old['lastSuccess'] }
            $sync = @{
                historyMode = $config.historyMode; startDate = [string]$config.startDate
                historyStartDateTime = $(if ($null -ne $cutoff) { $cutoff.ToString('o') } else { $null })
                lastFullReconciliationDateTime = $(if ($stats.fullReconciliationCompleted) { $finished } elseif ($null -ne $lastFull) { $lastFull.ToString('o') } else { $null })
                fullReconciliationPending = [bool]($full -and $skipped.Count -gt 0)
                lastSuccessfulScanDateTime = $lastSuccess; lastScan = $stats
            }
            Write-PerceptionJson $storePath @{
                schemaVersion = 2; source = 'live'; scope = $scope; sync = $sync
                lastSuccess = $lastSuccess; lastSaved = $finished; collectedCount = $completed; sessions = @($merged.Values)
            }
            Write-PerceptionJson $statePath @{
                running = $false; started = $started; finished = $finished; error = $null
                outcome = $stats.outcome; stats = $stats; skippedItems = $stats.skippedItems
            }
            Write-Output (
                "Scanned $($listed.Count) sessions; fetched $($stats.refreshedSessions) details " +
                "($($stats.newSessions) new); reused $($stats.reusedSessions); " +
                "skipped $($stats.skippedSessions); outside initial range $($stats.outsideWindow); retained $($merged.Count). " +
                "Outcome: $($stats.outcome). Full reconciliation completed: $($stats.fullReconciliationCompleted)."
            )
        }
        catch {
            Write-PerceptionJson $statePath @{
                running = $false; started = $started; finished = [DateTimeOffset]::UtcNow.ToString('o')
                error = $_.Exception.Message; skippedItems = @($skipped.ToArray())
            }
            throw
        }
    }
    finally { if ($null -ne $lock) { $lock.Dispose() } }
}
if (-not $LibraryOnly) { Invoke-PerceptionCollection -ForceFullRefresh:$FullRefresh }
