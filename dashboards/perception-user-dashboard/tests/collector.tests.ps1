#Requires -Version 7.4
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$testRoot = Join-Path ([IO.Path]::GetTempPath()) "perception-dashboard-test-$([guid]::NewGuid().ToString('N'))"
try {
    . (Join-Path $PSScriptRoot '..\Collect-PerceptionData.ps1') -DataDirectory $testRoot -LibraryOnly
    $null = New-Item -Path $testRoot -ItemType Directory
    Write-PerceptionJson (Join-Path $testRoot 'collection-config.json') @{ historyMode = 'all'; startDate = ''; reconciliationDays = 7 }
    function Import-Module { param($Name, $MinimumVersion, $ErrorAction) }
    function Get-MgContext {
        @{ TenantId = 'test-tenant'; Account = 'test-account'; ClientId = 'test-app'
            AuthType = 'Delegated'; Scopes = @('Perception.Read.All') }
    }
    $script:phase = 1
    $script:calls = [Collections.Generic.List[string]]::new()
    $script:httpFailures = @{}
    $script:extraSessionIds = @()
    $script:partialBundle = $false
    $script:partialRuns = $false
    function Invoke-MgGraphRequest {
        param($Method, $Uri, $OutputType)
        if ($Method -ne 'GET') { throw 'Collector must never write to Graph.' }
        $script:calls.Add($Uri)
        if ($script:phase -eq 3) { throw 'Simulated authentication failure' }
        if ($script:httpFailures.ContainsKey($Uri)) {
            throw [Net.Http.HttpRequestException]::new(
                'Simulated HTTP failure', $null, [Net.HttpStatusCode]($script:httpFailures[$Uri]))
        }
        if ($Uri -match '/sessions/(s\d+)$') {
            return @{ id = $Matches[1]; displayName = 'Still visible'; status = 'succeeded' }
        }
        if ($script:partialBundle -and $Uri -like '*/s2/playbookDefinition') {
            return @{ id = 'must-not-replace-cached-definition' }
        }
        if ($script:partialRuns -and $Uri -like '*/s3/agentRuns') {
            return @{ value = @(@{ id = 'must-not-save-partial-run'; status = 'running' })
                '@odata.nextLink' = 'https://graph.microsoft.com/beta/security/agenticSecurity/sessions/s3/agentRuns?opaque=missing-page' }
        }
        switch -Wildcard ($Uri) {
            '*/sessions' { @{
                value = @(@{ id = 's1'; status = $(if ($script:phase -eq 1) { 'running' } else { 'succeeded' }) }) +
                    @(foreach ($extraId in $script:extraSessionIds) { @{ id = $extraId; status = 'succeeded' } })
                '@odata.nextLink' = 'https://graph.microsoft.com/beta/security/agenticSecurity/sessions?opaque=keep%2Bexact'
            }; break }
            '*?opaque=keep%2Bexact' { @{ value = @(@{ id = 's2'; status = 'succeeded' }) }; break }
            '*/playbookDefinition' { @{ id = 'p'; displayName = 'Test playbook' }; break }
            '*/agentRuns' { @{ value = @(@{ id = 'r'; status = 'succeeded'; agent = @{ definitionName = 'Test.Agent' } }) }; break }
            default { throw "Unexpected request: $Uri" }
        }
    }
    Invoke-PerceptionCollection
    $script:phase = 2
    Invoke-PerceptionCollection
    $store = Get-Content (Join-Path $testRoot 'store.json') -Raw | ConvertFrom-Json
    if (@($store.sessions).Count -ne 2) { throw 'Repeat pulls duplicated sessions.' }
    if (($store.sessions | Where-Object id -EQ 's1').status -ne 'succeeded') { throw 'Status was not refreshed.' }
    if (-not $script:calls.Contains('https://graph.microsoft.com/beta/security/agenticSecurity/sessions?opaque=keep%2Bexact')) { throw 'Next link changed.' }
    $before = Get-Content (Join-Path $testRoot 'store.json') -Raw
    $script:phase = 3
    try { Invoke-PerceptionCollection; throw 'Expected failure was not raised.' }
    catch { if ($_.Exception.Message -notmatch 'Simulated authentication failure') { throw } }
    if ((Get-Content (Join-Path $testRoot 'store.json') -Raw) -ne $before) { throw 'Failed collection overwrote good data.' }
    $state = Get-Content (Join-Path $testRoot 'state.json') -Raw | ConvertFrom-Json
    if ($state.running -or -not $state.error) { throw 'Collection failure was not recorded.' }
    try { Invoke-PerceptionGet -Uri 'https://example.com/beta/security/agenticSecurity/sessions'; throw 'Expected URL rejection.' }
    catch { if ($_.Exception.Message -notmatch 'Unexpected Graph URL') { throw } }

    function Read-CollectorStore { Get-Content (Join-Path $testRoot 'store.json') -Raw | ConvertFrom-Json -AsHashtable }
    $script:phase = 2
    $baseline404 = Read-CollectorStore
    $cached1 = $baseline404.sessions | Where-Object id -EQ s1
    $cached2 = $baseline404.sessions | Where-Object id -EQ s2
    $script:extraSessionIds = @('s3', 's4')
    $script:partialBundle = $true
    $script:partialRuns = $true
    $root = 'https://graph.microsoft.com/beta/security/agenticSecurity'
    $script:httpFailures = @{
        "$root/sessions/s1/playbookDefinition" = 404; "$root/sessions/s1" = 404
        "$root/sessions/s2/agentRuns" = 404
        "$root/sessions/s3/agentRuns?opaque=missing-page" = 404
    }
    Invoke-PerceptionCollection -ForceFullRefresh
    $partial = Read-CollectorStore
    $state = Get-Content (Join-Path $testRoot 'state.json') -Raw | ConvertFrom-Json -AsHashtable
    if ($state.error -or $state.outcome -ne 'completedWithWarnings' -or
        $state.skippedItems.Count -ne 3 -or $partial.sync.lastScan.skippedSessions -ne 3 -or
        $partial.collectedCount -ne 1 -or $partial.sessions.Count -ne 4) {
        throw '404 sessions stopped the pull, hid the skips, or prevented a healthy session from being collected.'
    }
    if ($partial.lastSuccess -ne $baseline404.lastSuccess -or
        $partial.sync.lastFullReconciliationDateTime -ne $baseline404.sync.lastFullReconciliationDateTime -or
        -not $partial.sync.fullReconciliationPending -or $partial.sync.lastScan.fullReconciliationCompleted) {
        throw 'Warning-only pull advanced a complete-scan/reconciliation checkpoint.'
    }
    $missingParent = $partial.sessions | Where-Object id -EQ s1
    $missingDetails = $partial.sessions | Where-Object id -EQ s2
    $newIncomplete = $partial.sessions | Where-Object id -EQ s3
    if (-not $missingParent.collectionIssue.sessionUnavailable -or
        $missingParent.lastObservedDateTime -ne $cached1.lastObservedDateTime -or
        $missingDetails.collectionIssue.sessionUnavailable -or
        $missingDetails.detailsObservedDateTime -ne $cached2.detailsObservedDateTime -or
        $missingDetails.playbookDefinition.id -ne $cached2.playbookDefinition.id -or
        $missingDetails.agentRuns[0].id -ne $cached2.agentRuns[0].id) {
        throw 'A missing parent or detail overwrote cached observations or a coherent detail bundle.'
    }
    if ($newIncomplete.playbookDefinition -or $newIncomplete.agentRuns.Count -ne 0 -or
        $newIncomplete.detailsObservedDateTime -or $newIncomplete.collectionIssue.retainedCachedData -or
        $newIncomplete.collectionIssue.resource -ne 'agentRuns') {
        throw 'A failed later agent-run page was saved as complete details.'
    }
    $script:delays = [Collections.Generic.List[double]]::new()
    function Start-Sleep { param([double]$Seconds) $script:delays.Add($Seconds) }
    $script:partialRuns = $false
    $script:partialBundle = $false
    foreach ($case in @(
        @{ Failures = @{ "$root/sessions" = 404 }; Code = 404 },
        @{ Failures = @{ "$root/sessions/s1/playbookDefinition" = 401 }; Code = 401 },
        @{ Failures = @{ "$root/sessions/s1/playbookDefinition" = 403 }; Code = 403 },
        @{ Failures = @{ "$root/sessions/s1/playbookDefinition" = 404; "$root/sessions/s1" = 403 }; Code = 403 },
        @{ Failures = @{ "$root/sessions/s1/playbookDefinition" = 504 }; Code = 504 }
    )) {
        $script:httpFailures = $case.Failures
        $before = Get-Content (Join-Path $testRoot 'store.json') -Raw
        try { Invoke-PerceptionCollection -ForceFullRefresh; throw 'Expected fatal HTTP failure.' }
        catch { if ($_.Exception.Message -notlike "*HTTP $($case.Code)*") { throw } }
        if ((Get-Content (Join-Path $testRoot 'store.json') -Raw) -ne $before) {
            throw 'A list, authentication, permission, or persistent service error overwrote the saved store.'
        }
    }
    $script:httpFailures = @{}; $script:partialRuns = $false; $script:partialBundle = $false
    Invoke-PerceptionCollection
    $recovered = Read-CollectorStore
    if (-not $recovered.sync.lastScan.fullReconciliationCompleted -or $recovered.sync.fullReconciliationPending -or
        $recovered.sync.lastScan.skippedSessions -ne 0 -or $recovered.lastSuccess -ne $recovered.lastSaved -or
        @($recovered.sessions | Where-Object { $_.ContainsKey('collectionIssue') }).Count) {
        throw 'A later complete pull did not retry skipped details, clear warnings, and finish reconciliation.'
    }
    Remove-Item -LiteralPath (Join-Path $testRoot 'store.json')
    foreach ($id in @('s1', 's2', 's3', 's4')) {
        $script:httpFailures["$root/sessions/$id/playbookDefinition"] = 404
        $script:httpFailures["$root/sessions/$id"] = 404
    }
    Invoke-PerceptionCollection
    $empty = Read-CollectorStore
    if ($empty.lastSuccess -or $empty.sync.lastFullReconciliationDateTime -or $empty.sessions.Count -ne 0 -or
        $empty.sync.lastScan.skippedSessions -ne 4 -or -not $empty.sync.fullReconciliationPending) {
        throw 'First pull with every session unavailable fabricated a successful baseline or retained nonexistent new sessions.'
    }
    $script:httpFailures = @{}
    Invoke-PerceptionCollection
    if ((Read-CollectorStore).sync.lastScan.skippedSessions -ne 0) { throw 'First-pull warnings did not recover.' }

    $script:retryCalls = 0
    $script:retryErrors = @()
    $script:delays = [Collections.Generic.List[double]]::new()
    function Start-Sleep { param([double]$Seconds) $script:delays.Add($Seconds) }
    function Invoke-MgGraphRequest {
        param($Method, $Uri, $OutputType)
        $script:retryCalls++
        if ($script:retryCalls -le $script:retryErrors.Count) {
            throw $script:retryErrors[$script:retryCalls - 1]
        }
        return @{ value = @() }
    }
    $gateway = [Net.Http.HttpRequestException]::new(
        'GatewayTimeout', $null, [Net.HttpStatusCode]::GatewayTimeout)
    $aggregate = [AggregateException]::new(
        'Too many retries performed.', [Exception[]]@($gateway, $gateway, $gateway, $gateway))
    $script:retryErrors = @([InvalidOperationException]::new('SDK failure', $aggregate))
    $null = Invoke-PerceptionGet -Uri 'https://graph.microsoft.com/beta/security/agenticSecurity/sessions'
    if ($script:retryCalls -ne 2 -or $script:delays.Count -ne 1 -or $script:delays[0] -ne 2) {
        throw 'Wrapped aggregate GatewayTimeout was not retried.'
    }
    $sdkGatewayMessage = 'HTTP request failed with status code: GatewayTimeout.{"error":{"code":"UnknownError","message":"","innerError":{"date":"2026-12-07T21:17:24","request-id":"fixture-request-id"}}}'
    $messageOnlyAggregate = [AggregateException]::new(
        'Too many retries performed. More than 3 retries encountered while sending the request.',
        [Exception[]]@(
            [Net.Http.HttpRequestException]::new($sdkGatewayMessage),
            [Net.Http.HttpRequestException]::new($sdkGatewayMessage),
            [Net.Http.HttpRequestException]::new($sdkGatewayMessage),
            [Net.Http.HttpRequestException]::new($sdkGatewayMessage)
        ))
    foreach ($sdkError in @($messageOnlyAggregate, [Exception]::new($messageOnlyAggregate.Message))) {
        $script:retryCalls = 0; $script:delays.Clear()
        $script:retryErrors = @($sdkError)
        $null = Invoke-PerceptionGet -Uri 'https://graph.microsoft.com/beta/security/agenticSecurity/sessions'
        if ($script:retryCalls -ne 2 -or $script:delays.Count -ne 1 -or $script:delays[0] -ne 2) {
            throw 'SDK message-only GatewayTimeout was not retried.'
        }
    }
    $structuredForbidden = [Net.Http.HttpRequestException]::new(
        $sdkGatewayMessage, $null, [Net.HttpStatusCode]::Forbidden)
    if ((Get-PerceptionGraphFailure -Exception $structuredForbidden).StatusCode -ne 403) {
        throw 'Message fallback overrode a structured HTTP status.'
    }
    $numericFailure = [Exception]::new('HTTP request failed with status code: 503 (Service Unavailable).')
    if ((Get-PerceptionGraphFailure -Exception $numericFailure).StatusCode -ne 503) {
        throw 'Numeric SDK status was not recognized.'
    }
    $mixedFailure = [Exception]::new("$sdkGatewayMessage (HTTP request failed with status code: Forbidden.)")
    if ((Get-PerceptionGraphFailure -Exception $mixedFailure).StatusCode -ne 403) {
        throw 'Message-only non-transient failure was hidden by a transient error.'
    }
    $response = [Net.Http.HttpResponseMessage]::new([Net.HttpStatusCode]::TooManyRequests)
    try {
        $response.Headers.RetryAfter = [Net.Http.Headers.RetryConditionHeaderValue]::new([TimeSpan]::FromSeconds(60))
        $throttled = [Exception]::new('Throttled')
        $throttled | Add-Member -NotePropertyName Response -NotePropertyValue $response
        $script:retryCalls = 0; $script:delays.Clear()
        $script:retryErrors = @([AggregateException]::new('SDK retries exhausted', $throttled))
        $null = Invoke-PerceptionGet -Uri 'https://graph.microsoft.com/beta/security/agenticSecurity/sessions'
        if ($script:retryCalls -ne 2 -or $script:delays[0] -ne 60) { throw 'Nested Retry-After was ignored.' }
        $response.Headers.RetryAfter = [Net.Http.Headers.RetryConditionHeaderValue]::new([DateTimeOffset]::UtcNow.AddMinutes(2))
        $failure = Get-PerceptionGraphFailure -Exception $script:retryErrors[0]
        if ($failure.RetryDelay -lt 110 -or $failure.RetryDelay -gt 120) { throw 'Retry-After date was ignored.' }
    }
    finally { $response.Dispose() }
    $detailUri = 'https://graph.microsoft.com/beta/security/agenticSecurity/sessions/s1/agentRuns'
    $script:retryCalls = 0; $script:delays.Clear()
    $script:retryErrors = @($messageOnlyAggregate, $messageOnlyAggregate, $messageOnlyAggregate, $messageOnlyAggregate, $messageOnlyAggregate)
    try { $null = Invoke-PerceptionGet -Uri $detailUri; throw 'Expected retry exhaustion.' }
    catch {
        if ($_.Exception.Message -notlike "*$detailUri*HTTP 504*after 5 collector attempt(s)*Too many retries*") { throw }
        if ($_.Exception.InnerException -isnot [AggregateException] -or
            $_.Exception.Message -notlike '*fixture-request-id*') { throw 'Original SDK error was lost.' }
    }
    if ($script:retryCalls -ne 5 -or ($script:delays -join ',') -ne '2,4,8,16') { throw 'Retries were not bounded.' }
    foreach ($errorToTest in @(
        [Net.Http.HttpRequestException]::new('Forbidden', $null, [Net.HttpStatusCode]::Forbidden),
        [Exception]::new('Authentication failed'),
        [Exception]::new('HTTP request failed with status code: Forbidden.'),
        [Exception]::new('HTTP request failed with status code: NotAStatus.'),
        [Exception]::new('Authentication failed; GatewayTimeout is not an HTTP status here.')
    )) {
        $script:retryCalls = 0; $script:delays.Clear()
        $script:retryErrors = @([AggregateException]::new('SDK failure', $errorToTest))
        try { $null = Invoke-PerceptionGet -Uri $detailUri; throw 'Expected non-retryable failure.' }
        catch { if ($_.Exception.Message -notlike "*$detailUri*SDK failure*") { throw } }
        if ($script:retryCalls -ne 1 -or $script:delays.Count) { throw 'Non-transient error was retried.' }
    }
    Write-Output 'PASS: pagination, read-only calls, deduplication, refresh, atomic failure, 404 skip reporting/cache retention/recovery, fatal non-404 errors, URL validation, nested SDK errors, Retry-After, bounded retries, failure context.'
}
finally {
    if (Test-Path -LiteralPath $testRoot) { Remove-Item -LiteralPath $testRoot -Recurse -Force }
}
