$ErrorActionPreference='Stop'
$session=@{id='session';state='succeeded';displayName='Triage';inputsCollected=$true;outputsCollected=$true
    inputs=@(@{kind='defenderTriageAlertId';value='alert'});runs=@()}
foreach ($expected in 'True Positive','False Positive','Not set','No saved report') {
    $session.markdownOutputs=if ($expected -ne 'No saved report') {
        ,@(@{content="## Alert Classification`r`n`r`n$expected`r`n## Reasoning`r`nDiscussed a possible false positive."})
    } else {,@()}
    $w=@{incidents=@(@{id='1';alerts=@(@{id='alert'});sessions=@()});evidence=@{sessions=@($session)};comparisons=@()}
    $row=(& "$PSScriptRoot\..\collection\Join-PerceptionDefender.ps1" $w).comparisons[0]
    if ($row.triageOutcome -cne $expected -or !$row.rationale.Contains("Triage outcome (alert classification): $expected.") -or $row.perceptionClassification) {
        throw "Incorrect alert outcome or incident classification for $expected"
    }
}
'Passed: triage Markdown outcomes are visible, distinct from missing reports and not promoted to incident classifications.'
