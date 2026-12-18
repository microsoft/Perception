Set-StrictMode -Version Latest

function Get-PerceptionDefenderIncidents {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][DateTimeOffset]$Since,
        [Parameter(Mandatory)][DateTimeOffset]$Until,
        [ValidateSet('lastUpdateDateTime')][string]$DateField = 'lastUpdateDateTime',
        [switch]$ExpandAlerts,
        [Parameter(Mandatory)][string]$ExpectedTenantId,
        [Parameter(Mandatory)][securestring]$WebAccessToken,
        [scriptblock]$AccessTokenProvider,
        [string]$CheckpointDirectory,
        [ValidateRange(0,10000)][int]$PageLimit = 0
    )

    $now=[datetimeoffset]::UtcNow
    if ($Since -lt $now.AddDays(-7)) {$Since=$now.AddDays(-7)}
    if ($Since -ge $Until -or $Until -gt $now) { throw 'Defender requires a current modified-time window of at most seven days.' }
    $tenantId=$ExpectedTenantId
    $auth=@{Authentication='Bearer';Token=$WebAccessToken}
    $from = $Since.UtcDateTime.ToString("yyyy-MM-ddTHH:mm:ss.fffffff'Z'")
    $to = $Until.UtcDateTime.ToString("yyyy-MM-ddTHH:mm:ss.fffffff'Z'")
    $pageSize = 50
    $filter = "$DateField ge $from and $DateField lt $to"
    $baseUri = 'https://graph.microsoft.com/v1.0/security/incidents?$top=' + $pageSize + '&$filter=' + [Uri]::EscapeDataString($filter)
    if ($ExpandAlerts) { $baseUri += '&$expand=alerts' }
    if ($PageLimit) { $baseUri += '&$orderby=lastUpdateDateTime%20desc' }
    $uri = $baseUri
    $visited = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    $incidents = [Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
    $pages = 0
    $offset = 0
    while ($uri -and (-not $PageLimit -or $pages -lt $PageLimit)) {
        $nextUri = $null
        if (-not [Uri]::TryCreate($uri, [UriKind]::Absolute, [ref]$nextUri) -or
            $nextUri.Scheme -ne 'https' -or $nextUri.Host -ne 'graph.microsoft.com' -or
            $nextUri.Port -ne 443 -or $nextUri.UserInfo -or $nextUri.Fragment -or
            $nextUri.AbsolutePath -cne '/v1.0/security/incidents') {
            throw 'Defender pagination returned an untrusted URL. Collection stopped without forwarding credentials.'
        }
        if (-not $visited.Add($uri) -or $pages -ge 10000) { throw 'Defender pagination repeated a URL or exceeded the safety limit. Collection is incomplete.' }
        $response = $null
        $pageFile=if ($CheckpointDirectory) {Join-Path $CheckpointDirectory "defender-page-$($pages+1).json"}
        $cached=$null
        if ($pageFile -and [IO.File]::Exists($pageFile)) {
            $cached=[IO.File]::ReadAllText($pageFile) | ConvertFrom-Json -AsHashtable -Depth 50
            $expected=@{schemaVersion=1;tenantId=$tenantId;dateField=$DateField;expandAlerts=[bool]$ExpandAlerts;requestUri=$uri}
            $mismatches=@($expected.Keys | Where-Object {$cached[$_] -cne $expected[$_]})
            if ([datetimeoffset]$cached.from -ne $Since) {$mismatches+='from'}
            if ([datetimeoffset]$cached.until -ne $Until) {$mismatches+='until'}
            if ($mismatches.Count) {
                throw "Defender page checkpoint does not match this tenant, time window or request ($($mismatches -join ', ')). Saved data retained."
            }
        }
        $renewedAfterUnauthorized=$false
        for ($attempt = 0; !$cached -and $attempt -le 3; $attempt++) {
            if (Get-Variable progressInfo -ValueOnly -ErrorAction SilentlyContinue) {
                $progressInfo.requestDetail="Graph GET Defender incidents page $($pages+1) (awaiting response)"
                $progressInfo.updatedAt=[datetimeoffset]::UtcNow
            }
            if ($AccessTokenProvider) {$auth.Token=& $AccessTokenProvider}
            try {
                $response = Invoke-WebRequest -Uri $uri @auth -Method Get -TimeoutSec 90 -MaximumRedirection 0 -SkipHttpErrorCheck -ErrorAction Stop
            } catch [Net.Http.HttpRequestException],[OperationCanceledException] {
                $failure=[InvalidOperationException]::new("Defender request failed ($($_.Exception.GetType().Name)). Saved pages retained; retry collection to resume.")
                $failure.Data['RecoverableCollectionFailure']=$true
                throw $failure
            }
            if ([int]$response.StatusCode -eq 401 -and $AccessTokenProvider -and !$renewedAfterUnauthorized) {
                $auth.Token=& $AccessTokenProvider -ForceRefresh
                $renewedAfterUnauthorized=$true
                try {
                    $response=Invoke-WebRequest -Uri $uri @auth -Method Get -TimeoutSec 90 -MaximumRedirection 0 -SkipHttpErrorCheck -ErrorAction Stop
                } catch [Net.Http.HttpRequestException],[OperationCanceledException] {
                    $failure=[InvalidOperationException]::new("Defender request failed after renewal ($($_.Exception.GetType().Name)). Saved pages retained; retry collection to resume.")
                    $failure.Data['RecoverableCollectionFailure']=$true
                    throw $failure
                }
            }
            if (Get-Variable progressInfo -ValueOnly -ErrorAction SilentlyContinue) {
                $progressInfo.requestDetail=if ([int]$response.StatusCode -eq 200) {$null} else {"Graph GET Defender incidents page $($pages+1) (HTTP $([int]$response.StatusCode))"}
                $progressInfo.updatedAt=[datetimeoffset]::UtcNow
            }
            if ([int]$response.StatusCode -eq 200) { break }
            if ([int]$response.StatusCode -notin @(429,500,502,503,504) -or $attempt -eq 3) {
                $failure=[InvalidOperationException]::new("Defender incident collection failed with HTTP $([int]$response.StatusCode). Saved pages retained; retry collection to resume.")
                $failure.Data['RecoverableCollectionFailure']=$true
                throw $failure
            }
            $delay = [int][Math]::Pow(2, $attempt + 1)
            $retryAfter = [string]$response.Headers['Retry-After']
            $seconds = 0
            $retryAt = [DateTimeOffset]::MinValue
            if ([int]::TryParse($retryAfter, [ref]$seconds)) { $delay = [Math]::Max($delay, $seconds) }
            elseif ([DateTimeOffset]::TryParse($retryAfter, [ref]$retryAt)) { $delay = [Math]::Max($delay, [int][Math]::Ceiling(($retryAt - [DateTimeOffset]::UtcNow).TotalSeconds)) }
            if ($delay -gt 300) {
                $failure=[InvalidOperationException]::new('Defender requested a retry delay over five minutes. Saved pages retained; retry collection later.')
                $failure.Data['RecoverableCollectionFailure']=$true
                throw $failure
            }
            Write-Warning "Defender returned HTTP $([int]$response.StatusCode); retrying in $delay seconds."
            Start-Sleep -Seconds $delay
        }
        $body=if ($cached) {$cached.body | ConvertTo-Json -Depth 50 -Compress | ConvertFrom-Json -Depth 50} else {$response.Content | ConvertFrom-Json -Depth 50 -ErrorAction Stop}
        if ($null -eq $body.PSObject.Properties['value'] -or $body.value -isnot [array]) { throw 'Defender incident response is missing its value array.' }
        $previousCount = $incidents.Count
        foreach ($incident in $body.value) {
            if ($null -eq $incident.PSObject.Properties['id'] -or [string]$incident.id -cnotmatch '^[0-9]{1,32}\z' -or
                $null -eq $incident.PSObject.Properties[$DateField] -or
                !$incident.$DateField -or [DateTimeOffset]$incident.$DateField -lt $Since -or [DateTimeOffset]$incident.$DateField -ge $Until) {
                throw "Defender returned an invalid incident ID or a $DateField time outside the requested range. Collection stopped."
            }
            if ($ExpandAlerts) {
                if ($incident.tenantId -ne $tenantId -or $null -eq $incident.PSObject.Properties['alerts'] -or $incident.alerts -isnot [array] -or
                    ($null -ne $incident.PSObject.Properties['alerts@odata.nextLink'] -and $incident.'alerts@odata.nextLink')) {
                    throw 'Expanded Defender alert relationships are missing or paged. No complete incident-link snapshot can be published.'
                }
                foreach ($alert in $incident.alerts) {
                    if (-not $alert.id -or $alert.incidentId -ne $incident.id -or $alert.tenantId -ne $tenantId) {
                        throw 'An expanded alert has inconsistent incident or tenant provenance. Retry collection.'
                    }
                }
                $incident = $incident | Select-Object id,tenantId,displayName,status,severity,classification,determination,assignedTo,createdDateTime,lastUpdateDateTime,customTags,systemTags,
                    @{Name='alerts';Expression={,@($_.alerts | Select-Object id,providerAlertId,incidentId,tenantId,title,category,serviceSource,classification,determination,status,severity,createdDateTime,firstActivityDateTime,lastActivityDateTime,mitreTechniques,threatFamilyName)}}
            }
            $id = [string]$incident.id
            if ($incidents.ContainsKey($id)) {
                if (($incidents[$id] | ConvertTo-Json -Depth 50 -Compress) -cne ($incident | ConvertTo-Json -Depth 50 -Compress)) {
                    throw "Defender incident $id changed across pages. Retry collection for a consistent snapshot."
                }
            }
            else { $incidents.Add($id, $incident) }
        }
        $pages++
        if (Get-Variable progressInfo -ValueOnly -ErrorAction SilentlyContinue) {
            $progressInfo.stage=if ($DateField -eq 'lastUpdateDateTime') {'Changed Defender incidents collected'} else {'Defender baseline incidents collected'}
            $progressInfo.records=$incidents.Count;$progressInfo.updatedAt=[datetimeoffset]::UtcNow
        }
        $offset += $body.value.Count
        if ($body.value.Count -and $incidents.Count -eq $previousCount) { throw 'Defender pagination made no progress. Collection is incomplete.' }
        if ($pageFile -and !$cached) {
            & (Join-Path $PSScriptRoot 'Write-SyncCheckpoint.ps1') $pageFile @{
                schemaVersion=1;tenantId=$tenantId;from=$from;until=$to;dateField=$DateField;expandAlerts=[bool]$ExpandAlerts
                requestUri=$uri;body=$body
            }
        }
        Write-Verbose "Collected $($incidents.Count) unique Defender incidents across $pages pages."
        $uri = if ($null -ne $body.PSObject.Properties['@odata.nextLink'] -and $body.'@odata.nextLink') { [string]$body.'@odata.nextLink' }
            elseif ($body.value.Count -eq $pageSize) { $baseUri + '&$skip=' + $offset }
            else { '' }
    }
    [pscustomobject]@{
        schemaVersion = 1; generatedAt = [DateTimeOffset]::UtcNow.ToString('o')
        collectionComplete = (-not $uri); pages = $pages
        source = [pscustomobject]@{
            tenantId = $tenantId; endpoint = 'https://graph.microsoft.com/v1.0/security/incidents'
            from = $from; until = $to; dateField = $DateField
            retentionNote = 'Only incidents still available under the tenant retention policy can be returned. A six-month query does not guarantee six months of retained history.'
        }
        incidents = @($incidents.Values | Sort-Object { [DateTimeOffset]$_.createdDateTime }, id)
    }
}
