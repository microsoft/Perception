[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$InputPath,

    [string]$OutputPath = (Join-Path $PSScriptRoot '..\data\Perception-Agent-Behavior-Analysis.html'),

    [string]$JsonOutputPath = (Join-Path $PSScriptRoot '..\data\Perception-Agent-Behavior-Analysis.json'),

    [string]$AnalysisEndpoint = '',

    [string]$AnalysisModel = '',

    [ValidateSet('AzureFoundryGrok', 'AzureOpenAIResponses')]
    [string]$AnalysisProvider = 'AzureOpenAIResponses',

    [ValidateSet('EntraId', 'ApiKey')]
    [string]$AnalysisAuthentication = 'EntraId',

    [string]$AnalysisApiKeyEnvironmentVariable = '',

    [string]$AnalysisTenantId = '',

    [string]$ConfigurationPath = '',

    [string]$AnalysisSubscriptionId = '',

    [ValidateRange(1, 20)]
    [int]$AnalysisBatchSize = 8,

    [ValidateRange(1000, 20000)]
    [int]$AnalysisEvidenceCharactersPerRun = 6000,

    [ValidateRange(3, 100)]
    [int]$AgentBaselineWindow = 20,

    [ValidateRange(3, 20)]
    [int]$MinimumAgentBaselineRuns = 5,

    [switch]$NoOpen,

    [hashtable]$ProgressInfo,

    [string]$SourceLabel = '',

    [switch]$SavedContent,

    [switch]$DeepenProfiles
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
if (!$SavedContent) {
    if (!$PSBoundParameters.ContainsKey('OutputPath')) {$OutputPath=Join-Path $PSScriptRoot '..\data\Perception-Agent-Behavior-Profiles.html'}
    if (!$PSBoundParameters.ContainsKey('JsonOutputPath')) {$JsonOutputPath=Join-Path $PSScriptRoot '..\data\Perception-Agent-Behavior-Profiles.json'}
}
. (Join-Path $PSScriptRoot 'Get-PerceptionAuthentication.ps1')
. (Join-Path $PSScriptRoot 'Get-PerceptionConfiguration.ps1')
$dashboardConfig=Join-Path $PSScriptRoot '..\data\foundry.config.json'
if (!$ConfigurationPath -and (Test-Path -LiteralPath $dashboardConfig -PathType Leaf)) {$ConfigurationPath=$dashboardConfig}
$configuration = Get-PerceptionConfiguration -Path $ConfigurationPath

function ConvertTo-BehaviorHtmlText {
    param([AllowNull()][object]$Value)

    [Net.WebUtility]::HtmlEncode([string]$Value)
}

$resolvedInputPath = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($InputPath)
if (-not (Test-Path -LiteralPath $resolvedInputPath -PathType Leaf)) {
    throw "The saved collector output was not found: $resolvedInputPath"
}

$analysisScript = Join-Path $PSScriptRoot 'Get-PerceptionAgentBehaviorAnalysis.ps1'
if (-not (Test-Path -LiteralPath $analysisScript -PathType Leaf)) {
    throw "The agent behavior analysis engine was not found: $analysisScript"
}
. $analysisScript
if ($SavedContent -and $DeepenProfiles) {throw 'Saved-content analysis and agent-profile deepening are different scopes.'}

try {
    $sessionJson = if ([IO.Path]::GetExtension($resolvedInputPath) -ieq '.json') {
        [IO.File]::ReadAllText($resolvedInputPath)
    }
    else {
        $snapshotHtml = [IO.File]::ReadAllText($resolvedInputPath)
        $sessionDataMatch = [regex]::Match(
            $snapshotHtml,
            "const encodedSessionData = '([^']+)';",
            [Text.RegularExpressions.RegexOptions]::CultureInvariant
        )
        if (-not $sessionDataMatch.Success) {
            throw "The snapshot does not contain embedded session data: $resolvedInputPath"
        }
        [Text.Encoding]::UTF8.GetString(
            [Convert]::FromBase64String($sessionDataMatch.Groups[1].Value)
        )
    }
    $parsedSessionData = $sessionJson | ConvertFrom-Json -Depth 50 -ErrorAction Stop
    if ($DeepenProfiles) {
        $priorReport=$parsedSessionData
        if ($priorReport.runs -isnot [array] -or !$priorReport.runs.Count -or (Get-AnalysisPropertyValue $priorReport 'analysisScope') -eq 'saved-content') {throw 'Deeper analysis requires saved agent-run analyses, not metadata-only topic results.'}
        foreach ($run in $priorReport.runs) {
            if (!$run.agent -or !$run.createdAt -or !$run.analysis.topicTheme -or
                $run.analysis.driftStatus -notin 'baseline-building','expected','review','high-deviation' -or
                $null -eq $run.PSObject.Properties['messageCount'] -or $null -eq $run.PSObject.Properties['messagesTruncated'] -or
                $run.analysis.toolAuthors -isnot [array] -or $run.analysis.keyAspects -isnot [array]) {throw 'Local evidence needs complete saved agent-run analyses: identity, dates, themes, message metrics and coverage.'}
            $null=[datetimeoffset]$run.createdAt
        }
        if (@($priorReport.runs.runId | Sort-Object -Unique).Count -ne $priorReport.runs.Count) {throw 'Local evidence contains duplicate run IDs in the saved agent profiles.'}
        $sessions=@()
    } else {
    if ($SavedContent -and ($null -eq $parsedSessionData.PSObject.Properties['analysisScope'] -or $parsedSessionData.analysisScope -ne 'saved-content')) {
        . (Join-Path $PSScriptRoot 'Invoke-LocalBehaviorAnalysis.ps1')
        $parsedSessionData=Read-LocalBehaviorEvidence -Path $resolvedInputPath -SavedContent | ConvertTo-Json -Depth 50 | ConvertFrom-Json -Depth 50
    }
    $evidenceProperty = $parsedSessionData.PSObject.Properties['evidence']
    if ($null -ne $evidenceProperty) { $parsedSessionData = $evidenceProperty.Value }
    $sessionsProperty = $parsedSessionData.PSObject.Properties['sessions']
    $sessions = @(
        if ($null -ne $sessionsProperty) { $sessionsProperty.Value }
        else { $parsedSessionData }
    )
    if ($sessions.Count -gt 0 -and
        $null -eq $sessions[0].PSObject.Properties['runs']) {
        throw 'The JSON root must be the reusable live-environment session array.'
    }
    }
}
catch {
    throw "The live-environment session data is invalid: $($_.Exception.Message)"
}

$sourceRunCount = if ($DeepenProfiles) {$priorReport.runs.Count} else {@($sessions | ForEach-Object { @($_.runs) }).Count}
if (!$sourceRunCount) {throw 'Saved evidence contains no content records to analyze.'}

$resolvedAnalysisEndpoint = if (-not [string]::IsNullOrWhiteSpace($AnalysisEndpoint)) {
    $AnalysisEndpoint
}
elseif ($AnalysisProvider -eq 'AzureFoundryGrok' -and
    -not [string]::IsNullOrWhiteSpace($env:AZURE_GROK_ENDPOINT)) {
    $env:AZURE_GROK_ENDPOINT
}
elseif (-not [string]::IsNullOrWhiteSpace($env:AZURE_OPENAI_REPORTING_ENDPOINT)) {
    $env:AZURE_OPENAI_REPORTING_ENDPOINT
}
else {
    $configuration.model.endpoint
}
if ([string]::IsNullOrWhiteSpace($resolvedAnalysisEndpoint)) {
    throw 'Configure your own Azure model endpoint and deployment in perception.config.json, or explicitly supply AnalysisEndpoint and AnalysisModel. No built-in customer or developer resource is used.'
}
Assert-PerceptionModelEndpoint $resolvedAnalysisEndpoint
if (-not $PSBoundParameters.ContainsKey('AnalysisProvider')) {
    $AnalysisProvider = if ($resolvedAnalysisEndpoint.Contains('/chat/completions')) { 'AzureFoundryGrok' } else { 'AzureOpenAIResponses' }
}
if (($AnalysisProvider -eq 'AzureOpenAIResponses') -ne ([uri]$resolvedAnalysisEndpoint).AbsolutePath.EndsWith('/responses')) {
    throw 'AnalysisProvider does not match the configured endpoint API format. Choose AzureOpenAIResponses for /responses or AzureFoundryGrok for /chat/completions.'
}
$resolvedAnalysisModel = if (-not [string]::IsNullOrWhiteSpace($AnalysisModel)) {
    $AnalysisModel
}
elseif ($AnalysisProvider -eq 'AzureFoundryGrok' -and
    -not [string]::IsNullOrWhiteSpace($env:AZURE_GROK_MODEL)) {
    $env:AZURE_GROK_MODEL
}
elseif (-not [string]::IsNullOrWhiteSpace($env:AZURE_OPENAI_REPORTING_MODEL)) {
    $env:AZURE_OPENAI_REPORTING_MODEL
}
else {
    $configuration.model.deployment
}
if ([string]::IsNullOrWhiteSpace($resolvedAnalysisModel)) { throw 'Configure model.deployment or explicitly supply AnalysisModel.' }
if (-not $AnalysisTenantId) {
    $AnalysisTenantId = if ($configuration.model.tenantId) { $configuration.model.tenantId } else { $configuration.tenantId }
}
$analysisAccessToken = ''
$resolvedKeyEnvironmentVariable = ''
if ($AnalysisAuthentication -eq 'EntraId') {
    $resolvedSubscriptionId = if (-not [string]::IsNullOrWhiteSpace($AnalysisSubscriptionId)) {
        $AnalysisSubscriptionId
    }
    elseif (-not [string]::IsNullOrWhiteSpace($env:AZURE_SUBSCRIPTION_ID)) {
        $env:AZURE_SUBSCRIPTION_ID
    }
    else {
        ''
    }

    $analysisAccessToken = Get-PerceptionCliToken -Resource $configuration.model.tokenResource `
        -TenantId $AnalysisTenantId -SubscriptionId $resolvedSubscriptionId
}
else {
    $resolvedKeyEnvironmentVariable = if (-not [string]::IsNullOrWhiteSpace(
        $AnalysisApiKeyEnvironmentVariable
    )) {
        $AnalysisApiKeyEnvironmentVariable
    }
    else {
        $keyCandidates = if ($AnalysisProvider -eq 'AzureFoundryGrok') {
            @('AZURE_GROK_API_KEY', 'AZURE_FOUNDRY_API_KEY')
        }
        else {
            @(
                'AZURE_OPENAI_REPORTING_KEY',
                'AZURE_OPENAI_API_KEY2',
                'AZURE_OPENAI_API_KEY'
            )
        }
        $keyCandidates |
            Where-Object {
                -not [string]::IsNullOrWhiteSpace([Environment]::GetEnvironmentVariable($_))
            } |
            Select-Object -First 1
    }
    if ([string]::IsNullOrWhiteSpace($resolvedKeyEnvironmentVariable)) {
        throw 'API-key authentication was selected, but no configured key environment variable was found.'
    }
}

$usage=@{requests=0;responses=0;inputTokens=0;outputTokens=0;totalTokens=0;usageMissingResponses=0}
$recordLabel=if ($SavedContent) {'saved content records'} elseif ($DeepenProfiles) {'previously analyzed agent runs (no transcript reclassification)'} else {'agent runs'}
if ($ProgressInfo) {$ProgressInfo.stage="Analyzing themes for $sourceRunCount $recordLabel";$ProgressInfo.updatedAt=[datetimeoffset]::UtcNow.ToString('o')}
Write-Host "Analyzing $sourceRunCount $recordLabel from $resolvedInputPath..."
if (!$DeepenProfiles) {
$analysisSummary = Add-PerceptionAgentBehaviorAnalysis `
    -Sessions $sessions `
    -Provider $AnalysisProvider `
    -Endpoint $resolvedAnalysisEndpoint `
    -Model $resolvedAnalysisModel `
    -ApiKeyEnvironmentVariable $resolvedKeyEnvironmentVariable `
    -AccessToken $analysisAccessToken `
    -BatchSize $AnalysisBatchSize `
    -MaximumEvidenceCharacters $AnalysisEvidenceCharactersPerRun `
    -BaselineWindow $AgentBaselineWindow `
    -MinimumBaselineRuns $MinimumAgentBaselineRuns `
    -SkipDriftExplanations -SavedContent:$SavedContent -UsageInfo $usage -ProgressInfo $ProgressInfo

$reportRuns = @(
    foreach ($session in $sessions) {
        foreach ($run in @($session.runs)) {
            $agentDefinitionName = [string](Get-AnalysisPropertyValue `
                -InputObject $run.agent `
                -Name 'agentDefinitionName')
            $agentDisplayName = [string](Get-AnalysisPropertyValue `
                -InputObject $run.agent `
                -Name 'displayName')
            $agentName = if (-not [string]::IsNullOrWhiteSpace($agentDefinitionName)) {
                $agentDefinitionName
            }
            elseif (-not [string]::IsNullOrWhiteSpace($agentDisplayName)) {
                $agentDisplayName
            }
            else {
                '<unknown>'
            }

            [pscustomobject]@{
                runId = [string]$run.id
                sessionId = [string]$session.id
                sessionDisplayName = [string]$session.displayName
                sessionState = [string]$session.state
                agent = $agentName
                agentDisplayName = $agentDisplayName
                runState = [string]$run.state
                createdAt = [string]$run.createdAt
                durationMs = Get-AnalysisPropertyValue -InputObject $run -Name 'durationMs'
                messageCount = @($run.messages).Count
                messagePagesRead = Get-AnalysisPropertyValue -InputObject $run -Name 'messagePagesRead'
                messagesTruncated = [bool](Get-AnalysisPropertyValue `
                    -InputObject $run `
                    -Name 'messagesTruncated')
                markdownOutputCount = @($session.markdownOutputs).Count
                metadataOnly = [bool](Get-AnalysisPropertyValue $session 'metadataOnly')
                contentTruncated = $SavedContent -and ([string](Get-AnalysisPropertyValue $session 'contentText')).Length -gt $AnalysisEvidenceCharactersPerRun
                analysis = $run.analysis
            }
        }
    }
)
} else {
    $reportRuns=@($priorReport.runs)
    $analysisSummary=[pscustomobject]@{Provider=$AnalysisProvider;Model=$resolvedAnalysisModel;BaselineWindow=$AgentBaselineWindow;MinimumBaselineRuns=$MinimumAgentBaselineRuns;ArtifactAttribution='saved-run-analyses'}
}

$analysisApiKey = if (-not [string]::IsNullOrWhiteSpace($resolvedKeyEnvironmentVariable)) {
    [Environment]::GetEnvironmentVariable($resolvedKeyEnvironmentVariable)
}
else {
    ''
}
$agentThematicProfiles = @()
if (!$SavedContent) {
$agentThematicProfiles = @(
    if ($ProgressInfo) {$ProgressInfo.stage='Building per-agent conversation themes';$ProgressInfo.updatedAt=[datetimeoffset]::UtcNow.ToString('o')}
    Add-AgentConversationThemes `
        -Runs $reportRuns `
        -Provider $AnalysisProvider `
        -Endpoint $resolvedAnalysisEndpoint `
        -Model $resolvedAnalysisModel `
        -ApiKey $analysisApiKey `
        -AccessToken $analysisAccessToken -UsageInfo $usage -ProgressInfo $ProgressInfo
)
Update-AgentConversationDriftScores `
    -Runs $reportRuns `
    -BaselineWindow $AgentBaselineWindow `
    -MinimumBaselineRuns $MinimumAgentBaselineRuns
if ($ProgressInfo) {$ProgressInfo.stage='Explaining deviations from agent baselines';$ProgressInfo.updatedAt=[datetimeoffset]::UtcNow.ToString('o')}
Add-ConversationDriftExplanations `
    -Runs $reportRuns `
    -Provider $AnalysisProvider `
    -Endpoint $resolvedAnalysisEndpoint `
    -Model $resolvedAnalysisModel `
    -ApiKey $analysisApiKey `
    -AccessToken $analysisAccessToken `
    -BatchSize $AnalysisBatchSize -UsageInfo $usage -ProgressInfo $ProgressInfo
}

$agentSummaries = @(
    foreach ($group in @($reportRuns | Group-Object agent | Sort-Object Name)) {
        $runs = @($group.Group)
        $scoredRuns = @($runs | Where-Object { $null -ne $_.analysis.driftScore })
        $flaggedRuns = @(
            $runs |
                Where-Object { $_.analysis.driftStatus -in @('review', 'high-deviation') }
        )
        $averageScore = if ($scoredRuns.Count -gt 0) {
            [Math]::Round(
                ($scoredRuns.analysis.driftScore | Measure-Object -Average).Average,
                1
            )
        }
        else {
            $null
        }
        $topThemes = @(
            $runs.analysis.topicTheme |
                Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) } |
                Group-Object |
                Sort-Object Count -Descending |
                Select-Object -First 3 |
                ForEach-Object {
                    [pscustomobject]@{ theme = $_.Name; count = $_.Count }
                }
        )

        [pscustomobject]@{
            agent = $group.Name
            runCount = $runs.Count
            scoredRunCount = $scoredRuns.Count
            flaggedRunCount = $flaggedRuns.Count
            highDeviationRunCount = @(
                $runs |
                    Where-Object { $_.analysis.driftStatus -eq 'high-deviation' }
            ).Count
            incompleteRunCount = @($runs | Where-Object messagesTruncated).Count
            averageDriftScore = $averageScore
            topThemes = $topThemes
            thematicProfile = if (!$SavedContent) {@(
                $agentThematicProfiles |
                    Where-Object { $_.agent -eq $group.Name }
            )[0]} else {$null}
        }
    }
)
$finalFlaggedRunCount = @(
    $reportRuns |
        Where-Object { $_.analysis.driftStatus -in @('review', 'high-deviation') }
).Count

$generatedAt = [DateTimeOffset]::Now
$report = [ordered]@{
    analysisScope = if ($SavedContent) {'saved-content'} else {'runs'}
    generatedAt = if ($DeepenProfiles) {([datetimeoffset]$priorReport.generatedAt).ToString('o')} else {$generatedAt.ToString('o')}
    deepAnalysisAt = if ($DeepenProfiles) {$generatedAt.ToString('o')} else {$null}
    provenance = if ($DeepenProfiles) {Get-AnalysisPropertyValue $priorReport 'provenance'} else {$null}
    usage = $usage
    sourceSnapshot = if ($DeepenProfiles) {Get-AnalysisPropertyValue $priorReport 'sourceSnapshot'} elseif ($SourceLabel) {$SourceLabel} else {$resolvedInputPath}
    provider = $analysisSummary.Provider
    model = $analysisSummary.Model
    baselineWindow = if (!$SavedContent) {$analysisSummary.BaselineWindow} else {$null}
    minimumBaselineRuns = if (!$SavedContent) {$analysisSummary.MinimumBaselineRuns} else {$null}
    artifactAttribution = $analysisSummary.ArtifactAttribution
    sessionCount = if ($DeepenProfiles) {$priorReport.sessionCount} else {$sessions.Count}
    runCount = if (!$SavedContent) {$reportRuns.Count} else {$null}
    contentRecordCount = if ($SavedContent) {$reportRuns.Count} else {$null}
    flaggedRunCount = $finalFlaggedRunCount
    incompleteRunCount = @($reportRuns | Where-Object messagesTruncated).Count
    agents = $agentSummaries
    runs = $reportRuns
}
$reportJson = $report | ConvertTo-Json -Depth 30
$reportJsonBytes = [Text.Encoding]::UTF8.GetBytes($reportJson)
$reportDataBase64 = [Convert]::ToBase64String($reportJsonBytes)

$sankeySource = [IO.File]::ReadAllText((Join-Path $PSScriptRoot 'sankey.js')).Replace('export function renderSankey(', 'function renderSankey(')
$html = @"
<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Perception Agent Behavior Analysis</title>
<style>
  .report-nav { display: flex; flex-wrap: wrap; gap: 10px 20px; padding: 16px 24px; background: #fff; border-bottom: 1px solid #d8e0e9; }
  .report-nav a { color: #123b66; text-decoration: none; }
  .report-nav a:hover { text-decoration: underline; }
  .report-nav a[aria-current="page"] { font-weight: 700; }
  :root {
    color-scheme: light;
    --ink: #172033;
    --muted: #617086;
    --navy: #123b66;
    --blue: #2b78c5;
    --line: #d8e0e9;
    --panel: #fff;
    --canvas: #f3f6f9;
    --good: #237a43;
    --watch: #a86608;
    --bad: #ad3434;
  }
  * { box-sizing: border-box; }
  body { margin: 0; background: var(--canvas); color: var(--ink); font-family: Aptos, "Segoe UI", Arial, sans-serif; }
  header { padding: 30px clamp(20px, 5vw, 70px); background: linear-gradient(130deg, #071f38, #0d4f80 70%, #1472aa); color: white; }
  header div, main { max-width: 1380px; margin: 0 auto; }
  h1 { margin: 0; font-size: clamp(29px, 4vw, 44px); }
  header p { max-width: 850px; margin: 10px 0 0; color: #dbeeff; }
  main { padding: 25px 22px 40px; }
  .cards { display: grid; grid-template-columns: repeat(4, minmax(0, 1fr)); gap: 13px; }
  .card, section { border: 1px solid var(--line); border-radius: 13px; background: var(--panel); box-shadow: 0 9px 26px rgba(20,45,70,.07); }
  .card { padding: 18px; }
  .card span { display: block; color: var(--muted); font-size: 12px; font-weight: 700; text-transform: uppercase; }
  .card strong { display: block; margin-top: 4px; color: var(--navy); font-size: 29px; }
  section { margin-top: 19px; padding: 22px; }
  h2 { margin: 0 0 6px; color: var(--navy); }
  .intro, .muted { color: var(--muted); }
  .controls { display: flex; flex-wrap: wrap; gap: 9px; margin: 16px 0; }
  input, select { min-height: 40px; padding: 8px 10px; border: 1px solid var(--line); border-radius: 7px; background: white; color: var(--ink); }
  input { flex: 1 1 300px; }
  select { flex: 0 1 220px; }
  code { color: #712b68; overflow-wrap: anywhere; }
  .advisory { margin-top: 19px; padding: 13px 16px; border: 1px solid #e2c679; border-radius: 9px; background: #fffaf0; color: #66531d; }
  .sankey-wrap { margin-top: 15px; overflow-x: auto; border: 1px solid var(--line); border-radius: 9px; background: #fbfdff; }
  .sankey { display: block; width: 100%; min-width: 1100px; height: auto; }
  .sankey .column-label { fill: var(--muted); font-size: 11px; font-weight: 800; letter-spacing: .08em; text-transform: uppercase; }
  .sankey .node-label { fill: var(--ink); font-size: 10px; }
  .sankey .node-label.strong { font-size: 11px; font-weight: 750; }
  .sankey .flow { fill: none; stroke-opacity: .27; transition: stroke-opacity .15s ease; cursor: pointer; }
  .sankey .flow.outlier { stroke-opacity: .58; }
  .sankey .flow:hover, .sankey .flow:focus { stroke-opacity: .9; outline: none; }
  .sankey .node { stroke: #fff; stroke-width: 1; rx: 3px; }
  .sankey-legend { display: flex; flex-wrap: wrap; gap: 13px; margin-top: 10px; color: var(--muted); font-size: 11px; }
  .legend-item { display: inline-flex; align-items: center; gap: 5px; }
  .legend-dot { width: 9px; height: 9px; border-radius: 50%; }
  .agent-grid { display: grid; grid-template-columns: repeat(3, minmax(0, 1fr)); gap: 14px; margin-top: 16px; }
  .agent-card { min-width: 0; border: 1px solid var(--line); border-radius: 11px; background: #fff; box-shadow: 0 4px 14px rgba(20,45,70,.08); overflow: hidden; }
  .agent-head { display: flex; justify-content: space-between; gap: 12px; padding: 15px 16px 12px; border-bottom: 1px solid var(--line); }
  .agent-head h3 { margin: 0; color: var(--ink); font-size: 16px; overflow-wrap: anywhere; }
  .agent-id { color: var(--muted); font: 11px Consolas, monospace; text-align: right; overflow-wrap: anywhere; }
  .agent-body { padding: 14px 16px 16px; }
  .agent-stats { display: grid; grid-template-columns: repeat(4, minmax(0, 1fr)); gap: 7px; }
  .agent-stat { padding: 9px; border: 1px solid var(--line); border-radius: 6px; background: #f8fafc; }
  .agent-stat strong { display: block; color: var(--ink); font-size: 18px; }
  .agent-stat span { color: var(--muted); font-size: 9px; font-weight: 700; text-transform: uppercase; }
  .score-row { display: flex; justify-content: space-between; gap: 12px; margin-top: 12px; color: var(--muted); font-size: 11px; }
  .score-track { height: 6px; margin-top: 6px; border-radius: 999px; background: #e5e9ef; overflow: hidden; }
  .score-fill { height: 100%; background: linear-gradient(90deg, var(--good), #e5c263 65%, var(--bad)); }
  .label { margin-top: 14px; color: var(--muted); font-size: 10px; font-weight: 800; text-transform: uppercase; }
  .chips { display: flex; flex-wrap: wrap; gap: 5px; margin-top: 6px; }
  .chip { padding: 3px 7px; border: 1px solid #9fc8f2; border-radius: 999px; color: #236aaf; background: #f7fbff; font-size: 10px; }
  .chip.flag { border-color: #e2b56f; color: #8b5200; background: #fff8e9; }
  .theme-list { display: grid; gap: 7px; margin-top: 7px; }
  .theme-item { padding: 9px; border: 1px solid var(--line); border-radius: 7px; background: #f8fbfe; }
  .theme-title { display: flex; justify-content: space-between; gap: 8px; color: var(--navy); font-size: 12px; font-weight: 750; }
  .theme-description { margin-top: 3px; color: var(--muted); font-size: 11px; line-height: 1.35; }
  .agent-summary { min-height: 58px; margin: 12px 0 0; color: #4c5868; font-size: 12px; line-height: 1.45; }
  .agent-runs { margin-top: 13px; border-top: 1px solid var(--line); padding-top: 10px; }
  .agent-runs > summary { cursor: pointer; color: var(--navy); font-size: 12px; font-weight: 750; }
  .agent-runs-list { max-height: 560px; margin-top: 8px; overflow-y: auto; }
  .run { margin: 10px 0; border: 1px solid var(--line); border-left: 5px solid #6c7180; border-radius: 9px; background: #fff; }
  .run[data-status="expected"] { border-left-color: var(--good); }
  .run[data-status="review"] { border-left-color: var(--watch); }
  .run[data-status="high-deviation"] { border-left-color: var(--bad); }
  .run summary { display: flex; flex-wrap: wrap; align-items: center; gap: 9px; padding: 13px; cursor: pointer; }
  .run-body { padding: 0 14px 14px; }
  .pill { padding: 3px 8px; border-radius: 999px; background: #6c7180; color: white; font-size: 12px; font-weight: 700; }
  .pill.expected { background: var(--good); }
  .pill.review { background: var(--watch); }
  .pill.high-deviation { background: var(--bad); }
  .run-tag { padding: 2px 6px; border: 1px solid #9fc8f2; border-radius: 999px; color: #236aaf; background: #f7fbff; font-size: 10px; }
  .run-tag.flag { border-color: #e2b56f; color: #8b5200; background: #fff8e9; }
  .session-link { margin-left: auto; padding: 3px 8px; border: 1px solid #2b78c5; border-radius: 999px; color: #1e659d; background: #f7fbff; font-size: 10px; font-weight: 750; text-decoration: none; }
  .session-link:hover { background: #e8f3fd; }
  .facts { display: flex; flex-wrap: wrap; gap: 12px; color: var(--muted); font-size: 12px; }
  .theme { margin: 12px 0 4px; color: var(--navy); font-size: 18px; font-weight: 750; }
  .warning { margin: 10px 0; padding: 9px; border: 1px solid #dc8f8f; border-radius: 7px; background: #fff1f1; color: #7b2323; }
  .hidden { display: none !important; }
  footer { padding: 20px; color: var(--muted); text-align: center; font-size: 12px; }
  @media (max-width: 1050px) { .agent-grid { grid-template-columns: repeat(2, minmax(0, 1fr)); } }
  @media (max-width: 760px) { .cards { grid-template-columns: repeat(2, minmax(0, 1fr)); } .agent-grid { grid-template-columns: 1fr; } }
  @media (max-width: 480px) { .cards { grid-template-columns: 1fr; } main { padding-inline: 12px; } .agent-stats { grid-template-columns: repeat(2, minmax(0, 1fr)); } }
</style>
</head>
<body>
<header>
  <div>
    <h1>Perception Agent Behavior Analysis</h1>
    $(if ($DeepenProfiles) {"<p class='intro'>Deeper analysis of saved run findings, not a new collection or transcript analysis. Source report generated $(ConvertTo-BehaviorHtmlText $report.generatedAt); historical source coverage is unchanged.</p>"})
    <p>Separate analytical view of agent-run themes, key aspects, and rolling per-agent deviation. The live-environment dashboard remains unchanged.</p>
  </div>
</header>
<main>
  <div class="cards">
    <div class="card"><span>Agents</span><strong>$($agentSummaries.Count)</strong></div>
    <div class="card"><span>Runs analyzed</span><strong>$($reportRuns.Count)</strong></div>
    <div class="card"><span>Flagged for review</span><strong>$finalFlaggedRunCount</strong></div>
    <div class="card"><span>Incomplete transcripts</span><strong>$(@($reportRuns | Where-Object messagesTruncated).Count)</strong></div>
  </div>

  <div class="advisory"><strong>Advisory only:</strong> these are descriptive behavior patterns for each agent across its own run history. Deviation is not a correctness or quality score. A specialized agent can legitimately vary when its assigned task changes.</div>

  <section>
    <h2>Agent-theme outlier flow</h2>
    <p class="intro">Each conversation flows from its agent through its primary thematic cluster to its final status. Wider paths represent more conversations; orange and red branches isolate themes producing review or high-deviation outliers. Select a flow to open a conversation behind it.</p>
    <div class="sankey-legend">
      <span class="legend-item"><span class="legend-dot" style="background:#7a8798"></span>Baseline building</span>
      <span class="legend-item"><span class="legend-dot" style="background:#237a43"></span>Expected</span>
      <span class="legend-item"><span class="legend-dot" style="background:#d18a16"></span>Review</span>
      <span class="legend-item"><span class="legend-dot" style="background:#ad3434"></span>High deviation</span>
    </div>
    <div class="sankey-wrap"><svg id="behaviorSankey" class="sankey" role="img" aria-label="Flow from agents through conversation themes to behavioral outcomes"></svg></div>
  </section>

  <section>
    <h2>Agent behavior profiles</h2>
    <p class="intro">One profile per agent. Each agent is compared only with its own previous $AgentBaselineWindow runs, with at least $MinimumAgentBaselineRuns required. Expand a card to inspect its individual runs.</p>
    <div class="controls">
      <input id="search" type="search" placeholder="Search agent, recurring theme, aspect, session, or run ID">
      <select id="status"><option value="">All agent profiles</option><option value="high-deviation">Has high deviation</option><option value="review">Has review runs</option><option value="expected">Has expected runs</option><option value="baseline-building">Still building baseline</option></select>
    </div>
    <div id="agentCards" class="agent-grid"></div>
  </section>
</main>
<footer>
  Generated $($generatedAt.ToString('u')) using $(ConvertTo-BehaviorHtmlText $analysisSummary.Model).
  This report contains tenant-derived analytical data and should be handled like the source snapshot.
</footer>
<script>
  if (location.protocol === 'file:') {
    document.querySelectorAll('.report-nav a[data-file]').forEach(function (link) {
      link.href = link.dataset.file;
    });
  }
  const encodedReport = '$(ConvertTo-BehaviorHtmlText $reportDataBase64)';
  const binaryReport = atob(encodedReport);
  const reportBytes = Uint8Array.from(binaryReport, function (character) {
    return character.charCodeAt(0);
  });
  const report = JSON.parse(new TextDecoder().decode(reportBytes));
  const root = document.getElementById('agentCards');
  const search = document.getElementById('search');
  const status = document.getElementById('status');

  function element(tag, className, text) {
    const value = document.createElement(tag);
    if (className) value.className = className;
    if (text !== undefined && text !== null) value.textContent = String(text);
    return value;
  }

  function renderRun(run) {
    const analysis = run.analysis || {};
    const details = element('details', 'run');
    details.dataset.status = analysis.driftStatus || '';
    details.dataset.agent = run.agent || '';
    details.dataset.runId = run.runId || '';
    details.dataset.search = [
      run.agent, run.agentDisplayName, run.runId, run.sessionId, run.sessionDisplayName,
      analysis.topicTheme, (analysis.keyAspects || []).join(' '),
      (analysis.driftSignals || []).join(' ')
    ].join(' ').toLowerCase();

    const summary = element('summary');
    summary.append(element('strong', null, run.agentDisplayName || run.agent));
    summary.append(element('span', 'pill ' + (analysis.driftStatus || ''), String(analysis.driftStatus || 'unknown').replaceAll('-', ' ')));
    if (analysis.driftScore !== undefined && analysis.driftScore !== null) {
      summary.append(element('span', 'muted', 'drift ' + analysis.driftScore + '/100'));
    }
    (analysis.themeTags || []).forEach(function (tag) {
      summary.append(element('span', 'run-tag', tag));
    });
    (analysis.flagTags || []).forEach(function (tag) {
      summary.append(element('span', 'run-tag flag', tag));
    });
    summary.append(element('code', null, run.runId));
    const sessionLink = element('a', 'session-link', 'Open full session \u2197');
    sessionLink.href = 'Perception-Live-Environment.html#session=' +
      encodeURIComponent(run.sessionId || '') + '&run=' + encodeURIComponent(run.runId || '');
    sessionLink.target = '_blank';
    sessionLink.rel = 'noopener noreferrer';
    sessionLink.addEventListener('click', function (event) { event.stopPropagation(); });
    summary.append(sessionLink);
    details.append(summary);

    const body = element('div', 'run-body');
    const facts = element('div', 'facts');
    facts.append(element('span', null, run.createdAt || ''));
    facts.append(element('span', null, run.messageCount + ' messages'));
    facts.append(element('span', null, Number(run.durationMs || 0).toLocaleString() + ' ms'));
    facts.append(element('span', null, analysis.baselineRunCount + ' baseline runs'));
    facts.append(element('span', null, run.markdownOutputCount + ' session Markdown outputs'));
    body.append(facts);
    body.append(element('div', 'theme', analysis.topicTheme || 'No topic theme'));

    const aspects = element('ul');
    (analysis.keyAspects || []).forEach(function (item) {
      aspects.append(element('li', null, item));
    });
    body.append(aspects);

    const signals = element('ul', 'muted');
    (analysis.driftSignals || []).forEach(function (item) {
      signals.append(element('li', null, item));
    });
    body.append(signals);
    if (analysis.driftExplanation) {
      const explanation = element('p');
      explanation.append(element('strong', null, 'AI explanation: '));
      explanation.append(document.createTextNode(analysis.driftExplanation));
      body.append(explanation);
    }
    if (run.messagesTruncated) {
      body.append(element('div', 'warning', 'Transcript collection reached the configured page limit; this run has incomplete evidence.'));
    }
    body.append(element('div', 'muted', 'Session: ' + (run.sessionDisplayName || run.sessionId)));
    details.append(body);
    return details;
  }

  function openConversation(run) {
    const card = Array.from(document.querySelectorAll('.agent-card'))
      .find(function (candidate) { return candidate.dataset.agent === run.agent; });
    if (!card) return;
    card.classList.remove('hidden');
    const history = card.querySelector('.agent-runs');
    if (history) history.open = true;
    const conversation = Array.from(card.querySelectorAll('.run'))
      .find(function (candidate) { return candidate.dataset.runId === run.runId; });
    if (conversation) {
      conversation.open = true;
      conversation.scrollIntoView({ behavior: 'smooth', block: 'center' });
    }
  }

  $sankeySource
  function renderAgent(summary) {
    const profile = summary.thematicProfile || { overview: '', themes: [] };
    const runs = report.runs
      .filter(function (run) { return run.agent === summary.agent; })
      .sort(function (left, right) { return String(right.createdAt).localeCompare(String(left.createdAt)); });
    const flagTagCounts = {};
    runs.forEach(function (run) {
      ((run.analysis && run.analysis.flagTags) || []).forEach(function (tag) {
        flagTagCounts[tag] = (flagTagCounts[tag] || 0) + 1;
      });
    });
    const statuses = Array.from(new Set(runs.map(function (run) {
      return (run.analysis && run.analysis.driftStatus) || '';
    })));
    const card = element('article', 'agent-card');
    card.dataset.agent = summary.agent;
    card.dataset.statuses = statuses.join(' ');
    card.dataset.search = [
      summary.agent,
      profile.overview,
      profile.themes.map(function (item) { return item.name + ' ' + item.description; }).join(' '),
      Object.keys(flagTagCounts).join(' '),
      runs.map(function (run) {
        return [
          run.runId, run.sessionId, run.sessionDisplayName,
          run.analysis && run.analysis.topicTheme,
          ((run.analysis && run.analysis.themeTags) || []).join(' '),
          ((run.analysis && run.analysis.flagTags) || []).join(' ')
        ].join(' ');
      }).join(' ')
    ].join(' ').toLowerCase();

    const head = element('div', 'agent-head');
    head.append(element('h3', null, shortAgentName(summary.agent)));
    head.append(element('div', 'agent-id', summary.agent));
    card.append(head);

    const body = element('div', 'agent-body');
    const stats = element('div', 'agent-stats');
    [
      [summary.runCount, 'runs'],
      [summary.scoredRunCount, 'scored'],
      [summary.flaggedRunCount, 'flagged'],
      [summary.highDeviationRunCount, 'high']
    ].forEach(function (item) {
      const stat = element('div', 'agent-stat');
      stat.append(element('strong', null, item[0]));
      stat.append(element('span', null, item[1]));
      stats.append(stat);
    });
    body.append(stats);

    const score = summary.averageDriftScore;
    const scoreRow = element('div', 'score-row');
    scoreRow.append(element('span', null, 'Average deviation (descriptive)'));
    scoreRow.append(element('strong', null, score === null ? 'Building baseline' : score + ' / 100'));
    body.append(scoreRow);
    const track = element('div', 'score-track');
    const fill = element('div', 'score-fill');
    fill.style.width = (score === null ? 0 : Math.max(0, Math.min(100, score))) + '%';
    track.append(fill);
    body.append(track);

    body.append(element('div', 'label', 'Conversation themes'));
    const themeList = element('div', 'theme-list');
    profile.themes.forEach(function (item) {
      const theme = element('div', 'theme-item');
      const title = element('div', 'theme-title');
      title.append(element('span', null, item.name));
      title.append(element('span', 'muted', item.runCount + ' conversations'));
      theme.append(title);
      theme.append(element('div', 'theme-description', item.description));
      themeList.append(theme);
    });
    body.append(themeList);

    body.append(element('div', 'label', 'Flagged conversation tags'));
    const flagChips = element('div', 'chips');
    Object.entries(flagTagCounts)
      .sort(function (left, right) { return right[1] - left[1] || left[0].localeCompare(right[0]); })
      .forEach(function (item) {
        flagChips.append(element('span', 'chip flag', item[0] + ' (' + item[1] + ')'));
      });
    if (!Object.keys(flagTagCounts).length) {
      flagChips.append(element('span', 'muted', 'No conversations currently flagged.'));
    }
    body.append(flagChips);

    body.append(element('p', 'agent-summary', profile.overview ||
      ('This agent has ' + summary.runCount + ' recorded runs and is still building its thematic profile.')));

    const runDetails = element('details', 'agent-runs');
    runDetails.append(element('summary', null, 'View ' + runs.length + ' runs'));
    const runList = element('div', 'agent-runs-list');
    runs.forEach(function (run) { runList.append(renderRun(run)); });
    runDetails.append(runList);
    body.append(runDetails);
    card.append(body);
    return card;
  }

  report.agents.forEach(function (summary) { root.append(renderAgent(summary)); });
  renderSankey(document.getElementById('behaviorSankey'), report, openConversation);

  function applyFilters() {
    const term = search.value.trim().toLowerCase();
    root.querySelectorAll('.agent-card').forEach(function (card) {
      const visible = (!term || card.dataset.search.includes(term)) &&
        (!status.value || card.dataset.statuses.split(' ').includes(status.value));
      card.classList.toggle('hidden', !visible);
    });
  }
  search.addEventListener('input', applyFilters);
  status.addEventListener('change', applyFilters);
</script>
</body>
</html>
"@

if ($SavedContent) {
    $contentRows=@(foreach ($row in $reportRuns) {
        '<tr><td>'+(ConvertTo-BehaviorHtmlText $row.sessionDisplayName)+'</td><td>'+(ConvertTo-BehaviorHtmlText $row.analysis.topicTheme)+'</td><td>'+
            (ConvertTo-BehaviorHtmlText ($row.analysis.keyAspects -join '; '))+'</td></tr>'
    }) -join "`n"
    $html=@"
<!doctype html><html lang="en"><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<title>Perception Saved Content Analysis</title>
<style>body{font:15px system-ui;margin:2rem;color:#243329}table{border-collapse:collapse;width:100%}td,th{padding:.6rem;border-bottom:1px solid #ddd;text-align:left}svg{width:100%;min-width:940px}.chart{overflow:auto}.flow{fill:none;stroke-opacity:.4}.column-label{font-weight:600}.node-label{font-size:12px}</style>
<h1>Perception Saved Content Analysis</h1><p>$($reportRuns.Count) saved session content records. Topics describe supplied content only; no run transcript, agent behavior or baseline deviation is inferred.</p>
<div class="chart"><svg id="content-chart" role="group" aria-label="Saved sources to topics to coverage"></svg></div>
<table><thead><tr><th>Session</th><th>Content topic</th><th>Supporting aspects / limitations</th></tr></thead><tbody>$contentRows</tbody></table>
<script>$sankeySource
const report=JSON.parse(new TextDecoder().decode(Uint8Array.from(atob('$reportDataBase64'),c=>c.charCodeAt(0))));
renderSankey(document.getElementById('content-chart'),report,()=>{});
</script></html>
"@
}
$resolvedOutputPath = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutputPath)
$resolvedJsonOutputPath = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath(
    $JsonOutputPath
)
foreach ($directory in @(
    (Split-Path -Parent $resolvedOutputPath),
    (Split-Path -Parent $resolvedJsonOutputPath)
) | Sort-Object -Unique) {
    if (-not (Test-Path -LiteralPath $directory)) {
        $null = New-Item -ItemType Directory -Path $directory
    }
}

[IO.File]::WriteAllText(
    $resolvedJsonOutputPath,
    $reportJson,
    [Text.UTF8Encoding]::new($false)
)
[IO.File]::WriteAllText(
    $resolvedOutputPath,
    $html,
    [Text.UTF8Encoding]::new($false)
)
Write-Host "Behavior analysis JSON written to $resolvedJsonOutputPath"
Write-Host "Behavior analysis report written to $resolvedOutputPath"

if (-not $NoOpen) {
    Start-Process $resolvedOutputPath
}

[pscustomobject]@{
    GeneratedAt = $generatedAt
    SourceSnapshot = $resolvedInputPath
    SessionCount = $sessions.Count
    AgentRunCount = $reportRuns.Count
    AgentCount = $agentSummaries.Count
    FlaggedRunCount = $finalFlaggedRunCount
    IncompleteRunCount = @($reportRuns | Where-Object messagesTruncated).Count
    Model = $analysisSummary.Model
    Provider = $analysisSummary.Provider
    JsonOutputPath = $resolvedJsonOutputPath
    OutputPath = $resolvedOutputPath
}
