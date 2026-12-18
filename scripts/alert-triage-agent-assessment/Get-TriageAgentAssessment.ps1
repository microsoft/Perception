#requires -Version 5.1
<#
Portions of the Defender portal connection approach are based on XDRInternals.
MIT License
Copyright (c) 2025 Fabian & Nathan

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
#>
<#
.SYNOPSIS
    Collects historical Microsoft Graph alerts for offline Triage Agent assessment.
.DESCRIPTION
    Read-only assessment for Microsoft Graph global cloud. Optionally snapshots
    alert tuning configuration; it does not evaluate rule conditions.
    Catalog matching and assessment scope are calculated by the offline dashboard,
    not by this collector.
.PARAMETER OutputDirectory
    Destination for collected files. Defaults to the output folder beside this
    script. Missing directories are created automatically.
.EXAMPLE
    .\Get-TriageAgentAssessment.ps1 -TenantId '00000000-0000-0000-0000-000000000000' -Days 30
.EXAMPLE
    .\Get-TriageAgentAssessment.ps1 -TenantId '00000000-0000-0000-0000-000000000000' -IncludeTuningRules
.EXAMPLE
    .\Get-TriageAgentAssessment.ps1 -TenantId '00000000-0000-0000-0000-000000000000' -IncludeTuningRules -IncludeTuningRuleAlerts
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [guid]$TenantId,
    [ValidateRange(1, 365)]
    [int]$Days = 30,
    [ValidateNotNullOrEmpty()]
    [string]$OutputDirectory = (Join-Path $PSScriptRoot 'output'),
    [switch]$IncludeTuningRules,
    [switch]$IncludeTuningRuleAlerts
)

$ErrorActionPreference = 'Stop'

function Invoke-TriageBrowserCommand {
    param($Connection, [string]$Method, [hashtable]$Parameters, [string]$SessionId)
    $Connection.NextId++
    $id = $Connection.NextId
    $request = @{ id = $id; method = $Method }
    if ($Parameters) { $request.params = $Parameters }
    if ($SessionId) { $request.sessionId = $SessionId }
    $data = [System.Text.Encoding]::UTF8.GetBytes((ConvertTo-Json -InputObject $request -Compress -Depth 10) + [char]0)
    $Connection.ToBrowser.Write($data, 0, $data.Length)
    $Connection.ToBrowser.Flush()

    while ($true) {
        $end = $Connection.Pending.IndexOf([byte]0)
        if ($end -ge 0) {
            $message = $Connection.Pending.GetRange(0, $end).ToArray()
            $Connection.Pending.RemoveRange(0, $end + 1)
            $response = [System.Text.Encoding]::UTF8.GetString($message) | ConvertFrom-Json
            if ($response.id -ne $id) { continue }
            if ($response.error) { throw "Browser command $Method failed: $($response.error.message)" }
            return $response.result
        }
        $buffer = New-Object byte[] 16384
        $read = $Connection.FromBrowser.ReadAsync($buffer, 0, $buffer.Length)
        if (-not $read.Wait(10000)) { throw "Browser command $Method timed out." }
        if ($read.Result -eq 0) { throw 'Browser closed the authentication pipe.' }
        for ($i = 0; $i -lt $read.Result; $i++) { $Connection.Pending.Add($buffer[$i]) }
    }
}

function Start-TriageBrowser {
    param([string]$Url, [switch]$Headless)
    if ([Environment]::OSVersion.Platform -ne [PlatformID]::Win32NT -or $PSVersionTable.PSEdition -ne 'Desktop') {
        throw 'Standalone tuning authentication requires Windows PowerShell 5.1.'
    }
    $candidates = @(
        (Join-Path ${env:ProgramFiles(x86)} 'Microsoft\Edge\Application\msedge.exe')
        (Join-Path $env:ProgramFiles 'Microsoft\Edge\Application\msedge.exe')
        (Join-Path $env:ProgramFiles 'Google\Chrome\Application\chrome.exe')
        (Join-Path ${env:ProgramFiles(x86)} 'Google\Chrome\Application\chrome.exe')
    )
    $browser = $candidates | Where-Object { Test-Path -LiteralPath $_ -PathType Leaf } |
        Where-Object { (Get-Item -LiteralPath $_).VersionInfo.FileMajorPart -ge 154 } | Select-Object -First 1
    if (-not $browser) { throw 'Standalone tuning authentication requires Microsoft Edge or Google Chrome version 154 or later.' }
    $profile = Join-Path ([System.IO.Path]::GetTempPath()) ('TriageAssessment-' + [guid]::NewGuid().ToString('N'))
    $null = New-Item -ItemType Directory -Path $profile -ErrorAction Stop
    $toBrowser = $null
    $fromBrowser = $null
    $process = $null
    try {
        $toBrowser = New-Object System.IO.Pipes.AnonymousPipeServerStream([System.IO.Pipes.PipeDirection]::Out, [System.IO.HandleInheritability]::Inheritable)
        $fromBrowser = New-Object System.IO.Pipes.AnonymousPipeServerStream([System.IO.Pipes.PipeDirection]::In, [System.IO.HandleInheritability]::Inheritable)
        $start = New-Object System.Diagnostics.ProcessStartInfo
        $start.FileName = $browser
        $start.UseShellExecute = $false
        $start.RedirectStandardOutput = $true
        $start.RedirectStandardError = $true
        $start.Arguments = '--no-first-run --no-default-browser-check --incognito --remote-debugging-pipe --remote-debugging-io-pipes=' +
            $toBrowser.GetClientHandleAsString() + ',' + $fromBrowser.GetClientHandleAsString() +
            ' --user-data-dir="' + $profile + '"'
        if ($Headless) { $start.Arguments += ' --headless=new' }
        $start.Arguments += ' "' + $Url + '"'
        $process = [System.Diagnostics.Process]::Start($start)
        $toBrowser.DisposeLocalCopyOfClientHandle()
        $fromBrowser.DisposeLocalCopyOfClientHandle()
        $process.BeginOutputReadLine()
        $process.BeginErrorReadLine()
        return [pscustomobject]@{
            Process = $process
            ToBrowser = $toBrowser
            FromBrowser = $fromBrowser
            Pending = (New-Object 'System.Collections.Generic.List[byte]')
            NextId = 0
            Profile = $profile
        }
    } catch {
        if ($process -and -not $process.HasExited) { Stop-Process -Id $process.Id -Force }
        if ($toBrowser) { $toBrowser.Dispose() }
        if ($fromBrowser) { $fromBrowser.Dispose() }
        if (Test-Path -LiteralPath $profile) {
            Write-Warning "Browser startup failed. Remove the temporary profile after checking its contents: $profile"
        }
        throw
    }
}

function Stop-TriageBrowser {
    param($Connection)
    if (-not $Connection) { return }
    try {
        if (-not $Connection.Process.HasExited) {
            $closeRequest = [System.Text.Encoding]::UTF8.GetBytes('{"id":999999,"method":"Browser.close"}' + [char]0)
            $Connection.ToBrowser.Write($closeRequest, 0, $closeRequest.Length)
            $Connection.ToBrowser.Flush()
            if (-not $Connection.Process.WaitForExit(5000)) { Stop-Process -Id $Connection.Process.Id -Force -ErrorAction Stop }
        }
    } finally {
        $Connection.ToBrowser.Dispose()
        $Connection.FromBrowser.Dispose()
        $Connection.Process.Dispose()
        $tempRoot = [System.IO.Path]::GetFullPath([System.IO.Path]::GetTempPath())
        $profile = [System.IO.Path]::GetFullPath($Connection.Profile)
        if ([System.IO.Path]::GetDirectoryName($profile).TrimEnd('\') -ne $tempRoot.TrimEnd('\') -or
            [System.IO.Path]::GetFileName($profile) -notmatch '^TriageAssessment-[0-9a-f]{32}$') {
            throw 'Unexpected temporary browser profile path; refusing cleanup.'
        }
        if (Test-Path -LiteralPath $profile) {
            $removed = $false
            for ($i = 0; $i -lt 10 -and -not $removed; $i++) {
                try {
                    Remove-Item -LiteralPath $profile -Recurse -Force -ErrorAction Stop
                    $removed = $true
                } catch [System.IO.IOException] {
                    Start-Sleep -Milliseconds 500
                }
            }
            if (-not $removed) { throw "Could not remove temporary browser profile: $profile" }
        }
    }
}

function Get-TuningRuleAlertAssociations {
    param($Snapshot, $WebSession, [hashtable]$Headers, [datetimeoffset]$Start, [datetimeoffset]$End)
    if ($Start -ge $End) { throw 'Associated-alert collection requires a valid start and end interval.' }
    if ($Snapshot -is [array]) {
        $rules = $Snapshot
    } elseif ($null -ne $Snapshot -and $null -ne $Snapshot.PSObject.Properties['value'] -and $Snapshot.value -is [array]) {
        $rules = $Snapshot.value
    } else {
        $snapshotType = if ($null -eq $Snapshot) { 'null' } else { $Snapshot.GetType().FullName }
        throw "Invalid tuning snapshot: missing rule collection (response type: $snapshotType)."
    }
    $ruleIds = New-Object 'System.Collections.Generic.HashSet[long]'
    $pageCount = 0
    $associationCount = 0
    $missingTitleCount = 0
    $outsidePortalLookback = $Start -lt [datetimeoffset]::UtcNow.AddDays(-180)
    if ($outsidePortalLookback) {
        Write-Warning 'The assessment starts before the requested 180-day portal lookback; associated alerts may be incomplete.'
    }
    $uri = 'https://security.microsoft.com/apiproxy/mtp/alertsApiService/alerts'
    foreach ($rule in $rules) {
        $ruleId = [long]0
        if ($null -eq $rule.Id -or -not [long]::TryParse([string]$rule.Id, [ref]$ruleId) -or $ruleId -lt 0) {
            throw 'Invalid tuning snapshot: a rule has no valid numeric ID.'
        }
        if (-not $ruleIds.Add($ruleId)) { throw "Duplicate tuning rule ID $ruleId in snapshot." }
        if ($null -ne $rule.PSObject.Properties['alertsId'] -or $null -ne $rule.PSObject.Properties['alertTitlesMatched']) {
            throw "Tuning rule $ruleId already contains an association output field; refusing to overwrite it."
        }
        $seen = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
        $ids = New-Object 'System.Collections.Generic.List[string]'
        $seenTitles = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::Ordinal)
        $titles = New-Object 'System.Collections.Generic.List[string]'
        $pageNumber = 1
        do {
            Write-Host "Requesting associated alerts for tuning rule $ruleId, page $pageNumber..."
            $body = @{
                sortByField = 'LastEventTime'
                order = 'desc'
                daysAgo = '180'
                shouldReturnAlertsLinkedBy = $false
                suppressionRuleId = $ruleId
                pageNumber = [string]$pageNumber
                pageSize = '60'
            } | ConvertTo-Json -Compress
            $page = Invoke-RestMethod -Uri $uri -Method Post -WebSession $WebSession -Headers $Headers -ContentType 'application/json' -Body $body -ErrorAction Stop
            if ($null -eq $page -or $page.entityType -ne 'MtpSecurityAlert' -or
                $null -eq $page.PSObject.Properties['entities'] -or $page.entities -isnot [array] -or $page.entities.Count -gt 60 -or
                $null -eq $page.PSObject.Properties['nextPageParameters']) {
                throw "Invalid associated-alert response for rule $ruleId, page $pageNumber."
            }
            $pageCount++
            foreach ($item in $page.entities) {
                $id = [string]$item.alertId
                if ([string]::IsNullOrWhiteSpace($id)) { throw "Associated alert without an ID for rule $ruleId." }
                if ($null -ne $item.suppressionRuleId -and [string]$item.suppressionRuleId -ne [string]$ruleId) {
                    throw "Associated alert has a conflicting rule ID for rule $ruleId."
                }
                if (-not $seen.Add($id)) { throw "Duplicate associated alert in pages for rule $ruleId; results may have shifted." }
                $rawTime = $item.timeGenerated
                $generated = [datetimeoffset]::MinValue
                if ($rawTime -is [datetimeoffset]) {
                    $generated = $rawTime
                } elseif ($rawTime -is [datetime] -and $rawTime.Kind -ne [System.DateTimeKind]::Unspecified) {
                    $generated = [datetimeoffset]$rawTime
                } else {
                    if ($rawTime -isnot [string] -or $rawTime -notmatch '(Z|[+-]\d{2}:\d{2})$' -or
                        -not [datetimeoffset]::TryParse($rawTime, [System.Globalization.CultureInfo]::InvariantCulture,
                            [System.Globalization.DateTimeStyles]::None, [ref]$generated)) {
                        throw "Associated alert $id for rule $ruleId has a missing or invalid timeGenerated."
                    }
                }
                if ($generated -lt $Start -or $generated -ge $End) { continue }
                $ids.Add($id)
                $associationCount++
                if ($item.alertDisplayName -isnot [string] -or [string]::IsNullOrWhiteSpace($item.alertDisplayName)) {
                    $missingTitleCount++
                } elseif ($seenTitles.Add($item.alertDisplayName)) {
                    $titles.Add($item.alertDisplayName)
                }
            }
            $next = [string]$page.nextPageParameters
            if (-not [string]::IsNullOrWhiteSpace($next)) {
                $match = [regex]::Match($next, '^&?pageNumber=(\d+)&pageSize=(\d+)$')
                $nextPage = 0
                if (-not $match.Success -or -not [int]::TryParse($match.Groups[1].Value, [ref]$nextPage) -or
                    $nextPage -ne ($pageNumber + 1) -or $match.Groups[2].Value -ne '60' -or $page.entities.Count -eq 0) {
                    throw "Unexpected associated-alert continuation for rule $ruleId, page $pageNumber."
                }
                $pageNumber = $nextPage
            }
        } while (-not [string]::IsNullOrWhiteSpace($next))
        Add-Member -InputObject $rule -MemberType NoteProperty -Name 'alertsId' -Value $ids.ToArray() -ErrorAction Stop
        Add-Member -InputObject $rule -MemberType NoteProperty -Name 'alertTitlesMatched' -Value $titles.ToArray() -ErrorAction Stop
    }
    if ($missingTitleCount -gt 0) { Write-Warning "$missingTitleCount associated alerts had no usable title; their IDs were retained." }
    return [pscustomobject]@{
        RuleCount = $ruleIds.Count
        PageCount = $pageCount
        DaysAgo = 180
        StartsBeforePortalLookback = $outsidePortalLookback
        AssociationCount = $associationCount
        MissingTitleCount = $missingTitleCount
    }
}

function Get-TriageAlertTuning {
    param([string]$TenantId, [int]$TimeoutSeconds = 300, [switch]$IncludeRuleAlerts,
        [datetimeoffset]$AssociationStart, [datetimeoffset]$AssociationEnd, [ref]$AssociationInfo)
    $connection = $null
    try {
        Write-Host 'Opening a private browser for Defender sign-in. Complete authentication and select the requested tenant.'
        $connection = Start-TriageBrowser -Url "https://security.microsoft.com/?tid=$TenantId"
        $deadline = [datetime]::UtcNow.AddSeconds($TimeoutSeconds)
        $sessionId = $null
        $cookies = $null
        while ([datetime]::UtcNow -lt $deadline) {
            if ($connection.Process.HasExited) { throw 'The browser was closed before Defender sign-in completed.' }
            if (-not $sessionId) {
                $targets = Invoke-TriageBrowserCommand -Connection $connection -Method 'Target.getTargets'
                $target = @($targets.targetInfos | Where-Object { $_.type -eq 'page' -and $_.url -like 'https://security.microsoft.com/*' } | Select-Object -First 1)
                if ($target.Count -gt 0) {
                    $attached = Invoke-TriageBrowserCommand -Connection $connection -Method 'Target.attachToTarget' -Parameters @{ targetId = $target[0].targetId; flatten = $true }
                    $sessionId = $attached.sessionId
                }
            }
            if ($sessionId) {
                $result = Invoke-TriageBrowserCommand -Connection $connection -Method 'Network.getCookies' -SessionId $sessionId -Parameters @{ urls = @('https://security.microsoft.com/') }
                $cookies = @($result.cookies)
                $scc = @($cookies | Where-Object { $_.name -eq 'sccauth' -and $_.domain.TrimStart('.') -eq 'security.microsoft.com' -and $_.value } | Select-Object -First 1)
                $xsrf = @($cookies | Where-Object { $_.name -eq 'XSRF-TOKEN' -and $_.domain.TrimStart('.') -eq 'security.microsoft.com' -and $_.value } | Select-Object -First 1)
                if ($scc.Count -and $xsrf.Count) { break }
            }
            Start-Sleep -Seconds 2
        }
        if (-not $scc.Count -or -not $xsrf.Count) { throw 'Timed out waiting for the Defender portal session. Verify sign-in and tenant selection.' }
        $webSession = New-Object Microsoft.PowerShell.Commands.WebRequestSession
        foreach ($item in @($scc[0], $xsrf[0])) {
            $cookie = New-Object System.Net.Cookie($item.name, $item.value, '/', 'security.microsoft.com')
            $cookie.Secure = $true
            $webSession.Cookies.Add($cookie)
        }
        $token = [System.Net.WebUtility]::UrlDecode($xsrf[0].value)
        if ([string]::IsNullOrWhiteSpace($token) -or $token -match '[\r\n]') { throw 'Defender returned an invalid XSRF token.' }
        $headers = @{ 'X-XSRF-TOKEN' = $token; 'x-tid' = $TenantId; 'tenant-id' = $TenantId }
        $contextUri = 'https://security.microsoft.com/apiproxy/mtp/sccManagement/mgmt/TenantContext?realTime=true'
        $context = Invoke-RestMethod -Uri $contextUri -Method Get -WebSession $webSession -Headers $headers -ErrorAction Stop
        if ([string]::IsNullOrWhiteSpace([string]$context.AuthInfo.TenantId) -or $context.AuthInfo.TenantId -ne $TenantId) {
            throw 'The Defender portal tenant could not be verified against the requested tenant.'
        }
        $uri = 'https://security.microsoft.com/apiproxy/mtp/suppressionRulesService/suppressionRules'
        $response = Invoke-RestMethod -Uri $uri -Method Get -WebSession $webSession -Headers $headers -ErrorAction Stop
        if ($null -eq $response) { throw 'Defender returned no tuning response; the snapshot cannot be verified.' }
        if ($IncludeRuleAlerts) {
            if ($null -eq $AssociationInfo) { throw 'AssociationInfo is required when collecting associated alerts.' }
            $AssociationInfo.Value = Get-TuningRuleAlertAssociations -Snapshot $response -WebSession $webSession -Headers $headers -Start $AssociationStart -End $AssociationEnd
        }
        return ,$response
    } finally {
        if ($connection) { Stop-TriageBrowser -Connection $connection }
    }
}

function ConvertTo-SafeCsvValue {
    param($Value)
    if ($null -eq $Value) { return '' }
    $text = [string]$Value
    if ($text -match '^[\s\x00-\x1f]*[=+\-@]') { return "'$text" }
    return $text
}

function Get-GraphAlerts {
    param([datetimeoffset]$Start, [datetimeoffset]$End, [string]$ExpectedTenant, [ref]$PageInfo)
    $startText = $Start.UtcDateTime.ToString("yyyy-MM-ddTHH:mm:ss.fffffffZ")
    $endText = $End.UtcDateTime.ToString("yyyy-MM-ddTHH:mm:ss.fffffffZ")
    $filter = [uri]::EscapeDataString("createdDateTime ge $startText and createdDateTime lt $endText")
    $initialUri = 'https://graph.microsoft.com/v1.0/security/alerts_v2?$top=100&$filter=' + $filter
    $uri = $initialUri
    $visited = New-Object 'System.Collections.Generic.HashSet[string]'
    $seen = New-Object 'System.Collections.Generic.HashSet[string]'
    $alerts = New-Object 'System.Collections.Generic.List[object]'
    $pageCount = 0
    $rawCount = 0
    $usedOffsetFallback = $false
    $offsetRequest = $false
    do {
        $parsed = [uri]$uri
        if ($parsed.Scheme -ne 'https' -or $parsed.Host -ne 'graph.microsoft.com' -or
            $parsed.Port -ne 443 -or $parsed.AbsolutePath -ne '/v1.0/security/alerts_v2' -or
            -not [string]::IsNullOrEmpty($parsed.UserInfo)) {
            throw 'Unexpected Graph pagination URL; refusing to follow it.'
        }
        if (-not $visited.Add($uri)) { throw 'Graph pagination loop detected.' }
        $nextPageNumber = $pageCount + 1
        Write-Host "Requesting Graph page ${nextPageNumber}... (this may take time)"
        $page = Invoke-MgGraphRequest -Method GET -Uri $uri -Headers @{ Prefer = 'include-unknown-enum-members' } -OutputType PSObject -ErrorAction Stop
        if ($null -eq $page -or $null -eq $page.PSObject.Properties['value'] -or $null -eq $page.value) {
            throw 'Invalid Graph response: missing value collection.'
        }
        $pageCount++
        $pageItems = @($page.value)
        $rawCount += $pageItems.Count
        $hasNext = -not [string]::IsNullOrWhiteSpace([string]$page.'@odata.nextLink')
        $newCount = 0
        foreach ($alert in $page.value) {
            if ([string]::IsNullOrWhiteSpace([string]$alert.id)) { throw 'Graph returned an alert without an ID.' }
            if (-not [string]::IsNullOrWhiteSpace([string]$alert.tenantId) -and $alert.tenantId -ne $ExpectedTenant) {
                throw 'Graph returned an alert for a different tenant.'
            }
            if ($seen.Add([string]$alert.id)) { $alerts.Add($alert); $newCount++ }
        }
        if ($offsetRequest -and $pageItems.Count -gt 0 -and $newCount -ne $pageItems.Count) {
            throw 'The Graph offset check returned duplicate alerts. Results may have shifted; rerun the assessment.'
        }
        Write-Host "Graph page ${pageCount}: $($pageItems.Count) alerts, $newCount new; $($seen.Count) unique alerts collected; continuation link: $hasNext"
        $uri = [string]$page.'@odata.nextLink'
        $offsetRequest = $false
        if (-not $hasNext -and $pageItems.Count -ge 100) {
            $uri = $initialUri + '&$skip=' + $rawCount
            $offsetRequest = $true
            if (-not $usedOffsetFallback) {
                Write-Warning 'A full Graph page has no continuation link. Using documented $skip pagination; concurrent changes may affect completeness.'
            }
            $usedOffsetFallback = $true
        }
    } while (-not [string]::IsNullOrWhiteSpace($uri))
    Write-Host "Graph collection complete: $($seen.Count) unique alerts across $pageCount pages."
    if ($null -ne $PageInfo) {
        $PageInfo.Value = [pscustomobject]@{
            PageCount = $pageCount
            RawAlertCount = $rawCount
            UsedOffsetFallback = $usedOffsetFallback
        }
    }
    return $alerts.ToArray()
}

function Get-SuppressionCommentEvidence {
    param($Alert)
    $result = [ordered]@{
        Status = 'Unavailable'
        Matches = @()
    }
    $property = $Alert.PSObject.Properties['comments']
    if ($null -eq $property -or $null -eq $property.Value) { return [pscustomobject]$result }
    if ($property.Value -isnot [array]) {
        $result.Status = 'Malformed'
        return [pscustomobject]$result
    }

    $result.Status = 'Available'
    $matches = New-Object 'System.Collections.Generic.List[object]'
    foreach ($item in $property.Value) {
        if ($null -eq $item -or $item.comment -isnot [string]) {
            $result.Status = 'Malformed'
            continue
        }
        $match = [regex]::Match($item.comment, '^\s*Alert was suppressed by suppression rule:\s*(?<name>\S(?:[\s\S]*\S)?)\s*$', [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
        if ($match.Success) {
            $matches.Add([pscustomobject]@{
                RuleName = $match.Groups['name'].Value
                Comment = $item.comment
                CreatedByDisplayName = $item.createdByDisplayName
                CreatedDateTime = $item.createdDateTime
            })
        }
    }
    $result.Matches = $matches.ToArray()
    return [pscustomobject]$result
}

function ConvertTo-AssessmentRow {
    param($Alert, [string]$TuningStatus)
    $commentEvidence = Get-SuppressionCommentEvidence -Alert $Alert
    $row = [ordered]@{
        AlertId = $Alert.id
        CreatedDateTime = $Alert.createdDateTime
        Title = $Alert.title
        ServiceSource = $Alert.serviceSource
        DetectionSource = $Alert.detectionSource
        DetectorId = $Alert.detectorId
        Severity = $Alert.severity
        StatusAtCollection = $Alert.status
        Classification = $Alert.classification
        ResolvedDateTime = $Alert.resolvedDateTime
        IncidentId = $Alert.incidentId
        AlertWebUrl = $Alert.alertWebUrl
        SystemTags = (@($Alert.systemTags) -join '; ')
        TuningImpact = 'Unknown'
        AlertCommentsStatus = $commentEvidence.Status
        SuppressionCommentCount = $commentEvidence.Matches.Count
        SuppressionComments = if ($commentEvidence.Matches.Count) { ConvertTo-Json -InputObject $commentEvidence.Matches -Depth 5 -Compress } else { '' }
        TuningSnapshotStatus = $TuningStatus
        OperationalReadiness = 'NotAssessed'
    }
    foreach ($key in @($row.Keys)) { $row[$key] = ConvertTo-SafeCsvValue $row[$key] }
    return [pscustomobject]$row
}

if ($MyInvocation.InvocationName -eq '.') { return }

if ($IncludeTuningRuleAlerts -and -not $IncludeTuningRules) {
    throw 'IncludeTuningRuleAlerts requires IncludeTuningRules.'
}
if (-not (Get-Command Connect-MgGraph -ErrorAction SilentlyContinue) -or
    -not (Get-Command Invoke-MgGraphRequest -ErrorAction SilentlyContinue)) {
    throw 'Install Microsoft.Graph.Authentication before running this script: Install-Module Microsoft.Graph.Authentication -Scope CurrentUser'
}
if (Test-Path -LiteralPath $OutputDirectory) {
    if (-not (Test-Path -LiteralPath $OutputDirectory -PathType Container)) {
        throw "Output path is not a directory: $OutputDirectory"
    }
} else {
    New-Item -ItemType Directory -Path $OutputDirectory -Force -ErrorAction Stop | Out-Null
}

$end = [datetimeoffset]::UtcNow
$start = $end.AddDays(-$Days)
Write-Host "Connecting to Microsoft Graph tenant $TenantId (global cloud)..."
Connect-MgGraph -TenantId $TenantId.ToString() -Scopes 'SecurityAlert.Read.All' -ContextScope Process -NoWelcome -ErrorAction Stop | Out-Null
$context = Get-MgContext
if ($null -eq $context -or $context.TenantId -ne $TenantId.ToString() -or $context.Environment -ne 'Global') {
    throw 'Graph context does not match the requested tenant and global cloud.'
}
Write-Host "Retrieving alerts created from $($start.ToString('o')) through $($end.ToString('o')) (end exclusive)..."
$pageInfo = $null
$alerts = @(Get-GraphAlerts -Start $start -End $end -ExpectedTenant $TenantId.ToString() -PageInfo ([ref]$pageInfo))

$tuningStatus = 'NotCollected'
$tuning = $null
$associationInfo = $null
if ($IncludeTuningRules) {
    Write-Warning 'Alert tuning uses an unofficial Defender portal endpoint that may change without notice.'
    if ($IncludeTuningRuleAlerts) {
        Write-Warning 'Associated-alert collection is experimental, may be slow, and uses the portal 180-day filter. An absent association does not establish that no rule acted.'
        $tuning = Get-TriageAlertTuning -TenantId $TenantId.ToString() -IncludeRuleAlerts -AssociationStart $start -AssociationEnd $end -AssociationInfo ([ref]$associationInfo)
    } else {
        $tuning = Get-TriageAlertTuning -TenantId $TenantId.ToString()
    }
    if ($null -eq $tuning) { throw 'Defender returned no tuning response; assessment not written.' }
    $tuningStatus = 'SnapshotCollectedTenantVerified'
}

$stamp = [datetime]::UtcNow.ToString('yyyyMMddTHHmmssfffZ')
$base = Join-Path $OutputDirectory "triage-assessment-$stamp"
$csvPath = "$base.csv"
$metadataPath = "$base.metadata.json"
$tuningPath = "$base.tuning.json"
foreach ($path in @($csvPath, $metadataPath, $tuningPath)) {
    if (Test-Path -LiteralPath $path) { throw "Output file already exists: $path" }
}
$rows = @($alerts | ForEach-Object { ConvertTo-AssessmentRow -Alert $_ -TuningStatus $tuningStatus })
$unavailableComments = @($rows | Where-Object { $_.AlertCommentsStatus -eq 'Unavailable' }).Count
$malformedComments = @($rows | Where-Object { $_.AlertCommentsStatus -eq 'Malformed' }).Count
$matchingComments = @($rows | Where-Object { [int]$_.SuppressionCommentCount -gt 0 }).Count
if ($unavailableComments -or $malformedComments) {
    Write-Warning "Alert comments unavailable for $unavailableComments alerts and malformed for $malformedComments alerts; absence of a match is not conclusive."
}
if ($rows.Count -gt 0) {
    $rows | Export-Csv -LiteralPath $csvPath -NoTypeInformation -Encoding UTF8
} else {
    $emptyRow = ConvertTo-AssessmentRow -Alert ([pscustomobject]@{}) -TuningStatus $tuningStatus
    $header = ($emptyRow | ConvertTo-Csv -NoTypeInformation)[0]
    Set-Content -LiteralPath $csvPath -Value $header -Encoding UTF8
}
if ($IncludeTuningRules) {
    ConvertTo-Json -InputObject $tuning -Depth 100 | Set-Content -LiteralPath $tuningPath -Encoding UTF8
}
$metadata = [ordered]@{
    SchemaVersion = '1.0'
    TenantId = $TenantId.ToString()
    CollectedAtUtc = [datetimeoffset]::UtcNow.ToString('o')
    StartInclusiveUtc = $start.ToString('o')
    EndExclusiveUtc = $end.ToString('o')
    UniqueAlertCount = $rows.Count
    GraphPageCount = $pageInfo.PageCount
    GraphRawAlertCount = $pageInfo.RawAlertCount
    GraphUsedOffsetFallback = $pageInfo.UsedOffsetFallback
    TuningSnapshotStatus = $tuningStatus
    TuningAssociationCollection = if ($IncludeTuningRuleAlerts) { 'ExperimentalCollected' } else { 'NotCollected' }
    TuningAssociationDaysAgo = if ($null -ne $associationInfo) { $associationInfo.DaysAgo } else { $null }
    TuningAssociationTimestampField = if ($null -ne $associationInfo) { 'timeGenerated' } else { $null }
    TuningAssociationStartsBeforePortalLookback = if ($null -ne $associationInfo) { $associationInfo.StartsBeforePortalLookback } else { $null }
    TuningAssociationRuleCount = if ($null -ne $associationInfo) { $associationInfo.RuleCount } else { $null }
    TuningAssociationPageCount = if ($null -ne $associationInfo) { $associationInfo.PageCount } else { $null }
    TuningAssociationAlertCount = if ($null -ne $associationInfo) { $associationInfo.AssociationCount } else { $null }
    TuningAssociationMissingTitleCount = if ($null -ne $associationInfo) { $associationInfo.MissingTitleCount } else { $null }
    TuningImpactEvaluated = $false
    OperationalReadinessEvaluated = $false
}
ConvertTo-Json -InputObject $metadata -Depth 5 | Set-Content -LiteralPath $metadataPath -Encoding UTF8
Write-Host "Alerts collected: $($rows.Count). Load the CSV in the dashboard to assess coverage."
if ($null -ne $associationInfo) {
    Write-Host "Observed rule-alert associations: $($associationInfo.AssociationCount); the same alert may appear under multiple rules."
}
Write-Host "Alerts with a suppression-rule comment pattern: $matchingComments. Review the comments and their provenance; attribution is not verified."
Write-Host "CSV: $csvPath"
Write-Host "Metadata: $metadataPath"
if ($IncludeTuningRules) { Write-Host "Tuning snapshot: $tuningPath" }
Write-Warning 'Coverage is calculated in the offline dashboard. Tuning impact and operational readiness were not assessed.'
