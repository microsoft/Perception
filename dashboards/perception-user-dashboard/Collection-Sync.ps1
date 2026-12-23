function Get-PerceptionTimestamp {
    param([AllowNull()][object]$Value)
    if ($Value -is [DateTimeOffset]) { return $Value }
    if ($Value -is [datetime]) { return [DateTimeOffset]$Value }
    $parsed = [DateTimeOffset]::MinValue
    if ($Value -and [DateTimeOffset]::TryParse(
        [string]$Value, [Globalization.CultureInfo]::InvariantCulture,
        [Globalization.DateTimeStyles]::AssumeUniversal, [ref]$parsed)) {
        return $parsed
    }
    return $null
}

function Get-PerceptionCollectionConfig {
    param([string]$Directory, [bool]$HasStore)
    $path = Join-Path $Directory 'collection-config.json'
    if (-not (Test-Path -LiteralPath $path)) {
        if ($HasStore) { return @{ historyMode = 'all'; startDate = ''; reconciliationDays = 7 } }
        throw 'Choose and save the initial history range in the dashboard before the first pull.'
    }
    $config = Get-Content -LiteralPath $path -Raw | ConvertFrom-Json -AsHashtable
    if (-not $config.ContainsKey('historyMode') -or -not $config.ContainsKey('startDate') -or
        $config.startDate -isnot [string] -or -not $config.ContainsKey('reconciliationDays') -or
        $config.historyMode -notin @('all', '30days', '90days', 'custom') -or $config.reconciliationDays -ne 7) {
        throw 'Invalid collection settings. Save the initial history range in the dashboard again.'
    }
    if ($config.historyMode -eq 'custom') {
        $date = [datetime]::MinValue
        if (-not [datetime]::TryParseExact([string]$config.startDate, 'yyyy-MM-dd',
            [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::None, [ref]$date) -or
            $date.Date -gt [datetime]::UtcNow.Date) {
            throw 'Invalid history start date. Use a UTC date in yyyy-MM-dd format, no later than today.'
        }
    }
    return $config
}

function ConvertTo-PerceptionCanonicalJson {
    param([AllowNull()][object]$Value)
    if ($null -eq $Value) { return 'null' }
    if ($Value -is [Collections.IDictionary]) {
        $parts = @(foreach ($key in @($Value.Keys | Sort-Object)) {
            $name = ConvertTo-Json -InputObject ([string]$key) -Compress
            $item = ConvertTo-PerceptionCanonicalJson $Value[$key]
            "${name}:$item"
        })
        return '{' + ($parts -join ',') + '}'
    }
    if ($Value -is [Collections.IEnumerable] -and $Value -isnot [string]) {
        $parts = @(foreach ($item in $Value) { ConvertTo-PerceptionCanonicalJson $item })
        return '[' + ($parts -join ',') + ']'
    }
    return ConvertTo-Json -InputObject $Value -Depth 60 -Compress
}

function Get-PerceptionRefreshReason {
    param([Collections.IDictionary]$Current, [AllowNull()][Collections.IDictionary]$Previous, [bool]$Full)
    if ($null -eq $Previous) { return 'new' }
    if ($Full) { return 'reconciliation' }
    if ($Previous.Contains('collectionIssue') -and $Previous.collectionIssue) { return 'incomplete' }
    if (-not $Previous.Contains('playbookDefinition') -or -not $Previous.playbookDefinition -or
        -not $Previous.Contains('agentRuns') -or @($Previous.agentRuns).Count -eq 0) { return 'incomplete' }
    if ($Current['status'] -notin @('succeeded', 'failed')) { return 'active' }
    foreach ($run in $Previous.agentRuns) {
        if ($run['status'] -notin @('succeeded', 'failed')) { return 'active' }
    }
    $modified = Get-PerceptionTimestamp $Current['lastModifiedDateTime']
    if ($null -eq $modified) { return 'unversioned' }
    foreach ($property in @('createdDateTime', 'lastModifiedDateTime', 'status', 'statusDetail', 'displayName', 'initiatedBy', 'tags')) {
        if ($property -in @('createdDateTime', 'lastModifiedDateTime')) {
            $currentTime = Get-PerceptionTimestamp $Current[$property]
            $previousTime = Get-PerceptionTimestamp $Previous[$property]
            if ($null -ne $currentTime -and $null -ne $previousTime) {
                if ($currentTime.UtcTicks -ne $previousTime.UtcTicks) { return 'changed' }
                continue
            }
        }
        if ((ConvertTo-PerceptionCanonicalJson $Current[$property]) -cne
            (ConvertTo-PerceptionCanonicalJson $Previous[$property])) { return 'changed' }
    }
    return 'unchanged'
}
