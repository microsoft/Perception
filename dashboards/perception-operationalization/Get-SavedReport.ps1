param([string]$DataDirectory,[string]$TenantId,[string]$SessionId,[string]$OutputId,[string]$Hash)
$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot 'behavior\Get-SavedOutcomeAnalysis.ps1')
$stream=[IO.File]::OpenRead((Join-Path $DataDirectory 'Threat-Workspace.json'))
try {
    $doc=[System.Text.Json.JsonDocument]::Parse($stream)
    $root=$doc.RootElement
    if (!$TenantId -or $root.GetProperty('tenantId').GetString() -cne $TenantId) {return}
    $evidence=$root.GetProperty('evidence')
    $value=[System.Text.Json.JsonElement]::new()
    if ($evidence.TryGetProperty('tenantId',[ref]$value) -and $value.GetString() -and $value.GetString() -cne $TenantId) {return}
    foreach ($session in $evidence.GetProperty('sessions').EnumerateArray()) {
        if ($session.GetProperty('id').GetString() -cne $SessionId) {continue}
        if ($session.TryGetProperty('state',[ref]$value) -and $value.GetString() -eq 'failed') {return}
        if ($session.TryGetProperty('collectionSkippedReason',[ref]$value) -and $value.GetString() -eq 'failed-session') {return}
        if (!$session.TryGetProperty('markdownOutputs',[ref]$value) -or $value.ValueKind -ne 'Array') {return}
        foreach ($output in $value.EnumerateArray()) {
            $file=$output.GetRawText() | ConvertFrom-Json -AsHashtable
            if ($file['error'] -or $file['path'] -cne $OutputId -or !$file['content']) {continue}
            if ((Get-OutcomeHash $file.content) -ceq $Hash) {return $file.content}
        }
        return
    }
} finally {
    if ($doc) {$doc.Dispose()}
    $stream.Dispose()
}
