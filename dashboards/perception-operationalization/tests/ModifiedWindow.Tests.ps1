$ErrorActionPreference='Stop'
$out=[IO.Directory]::CreateTempSubdirectory('modified-window-')
try {
    $now=[datetimeoffset]::UtcNow
    $old=$now.AddDays(-20).ToString('o')
    $fixtureCreated=$old
    $recent=$now.AddDays(-1).ToString('o')
    $tenant=[guid]::NewGuid()
    $queried=[Collections.Generic.List[string]]::new()
    function Invoke-WebRequest($Uri) {
        $url=[uri]::UnescapeDataString($Uri)
        $queried.Add($url)
        $payload=if ($url -match '/security/incidents\?') {
            if ($url -notmatch 'lastUpdateDateTime ge ([^ ]+)' -or [datetimeoffset]$Matches[1] -lt $now.AddDays(-7)) {throw 'Unbounded Defender request'}
            @{value=@(@{id='42';tenantId="$tenant";displayName='Updated incident';createdDateTime=$fixtureCreated;lastUpdateDateTime=$recent;alerts=@()})}
        } elseif ($url -like '*cursor=past-window') {throw 'Collector followed a continuation beyond the modified window'}
        elseif ($url -like '*cursor=boundary') {
            @{value=@(@{id='old';lastModifiedDateTime=$fixtureCreated});'@odata.nextLink'='https://graph.microsoft.com/beta/security/agenticSecurity/sessions?cursor=past-window'}
        } elseif ($url -match '/sessions\?') {
            @{value=@(@{id='undated'},@{id='recent';status='succeeded';lastModifiedDateTime=$recent});'@odata.nextLink'='https://graph.microsoft.com/beta/security/agenticSecurity/sessions?cursor=boundary'}
        } elseif ($url -match '/sessions/recent$') {
            @{id='recent';status='succeeded';createdDateTime=$fixtureCreated;lastModifiedDateTime=$recent}
        } elseif ($url -match '/sessions/recent/(agentRuns|inputs|outputs)$') {@{value=@()}}
        else {throw "Unexpected content request: $url"}
        @{Content=($payload|ConvertTo-Json -Depth 6);StatusCode=200}
    }
    $workspace=@{tenantId="$tenant";runs=@();comparisons=@();perceptionSync=@{until=$old};incidents=@(@{id='9';createdDateTime=$old;sessions=@()})}
    $argsForSync=@{TenantId=$tenant;AccessToken=(ConvertTo-SecureString 'fixture' -AsPlainText -Force);Workspace=$workspace;DataDirectory=$out.FullName;SinceLatest=$true}
    $result=& "$PSScriptRoot\..\collection\Update-ThreatWorkspace.ps1" @argsForSync
    if (!($queried -like '*cursor=boundary')) {throw 'Stopped before reaching a dated record outside the window'}
    if ($result.incidents.id -notcontains '9' -or $result.incidents.id -notcontains '42' -or
        !($queried -match '/sessions/recent$') -or $result.sessionWindow.since -lt $now.AddDays(-7)) {throw 'Modified-time selection or retention failed'}
    $pin=[IO.Directory]::CreateDirectory((Join-Path $out.FullName 'stale'))
    & "$PSScriptRoot\..\collection\Write-SyncCheckpoint.ps1" (Join-Path $pin.FullName 'collection-request.json') @{
        tenantId="$tenant";days=7;dateField='lastUpdateDateTime';since=$now.AddDays(-21);until=$old}
    $before=$queried.Count
    try {& "$PSScriptRoot\..\collection\Update-ThreatWorkspace.ps1" @argsForSync -CheckpointDirectory $pin.FullName;throw 'Accepted stale checkpoint'}
    catch {if ($_.Exception.Message -notlike 'Expired or legacy collection window*') {throw}}
    if ($queried.Count -ne $before) {throw 'Expired window issued requests'}
    'Passed: modified-time queries, older saved incident retention, undated session skip, stale cursor clamp and expired checkpoint rejection.'
} finally {$out.Delete($true)}
