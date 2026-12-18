param([Parameter(Mandatory)]$Incident,[Parameter(Mandatory)]$Session,[string[]]$Texts)
. (Join-Path $PSScriptRoot 'ComparisonSignals.ps1')
$c=[Collections.Generic.HashSet[string]]::new()
$d=[Collections.Generic.HashSet[string]]::new()
$s=[Collections.Generic.HashSet[string]]::new()
$e=[Collections.Generic.List[string]]::new()
foreach ($text in $Texts) {if ($text) {Add-AiSignalMatches $text $c $d $s $e}}
$classification=Get-SingleSignal $c
$determination=Get-SingleSignal $d
$severity=Get-SingleSignal $s
$cc=Compare-NormalizedSignal $classification $Incident.classification
$dc=Compare-NormalizedSignal $determination $Incident.determination
$sc=Compare-NormalizedSignal $severity $Incident.severity
$verdict=if (!$classification -and !$determination) {'Insufficient'}
    elseif ('Conflict' -in @($cc,$dc,$sc)) {'Conflict'}
    elseif ($cc -eq 'Match' -and $dc -eq 'Match') {'Agree'}
    elseif ('Match' -in @($cc,$dc,$sc) -or $Incident.status -eq 'resolved') {'Partial'}
    else {'Insufficient'}
@{incidentId=[string]$Incident.id;sessionId=$Session.id;title=$Session.displayName;state=$Session.status
  defenderStatus=$Incident.status;defenderClassification=$Incident.classification;defenderDetermination=$Incident.determination;defenderSeverity=$Incident.severity
  perceptionStatus=if ($classification -or $determination) {'Concluded'} else {'NoConclusion'}
  perceptionSeverity=$severity;perceptionClassification=$classification;perceptionDetermination=$determination;verdict=$verdict
  rationale="From retained Graph text outputs: classification $cc; determination $dc; severity $sc. Session completion does not verify remediation."}
