param([Parameter(Mandatory)][hashtable]$Workspace,[Parameter(Mandatory)][string]$Checkpoint)
$ErrorActionPreference='Stop'
function Read-SavedJson($path) {[IO.File]::ReadAllText($path) | ConvertFrom-Json -AsHashtable}
$baseline=Read-SavedJson (Join-Path $Checkpoint 'baseline.json')
$rows=$baseline.rows
$sessions=[Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
$listingDirectory=& (Join-Path $PSScriptRoot 'Get-PerceptionListingDirectory.ps1') -CheckpointDirectory $Checkpoint -SavedOnly
$pages=@(Get-ChildItem -LiteralPath $listingDirectory -Filter 'page-*.json' -File)
if (!$pages.Count -or !$rows.Count) {throw 'No saved session pages or Defender inventory in this checkpoint.'}
for ($i=1;$i -le $pages.Count;$i++) {
    $page=Read-SavedJson (Join-Path $listingDirectory "page-$i.json")
    if ($page.value -isnot [array]) {throw "Invalid session page $i."}
    foreach ($s in $page.value) {
        if (!$s.id) {throw "Missing session ID on page $i."}
        $sessions[$s.id]=@{id=$s.id;title=$s.displayName;status=$s.status;modified=$s.lastModifiedDateTime;incidentIds=@()}
    }
}
$comparisons=@{}
$rawSessions=@{}
function Add-SavedLink($id,$incidentId,$title,$state) {
    if ($sessions.ContainsKey($id) -and $incidentId -notin $sessions[$id].incidentIds) {$sessions[$id].incidentIds+= $incidentId}
    $row=$rows[[string]$incidentId]
    if ($row -and $id -notin $row.sessions.id) {$row.sessions+=@{id=$id;title=$title;state=$state}}
}
foreach ($incident in $Workspace.incidents) {
    foreach ($s in $incident.sessions) {Add-SavedLink $s.id $incident.id $s.title $s.state}
}
foreach ($c in $Workspace.comparisons) {
    if ($rows.Contains([string]$c.incidentId)) {$comparisons["$($c.incidentId):$($c.sessionId)"]=$c}
}
foreach ($pattern in 'checked-*.json','saved-check-*.json') {
    foreach ($file in Get-ChildItem -LiteralPath $Checkpoint -Filter $pattern -File | Sort-Object Name) {
        $check=Read-SavedJson $file.FullName
        if ($check['evidence']) {$rawSessions[$check.id]=$check.evidence}
        foreach ($l in $check.links) {
            Add-SavedLink $l.id $l.incidentId $l.title $l.state
            if ($l.comparison -and $rows.Contains([string]$l.incidentId)) {$comparisons["$($l.incidentId):$($l.id)"]=$l.comparison}
        }
    }
}
$view=@{}+$Workspace
$view.incidents=@($rows.Values)
$view.comparisons=@($comparisons.Values)
$view.savedSessions=@($sessions.Values)
if ($rawSessions.Count) {
    $view.evidence=@{sessions=@($rawSessions.Values)}
    $view=& (Join-Path $PSScriptRoot 'Join-PerceptionDefender.ps1') -Workspace $view
    $view.Remove('evidence')
}
$view.asOf=$baseline.generatedAt
$view.notes=@("Showing the saved Defender baseline and $($sessions.Count) retrieved Perception sessions. Session-list coverage is partial. Links and comparisons use saved data only, joining collected inputs and report files locally where available.")
$view
