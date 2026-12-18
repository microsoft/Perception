function ConvertTo-NormalizedClassification {
    param([Parameter(Mandatory)][string]$Value)

    switch -Regex ($Value.Trim()) {
        '^(?i:true[\s_-]*positive|tp)$' { 'truePositive'; break }
        '^(?i:false[\s_-]*positive|fp)$' { 'falsePositive'; break }
        '^(?i:benign[\s_-]*positive|bp)$' { 'benignPositive'; break }
        '^(?i:unknown)$' { 'unknown'; break }
        default { $null }
    }
}

function ConvertTo-NormalizedDetermination {
    param([Parameter(Mandatory)][string]$Value)

    $normalized = $Value.Trim() -replace '[\s_-]+', ''
    switch -Regex ($normalized) {
        '^(?i:notmalicious|benign)$' { 'notMalicious'; break }
        '^(?i:malware)$' { 'malware'; break }
        '^(?i:phishing)$' { 'phishing'; break }
        '^(?i:compromisedaccount)$' { 'compromisedAccount'; break }
        '^(?i:securitytesting|penetrationtest(?:ing)?)$' { 'securityTesting'; break }
        '^(?i:unwantedsoftware)$' { 'unwantedSoftware'; break }
        '^(?i:apt|advancedpersistentthreat)$' { 'apt'; break }
        '^(?i:malicioususeractivity)$' { 'maliciousUserActivity'; break }
        '^(?i:lineofbusinessapplication|lobapplication)$' { 'lineOfBusinessApplication'; break }
        '^(?i:multistagedattack)$' { 'multiStagedAttack'; break }
        '^(?i:notenoughdatatovalidate)$' { 'notEnoughDataToValidate'; break }
        '^(?i:securitypersonnel)$' { 'securityPersonnel'; break }
        '^(?i:other)$' { 'other'; break }
        '^(?i:unknown)$' { 'unknown'; break }
        default { $null }
    }
}

function Add-AiSignalMatches {
    param(
        [Parameter(Mandatory)][string]$Content,
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [Collections.Generic.HashSet[string]]$Classifications,
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [Collections.Generic.HashSet[string]]$Determinations,
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [Collections.Generic.HashSet[string]]$Severities,
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [Collections.Generic.List[string]]$Evidence
    )

    $classificationPatterns = @(
        '(?im)(?:Incident\s+Classification|Accepted\s+Classification|Final\s+Classification)\**\s*:\s*\**\s*(True[\s_-]*Positive|False[\s_-]*Positive|Benign[\s_-]*Positive|Unknown)\b',
        '(?im)(?:accepted|final|preliminary\s+and\s+final)\s+verdict\s*(?:is|:)\s*\**\s*(True[\s_-]*Positive|False[\s_-]*Positive|Benign[\s_-]*Positive|TP|FP)\b',
        '(?im)\bclassified\s+(?:it|the\s+incident)\s+as\s+(?:a\s+)?(?:high-confidence\s+)?(True[\s_-]*Positive|False[\s_-]*Positive|Benign[\s_-]*Positive)\b'
    )
    $determinationPatterns = @(
        '(?im)(?:Incident\s+Determination|Accepted\s+Determination|Final\s+Determination)\**\s*:\s*\**\s*([A-Za-z][A-Za-z -]{2,60})(?:\**\s*(?:[,.;\r\n]|$))',
        '(?im)(?:accepted|final|preliminary\s+and\s+final)\s+verdict\s*(?:is|:)\s*\**\s*(?:True[\s_-]*Positive|False[\s_-]*Positive|Benign[\s_-]*Positive|TP|FP)\s*/\s*([A-Za-z][A-Za-z -]{2,60})(?:\**\s*(?:[,.;\r\n]|$))'
    )
    $severityPatterns = @(
        '(?im)(?:Incident\s+Severity|Final\s+Severity|Severity)\**\s*:\s*`?\**\s*(Informational|Low|Medium|High)\b'
    )

    foreach ($pattern in $classificationPatterns) {
        foreach ($match in [regex]::Matches($Content, $pattern)) {
            $value = ConvertTo-NormalizedClassification -Value $match.Groups[1].Value
            if ($null -ne $value) {
                [void]$Classifications.Add($value)
                if ($Evidence.Count -lt 8) {
                    $Evidence.Add("AI classification: $value")
                }
            }
        }
    }

    foreach ($pattern in $determinationPatterns) {
        foreach ($match in [regex]::Matches($Content, $pattern)) {
            $value = ConvertTo-NormalizedDetermination -Value $match.Groups[1].Value
            if ($null -ne $value) {
                [void]$Determinations.Add($value)
                if ($Evidence.Count -lt 8) {
                    $Evidence.Add("AI determination: $value")
                }
            }
        }
    }

    foreach ($pattern in $severityPatterns) {
        foreach ($match in [regex]::Matches($Content, $pattern)) {
            $value = $match.Groups[1].Value.ToLowerInvariant()
            [void]$Severities.Add($value)
            if ($Evidence.Count -lt 8) {
                $Evidence.Add("AI severity: $value")
            }
        }
    }
}

function Compare-NormalizedSignal {
    param(
        [AllowNull()][string]$AiValue,
        [AllowNull()][string]$DefenderValue
    )

    $aiMissing = [string]::IsNullOrWhiteSpace($AiValue) -or $AiValue -eq 'unknown'
    $defenderMissing = [string]::IsNullOrWhiteSpace($DefenderValue) -or $DefenderValue -eq 'unknown'
    if ($aiMissing -and $defenderMissing) { return 'BothUnknown' }
    if ($aiMissing) { return 'AiMissing' }
    if ($defenderMissing) { return 'DefenderMissing' }
    if ($AiValue -eq $DefenderValue) { return 'Match' }
    'Conflict'
}

function Get-SingleSignal {
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [Collections.Generic.HashSet[string]]$Signals
    )

    $known = @($Signals | Where-Object { $_ -ne 'unknown' } | Sort-Object)
    if ($known.Count -eq 1) { return $known[0] }
    if ($known.Count -gt 1) { return "ambiguous:$($known -join '|')" }
    if ($Signals.Contains('unknown')) { return 'unknown' }
    $null
}