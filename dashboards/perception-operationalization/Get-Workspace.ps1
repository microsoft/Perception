#requires -Version 7.2
param([Parameter(Mandatory)][string]$DataDirectory,[string]$BehaviorReportPath)
$ErrorActionPreference = 'Stop'
$notes = [Collections.Generic.List[string]]::new()
function Get-BehaviorRows($behavior) {
    foreach ($r in $behavior.runs) {
        @{id=$r.runId;sessionId=$r.sessionId;agent=$(if ($r.agentDisplayName) {$r.agentDisplayName} else {$r.agent});state=$r.runState;theme=$r.analysis.topicTheme
          agentKey=$r.agent;themeTags=$r.analysis['themeTags'];keyAspects=$r.analysis['keyAspects'];flagTags=$r.analysis['flagTags']
          title=$r['sessionDisplayName'];createdAt=$r['createdAt'];baselineRunCount=$r.analysis['baselineRunCount'];driftSignals=$r.analysis['driftSignals']
          messageCount=$r['messageCount'];durationMs=$r['durationMs'];toolAuthors=$r.analysis['toolAuthors'];metrics=$r.analysis['metrics']
          metadataOnly=$r['metadataOnly'];contentTruncated=$r['contentTruncated']
          driftStatus=$r.analysis.driftStatus;driftScore=$r.analysis.driftScore;explanation=$r.analysis.driftExplanation;evidenceComplete=$r.analysis.evidenceComplete}
    }
}
function Set-BehaviorReport($workspace,[string]$Path) {
    $report=Get-Content -LiteralPath $Path -Raw | ConvertFrom-Json -AsHashtable -Depth 50
    if ($report.runs -isnot [array]) {throw 'Behavior report must contain an analyzed runs array.'}
    $provenance=if ($report['provenance'] -is [hashtable]) {$report.provenance} else {@{}}
    $workspace.runs=@(Get-BehaviorRows $report)
    $workspace.behaviorAnalysis=@{generatedAt=$report['generatedAt'];model=$report['model'];provider=$report['provider'];evidence=$report['evidence'];scope=$report['analysisScope']
        historical=[bool]$provenance['historical'];sourceReport=$provenance['sourceReport'];deepAnalysisAt=$report['deepAnalysisAt'];usage=$report['usage']
        baselineWindow=$report['baselineWindow'];minimumBaselineRuns=$report['minimumBaselineRuns']
        profiles=@(if ($report['analysisScope'] -ne 'saved-content' -and $report['agents'] -is [array]) {$report.agents})}
    $contentPath=Join-Path $DataDirectory 'Perception-Agent-Behavior-Analysis.json'
    if ($report['analysisScope'] -ne 'saved-content' -and [IO.File]::Exists($contentPath)) {
        $content=[IO.File]::ReadAllText($contentPath) | ConvertFrom-Json -AsHashtable -Depth 50
        if ($content['analysisScope'] -eq 'saved-content') {$workspace.behaviorAnalysis.savedContent=@{generatedAt=$content.generatedAt;recordCount=$content.runs.Count}}
    }
}
function Set-OutcomeMapSources($workspace) {
        $runs=@{}
        $profilePath=Join-Path $DataDirectory 'Perception-Agent-Behavior-Profiles.json'
        if ([IO.File]::Exists($profilePath)) {
            $profiles=[IO.File]::ReadAllText($profilePath) | ConvertFrom-Json -AsHashtable -Depth 50
            if ($profiles.runs -isnot [array]) {throw 'Saved profile report must contain a runs array for map provenance.'}
            foreach ($run in @(Get-BehaviorRows $profiles)) {
                $run.analysisHistorical=[bool]($profiles['provenance'] -and $profiles.provenance['historical'])
                $run.analysisGeneratedAt=$profiles['generatedAt']
                $runs[(ConvertTo-Json -InputObject @($run.sessionId,$run.id) -Compress)]=$run
            }
        }
        $sessions=if ($workspace['evidence']) {$workspace.evidence['sessions']} else {@()}
        foreach ($session in $sessions) {
            foreach ($run in @(Get-ReviewRuns $session)) {
                if (!$run['id']) {continue}
                $key=ConvertTo-Json -InputObject @($session.id,$run.id) -Compress
                # Current collector metadata wins; older AI findings must not become current outcomes.
                $runs[$key]=@{id=$run.id;sessionId=$session.id;title=$session['displayName'];state=$run['state']
                    agentKey=$run['agentKey'];agent=$run['agent'];keyAspects=@()
                    analysisHistorical=$false}
            }
        }
        $workspace.outcomeMapRuns=@($runs.Values)
    }
if (!$BehaviorReportPath) {
    $reports=@(foreach ($name in 'Perception-Agent-Behavior-Profiles.json','Perception-Agent-Behavior-Analysis.json') {
        $path=Join-Path $DataDirectory $name
        if (Test-Path -LiteralPath $path -PathType Leaf) {Get-Item -LiteralPath $path}
    })
    if ($reports.Count) {$BehaviorReportPath=($reports | Sort-Object LastWriteTimeUtc -Descending | Select-Object -First 1).FullName}
}
$nativePath=Join-Path $DataDirectory 'Threat-Workspace.json'
if (Test-Path -LiteralPath $nativePath -PathType Leaf) {
    . (Join-Path $PSScriptRoot 'behavior\Get-AgentReview.ps1')
    $native=Get-Content -LiteralPath $nativePath -Raw | ConvertFrom-Json -AsHashtable -Depth 50
    if ($native.incidents -isnot [array] -or $native.comparisons -isnot [array] -or $native.runs -isnot [array]) {throw 'Invalid v3 workspace snapshot.'}
    if ($native['evidence']) {$native=& (Join-Path $PSScriptRoot 'collection\Join-PerceptionDefender.ps1') -Workspace $native}
    Set-OutcomeMapSources $native
    if ($BehaviorReportPath) {Set-BehaviorReport $native $BehaviorReportPath}
    . (Join-Path $PSScriptRoot 'behavior\Get-SavedOutcomeAnalysis.ps1')
    Set-SavedOutcomeProjection $native $DataDirectory
    Set-AgentReviewProjection $native $DataDirectory
    $native.Remove('evidence')
    return $native
}
$savedFiles=@(if (Test-Path -LiteralPath $DataDirectory -PathType Container) {
    Get-ChildItem -LiteralPath $DataDirectory -File -Force | Where-Object Name -NotIn 'collection.config.json','foundry.config.json'
})
if (!$savedFiles.Count) {
    return @{tenantId='';requiresSetup=$true;asOf=$null;incidents=@();comparisons=@();runs=@();savedSessions=@()
        notes=@('First-time setup: expand Workspace data to enter your tenant and existing collection registration. Nothing has been collected.')}
}
function Read-Report($Name) {
    $p = Join-Path $DataDirectory "Perception-$Name.json"
    if (Test-Path -LiteralPath $p -PathType Leaf) {
        return (Get-Content -LiteralPath $p -Raw | ConvertFrom-Json -AsHashtable -Depth 100)
    }
    $notes.Add("No saved $Name report found.")
}
$inventory = Read-Report 'Defender-Incidents'
$tenant = $inventory.source.tenantId
if (!$tenant -or $inventory.incidents -isnot [array]) {throw 'A Defender incident inventory with source tenant and incident array is required.'}
$index = [ordered]@{}
foreach ($i in $inventory.incidents) {
    if (!$i.id -or $i.tenantId -ne $tenant) {throw 'Invalid incident identity in Defender inventory.'}
    $index.Add([string]$i.id, @{id=[string]$i.id; title=$i.displayName; severity=$i.severity; status=$i.status; classification=$i.classification; alerts=@(); sessions=@()})
}
function Add-Alerts($snapshot) {
    if (!$snapshot) {return}
    if ($snapshot.source.tenantId -ne $tenant) {throw 'Expanded alert snapshot tenant does not match the inventory.'}
    foreach ($i in $snapshot.incidents) {
        $row = $index[[string]$i.id]
        if (!$row -or !$i.alerts) {continue}
        if ($i.tenantId -ne $tenant) {throw 'Expanded incident tenant mismatch.'}
        $seen = @{}
        foreach ($a in $row.alerts) {$seen[$a.id]=$true}
        foreach ($a in $i.alerts) {
            if (!$a.id -or $a.tenantId -ne $tenant -or [string]$a.incidentId -ne $row.id) {throw 'Invalid incident or tenant reference on a retained alert.'}
            if (!$seen.ContainsKey($a.id)) {
                $row.alerts += @{id=$a.id;title=$a.title;severity=$a.severity;status=$a.status;category=$a.category;mitreTechniques=$a.mitreTechniques}
                $seen[$a.id]=$true
            }
        }
    }
}
Add-Alerts $inventory
# Older snapshots retained expanded Defender alerts separately from the incident inventory.
$expanded = (Read-Report 'Sensitive-Data').incidentSnapshot
Add-Alerts $expanded
$operational = Read-Report 'Operational-Loops'
$flow = $operational.operationalLoops.defenderFlow
$sessions = @{}
foreach ($s in $operational.snapshotInsights.sessions) {$sessions[[string]$s.id] = $s}
function Add-Link($row,$id,$title,$state) {
    if (!$row -or !$id) {return}
    $existing = $row.sessions.Where({$_.id -eq $id},'First')
    if ($existing.Count) {
        if ($title) {$existing[0].title=$title}
        if ($state) {$existing[0].state=$state}
    } else {$row.sessions += @{id=$id;title=$title;state=$state}}
}
if ($flow.cases -and $flow.incidentSource.tenantId -ne $tenant) {throw 'Operational incident source tenant mismatch.'}
foreach ($case in $flow.cases) {
    $row = $index[[string]$case.incidentId]
    if (!$row) {continue}
    foreach ($id in (@($case.historySessionIds)+@($case.snapshotSessionIds)+@($case.sessionIds))) {
        if ($id) {$s=$sessions[[string]$id]; Add-Link $row $id $s.title $s.apiState}
    }
    foreach ($w in $case.historySessionWorkflows) {
        if ($w.sessionId -and !$sessions[[string]$w.sessionId]) {Add-Link $row $w.sessionId $w.workflow $null}
    }
}
$investigations = Read-Report 'Defender-Investigations'
$comparisons = @(foreach ($c in $investigations.Comparisons) {
    $row = $index[[string]$c.IncidentId]
    if (!$row -or !$c.PerceptionSessionId) {continue}
    if ($c.JoinStatus -eq 'Matched') {Add-Link $row $c.PerceptionSessionId $c.PerceptionDisplayName $c.PerceptionState}
    @{incidentId=$row.id;sessionId=$c.PerceptionSessionId;title=$c.PerceptionDisplayName;state=$c.PerceptionState
      defenderStatus=$c.DefenderStatus;perceptionStatus=$c.AiStatus;defenderClassification=$c.DefenderClassification
      perceptionClassification=$c.AiClassification;defenderSeverity=$c.DefenderSeverity;perceptionSeverity=$c.AiSeverity
      defenderDetermination=$c.DefenderDetermination;perceptionDetermination=$c.AiDetermination;verdict=$c.Verdict;rationale=$c.VerdictRationale}
})
$behavior = if ($BehaviorReportPath) {Get-Content -LiteralPath $BehaviorReportPath -Raw | ConvertFrom-Json -AsHashtable -Depth 100} else {Read-Report 'Agent-Behavior-Analysis'}
$runs = @(Get-BehaviorRows $behavior)
$notes.Add('The threat register is the saved Defender incident inventory. Only retained alerts with matching incident and tenant IDs are included. No sensitive-data events or business-risk records are displayed.')
$notes.Add('Session links come from the saved investigation comparisons and operational incident mappings.')
$notes.Add('Agent Behavior Analysis shows the saved run cohort, including runs without a Defender incident link.')
if ($investigations -and !$investigations.Summary.CollectionComplete) {$notes.Add('The saved investigation comparison collection is incomplete. Missing comparisons do not establish that no work occurred.')}
$result=@{asOf=$inventory.generatedAt;tenantId=$tenant;incidents=@($index.Values);comparisons=$comparisons;runs=$runs;notes=$notes.ToArray()}
if ($BehaviorReportPath) {Set-BehaviorReport $result $BehaviorReportPath}
$result
