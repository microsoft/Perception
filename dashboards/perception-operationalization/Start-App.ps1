#requires -Version 7.2
[CmdletBinding()]
param(
    [ValidateRange(1024,65535)][int]$Port = 8766,
    [string]$DataDirectory = (Join-Path $PSScriptRoot 'data'),
    [string]$BehaviorReportPath,
    [switch]$RefreshPerception,
    [switch]$SavePerceptionLinks,
    [switch]$RefreshThreatData,
    [switch]$ProbePerceptionHistory,
    [ValidateRange(1,180)][int]$HistoryProbeDays,
    [switch]$DashboardSync,
    [switch]$AllPerceptionHistory,
    [string]$DisplayCheckpoint,
    [switch]$UseSavedSessions,
    [ValidateRange(1,7)][int]$Days=7,
    [guid]$WebTenantId,
    [guid]$WebClientId,
    [string]$WebSecretPath,
    [switch]$NoOpen
)
$ErrorActionPreference = 'Stop'
if ($ProbePerceptionHistory -or $AllPerceptionHistory) {throw 'Historical content requests are disabled in this seven-day test build.'}
$probe=$null
if ($ProbePerceptionHistory -and ($RefreshThreatData -or $UseSavedSessions -or $RefreshPerception -or $SavePerceptionLinks)) {throw 'History diagnostics cannot be combined with collection switches.'}
if ($HistoryProbeDays -and !$ProbePerceptionHistory) {throw 'HistoryProbeDays requires ProbePerceptionHistory.'}
$fullSync=[bool]($RefreshThreatData -or $ProbePerceptionHistory)
if ($UseSavedSessions -and (!$fullSync -or $AllPerceptionHistory)) {throw 'UseSavedSessions needs a combined sync with the existing seven-day checkpoint.'}
if ($RefreshPerception -or $SavePerceptionLinks) {throw 'Perception-only collection has been removed. Use -RefreshThreatData with the existing web sign-in to collect Defender and Perception together.'}
if ($WebSecretPath -or $WebTenantId -or $WebClientId) {
    if (!$WebSecretPath -or !$WebTenantId -or !$WebClientId) {throw 'Web access requires WebTenantId, WebClientId and WebSecretPath.'}
}
$dist = Join-Path $PSScriptRoot 'dist'
if (-not (Test-Path (Join-Path $dist 'index.html') -PathType Leaf)) {
    throw 'No frontend build found. From v01, run npm ci and npm run build.'
}
$routes = @{}
function Register-Content($Path, $Type, [byte[]]$Bytes) {
    $routes[$Path] = @{type = $Type; bytes = $Bytes}
}
Register-Content '/' 'text/html; charset=utf-8' ([IO.File]::ReadAllBytes((Join-Path $dist 'index.html')))
foreach ($f in Get-ChildItem (Join-Path $dist 'assets') -File) {
    $type = switch ($f.Extension) { '.css' {'text/css'} '.js' {'text/javascript'} '.png' {'image/png'} }
    if ($type) {Register-Content "/assets/$($f.Name)" $type ([IO.File]::ReadAllBytes($f.FullName))}
}
[void][IO.Directory]::CreateDirectory($DataDirectory)
$workspace = & (Join-Path $PSScriptRoot 'Get-Workspace.ps1') -DataDirectory $DataDirectory -BehaviorReportPath $BehaviorReportPath
. (Join-Path $PSScriptRoot 'CollectionSettings.ps1')
. (Join-Path $PSScriptRoot 'Test-PerceptionWebAccess.ps1')
$collectionSettings=Get-CollectionSettings $DataDirectory $workspace.tenantId
if ($WebSecretPath) {
    $collectionSettings.tenantId=$WebTenantId.ToString()
    $collectionSettings.clientId=$WebClientId.ToString()
    $collectionSettings.secretPath=$ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($WebSecretPath)
}
if ($PSBoundParameters.ContainsKey('Days')) {$collectionSettings.days=$Days}
if ($fullSync -or $WebSecretPath) {$collectionSettings=ConvertTo-CollectionSettings $collectionSettings $workspace.tenantId -RequireRegistration}
$Days=$collectionSettings.days
if ($collectionSettings.mode -eq 'history') {$AllPerceptionHistory=$true}
$refreshSinceLatest=$collectionSettings.mode -eq 'latest' -and !$AllPerceptionHistory -and !$UseSavedSessions
$refreshFullWindow=$collectionSettings.mode -eq 'window' -and !$UseSavedSessions
$display=if ($DisplayCheckpoint) {
    & (Join-Path $PSScriptRoot 'collection\Get-CheckpointView.ps1') $workspace $DisplayCheckpoint
} else {$workspace}
Register-Content '/api/workspace' 'application/json; charset=utf-8' ([Text.Encoding]::UTF8.GetBytes(($display | ConvertTo-Json -Depth 20 -Compress)))
$display=$null
$refreshStatus=[hashtable]::Synchronized(@{state='idle';stage='No background refresh';records=0;updatedAt=[datetimeoffset]::UtcNow;canReloadLocal=$true;days=$Days})
$refreshJob=$null
$localReload=$false
$recoverNonFailedSessions=$false
. (Join-Path $PSScriptRoot 'behavior\Invoke-LocalBehaviorAnalysis.ps1')
$behaviorState=@{job=$null;status=[hashtable]::Synchronized(@{state='idle';stage='No AI analysis running';updatedAt=[datetimeoffset]::UtcNow.ToString('o')})}
$worker={
    param($root,$dataDir,$tenant,$access,$days,$previous,$progressInfo,$client,$accountKey,$allHistory,$savedOnly,$latest,$fullWindow,$authentication,$recoverNonFailed,$probeHistory,$historyProbeDays)
    $ErrorActionPreference='Stop'
    try {
            . (Join-Path $root 'Test-PerceptionWebAccess.ps1')
            $tokenProvider=if ($authentication) { {param([switch]$ForceRefresh) Get-CollectorAccessToken -Authentication $authentication -ForceRefresh:$ForceRefresh} }
            if ($probeHistory) {
                $progressInfo.stage='Checking known historical Graph sessions; no collection or saved-file changes'
                $diagnosticArgs=@{TenantId=$tenant;AccessToken=$access;AccessTokenProvider=$tokenProvider;Workspace=$previous;DataDirectory=$dataDir;ProbePerceptionHistory=$true}
                if ($historyProbeDays) {$diagnosticArgs.HistoryProbeDays=$historyProbeDays}
                $diagnostic=& (Join-Path $root 'collection\Update-ThreatWorkspace.ps1') @diagnosticArgs
                return @{type='application/json; charset=utf-8';bytes=[Text.Encoding]::UTF8.GetBytes(($previous | ConvertTo-Json -Depth 20 -Compress));workspace=$previous;historyProbe=$diagnostic}
            }
            if (!$accountKey) {throw 'Missing account identity for resumable sync.'}
            $key=if ($latest -or $fullWindow -or $allHistory) {
                "$tenant|$client|$accountKey|$days|$(if ($latest) {'latest'} elseif ($fullWindow) {'window'} else {'history'})|$($previous.perceptionSync.until)"
            } else {
                "$tenant|$client|$accountKey|$days|$($previous.asOf)|$($previous.defenderSync.until)$(if (!$allHistory) {'|modified-7d'})"
            }
            $hash=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($key)))
            $prefix="sync-modified7-$hash"
            $checkpoint=$null
            $floor=[datetimeoffset]::UtcNow.AddDays(-$days)
            foreach ($candidate in Get-ChildItem -LiteralPath $dataDir -Directory -Filter "$prefix-*" | Sort-Object Name -Descending) {
                $path=Join-Path $candidate.FullName 'collection-request.json'
                if (![IO.File]::Exists($path)) {continue}
                $pin=[IO.File]::ReadAllText($path) | ConvertFrom-Json -AsHashtable
                if ([datetimeoffset]$pin.until -gt $floor -and ([datetimeoffset]$pin.since -ge $floor -or [IO.File]::Exists((Join-Path $candidate.FullName 'baseline.json')))) {$checkpoint=$candidate.FullName;break}
            }
            if (!$checkpoint) {
                if ($recoverNonFailed -or $savedOnly) {throw 'No current modified-time checkpoint. Start Collect / refresh data; older checkpoints remain on disk.'}
                $checkpoint=[IO.Directory]::CreateDirectory((Join-Path $dataDir "$prefix-$([datetime]::UtcNow.Ticks)")).FullName
            }
            $lock=[IO.File]::Open((Join-Path $checkpoint 'writer.lock'),'OpenOrCreate','ReadWrite','None')
            $updated=& (Join-Path $root 'collection\Update-ThreatWorkspace.ps1') -TenantId $tenant -AccessToken $access -AccessTokenProvider $tokenProvider -Workspace $previous -DataDirectory $dataDir -Days $days -CheckpointDirectory $checkpoint -RecentSessions:(!$allHistory -and !$savedOnly) -UseSavedSessions:$savedOnly -SinceLatest:$latest -FullWindow:$fullWindow -RecoverNonFailedSessions:$recoverNonFailed
        . (Join-Path $root 'behavior\Get-SavedOutcomeAnalysis.ps1')
        Set-SavedOutcomeProjection $updated $dataDir
        $mapView=& (Join-Path $root 'Get-Workspace.ps1') -DataDirectory $dataDir
        $updated.outcomeMapRuns=$mapView.outcomeMapRuns
        $updated.agentReview=$mapView.agentReview
        $updated.Remove('evidence')
        $bytes=[Text.Encoding]::UTF8.GetBytes(($updated | ConvertTo-Json -Depth 20 -Compress))
        if ($lock -and !$savedOnly -and !$updated.perceptionCoverage.partial -and $updated['collectionComplete'] -ne $false) {
            $lock.Dispose()
            try {[IO.Directory]::Delete($checkpoint,$true)} catch [IO.IOException],[UnauthorizedAccessException] {Write-Warning 'Snapshot published; old checkpoint could not be removed.'}
        }
        @{type='application/json; charset=utf-8';bytes=$bytes;workspace=$updated}
    } finally {if ($lock) {$lock.Dispose()};if ($authentication) {Clear-CollectorAuthentication $authentication} else {$access.Dispose()}}
}
$listener = [Net.HttpListener]::new()
$url = "http://127.0.0.1:$Port/"
$listener.Prefixes.Add($url)
try {
    $listener.Start()
    if ($RefreshThreatData -or $ProbePerceptionHistory) {
        $probe=Start-PerceptionWebProbe ([guid]$collectionSettings.tenantId) ([guid]$collectionSettings.clientId) $collectionSettings.secretPath -IncludeDefender -Port $Port
        $refreshStatus.state='signIn';$refreshStatus.stage='Complete Microsoft sign-in within five minutes.'
    }
    Write-Host "Perception Operationalization Dashboard: $url"
    if (-not $NoOpen) {Start-Process $url}
    while ($listener.IsListening) {
        $ctx = $listener.GetContext()
        $res = $ctx.Response
        try {
            $res.Headers['Cache-Control'] = 'no-store'
            $res.Headers['X-Content-Type-Options'] = 'nosniff'
            $res.Headers['Referrer-Policy'] = 'no-referrer'
            $res.Headers['Content-Security-Policy'] = "default-src 'none'; script-src 'self'; style-src 'self' 'unsafe-inline'; img-src 'self' data:; connect-src 'self'; frame-ancestors 'none'; base-uri 'none'"
            if ($behaviorState.job -and $behaviorState.job.State -in 'Completed','Failed','Stopped') {
                try {
                    $result=Receive-Job $behaviorState.job -ErrorAction Stop
                    if ($behaviorState.job.State -ne 'Completed') {throw 'No completed operation result.'}
                    if ($behaviorState.status.operation -eq 'signin-model') {
                        if ($result.cancelled) {
                            $behaviorState.status.state='cancelled'
                            $behaviorState.status.stage='Model browser sign-in cancelled. Saved evidence and report are unchanged.'
                        } elseif ($result.signedIn -eq $true) {
                            $behaviorState.status.state='signedIn'
                            $behaviorState.status.stage='Model browser sign-in completed. Approve model use and run AI analysis. Model permissions are checked during analysis; no evidence has been sent.'
                        } else {throw 'Model browser sign-in did not return a result.'}
                    } else {
                        if ($result.bytes -isnot [byte[]]) {throw 'No completed analysis result.'}
                        $workspace=$result.workspace
                        if ($behaviorState.status.operation -notin 'extract-outcomes','review-alignment') {
                            if (!$localReload) {$DisplayCheckpoint=$null}
                            $BehaviorReportPath=$result.reportPath
                        }
                        $routes['/api/workspace']=@{type='application/json; charset=utf-8';bytes=$result.bytes}
                        $behaviorState.status.state='complete'
                        $behaviorState.status.stage=if ($behaviorState.status.operation -eq 'review-alignment') {'Report-alignment review saved. Execution checks remain separate; conversation and tool behavior are not assessed.'} else {'AI analysis saved. Graph updated from local v3 evidence.'}
                    }
                } catch {
                    $behaviorState.status.state='failed'
                    $message=$_.Exception.Message
                    $failure=Get-LocalBehaviorFailure $_
                    $behaviorState.status.failure=$failure
                    $behaviorState.status.stage=$failure.message
                    if ($behaviorState.status.operation -eq 'review-alignment' -and $behaviorState.status.counts) {
                        $counts=$behaviorState.status.counts
                        $behaviorState.status.stage+=" $($counts.completedSessions) of $($counts.totalSessions) reviews saved; $($counts.remainingSessions) remaining. Approve model use and select Retry report alignment to reuse unchanged reviews."
                    } elseif ($behaviorState.status.operation -eq 'extract-outcomes' -and $behaviorState.status.counts) {
                        $counts=$behaviorState.status.counts
                        $behaviorState.status.stage+=" $($counts.completedReports) of $($counts.totalReports) eligible reports saved; $($counts.remainingReports) remaining. Approve model use and select Retry report extraction to reuse unchanged reports."
                    }
                    Write-Warning "Behavior analysis failed: $message"
                } finally {
                    $behaviorState.status.updatedAt=[datetimeoffset]::UtcNow.ToString('o')
                    Remove-Job $behaviorState.job -Force
                    $behaviorState.job=$null
                }
            }
            if ($refreshJob -and $refreshJob.State -in 'Completed','Failed','Stopped') {
                try {
                    $result=Receive-Job $refreshJob -ErrorAction Stop
                    if ($refreshJob.State -ne 'Completed' -or $result.bytes -isnot [byte[]]) {throw 'No completed refresh result.'}
                    $workspace=$result.workspace
                    $routes['/api/workspace']=@{type=$result.type;bytes=$result.bytes}
                    $refreshStatus.state='complete';$refreshStatus.stage='Snapshot ready. Reload the dashboard.'
                    if ($localReload) {
                        $refreshStatus.stage='Saved workspace reloaded. No Graph requests made.'
                    }
                    elseif ($fullSync -and $workspace.sessionWindow) {
                        $window=$workspace.sessionWindow
                        $refreshStatus.stage="Snapshot ready: $($window.checked) sessions checked since $($window.since); $($window.listed) listed, $($window.undated) without usable timestamps."
                    }
                    if (!$localReload -and $workspace.perceptionCoverage.partial -and $workspace.perceptionCoverage.lastFailure) {
                        $refreshStatus.state='partial';$refreshStatus.stage="Partial Perception coverage: $($workspace.perceptionCoverage.lastFailure). Verified and earlier links retained. Reload the dashboard."
                    }
                    elseif (!$localReload -and $UseSavedSessions) {
                        $refreshStatus.state='partial';$refreshStatus.stage="Saved set checked: $($workspace.perceptionCoverage.checked) unique sessions. Tenant-wide list incomplete. Reload the dashboard."
                    }
                    if (!$localReload -and $workspace['collectionComplete'] -eq $false -and $workspace['collectionCoverage']) {
                        $refreshStatus.state='partial'
                        $parts=@(foreach ($source in 'perception','defender') {
                            $sourceCoverage=$workspace.collectionCoverage[$source]
                            if (!$sourceCoverage.complete) {"${source}: $($sourceCoverage.failure)"}
                        })
                        $refreshStatus.stage="Available evidence published with partial collection. $($parts -join ' ') Completed pages retained."
                        if ($workspace.perceptionCoverage.scope -eq 'non-failed-recovery') {
                            $refreshStatus.stage="Targeted non-failed recovery published with partial coverage. $($parts -join ' ') The unfiltered listing was not restarted."
                        }
                    }
                    if ($ProbePerceptionHistory -and !$localReload) {
                        if (!$result.historyProbe) {throw 'History diagnostic did not return results.'}
                        $refreshStatus.historyProbe=$result.historyProbe
                        $refreshStatus.state='complete'
                        $refreshStatus.stage='Read-only history diagnostic finished. Inspect historyProbe for individual HTTP results. Saved snapshot unchanged.'
                    }
                } catch {
                    $refreshStatus.state='failed'
                    $location=if ($_.InvocationInfo.ScriptName) {" at $([IO.Path]::GetFileName($_.InvocationInfo.ScriptName)):$($_.InvocationInfo.ScriptLineNumber)"} else {''}
                    $diagnostic="$($_.Exception.GetType().Name)$location"
                    $detail=if ($refreshStatus.requestDetail) {"$($refreshStatus.requestDetail) ($diagnostic)"} else {$diagnostic}
                    $refreshStatus.stage="Collection failed during $($refreshStatus.stage): $detail. Previous snapshot retained."
                    Write-Warning $refreshStatus.stage
                } finally {
                    $refreshStatus.updatedAt=[datetimeoffset]::UtcNow
                    Remove-Job $refreshJob -Force
                    $refreshJob=$null
                    $localReload=$false
                }
            }
            if ($probe -and [datetime]::UtcNow -gt $probe.deadline) {
                $probe=$null
                $refreshStatus.state='failed';$refreshStatus.stage='Sign-in expired. Start a new sync.'
                $refreshStatus.updatedAt=[datetimeoffset]::UtcNow
            }
            if ($ctx.Request.Url.AbsolutePath -ceq '/api/refresh-status') {
                $status=@{}
                [Threading.Monitor]::Enter($refreshStatus.SyncRoot)
                try {foreach ($k in $refreshStatus.Keys) {$status[$k]=$refreshStatus[$k]}} finally {[Threading.Monitor]::Exit($refreshStatus.SyncRoot)}
                $status.settings=$collectionSettings
                $status.secretAvailable=if ($collectionSettings.secretPath -clike 'dpapi:*') {
                    [IO.File]::Exists((Get-CollectionSecretFile $collectionSettings.secretPath))
                } else {[bool]$collectionSettings.secretPath}
                $status.requiresSetup=[bool]$workspace['requiresSetup']
                if ($status.requiresSetup) {$status.canReloadLocal=$false}
                $status.lastDefenderPull=$workspace.defenderSync.until
                $status.lastPerceptionPull=$workspace.perceptionSync.until
                $status.canRecoverNonFailedSessions=[bool]($workspace.perceptionCoverage.lastFailure -match '^HTTP 400 listing sessions on page ' -or $workspace.perceptionCoverage.scope -in 'saved-pages','non-failed-recovery')
                $status.statusRecovery=$workspace.perceptionCoverage.statusRecovery
                $status.operationBusy=[bool]($probe -or $refreshJob -or $behaviorState.job)
                Register-Content '/api/refresh-status' 'application/json; charset=utf-8' ([Text.Encoding]::UTF8.GetBytes(($status | ConvertTo-Json -Depth 6 -Compress)))
            }
            $route = $routes[$ctx.Request.Url.AbsolutePath]
            if ($ctx.Request.Url.AbsolutePath -ceq '/api/saved-report') {
                $req=$ctx.Request
                if ($req.HttpMethod -cne 'GET' -or $req.Headers['X-Workspace-Report'] -cne 'read' -or
                    $req.Headers['Host'] -cne "127.0.0.1:$Port") {$res.StatusCode=403;continue}
                $sessionId=$req.QueryString['session']
                $hash=$req.QueryString['hash']
                $entry=$workspace.outcomeAnalysis.sessionCoverage.Where({$_.sessionId -ceq $sessionId},'First')
                $files=@($entry.files | Where-Object {$_.hash -ceq $hash})
                if (!$sessionId -or $hash -cnotmatch '^[A-F0-9]{64}$' -or !$files.Count) {$res.StatusCode=404;continue}
                try {
                    $text=& (Join-Path $PSScriptRoot 'Get-SavedReport.ps1') $DataDirectory $workspace.tenantId $sessionId $files[0].outputId $hash
                    if (!$text) {$res.StatusCode=409;continue}
                    $res.ContentType='text/plain; charset=utf-8'
                    $bytes=[Text.Encoding]::UTF8.GetBytes($text)
                    $res.OutputStream.Write($bytes,0,$bytes.Length)
                } catch [IO.IOException],[System.Text.Json.JsonException],[System.Management.Automation.MethodInvocationException] {
                    Write-Warning "Saved report read failed: $($_.Exception.GetType().Name)"
                    $res.StatusCode=500
                }
            }
            elseif ($ctx.Request.Url.AbsolutePath -ceq '/api/behavior-analysis') {
                Invoke-LocalBehaviorRequest $ctx.Request $res $DataDirectory $Port $behaviorState $workspace.tenantId $routes['/api/workspace'].bytes ([bool]($probe -or $refreshJob))
            }
            elseif ($ctx.Request.Url.AbsolutePath -ceq '/api/foundry-settings') {
                if ($behaviorState.job -and $ctx.Request.HttpMethod -ceq 'POST') {
                    $res.StatusCode=409
                    $res.ContentType='application/json; charset=utf-8'
                    $bytes=[Text.Encoding]::UTF8.GetBytes('{"error":"Wait for the current AI analysis to finish before changing Foundry settings."}')
                    $res.OutputStream.Write($bytes,0,$bytes.Length)
                }
                else {
                    & (Join-Path $PSScriptRoot 'FoundrySettings.ps1') $ctx.Request $res $DataDirectory $Port
                }
            }
            elseif ($ctx.Request.Url.AbsolutePath -ceq '/api/collection') {
                $req=$ctx.Request
                $res.ContentType='application/json; charset=utf-8'
                $origin=$req.Headers['Origin']
                if ($req.HttpMethod -cne 'POST') {$res.StatusCode=405;$res.Headers['Allow']='POST'}
                elseif (!$req.IsLocal -or $origin -cnotin "http://127.0.0.1:$Port","http://localhost:$Port" -or $origin -cne $req.Url.GetLeftPart('Authority') -or $req.Headers['X-Workspace-Sync'] -cne '1') {$res.StatusCode=403}
                elseif ($req.ContentType -notmatch '^application/json(?:;|$)' -or $req.ContentLength64 -notin 1..8192) {$res.StatusCode=400}
                else {
                    $reader=[IO.StreamReader]::new($req.InputStream,[Text.Encoding]::UTF8)
                    $requestError=$null;$body=$null;$newSecret=$false
                    try {
                        $body=$reader.ReadToEnd() | ConvertFrom-Json -AsHashtable -Depth 5
                        if ($body -isnot [hashtable] -or $body['action'] -cnotin 'save-settings','collect','recover-nonfailed','cancel-signin','remove-secret') {throw 'Invalid operation.'}
                        $newSecret=$body.ContainsKey('clientSecret')
                        if ($newSecret -and ($body.action -cne 'save-settings' -or $body.clientSecret -isnot [string] -or
                            [string]::IsNullOrWhiteSpace($body.clientSecret) -or $body.clientSecret -match '[\x00-\x1f\x7f]' -or $body.clientSecret.Length -gt 2048)) {
                            throw 'Invalid secret.'
                        }
                        $requestedSettings=if ($body.action -eq 'remove-secret') {
                            if ($collectionSettings.secretPath -cnotlike 'dpapi:*' -or $body.settings.secretPath -cne $collectionSettings.secretPath) {throw 'No matching encrypted secret.'}
                            $copy=@{}+$collectionSettings
                            $copy.secretPath=''
                            $copy
                        } elseif ($body.action -ne 'cancel-signin') {
                            $settingsTenant=if ($workspace['requiresSetup']) {[string]$body.settings.tenantId} else {$workspace.tenantId}
                            if ($newSecret) {
                                $body.settings.secretPath='dpapi:'+ [guid]::NewGuid().ToString('N')
                            } elseif ($body.settings.secretPath -clike 'dpapi:*' -and
                                ($body.settings.secretPath -cne $collectionSettings.secretPath -or $body.settings.clientId -ne $collectionSettings.clientId)) {
                                throw 'Registration changed.'
                            }
                            ConvertTo-CollectionSettings $body['settings'] $settingsTenant -RequireRegistration -NewSecret:$newSecret
                        }
                    } catch {
                        $requestError='Invalid collection request. Check the registration IDs, credential and refresh window.'
                    } finally {$reader.Dispose()}
                    $reply=@{}
                    if ($requestError) {$res.StatusCode=400;$reply.error=$requestError}
                    elseif ($body.action -eq 'cancel-signin') {
                        if (!$probe) {$res.StatusCode=409;$reply.error='No sign-in is pending.'}
                        else {$probe=$null;$refreshStatus.state='idle';$refreshStatus.stage='Sign-in cancelled. Saved evidence is unchanged.';$reply.state='idle'}
                    }
                    elseif ($probe -or $refreshJob -or $behaviorState.job) {$res.StatusCode=409;$reply.error='Another workspace operation is in progress.'}
                    elseif ($body.action -eq 'recover-nonfailed' -and $workspace.perceptionCoverage.lastFailure -notmatch '^HTTP 400 listing sessions on page ' -and $workspace.perceptionCoverage.scope -notin 'saved-pages','non-failed-recovery') {
                        $res.StatusCode=409;$reply.error='Non-failed recovery is available only after a session-list failure or partial recovery.'
                    }
                    elseif ($body.action -eq 'recover-nonfailed' -and @('tenantId','clientId','secretPath','days','mode').Where({$requestedSettings[$_] -cne $collectionSettings[$_]}).Count) {
                        $res.StatusCode=409;$reply.error='Keep the existing registration and collection scope when recovering non-failed sessions.'
                    }
                    else {
                        try {
                            if ($workspace['requiresSetup']) {
                                $null=& (Join-Path $PSScriptRoot 'Initialize-Workspace.ps1') -TenantId ([guid]$requestedSettings.tenantId) -DataDirectory $DataDirectory
                                $workspace=& (Join-Path $PSScriptRoot 'Get-Workspace.ps1') -DataDirectory $DataDirectory -BehaviorReportPath $BehaviorReportPath
                                $collectionSettings.tenantId=$workspace.tenantId
                                Register-Content '/api/workspace' 'application/json; charset=utf-8' ([Text.Encoding]::UTF8.GetBytes(($workspace | ConvertTo-Json -Depth 20 -Compress)))
                                $reply.workspaceInitialized=$true
                            }
                            $previousRef=$collectionSettings.secretPath
                            if ($newSecret) {
                                Save-EncryptedRegistration $DataDirectory $requestedSettings $body.clientSecret
                            } else {
                                Save-CollectionSettings $DataDirectory $requestedSettings
                            }
                            $collectionSettings=$requestedSettings
                            if ($previousRef -clike 'dpapi:*' -and $previousRef -cne $collectionSettings.secretPath) {
                                [IO.File]::Delete((Get-CollectionSecretFile $previousRef))
                            }
                            $Days=$collectionSettings.days
                            $refreshStatus.days=$Days
                            $reply.settings=$collectionSettings
                            if ($body.action -in 'collect','recover-nonfailed') {
                                $recoverNonFailedSessions=$body.action -eq 'recover-nonfailed'
                                $fullSync=$true;$AllPerceptionHistory=$collectionSettings.mode -eq 'history';$UseSavedSessions=$false
                                $refreshSinceLatest=$collectionSettings.mode -eq 'latest';$refreshFullWindow=$collectionSettings.mode -eq 'window'
                                $probe=Start-PerceptionWebProbe ([guid]$collectionSettings.tenantId) ([guid]$collectionSettings.clientId) $collectionSettings.secretPath -IncludeDefender -Port $Port
                                $refreshStatus.state='signIn'
                                $refreshStatus.stage=if ($recoverNonFailedSessions) {'Complete Microsoft web sign-in within five minutes for targeted non-failed recovery. The unfiltered listing will not restart.'} else {'Complete the existing Microsoft web sign-in within five minutes. Collection starts afterward.'}
                                $refreshStatus.records=0;$refreshStatus.requestDetail=$null
                                $reply.state='signIn';$res.StatusCode=202
                            } else {$reply.state='saved'}
                        } catch {
                            $res.StatusCode=500;$reply.error='Could not finish updating the registration or starting sign-in. Reload settings and check Windows profile access.'
                            Write-Warning "Registration operation failed ($($_.Exception.GetType().Name))."
                        }
                    }
                    $body=$null
                    $refreshStatus.updatedAt=[datetimeoffset]::UtcNow
                    $bytes=[Text.Encoding]::UTF8.GetBytes(($reply | ConvertTo-Json -Depth 5 -Compress))
                    $res.OutputStream.Write($bytes,0,$bytes.Length)
                }
            }
            elseif ($ctx.Request.Url.AbsolutePath -ceq '/api/reload-local') {
                $req=$ctx.Request
                $origin=$req.Headers['Origin']
                if ($req.HttpMethod -cne 'POST') {$res.StatusCode=405;$res.Headers['Allow']='POST'}
                elseif (!$req.IsLocal -or $origin -cnotin "http://127.0.0.1:$Port","http://localhost:$Port" -or $origin -cne $req.Url.GetLeftPart('Authority') -or $req.Headers['X-Workspace-Sync'] -cne '1') {$res.StatusCode=403}
                elseif ($probe -or $refreshJob -or $behaviorState.job) {$res.StatusCode=409}
                else {
                    try {
                        $refreshJob=Start-ThreadJob -ArgumentList $PSScriptRoot,$DataDirectory,$BehaviorReportPath,$DisplayCheckpoint -ScriptBlock {
                            param($root,$dir,$behavior,$checkpoint)
                            $ErrorActionPreference='Stop'
                            $saved=& (Join-Path $root 'Get-Workspace.ps1') -DataDirectory $dir -BehaviorReportPath $behavior
                            $view=if ($checkpoint) {& (Join-Path $root 'collection\Get-CheckpointView.ps1') $saved $checkpoint} else {$saved}
                            @{type='application/json; charset=utf-8';bytes=[Text.Encoding]::UTF8.GetBytes(($view | ConvertTo-Json -Depth 20 -Compress));workspace=$saved}
                        }
                        $localReload=$true
                        $refreshStatus.state='running';$refreshStatus.stage='Loading local incidents and saved Perception links'
                        $refreshStatus.records=0;$refreshStatus.requestDetail=$null;$res.StatusCode=202
                    } catch {
                        $refreshStatus.state='failed';$refreshStatus.stage='Could not start local reload. Previous view retained.'
                        $res.StatusCode=500
                    }
                    $refreshStatus.updatedAt=[datetimeoffset]::UtcNow
                }
            }
            elseif ($ctx.Request.HttpMethod -notin 'GET','HEAD') {$res.StatusCode = 405; $res.Headers['Allow'] = 'GET, HEAD'}
            elseif ($ctx.Request.Url.AbsolutePath -ceq '/auth/callback') {
                $req=$ctx.Request
                if (!$probe -or $req.HttpMethod -cne 'GET' -or !$req.IsLocal -or $req.Url.GetLeftPart('Path') -cne $probe.redirect -or
                    [datetime]::UtcNow -gt $probe.deadline -or $req.QueryString['state'] -cne $probe.state) {
                    $res.StatusCode=400
                } else {
                    $pendingProbe=$probe; $probe=$null
                    try {
                        if ($fullSync) {
                            $access=Complete-PerceptionWebProbe $pendingProbe $req -ForRefresh
                            try {
                                if ($workspace.tenantId -ne $collectionSettings.tenantId) {throw 'Web sign-in tenant differs from the workspace.'}
                                $refreshStatus.stage=if ($recoverNonFailedSessions) {'Starting targeted non-failed recovery'} else {'Starting collection'}
                                $refreshStatus.requestDetail=$null
                                $refreshJob=Start-ThreadJob -ScriptBlock $worker -ArgumentList $PSScriptRoot,$DataDirectory,([guid]$collectionSettings.tenantId),$access,$Days,$workspace,$refreshStatus,([guid]$collectionSettings.clientId),$pendingProbe.accountKey,([bool]$AllPerceptionHistory),([bool]$UseSavedSessions),([bool]$refreshSinceLatest),([bool]$refreshFullWindow),$pendingProbe['authentication'],([bool]$recoverNonFailedSessions),([bool]$ProbePerceptionHistory),$HistoryProbeDays
                            } catch {if ($pendingProbe['authentication']) {Clear-CollectorAuthentication $pendingProbe.authentication} else {$access.Dispose()};throw}
                            $refreshStatus.state='running'
                            $res.StatusCode=202
                            $message='Sign-in succeeded. Return to the dashboard to follow refresh progress.'
                        } else {$message=Complete-PerceptionWebProbe $pendingProbe $req;$refreshStatus.state='idle';$refreshStatus.stage='Sign-in test complete.'}
                    }
                    catch {
                        $res.StatusCode=400
                        $message=if ($_.Exception.Message -match '^(Sign-in did not return an authorization code|Token exchange unsuccessful|Account lookup unsuccessful|The delegated (Defender incident|Perception) read scope was not granted|Collection sign-in did not provide renewable credentials|Perception session-list test unsuccessful|Perception collection failed|Web sign-in tenant differs)') {$_.Exception.Message} else {"Delegated operation failed at $($_.InvocationInfo.ScriptName | Split-Path -Leaf):$($_.InvocationInfo.ScriptLineNumber) ($($_.Exception.GetType().Name))."}
                        $refreshStatus.state='failed';$refreshStatus.stage=$message
                    } finally {$pendingProbe=$null;$refreshStatus.updatedAt=[datetimeoffset]::UtcNow}
                    Write-Host $message
                    $res.ContentType='text/plain; charset=utf-8'
                    $bytes=[Text.Encoding]::UTF8.GetBytes($message)
                    $res.OutputStream.Write($bytes,0,$bytes.Length)
                }
            }
            elseif (-not $route) {$res.StatusCode = 404}
            else {
                $res.ContentType = $route.type
                $res.ContentLength64 = $route.bytes.Length
                if ($ctx.Request.HttpMethod -eq 'GET') {$res.OutputStream.Write($route.bytes, 0, $route.bytes.Length)}
            }
        } catch [Net.HttpListenerException], [IO.IOException] {
            Write-Warning "Local response interrupted: $($_.Exception.Message)"
        } finally {
            try {$res.Close()} catch [Net.HttpListenerException],[IO.IOException] {
                Write-Warning "Local response interrupted on close: $($_.Exception.Message)"
            }
        }
    }
} finally {$listener.Close();if ($refreshJob) {Remove-Job $refreshJob -Force};if ($behaviorState.job) {Remove-Job $behaviorState.job -Force}}
