param([Parameter(Mandatory)][hashtable]$Workspace)
$ErrorActionPreference='Stop'
if (!$Workspace['evidence'] -or $Workspace.evidence['sessions'] -isnot [array]) {return $Workspace}
if ($Workspace['tenantId'] -and $Workspace.evidence['tenantId'] -and
    [guid]$Workspace.tenantId -ne [guid]$Workspace.evidence.tenantId) {throw 'Saved Perception and Defender evidence belong to different tenants.'}
$sources=@{}
foreach ($session in $Workspace.evidence.sessions) {
    if ($session['inputsCollected'] -or $session['linkCheckComplete']) {
        if (!$session['id'] -or $session['inputs'] -isnot [array]) {throw 'Saved Perception join requires session IDs and collected inputs arrays.'}
        $sources[$session.id]=$session
    }
}
$incidents=@{}
$alertParent=[Collections.Generic.Dictionary[string,string]]::new([StringComparer]::Ordinal)
foreach ($incident in $Workspace.incidents) {
    $incident.sessions=@($incident.sessions | Where-Object {!$sources.ContainsKey($_.id)})
    $incidents[[string]$incident.id]=$incident
    foreach ($alert in $incident['alerts']) {
        if (!$alert.id) {continue}
        if (!$alertParent.ContainsKey($alert.id)) {$alertParent[$alert.id]=[string]$incident.id}
        elseif ($alertParent[$alert.id] -cne [string]$incident.id) {$alertParent[$alert.id]=''}
    }
}
$comparisons=[Collections.Generic.List[object]]::new()
$previous=@{}
foreach ($comparison in $Workspace.comparisons) {
    $previous[(ConvertTo-Json -InputObject @([string]$comparison.incidentId,$comparison.sessionId) -Compress)]=$comparison
    if (!$sources.ContainsKey($comparison.sessionId)) {$comparisons.Add($comparison)}
}
foreach ($session in $sources.Values) {
    $targets=@{}
    foreach ($inputItem in $session.inputs) {
        if ($inputItem.kind -eq 'defenderIncidentId') {
            $id=[string]$inputItem.value
            if ($id -notmatch '^\d+$') {throw 'Invalid Defender incident ID in saved Perception input.'}
        } elseif ($inputItem.kind -eq 'defenderTriageAlertId') {
            if ($inputItem.value -isnot [string] -or !$alertParent.ContainsKey($inputItem.value)) {continue}
            $id=$alertParent[$inputItem.value]
        } else {continue}
        if (!$id -or !$incidents.ContainsKey($id)) {continue}
        if (!$targets.ContainsKey($id)) {$targets[$id]=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)}
        if ($inputItem.kind -eq 'defenderTriageAlertId') {$null=$targets[$id].Add($inputItem.value)}
    }
    foreach ($id in $targets.Keys) {
        $incident=$incidents[$id]
        $incident.sessions+=@{id=$session.id;title=$session.displayName;state=$session.state}
        $texts=@($session.markdownOutputs | Where-Object {!$_['error'] -and $_['content']} | ForEach-Object {$_.content})
        $prior=$previous[(ConvertTo-Json -InputObject @($id,$session.id) -Compress)]
        if (!$session['outputsCollected'] -and !$texts.Count -and $prior) {
            $copy=@{}+$prior;$copy.perceptionEvidenceComplete=$false;$copy.perceptionEvidenceRetained=$true
            $comparison=$copy
        } else {
        $comparison=& (Join-Path $PSScriptRoot 'New-InvestigationComparison.ps1') -Incident $incident `
            -Session @{id=$session.id;displayName=$session.displayName;status=$session.state} -Texts $texts
        $comparison.perceptionContentAsOf=$session['contentAsOf']
        $comparison.perceptionEvidenceComplete=[bool]$session['collectionComplete']
        if ($Workspace['collectionCoverage']) {
            $comparison.defenderContentAsOf=$Workspace.collectionCoverage.defender.asOf
            $comparison.defenderEvidenceComplete=[bool]$Workspace.collectionCoverage.defender.complete
        }
        }
        if ($targets[$id].Count) {
            $comparison.triageAlertIds=@($targets[$id] | Sort-Object)
            $comparison.triageRunIds=@($session['runs'] | Where-Object {$_ -and $_['id'] -and $_['agent'] -and $_.agent['agentDefinitionName'] -match '(^|\.)TriageAgent$'} | ForEach-Object {$_.id} | Sort-Object -Unique)
            $comparison.reportRationale=$comparison['reportRationale'] ?? $comparison.rationale
            $values=@(foreach ($text in $texts) {
                foreach ($match in [regex]::Matches($text,'(?im)^#{1,6}[ \t]+Alert classification[ \t]*\r?\n(?:[ \t]*\r?\n)*[ \t]*(True Positive|False Positive|Benign Positive|Unknown|Not set)[ \t]*\r?$')) {
                    $match.Groups[1].Value
                }
            })
            $values=@($values | Sort-Object -Unique)
            $comparison.triageOutcome=if ($values.Count -gt 1) {"Conflicting report values: $($values -join ', ')"}
                elseif ($values.Count) {$values[0]}
                elseif (!$texts.Count -and $comparison['perceptionEvidenceRetained'] -and $prior['triageOutcome']) {$prior.triageOutcome}
                elseif (!$texts.Count) {'No saved report'}
                else {'No recognized alert classification in saved report'}
            $comparison.rationale="Triage outcome (alert classification): $($comparison.triageOutcome). Linked via Defender triage alert: $($comparison.triageAlertIds -join ', '). $(if ($comparison.triageRunIds.Count) {"Triage run: $($comparison.triageRunIds -join ', '). "})$($comparison.reportRationale)"
        } elseif ($comparison.ContainsKey('reportRationale')) {
            $comparison.rationale=$comparison.reportRationale
            foreach ($key in 'reportRationale','triageAlertIds','triageRunIds','triageOutcome') {$comparison.Remove($key)}
        }
        $comparisons.Add($comparison)
    }
}
$Workspace.comparisons=@($comparisons.ToArray())
if ($Workspace['savedSessions'] -is [array]) {
    $links=@{}
    foreach ($incident in $Workspace.incidents) {
        foreach ($session in $incident.sessions) {
            if (!$links.ContainsKey($session.id)) {$links[$session.id]=[Collections.Generic.List[string]]::new()}
            $links[$session.id].Add([string]$incident.id)
        }
    }
    foreach ($session in $Workspace.savedSessions) {$session.incidentIds=@($links[$session.id] | Where-Object {$_})}
}
$Workspace
