$ErrorActionPreference='Stop'
$source=Split-Path $PSScriptRoot
$folder=[IO.Directory]::CreateTempSubdirectory('v01-first-run-')
$root=$folder.FullName
$server=$null
$managedFiles=[Collections.Generic.List[string]]::new()
. (Join-Path $source 'Test-PerceptionWebAccess.ps1')
function Start-Fixture {
    $script:server=Start-Process (Join-Path $PSHOME 'pwsh.exe') -PassThru -NoNewWindow -ArgumentList "-NoProfile -File `"$root\Start-App.ps1`" -Port $port -NoOpen"
    $deadline=[datetime]::UtcNow.AddSeconds(45)
    while ([datetime]::UtcNow -lt $deadline) {
        if ($server.HasExited) {throw 'First-run server exited before becoming ready.'}
        try {
            $response=Invoke-WebRequest "$url/" -NoProxy -TimeoutSec 2
            if ($response.StatusCode -eq 200) {return}
        } catch [Net.Http.HttpRequestException],[OperationCanceledException] {
            Start-Sleep -Milliseconds 200
        }
    }
    throw 'First-run server did not become ready.'
}
try {
    foreach ($name in 'Start-App.ps1','Get-Workspace.ps1','CollectionSettings.ps1','FoundrySettings.ps1','Initialize-Workspace.ps1') {
        Copy-Item -LiteralPath (Join-Path $source $name) -Destination $root
    }
    foreach ($name in 'behavior','collection','dist') {
        Copy-Item -LiteralPath (Join-Path $source $name) -Destination (Join-Path $root $name) -Recurse
    }
    [IO.File]::WriteAllText((Join-Path $root 'Test-PerceptionWebAccess.ps1'),"function Start-PerceptionWebProbe {throw 'First-run setup must not sign in.'}")
    $socket=[Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback,0)
    $socket.Start();$port=$socket.LocalEndpoint.Port;$socket.Stop()
    $url="http://127.0.0.1:$port"
    $data=Join-Path $root 'data'
    $snapshot=Join-Path $data 'Threat-Workspace.json'
    Start-Fixture
    $status=Invoke-RestMethod "$url/api/refresh-status" -NoProxy
    $view=Invoke-RestMethod "$url/api/workspace" -NoProxy
    if (!$status.requiresSetup -or $status.canReloadLocal -or !$view.requiresSetup -or $view.tenantId -or
        (Test-Path -LiteralPath $snapshot)) {throw 'Fresh startup must wait for UI setup without inventing a tenant or snapshot.'}
    $secret=Join-Path $root 'fixture.secret'
    [IO.File]::WriteAllText($secret,'Synthetic test secret')
    $tenant=[guid]::NewGuid().ToString()
    $settings=@{schemaVersion=1;tenantId=$tenant;clientId=[guid]::NewGuid().ToString();secretPath=$secret;days=7;mode='latest'}
    $post=@{Uri="$url/api/collection";Method='Post';NoProxy=$true;SkipHttpErrorCheck=$true;ContentType='application/json'
        Headers=@{Origin=$url;'X-Workspace-Sync'='1'}}
    $invalid=@{}+$settings;$invalid.tenantId=[guid]::Empty.ToString()
    $body=@{action='save-settings';settings=$invalid}|ConvertTo-Json -Depth 4
    if ((Invoke-WebRequest @post -Body $body).StatusCode -ne 400) {throw 'Empty tenant accepted during first-run setup.'}
    $invalid.tenantId='not-a-guid'
    $body=@{action='save-settings';settings=$invalid}|ConvertTo-Json -Depth 4
    if ((Invoke-WebRequest @post -Body $body).StatusCode -ne 400) {throw 'Invalid tenant accepted during first-run setup.'}
    $body=@{action='save-settings';settings=$settings}|ConvertTo-Json -Depth 4
    if ((Invoke-WebRequest "$url/api/collection" -Method Post -ContentType 'application/json' -Body $body -NoProxy -SkipHttpErrorCheck).StatusCode -ne 403) {
        throw 'Untrusted first-run initialization accepted.'
    }
    if ((Test-Path -LiteralPath $snapshot) -or (Test-Path -LiteralPath (Join-Path $data 'collection.config.json'))) {
        throw 'Rejected setup wrote a workspace or settings.'
    }
    $response=Invoke-WebRequest @post -Body $body
    $reply=$response.Content|ConvertFrom-Json
    $status=Invoke-RestMethod "$url/api/refresh-status" -NoProxy
    $view=Invoke-RestMethod "$url/api/workspace" -NoProxy
    if ($response.StatusCode -ne 200 -or !$reply.workspaceInitialized -or $status.requiresSetup -or
        $status.state -ne 'idle' -or $status.operationBusy -or !$status.canReloadLocal -or
        $view.tenantId -cne $tenant -or $view.incidents.Count -or $view.agentReview.rows.Count) {
        throw 'Saving first-run settings must initialize an empty own-tenant workspace without starting sign-in or collection.'
    }
    $snapshotHash=(Get-FileHash -LiteralPath $snapshot).Hash
    $settingsHash=(Get-FileHash -LiteralPath (Join-Path $data 'collection.config.json')).Hash
    $other=@{}+$settings;$other.tenantId=[guid]::NewGuid().ToString()
    $body=@{action='save-settings';settings=$other}|ConvertTo-Json -Depth 4
    if ((Invoke-WebRequest @post -Body $body).StatusCode -ne 400 -or
        (Get-FileHash -LiteralPath $snapshot).Hash -cne $snapshotHash -or
        (Get-FileHash -LiteralPath (Join-Path $data 'collection.config.json')).Hash -cne $settingsHash) {
        throw 'Initialized tenant changes must be rejected without changing evidence or settings.'
    }
    Stop-Process -Id $server.Id -Force
    $server.WaitForExit()
    Start-Fixture
    $status=Invoke-RestMethod "$url/api/refresh-status" -NoProxy
    if ($status.requiresSetup -or $status.settings.tenantId -cne $tenant -or $status.state -ne 'idle' -or
        (Get-FileHash -LiteralPath $snapshot).Hash -cne $snapshotHash) {throw 'First-run tenant/settings did not persist safely across restart.'}
    $ref=$null
    foreach ($iteration in 1,2) {
        $value=[guid]::NewGuid().ToString('N')
        $body=@{action='save-settings';settings=$status.settings;clientSecret=$value}|ConvertTo-Json -Depth 4
        $response=Invoke-WebRequest @post -Body $body
        if ($response.StatusCode -ne 200) {throw "Encrypted registration failed: HTTP $($response.StatusCode)"}
        $updated=$response.Content|ConvertFrom-Json
        $ref=$updated.settings.secretPath
        $file=Get-CollectionSecretFile $ref
        $managedFiles.Add($file)
        if ($iteration -eq 2 -and [IO.File]::Exists($managedFiles[0])) {throw 'Old encrypted file retained.'}
        if (![IO.File]::Exists($secret)) {throw 'Legacy file was removed.'}
        Stop-Process -Id $server.Id -Force
        $server.WaitForExit()
        Start-Fixture
        $status=Invoke-RestMethod "$url/api/refresh-status" -NoProxy
        $config=[IO.File]::ReadAllText((Join-Path $data 'collection.config.json'))
        if (!$status.secretAvailable -or $status.settings.secretPath -cne $ref -or
            ($response.Content+($status|ConvertTo-Json -Depth 6)+$config+[IO.File]::ReadAllText($file)).Contains($value)) {throw 'Unexpected credential storage or disclosure.'}
        $probe=@{tenantId=$tenant;client=$settings.clientId;secretPath=$ref}
        if ((Read-RegistrationSecret $probe) -cne $value) {throw 'Credential did not round-trip.'}
        $probe.client=[guid]::NewGuid()
        try {$null=Read-RegistrationSecret $probe;throw 'Wrong application accepted.'}
        catch [Security.Cryptography.CryptographicException] {}
    }
    $body=@{action='remove-secret';settings=$status.settings}|ConvertTo-Json -Depth 4
    $response=Invoke-WebRequest @post -Body $body
    $status=Invoke-RestMethod "$url/api/refresh-status" -NoProxy
    if ($response.StatusCode -ne 200 -or [IO.File]::Exists($file) -or $status.secretAvailable -or $status.settings.secretPath) {throw 'Removal failed.'}
    Write-Host 'Passed: legacy setup, tenant locking, DPAPI storage, restart, application binding, replacement, redaction and removal.'
} finally {
    if ($server -and !$server.HasExited) {Stop-Process -Id $server.Id -Force;$server.WaitForExit()}
    foreach ($file in $managedFiles) {[IO.File]::Delete($file)}
    Remove-Item -LiteralPath $root -Recurse -Force
}
