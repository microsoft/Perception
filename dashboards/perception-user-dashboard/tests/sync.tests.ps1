#Requires -Version 7.4
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$testRoot = Join-Path ([IO.Path]::GetTempPath()) "perception-sync-test-$([guid]::NewGuid().ToString('N'))"
try {
    . (Join-Path $PSScriptRoot '..\Collect-PerceptionData.ps1') -DataDirectory $testRoot -LibraryOnly
    $prior = @{
        status = 'succeeded'; lastModifiedDateTime = '2020-01-01T00:00:00Z'
        initiatedBy = @{ user = @{ id = 'u'; displayName = 'Fixture' } }
        playbookDefinition = @{ id = 'p' }; agentRuns = @(@{ status = 'succeeded' })
    }
    $same = $prior.Clone()
    $same.initiatedBy = @{ user = @{ displayName = 'Fixture'; id = 'u' } }
    $same.lastModifiedDateTime = [datetime]::Parse('2020-01-01T00:00:00Z').ToUniversalTime()
    if ((Get-PerceptionRefreshReason $same $prior $false) -ne 'unchanged') { throw 'Equivalent metadata was not reused.' }
    $stale = $prior.Clone(); $stale.collectionIssue = @{ statusCode = 404 }
    if ((Get-PerceptionRefreshReason $same $stale $false) -ne 'incomplete') { throw 'Skipped details were incorrectly reused.' }
    $changed = $prior.Clone(); $changed.status = 'failed'
    if ((Get-PerceptionRefreshReason $changed $prior $false) -ne 'changed') { throw 'Lifecycle change without timestamp movement was missed.' }
    $unversioned = $prior.Clone(); $unversioned.Remove('lastModifiedDateTime')
    if ((Get-PerceptionRefreshReason $unversioned $prior $false) -ne 'unversioned') { throw 'Missing version was incorrectly trusted.' }
    $unfinishedChild = $prior.Clone(); $unfinishedChild.agentRuns = @(@{ status = 'running' })
    if ((Get-PerceptionRefreshReason $prior $unfinishedChild $false) -ne 'active') { throw 'Unfinished child under a completed session was skipped.' }
    function Import-Module { param($Name, $MinimumVersion, $ErrorAction) }
    function Get-MgContext {
        @{ TenantId = 'test-tenant'; Account = 'test-account'; ClientId = 'test-app'
            AuthType = 'Delegated'; Scopes = @('Perception.Read.All') }
    }
    $script:detailCalls = [Collections.Generic.List[string]]::new()
    $script:pageCalls = 0
    $script:failDetails = $false
    $script:headers = @(
        @{ id = 'complete'; createdDateTime = '2020-01-01T00:00:00Z'; lastModifiedDateTime = '2020-01-01T01:00:00Z'; status = 'succeeded' },
        @{ id = 'active'; createdDateTime = '2020-01-01T00:00:00Z'; lastModifiedDateTime = '2020-01-01T00:00:00Z'; status = 'running' }
    )
    function Invoke-MgGraphRequest {
        param($Method, $Uri, $OutputType)
        if ($Method -ne 'GET') { throw 'Unexpected write.' }
        if ($Uri -like '*/sessions') {
            $script:pageCalls++
            return @{ value = @(); '@odata.nextLink' = 'https://graph.microsoft.com/beta/security/agenticSecurity/sessions?next=opaque%2B1' }
        }
        if ($Uri -like '*?next=opaque%2B1') {
            $script:pageCalls++
            $copies = @(foreach ($header in $script:headers) {
                $copy = @{}; foreach ($key in $header.Keys) { $copy[$key] = $header[$key] }; $copy
            })
            return @{ value = $copies }
        }
        $script:detailCalls.Add($Uri)
        if ($script:failDetails) { throw 'Simulated detail failure' }
        if ($Uri -like '*/playbookDefinition') { return @{ id = 'p'; displayName = 'Test' } }
        if ($Uri -like '*/agentRuns') { return @{ value = @(@{ id = 'r'; status = 'succeeded'; agent = @{ definitionName = 'A' } }) } }
        throw "Unexpected URI $Uri"
    }
    function Read-Store { Get-Content (Join-Path $testRoot 'store.json') -Raw | ConvertFrom-Json -AsHashtable }
    try { Invoke-PerceptionCollection; throw 'Expected initial scope prompt.' }
    catch { if ($_.Exception.Message -notmatch 'Choose and save the initial history range') { throw } }
    Write-PerceptionJson (Join-Path $testRoot 'collection-config.json') @{ historyMode = 'all'; startDate = ''; reconciliationDays = 7 }
    Invoke-PerceptionCollection
    if ($script:detailCalls.Count -ne 4 -or $script:pageCalls -ne 2) { throw 'Initial import did not fetch all pages/details.' }
    $baseline = Read-Store
    if (-not $baseline.sync.lastScan.fullReconciliation) { throw 'Initial baseline not marked complete.' }
    $legacy = $baseline.Clone(); $legacy.Remove('sync'); $legacy.schemaVersion = 1
    Write-PerceptionJson (Join-Path $testRoot 'store.json') $legacy
    $script:detailCalls.Clear()
    Invoke-PerceptionCollection
    $store = Read-Store
    if ($script:detailCalls.Count -ne 2 -or $store.sync.lastScan.reusedSessions -ne 1) { throw 'Unchanged completed session was not reused, or active session was skipped.' }
    $oldDetailsTime = ($baseline.sessions | Where-Object id -EQ complete).detailsObservedDateTime
    if (($store.sessions | Where-Object id -EQ complete).detailsObservedDateTime -ne $oldDetailsTime) { throw 'Reused detail age was overwritten.' }
    # A late-arriving session predating the watermark must still be found.
    $script:headers += @{ id = 'late'; createdDateTime = '2019-01-01T00:00:00Z'; lastModifiedDateTime = '2019-01-01T01:00:00Z'; status = 'succeeded' }
    $script:headers[0].lastModifiedDateTime = '2020-01-02T00:00:00Z'
    $script:detailCalls.Clear()
    Invoke-PerceptionCollection
    $store = Read-Store
    if ($store.sync.lastScan.newSessions -ne 1 -or $store.sync.lastScan.refreshedSessions -ne 3) { throw 'Changed or late-arriving sessions were missed.' }
    $script:detailCalls.Clear()
    Invoke-PerceptionCollection -ForceFullRefresh
    if ($script:detailCalls.Count -ne 6) { throw 'Manual full reconciliation skipped details.' }
    $store = Read-Store
    $store.sync.lastFullReconciliationDateTime = [DateTimeOffset]::UtcNow.AddDays(-8).ToString('o')
    Write-PerceptionJson (Join-Path $testRoot 'store.json') $store
    Invoke-PerceptionCollection
    if (-not (Read-Store).sync.lastScan.fullReconciliation) { throw 'Weekly full reconciliation did not run.' }
    $before = Get-Content (Join-Path $testRoot 'store.json') -Raw
    $script:failDetails = $true
    try { Invoke-PerceptionCollection; throw 'Expected detail failure.' }
    catch { if ($_.Exception.Message -notmatch 'Simulated detail failure') { throw } }
    if ((Get-Content (Join-Path $testRoot 'store.json') -Raw) -ne $before) { throw 'Failed pull advanced data or sync checkpoint.' }
    $script:failDetails = $false
    Remove-Item -LiteralPath (Join-Path $testRoot 'store.json')
    Write-PerceptionJson (Join-Path $testRoot 'collection-config.json') @{ historyMode = '30days'; startDate = ''; reconciliationDays = 7 }
    $script:headers += @{ id = 'undated'; status = 'succeeded'; lastModifiedDateTime = '2020-01-01T00:00:00Z' }
    Invoke-PerceptionCollection
    $store = Read-Store
    if ($store.sessions.Count -ne 1 -or $store.sessions[0].id -ne 'undated' -or
        $store.sync.lastScan.outsideWindow -ne 3) { throw 'Initial lookback or undated inclusion failed.' }
    $anchoredCutoff = $store.sync.historyStartDateTime
    Invoke-PerceptionCollection
    if ((Read-Store).sync.historyStartDateTime -ne $anchoredCutoff) { throw 'Initial lookback moved on subsequent pulls.' }
    Write-PerceptionJson (Join-Path $testRoot 'collection-config.json') @{ historyMode = 'all'; startDate = ''; reconciliationDays = 7 }
    Invoke-PerceptionCollection
    if ((Read-Store).sessions.Count -ne 4) { throw 'Widening the initial history did not backfill.' }
    Write-PerceptionJson (Join-Path $testRoot 'collection-config.json') @{ historyMode = 'custom'; startDate = '2020-01-01'; reconciliationDays = 7 }
    Invoke-PerceptionCollection
    if ((Read-Store).sessions.Count -ne 4) { throw 'Narrowing the history deleted retained records.' }
    Remove-Item -LiteralPath (Join-Path $testRoot 'store.json')
    Invoke-PerceptionCollection
    if ((Read-Store).sessions.Count -ne 3) { throw 'Custom start date did not include its midnight boundary.' }
    Write-Output 'PASS: initial choice, full paging, incremental reuse, active/changed/late sessions, weekly/manual reconciliation, failure checkpoint, anchored lookback, undated inclusion, backfill.'
}
finally {
    if (Test-Path -LiteralPath $testRoot) { Remove-Item -LiteralPath $testRoot -Recurse -Force }
}
