#requires -Version 7.2
param(
    [Parameter(Mandatory)][string]$InputPath,
    [string]$OutputPath=(Join-Path $PSScriptRoot '..\data\Perception-Agent-Behavior-Profiles.json')
)
$ErrorActionPreference='Stop'
$html=[IO.File]::ReadAllText($ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($InputPath))
$match=[regex]::Match($html,'(?s)const\s+encodedReport\s*=\s*[''"](?<data>[A-Za-z0-9+/=\r\n]+)[''"]')
if (!$match.Success) {throw 'The supplied HTML does not contain an encoded agent behavior report.'}
$report=[Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($match.Groups['data'].Value)) | ConvertFrom-Json -AsHashtable -Depth 50
if ($report.agents -isnot [array] -or !$report.agents.Count -or $report.runs -isnot [array] -or !$report.runs.Count -or !$report.generatedAt) {throw 'The supplied report needs agent profiles, analyzed runs and its original generation date.'}
foreach ($agent in $report.agents) {
    if (!$agent.agent -or !$agent.thematicProfile.overview -or $agent.thematicProfile.themes -isnot [array]) {throw 'The supplied report contains an incomplete agent profile.'}
}
foreach ($run in $report.runs) {
    if (!$run.runId -or !$run.agent -or !$run.createdAt -or $run.analysis.driftStatus -cnotin 'baseline-building','expected','review','high-deviation') {throw 'The supplied report contains an incomplete run assessment.'}
}
$report.analysisScope='runs'
$report.provenance=@{historical=$true;kind='imported-profile-report';sourceReport=[IO.Path]::GetFileName($InputPath);importedAt=[datetimeoffset]::UtcNow.ToString('o')}
$path=$ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutputPath)
$temp="$path.$([guid]::NewGuid()).tmp"
try {
    [IO.File]::WriteAllText($temp,($report | ConvertTo-Json -Depth 50),[Text.UTF8Encoding]::new($false))
    [IO.File]::Move($temp,$path,$true)
} finally {if ([IO.File]::Exists($temp)) {[IO.File]::Delete($temp)}}
[pscustomobject]@{Path=$path;AgentCount=$report.agents.Count;RunCount=$report.runs.Count;GeneratedAt=$report.generatedAt;Historical=$true}
