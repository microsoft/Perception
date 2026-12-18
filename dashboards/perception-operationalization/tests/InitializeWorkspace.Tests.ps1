$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot
$folder=[IO.Directory]::CreateTempSubdirectory('customer-initialize-')
try {
    $tenant=[guid]::NewGuid()
    $data=Join-Path $folder.FullName 'data'
    $initial=& (Join-Path $root 'Get-Workspace.ps1') -DataDirectory $data
    if (!$initial.requiresSetup -or $initial.tenantId -or (Test-Path -LiteralPath $data)) {throw 'Fresh startup must expose setup without inventing a tenant or writing evidence.'}
    $result=& (Join-Path $root 'Initialize-Workspace.ps1') -TenantId $tenant -DataDirectory $data
    $saved=Get-Content -LiteralPath $result.SnapshotPath -Raw | ConvertFrom-Json -AsHashtable
    $view=& (Join-Path $root 'Get-Workspace.ps1') -DataDirectory $data
    if ($saved.tenantId -cne $tenant.ToString() -or $saved.asOf -or $saved.collectionComplete -or
        $saved.incidents.Count -or $saved.comparisons.Count -or $saved.runs.Count -or
        $saved.savedSessions.Count -or $saved.evidence.sessions.Count -or $view.agentReview.rows.Count) {
        throw 'Initialization must create a readable, empty workspace for only the supplied tenant.'
    }
    if (@(Get-ChildItem -LiteralPath $data -File -Force).Count -ne 1) {throw 'Initialization must not create credentials, settings, caches or analysis files.'}
    $before=(Get-FileHash -LiteralPath $result.SnapshotPath).Hash
    try {
        $null=& (Join-Path $root 'Initialize-Workspace.ps1') -TenantId ([guid]::NewGuid()) -DataDirectory $data
        throw 'Existing workspace was overwritten.'
    } catch {if ($_.Exception.Message -notlike 'A workspace already exists.*') {throw}}
    if ((Get-FileHash -LiteralPath $result.SnapshotPath).Hash -cne $before) {throw 'Refused initialization changed saved data.'}
    $invalid=Join-Path $folder.FullName 'invalid'
    try {
        $null=& (Join-Path $root 'Initialize-Workspace.ps1') -TenantId ([guid]::Empty) -DataDirectory $invalid
        throw 'Empty tenant accepted.'
    } catch {if ($_.Exception.Message -notlike 'Enter your own non-empty*') {throw}}
    if (Test-Path -LiteralPath $invalid) {throw 'Invalid tenant must not create a workspace.'}
    Write-Host 'Passed: own-tenant empty initialization, offline projection, no local configuration or credentials, overwrite refusal and empty-tenant rejection.'
} finally {
    Remove-Item -LiteralPath $folder.FullName -Recurse -Force
}
