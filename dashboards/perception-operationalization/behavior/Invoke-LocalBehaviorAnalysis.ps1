function Get-LocalBehaviorSources([string]$DataDirectory) {
    @(Get-ChildItem -LiteralPath $DataDirectory -File | Where-Object {
        $_.Name -eq 'Threat-Workspace.json' -and
        !($_.Attributes -band [IO.FileAttributes]::ReparsePoint)
    } | Sort-Object LastWriteTimeUtc -Descending | ForEach-Object {
        @{id=$_.Name;modifiedAt=$_.LastWriteTimeUtc.ToString('o');bytes=$_.Length}
    })
}

function Get-LocalBehaviorFailure([Management.Automation.ErrorRecord]$Failure) {
    $exception=$Failure.Exception
    while ($exception) {
        if ($exception.Data.Contains('ModelHttpStatusCode')) {
            $code=[int]$exception.Data['ModelHttpStatusCode']
            $action=switch ($code) {
                401 {'Sign in to model again, then retry.'}
                403 {'Check model access permissions and the configured tenant, then retry.'}
                429 {'The model rate limit was reached. Wait before retrying.'}
                {$_ -ge 500} {'The model service is unavailable. Wait before retrying.'}
                default {'Check the configured model endpoint and deployment before retrying.'}
            }
            return @{code='model-http';httpStatus=$code;message="Model request failed (HTTP $code). $action Previous report retained."}
        }
        if ($exception.Data.Contains('ModelFailureKind')) {
            $kind=[string]$exception.Data['ModelFailureKind']
            $message=switch ($kind) {
                'timeout' {'The model request timed out. Check connectivity and retry.'}
                'transport' {'The model request could not complete. Check connectivity and retry.'}
                'incomplete-response' {'The model returned an incomplete response. Check the deployment and output-token limit before retrying.'}
                default {'The model response could not be validated. Retry the unfinished review; repeated failures require checking the deployment.'}
            }
            return @{code=$kind;message="$message Previous report retained."}
        }
        $exception=$exception.InnerException
    }
    $message=$Failure.Exception.Message
    if ($message -match '^Agent review (returned an invalid (assessment or findings|summary|finding)|cited text absent from the submitted report excerpts)\. Previous review retained\.$') {
        return @{code='invalid-review';message="$message Retry the unfinished review; completed reviews are retained."}
    }
    if ($message -match '^Outcome extraction (returned an invalid items array \(maximum 12\)|returned an invalid kind or status|returned an invalid evidence reference|returned invalid (title|detail|priority|excerpt) text|cited text absent from its original report)\. Previous report retained\.$') {
        return @{code='invalid-outcome';message="$message Retry the unfinished extraction; completed reports are retained."}
    }
    if ($message -match '^(Local evidence|No eligible local runs|Configure the Foundry|Azure CLI|Model browser sign-in)') {
        return @{code='configuration-or-evidence';message="$message Previous report retained."}
    }
    @{code='analysis-failed';message='AI analysis failed. Previous report retained. Check the server console for details.'}
}

function Read-SavedBehaviorContent($Document) {
    $body=$Document
    $collectorEvidence=$Document -is [hashtable] -and $Document['evidence'] -is [hashtable]
    if ($collectorEvidence) {$body=$Document.evidence}
    $items=@{}
    function Get-ContentItem([string]$Id,[string]$Title) {
        if (!$Id) {throw 'Saved Perception content needs a session or content ID so its source remains traceable.'}
        if (!$items.ContainsKey($Id)) {$items[$Id]=@{id=$Id;displayName=$Title;parts=[Collections.Generic.List[string]]::new();hasDetails=$false}}
        $items[$Id]
    }
    function Add-ContentText($Item,[string]$Text) {
        if (![string]::IsNullOrWhiteSpace($Text) -and !$Item.parts.Contains($Text)) {$Item.parts.Add($Text)}
    }
    $sourceSessions=if ($body -is [array]) {$body} elseif ($body -is [hashtable] -and $body['sessions'] -is [array]) {$body.sessions} else {@()}
    foreach ($session in $sourceSessions) {
        if (($session['state'] ?? $session['status']) -eq 'failed' -or $session['collectionSkippedReason'] -eq 'failed-session') {continue}
        if ($collectorEvidence) {
            $hasReport=@($session['markdownOutputs'] | Where-Object {$_ -and !$_['error'] -and ![string]::IsNullOrWhiteSpace([string]$_['content'])}).Count -gt 0
            $hasMessages=@($session['runs'] | Where-Object {$_ -and ($_['state'] ?? $_['status']) -ne 'failed'} |
                ForEach-Object {$_['messages']} | Where-Object {$_ -and ![string]::IsNullOrWhiteSpace([string]$_['content'])}).Count -gt 0
            if (!$hasReport -and !$hasMessages) {continue}
        }
        $item=Get-ContentItem $session.id ($session['displayName'] ?? $session['title'])
        if ($item.displayName) {Add-ContentText $item "Saved session title: $($item.displayName)"}
        foreach ($output in $session['markdownOutputs']) {
            if (!$output['error'] -and ![string]::IsNullOrWhiteSpace([string]$output['content'])) {
                Add-ContentText $item "Saved session output: $($output.content)";$item.hasDetails=$true
            }
        }
        foreach ($inputItem in $session['inputs']) {
            if ($inputItem['value'] -is [string] -and ![string]::IsNullOrWhiteSpace($inputItem.value)) {
                Add-ContentText $item "Saved session input ($($inputItem['kind'])): $($inputItem.value)";$item.hasDetails=$true
            }
        }
        foreach ($run in $session['runs']) {
            if (($run['state'] ?? $run['status']) -eq 'failed') {continue}
            foreach ($message in $run['messages']) {
                if (![string]::IsNullOrWhiteSpace([string]$message['content'])) {
                    Add-ContentText $item "Saved message ($($message['role'])): $($message.content)";$item.hasDetails=$true
                }
            }
        }
    }
    if ($Document -is [hashtable] -and !$collectorEvidence) {
        foreach ($incident in $Document['incidents']) {
            foreach ($session in $incident['sessions']) {
                $item=Get-ContentItem $session.id $session['title']
                if ($item.displayName) {Add-ContentText $item "Saved session title: $($item.displayName)"}
                if ($incident['title']) {Add-ContentText $item "Linked Defender incident title (context, not a transcript): $($incident.title)"}
            }
        }
        foreach ($comparison in $Document['comparisons']) {
            $item=Get-ContentItem $comparison.sessionId $comparison['title']
            if ($item.displayName) {Add-ContentText $item "Saved session title: $($item.displayName)"}
            $facts=@(foreach ($key in 'defenderStatus','perceptionStatus','defenderSeverity','perceptionSeverity','defenderClassification','perceptionClassification','defenderDetermination','perceptionDetermination','rationale') {
                if (![string]::IsNullOrWhiteSpace([string]$comparison[$key])) {"${key}: $($comparison[$key])"}
            })
            if ($facts.Count) {Add-ContentText $item ("Saved comparison (not the original conversation):`n"+($facts -join "`n"));$item.hasDetails=$true}
        }
    }
    $titleOnly=0
    $sessions=@(foreach ($item in $items.Values) {
        if (!$item.parts.Count) {continue}
        if (!$item.hasDetails) {$titleOnly++}
        @{id=$item.id;displayName=$item.displayName;state='saved-content';createdAt='';tags=@();markdownOutputs=@()
          contentText=($item.parts -join "`n`n");metadataOnly=!$item.hasDetails
          runs=@(@{id="content:$($item.id)";agent=@{agentDefinitionName='Saved Perception content';displayName='Saved Perception content'}
            state='saved-content';createdAt='';messages=@();messagesTruncated=$true;evidenceKind='saved-content'})}
    })
    @{analysisScope='saved-content';partial=($titleOnly -gt 0 -or ($body -is [hashtable] -and [bool]$body['partial']))
      counts=@{items=$sessions.Count;sessions=$sessions.Count;runs=$sessions.Count;titleOnlySessions=$titleOnly;withDetailsSessions=$sessions.Count-$titleOnly}
      sessions=$sessions}
}

function Read-LocalBehaviorEvidence([string]$Path,[datetimeoffset]$Since=[datetimeoffset]::MinValue,[datetimeoffset]$Until=[datetimeoffset]::MaxValue,[switch]$SavedContent) {
    $doc=[IO.File]::ReadAllText($Path) | ConvertFrom-Json -AsHashtable -Depth 50
    if ($SavedContent) {return Read-SavedBehaviorContent $doc}
    if ($doc -is [hashtable] -and $doc['evidence'] -is [hashtable]) {$doc=$doc.evidence}
    if ($doc -is [array]) {$doc=@{sessions=$doc}}
    if ($doc -is [hashtable] -and $doc['sessions'] -isnot [array] -and $doc['incidents'] -is [array] -and $doc['runs'] -is [array]) {$doc=@{sessions=@();partial=$true}}
    if ($doc -isnot [hashtable] -or $doc['sessions'] -isnot [array]) {throw 'Local evidence needs saved sessions with dated, agent-attributed run messages for profiles. Titles and previous AI findings are not run evidence.'}
    $counts=@{sessions=0;runs=0;failedRunsSkipped=0;undatedRunsSkipped=0;outsideWindowSkipped=0;missingMessagesSkipped=0;duplicateRunsSkipped=0;missingAgentSkipped=0}
    $seen=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    $sessions=@(foreach ($session in $doc.sessions) {
        if ($session -isnot [hashtable] -or !$session['id'] -or $session['runs'] -isnot [array]) {throw 'Local evidence contains a session without an ID or runs array.'}
        $runs=@(foreach ($run in $session.runs) {
            if ($run -isnot [hashtable]) {throw 'Local evidence contains an invalid run.'}
            $state=$run['state'] ?? $run['status']
            if ($state -eq 'failed') {$counts.failedRunsSkipped++;continue}
            $created=[datetimeoffset]::MinValue
            $stamp=$run['createdAt']
            if ($stamp -is [datetime] -or $stamp -is [datetimeoffset]) {$created=[datetimeoffset]$stamp}
            elseif (![datetimeoffset]::TryParse([string]$stamp,[ref]$created)) {$counts.undatedRunsSkipped++;continue}
            if ($created -lt $Since -or $created -ge $Until) {$counts.outsideWindowSkipped++;continue}
            if (!$run['id'] -or !$state -or $run['agent'] -isnot [hashtable]) {throw 'Local evidence contains an invalid run identity, state or agent.'}
            if ($run['messages'] -isnot [array] -or !@($run.messages | Where-Object {![string]::IsNullOrWhiteSpace([string]$_['content'])}).Count) {
                $counts.missingMessagesSkipped++;continue
            }
            if (!$run.agent['agentDefinitionName'] -and !$run.agent['displayName']) {$counts.missingAgentSkipped++;continue}
            if (!$seen.Add("$($session.id)`n$($run.id)")) {$counts.duplicateRunsSkipped++;continue}
            $copy=@{}+$run
            $copy.state=$state
            $copy.createdAt=$created.ToString('o')
            $copy.messagesTruncated=[bool]$run['messagesTruncated']
            $counts.runs++
            $copy
        })
        if ($runs.Count) {
            $copy=@{}+$session
            $copy.runs=$runs
            if (!$copy.ContainsKey('markdownOutputs')) {$copy.markdownOutputs=@()}
            if (!$copy.ContainsKey('tags')) {$copy.tags=@()}
            foreach ($key in 'displayName','state','createdAt') {if (!$copy.ContainsKey($key)) {$copy[$key]=''}}
            $counts.sessions++
            $copy
        }
    })
    @{since=$Since.ToString('o');until=$Until.ToString('o');partial=[bool]$doc['partial'];counts=$counts;sessions=$sessions}
}

$modelSignInWorker = {
    param($root,$config,$status)
    $ErrorActionPreference='Stop'
    . (Join-Path $root 'behavior\Get-PerceptionAuthentication.ps1')
    $tenant=if ($config.model.tenantId) {$config.model.tenantId} else {$config.tenantId}
    Connect-PerceptionModelBrowser -Resource $config.model.tokenResource -TenantId $tenant -ProgressInfo $status
}

$localBehaviorWorker = {
    param($root,$dir,$source,$tenant,$viewBytes,$status,$mode)
    $ErrorActionPreference='Stop'
    . (Join-Path $root 'behavior\Invoke-LocalBehaviorAnalysis.ps1')
    . (Join-Path $root 'behavior\Get-PerceptionConfiguration.ps1')
    $prefix=Join-Path $dir ".behavior-$([guid]::NewGuid())"
    $inputFile="$prefix-input.json"
    $configFile="$prefix-config.json"
    $jsonFile="$prefix-report.json"
    $htmlFile="$prefix-report.html"
    try {
        $status.stage='Reading local v3 evidence'
        if ($mode -eq 'review-alignment') {
            . (Join-Path $root 'behavior\Get-AgentReview.ps1')
            Invoke-AgentAlignmentReview $dir $status
            $updated=& (Join-Path $root 'Get-Workspace.ps1') -DataDirectory $dir
            $view=[Text.Encoding]::UTF8.GetString($viewBytes) | ConvertFrom-Json -AsHashtable -Depth 50
            $view.agentReview=$updated.agentReview
            @{bytes=[Text.Encoding]::UTF8.GetBytes(($view | ConvertTo-Json -Depth 20 -Compress));workspace=$updated}
            return
        }
        if ($mode -eq 'extract-outcomes') {
            . (Join-Path $root 'behavior\Get-SavedOutcomeAnalysis.ps1')
            $null=Invoke-SavedOutcomeExtraction $dir $status
            $updated=& (Join-Path $root 'Get-Workspace.ps1') -DataDirectory $dir
            $view=[Text.Encoding]::UTF8.GetString($viewBytes) | ConvertFrom-Json -AsHashtable -Depth 50
            $view.outcomeAnalysis=$updated.outcomeAnalysis
            @{bytes=[Text.Encoding]::UTF8.GetBytes(($view | ConvertTo-Json -Depth 20 -Compress));workspace=$updated}
            return
        }
        $deep=$mode -eq 'deepen-profiles'
        $content=$mode -eq 'analyze-content'
        $evidence=if ($deep) {
            $prior=[IO.File]::ReadAllText((Join-Path $dir 'Perception-Agent-Behavior-Profiles.json')) | ConvertFrom-Json -AsHashtable -Depth 50
            if ($prior['analysisScope'] -eq 'saved-content' -or $prior.runs -isnot [array] -or !$prior.runs.Count) {throw 'Local evidence has no saved agent-run profile analyses to deepen.'}
            @{counts=@{runs=$prior.runs.Count;sessions=@($prior.runs.sessionId|Sort-Object -Unique).Count;agents=@($prior.runs.agent|Sort-Object -Unique).Count};partial=$false}
        } else {Read-LocalBehaviorEvidence -Path (Join-Path $dir $source) -Until ([datetimeoffset]::UtcNow) -SavedContent:$content}
        $status.counts=$evidence.counts
        $status.updatedAt=[datetimeoffset]::UtcNow.ToString('o')
        if ($content -and !$evidence.counts.runs) {throw 'Local evidence contains no readable reports or successful-run messages for content analysis. Metadata-only and failed sessions are excluded. Previous reports retained; no model request was made.'}
        if (!$evidence.counts.runs) {throw 'Local evidence contains no eligible dated, agent-attributed runs with messages. Fresh profiles require that saved evidence from the single collector. Titles and previous AI findings are not substituted; historical profiles are retained. No model request was made.'}
        $config=Get-PerceptionConfiguration -Path (Join-Path $dir 'foundry.config.json')
        if (!$config.model.endpoint -or !$config.model.deployment) {throw 'Configure the Foundry endpoint and deployment before running analysis.'}
        [IO.File]::WriteAllText($configFile,($config | ConvertTo-Json -Depth 6))
        [IO.File]::WriteAllText($inputFile,($(if ($deep) {$prior} else {$evidence}) | ConvertTo-Json -Depth 50 -Compress))
        $status.stage=if ($content) {"Analyzing $($evidence.counts.runs) saved session content records"} else {"Building agent behavior profiles from $($evidence.counts.runs) saved runs"}
        $status.updatedAt=[datetimeoffset]::UtcNow.ToString('o')
        $null=& (Join-Path $root 'behavior\New-PerceptionAgentBehaviorReport.ps1') -InputPath $inputFile `
            -ConfigurationPath $configFile -JsonOutputPath $jsonFile -OutputPath $htmlFile -NoOpen -ProgressInfo $status -SourceLabel $source -DeepenProfiles:$deep -SavedContent:$content
        $status.stage='Publishing behavior analysis'
        $report=[IO.File]::ReadAllText($jsonFile) | ConvertFrom-Json -AsHashtable -Depth 50
        if ($report.runs -isnot [array] -or $report.runs.Count -ne $evidence.counts.runs) {throw 'Analysis returned an unexpected run count.'}
        $report.analysisScope=if ($content) {'saved-content'} else {'runs'}
        $report.provenance=if ($deep -and $prior['provenance']) {$prior.provenance} elseif ($deep) {@{historical=$true;kind='saved-profile-deepening'}} else {@{historical=$false;kind=$(if ($content) {'saved-content-analysis'} else {'agent-profile-analysis'})}}
        $report.sourceSnapshot=if ($deep) {$prior['sourceSnapshot']} else {$source}
        $report.evidence=if ($deep) {@{source='Perception-Agent-Behavior-Profiles.json';scope='saved-run-analysis-deepening';partial=$evidence.partial;counts=$evidence.counts}} elseif ($content) {@{source=$source;scope='saved-content';partial=$evidence.partial;counts=$evidence.counts}} else {@{source=$source;scope='agent-profiles';since=$evidence.since;until=$evidence.until;partial=$evidence.partial;counts=$evidence.counts}}
        [IO.File]::WriteAllText($jsonFile,($report | ConvertTo-Json -Depth 50 -Compress))
        $updated=& (Join-Path $root 'Get-Workspace.ps1') -DataDirectory $dir -BehaviorReportPath $jsonFile
        $view=[Text.Encoding]::UTF8.GetString($viewBytes) | ConvertFrom-Json -AsHashtable -Depth 50
        $view.runs=$updated.runs
        $view.behaviorAnalysis=$updated.behaviorAnalysis
        $view.outcomeMapRuns=$updated.outcomeMapRuns
        $bytes=[Text.Encoding]::UTF8.GetBytes(($view | ConvertTo-Json -Depth 20 -Compress))
        $reportName=if ($content) {'Perception-Agent-Behavior-Analysis'} else {'Perception-Agent-Behavior-Profiles'}
        $reportPath=Join-Path $dir "$reportName.json"
        [IO.File]::Move($htmlFile,(Join-Path $dir "$reportName.html"),$true)
        [IO.File]::Move($jsonFile,$reportPath,$true)
        @{bytes=$bytes;workspace=$updated;reportPath=$reportPath}
    } finally {
        foreach ($file in $inputFile,$configFile,$jsonFile,$htmlFile) {if ([IO.File]::Exists($file)) {[IO.File]::Delete($file)}}
    }
}

function Invoke-LocalBehaviorRequest($Request,$Response,[string]$DataDirectory,[int]$Port,$State,[string]$TenantId,[byte[]]$ViewBytes,[bool]$Busy) {
    $Response.ContentType='application/json; charset=utf-8'
    function Reply([int]$Code,$Value) {
        $Response.StatusCode=$Code
        $bytes=[Text.Encoding]::UTF8.GetBytes(($Value | ConvertTo-Json -Depth 8 -Compress))
        $Response.OutputStream.Write($bytes,0,$bytes.Length)
    }
    if ($Request.HttpMethod -ceq 'GET') {
        $status=@{}
        [Threading.Monitor]::Enter($State.status.SyncRoot)
        try {foreach ($key in $State.status.Keys) {$status[$key]=$State.status[$key]}} finally {[Threading.Monitor]::Exit($State.status.SyncRoot)}
        $status.sources=@(Get-LocalBehaviorSources $DataDirectory)
        $status.profilesAvailable=[IO.File]::Exists((Join-Path $DataDirectory 'Perception-Agent-Behavior-Profiles.json'))
        foreach ($entry in @(
            @{file='Agent-Review-Checkpoint.json';items='reviews';key='reviewCheckpoint';count='savedReviews';label='review'},
            @{file='Outcome-Extraction-Checkpoint.json';items='reports';key='outcomeCheckpoint';count='savedReports';label='outcome extraction'}
        )) {
            $checkpoint=Join-Path $DataDirectory $entry.file
            if ([IO.File]::Exists($checkpoint)) {
                try {
                    $saved=[IO.File]::ReadAllText($checkpoint) | ConvertFrom-Json -AsHashtable -Depth 30
                    if ($saved -isnot [hashtable] -or $saved['schemaVersion'] -ne 1 -or [string]$saved['tenantId'] -cne $TenantId -or $saved[$entry.items] -isnot [array]) {
                        throw [IO.InvalidDataException]::new("Saved $($entry.label) checkpoint does not match the workspace schema or tenant.")
                    }
                    $summary=@{};$summary[$entry.count]=$saved[$entry.items].Count
                    $status[$entry.key]=$summary
                } catch [IO.IOException],[IO.InvalidDataException],[ArgumentException],[UnauthorizedAccessException] {
                    $status[$entry.key]=@{error="Saved $($entry.label) checkpoint could not be read or does not match this workspace. Check the server console before retrying."}
                    Write-Warning "Saved $($entry.label) checkpoint status failed ($($_.Exception.GetType().Name))."
                }
            }
        }
        Reply 200 $status
        return
    }
    if ($Request.HttpMethod -cne 'POST') {$Response.Headers['Allow']='GET, POST';$Response.StatusCode=405;return}
    $origin=$Request.Headers['Origin']
    if (!$Request.IsLocal -or $origin -cnotin "http://localhost:$Port","http://127.0.0.1:$Port" -or
        $origin -cne $Request.Url.GetLeftPart('Authority') -or $Request.Headers['X-Workspace-Analysis'] -cne '1') {$Response.StatusCode=403;return}
    if ($Request.ContentType -notmatch '^application/json(?:;|$)' -or $Request.ContentLength64 -notin 1..8192) {Reply 400 @{error='Expected a small JSON analysis request.'};return}
    $reader=[IO.StreamReader]::new($Request.InputStream,[Text.Encoding]::UTF8)
    try {
        $body=$reader.ReadToEnd() | ConvertFrom-Json -AsHashtable -Depth 4
        if ($body -isnot [hashtable]) {Reply 400 @{error='Invalid analysis request.'};return}
    } catch {Reply 400 @{error='Invalid analysis request.'};return} finally {$reader.Dispose()}
    $action=$body['action'] ?? 'analyze'
    if ($action -cnotin 'analyze','analyze-content','review-alignment','deepen-profiles','extract-outcomes','signin-model','cancel-model-signin') {Reply 400 @{error='This endpoint only analyzes saved collector output or saved agent profiles, or signs into the model. Use the existing combined workspace collector for all Defender and Perception collection.'};return}
    if ($action -in 'signin-model','cancel-model-signin' -and @($body.Keys | Where-Object {$_ -cne 'action'}).Count) {Reply 400 @{error='Model sign-in uses saved Foundry settings. Do not send credentials or evidence.'};return}
    if ($action -eq 'cancel-model-signin') {
        if (!$State.job -or $State.status.operation -ne 'signin-model') {Reply 409 @{error='No model browser sign-in is pending.'};return}
        $State.status.cancelRequested=$true
        $State.status.stage='Cancelling model browser sign-in'
        Reply 202 @{state='running'}
        return
    }
    if ($Busy -or $State.job) {Reply 409 @{error='Another workspace operation is in progress.'};return}
    if ($action -eq 'signin-model') {
        try {
            . (Join-Path $PSScriptRoot 'Get-PerceptionConfiguration.ps1')
            $config=Get-PerceptionConfiguration -Path (Join-Path $DataDirectory 'foundry.config.json')
            if (!$config.model.endpoint -or !$config.model.deployment) {throw 'Configure the Foundry endpoint and deployment before signing in to the model.'}
        } catch {Reply 400 @{error='Configure valid Foundry AI settings before signing in to the model.'};return}
    }
    elseif ($body['consent'] -isnot [bool] -or !$body.consent -or ($action -in 'analyze','analyze-content' -and $body['source'] -cnotin @(Get-LocalBehaviorSources $DataDirectory).id)) {
        Reply 400 @{error='Select the saved v3 evidence or profiles and explicitly approve sending them to the configured model.'};return
    }
    if ($action -eq 'deepen-profiles' -and ![IO.File]::Exists((Join-Path $DataDirectory 'Perception-Agent-Behavior-Profiles.json'))) {Reply 400 @{error='Import or generate agent behavior profiles before requesting deeper analysis.'};return}
    try {
        $State.status.state='running'
        $State.status.operation=$action
        $State.status.stage=if ($action -eq 'signin-model') {'Complete Microsoft model sign-in in your browser within five minutes. No evidence is sent.'} else {'Preparing local v3 analysis'}
        $State.status.counts=$null
        $State.status.usage=$null
        $State.status.failure=$null
        $State.status.source=$body['source']
        $State.status.cancelRequested=$false
        $State.status.updatedAt=[datetimeoffset]::UtcNow.ToString('o')
        $root=Split-Path -Parent $PSScriptRoot
        $State.job=if ($action -eq 'signin-model') {
            Start-ThreadJob -ScriptBlock $modelSignInWorker -ArgumentList $root,$config,$State.status
        } else {
            Start-ThreadJob -ScriptBlock $localBehaviorWorker -ArgumentList $root,$DataDirectory,$body['source'],$TenantId,$ViewBytes,$State.status,$action
        }
        Reply 202 @{state='running'}
    } catch {
        $State.status.state='failed';$State.status.stage='Could not start the requested operation. Previous report retained.'
        Reply 500 @{error=$State.status.stage}
        Write-Warning $_.Exception.Message
    }
}
