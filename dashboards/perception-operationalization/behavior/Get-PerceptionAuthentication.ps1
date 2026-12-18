Set-StrictMode -Version Latest

function Get-JwtClaims {
    param([Parameter(Mandatory)][string]$Token)

    $parts = $Token.Split('.')
    if ($parts.Count -ne 3) { throw 'The supplied Microsoft Graph token is not a JWT.' }
    $payload = $parts[1].Replace('-', '+').Replace('_', '/')
    switch ($payload.Length % 4) {
        2 { $payload += '==' }
        3 { $payload += '=' }
        1 { throw 'The Microsoft Graph token has invalid Base64Url encoding.' }
    }
    $json = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($payload))
    $json | ConvertFrom-Json -ErrorAction Stop
}

function Assert-GraphToken {
    param(
        [Parameter(Mandatory)][string]$Token, [string]$TenantId = '',
        [ValidateSet('SecurityIncident.Read.All','ThreatHunting.Read.All')][string]$Permission = 'SecurityIncident.Read.All'
    )

    $claims = Get-JwtClaims -Token $Token
    if ($null -eq $claims.PSObject.Properties['aud'] -or
        [string]$claims.aud -notin @('https://graph.microsoft.com', '00000003-0000-0000-c000-000000000000')) {
        throw 'The token audience is not Microsoft Graph.'
    }
    if ($null -eq $claims.PSObject.Properties['exp'] -or [DateTimeOffset]::FromUnixTimeSeconds([long]$claims.exp) -le [DateTimeOffset]::UtcNow) {
        throw 'The Microsoft Graph token is expired or has no expiry.'
    }
    if ($TenantId -and ($null -eq $claims.PSObject.Properties['tid'] -or [string]$claims.tid -ne $TenantId)) {
        throw 'The Microsoft Graph token does not belong to the configured tenant.'
    }
    $scopes = if ($null -ne $claims.PSObject.Properties['scp']) { [string]$claims.scp } else { '' }
    $roles = if ($null -ne $claims.PSObject.Properties['roles']) { @($claims.roles) } else { @() }
    if ($Permission -eq 'ThreatHunting.Read.All') {
        if ($scopes -notmatch '(^| )ThreatHunting\.Read\.All( |$)' -and $roles -notcontains 'ThreatHunting.Read.All') {
            throw 'Microsoft Graph hunting requires ThreatHunting.Read.All. Sign in to the intended tenant with that permission and obtain admin consent if required. No alternate credentials were attempted.'
        }
    }
    elseif ($scopes -notmatch '(^| )SecurityIncident\.(Read|ReadWrite)(\.All)?( |$)' -and
        @($roles | Where-Object { $_ -in @('SecurityIncident.Read.All','SecurityIncident.ReadWrite.All') }).Count -eq 0) {
        throw 'The Microsoft Graph token lacks incident-read permission. Obtain tenant admin consent for SecurityIncident.Read.All. GraphTokenPath is an explicit last-resort override only.'
    }
    $Token
}

function Get-GraphTokenFromFile {
    param(
        [Parameter(Mandatory)][string]$Path, [string]$TenantId = '',
        [ValidateSet('SecurityIncident.Read.All','ThreatHunting.Read.All')][string]$Permission = 'SecurityIncident.Read.All'
    )

    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { throw "Microsoft Graph token file was not found: $Path" }
    $raw = [IO.File]::ReadAllText($ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Path)).Trim()
    $token = $raw
    if ($raw.StartsWith('{')) {
        try { $tokenObject = $raw | ConvertFrom-Json -ErrorAction Stop }
        catch { throw 'The Microsoft Graph token file contains invalid JSON.' }
        if ($null -ne $tokenObject.PSObject.Properties['accessToken']) { $token = [string]$tokenObject.accessToken }
        elseif ($null -ne $tokenObject.PSObject.Properties['access_token']) { $token = [string]$tokenObject.access_token }
        else { throw 'Token JSON contains neither accessToken nor access_token.' }
    }
    if ($token.StartsWith('Bearer ', [StringComparison]::OrdinalIgnoreCase)) { $token = $token.Substring(7).Trim() }
    Assert-GraphToken -Token $token -TenantId $TenantId -Permission $Permission
}

function Get-PerceptionCliToken {
    [CmdletBinding(DefaultParameterSetName = 'Scope')]
    param(
        [Parameter(Mandatory, ParameterSetName = 'Scope')][string]$Scope,
        [Parameter(Mandatory, ParameterSetName = 'Resource')][string]$Resource,
        [string]$TenantId = '',
        [string]$SubscriptionId = ''
    )

    $arguments = @('account','get-access-token','--query','accessToken','--output','tsv','--only-show-errors')
    if ($PSCmdlet.ParameterSetName -eq 'Scope') { $arguments += @('--scope', $Scope) }
    else { $arguments += @('--resource', $Resource) }
    if ($TenantId) { $arguments += @('--tenant', $TenantId) }
    if ($SubscriptionId) { $arguments += @('--subscription', $SubscriptionId) }
    $process=New-PerceptionCliProcess -Arguments $arguments
    $started=$false
    try {
        $started=$process.Start()
        if (!$started) {throw 'Azure CLI model token acquisition could not start.'}
        $output=$process.StandardOutput.ReadToEndAsync()
        $errors=$process.StandardError.ReadToEndAsync()
        if (!$process.WaitForExit(60000)) {throw 'Azure CLI model token acquisition timed out. Use Sign in to model and retry.'}
        $token=$output.GetAwaiter().GetResult().Trim()
        if ($process.ExitCode -ne 0 -or [string]::IsNullOrWhiteSpace($token) -or $token -match '\s') {
            throw 'Azure CLI could not acquire the requested access token. In v3, select Sign in to model, complete browser sign-in, then retry analysis. For command-line use, run az login with the intended tenant. Verify the model audience and permissions. No alternate credentials were attempted.'
        }
        $token
    } finally {
        if ($started -and !$process.HasExited) {$process.Kill($true);$process.WaitForExit()}
        $process.Dispose()
    }
}

function New-PerceptionCliProcess([string[]]$Arguments) {
    $cli=Get-Command az -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if (!$cli) {throw 'Azure CLI is required for model browser sign-in. Install it on the workstation running v3.'}
    $command='$ErrorActionPreference=''Stop''; & '''+$cli.Source.Replace("'","''")+"' "+(($Arguments | ForEach-Object {"'"+$_.Replace("'","''")+"'"}) -join ' ')+'; exit $LASTEXITCODE'
    $info=[Diagnostics.ProcessStartInfo]::new((Join-Path $PSHOME 'pwsh.exe'))
    foreach ($argument in '-NoProfile','-NonInteractive','-EncodedCommand',([Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($command)))) {$info.ArgumentList.Add($argument)}
    $info.UseShellExecute=$false
    $info.CreateNoWindow=$true
    $info.RedirectStandardOutput=$true
    $info.RedirectStandardError=$true
    $info.Environment['AZURE_CORE_ENABLE_BROKER_ON_WINDOWS']='false'
    $info.Environment['AZURE_CORE_LOGIN_EXPERIENCE_V2']='off'
    $process=[Diagnostics.Process]::new()
    $process.StartInfo=$info
    $process
}

function Connect-PerceptionModelBrowser {
    param(
        [Parameter(Mandatory)][ValidateSet('https://cognitiveservices.azure.com','https://ai.azure.com')][string]$Resource,
        [string]$TenantId='',
        [Parameter(Mandatory)][hashtable]$ProgressInfo,
        [ValidateRange(1,600)][int]$TimeoutSeconds=300
    )
    $ErrorActionPreference='Stop'
    $tenant=[guid]::Empty
    if ($TenantId -and (![guid]::TryParse($TenantId,[ref]$tenant) -or $tenant -eq [guid]::Empty)) {throw 'Model browser sign-in needs a valid model tenant GUID or an empty tenant.'}
    if ($ProgressInfo['cancelRequested']) {return @{cancelled=$true;signedIn=$false}}
    $arguments=@('login','--scope',"$Resource/.default",'--allow-no-subscriptions','--output','none','--only-show-errors')
    if ($TenantId) {$arguments+=@('--tenant',$tenant.ToString())}
    $process=New-PerceptionCliProcess -Arguments $arguments
    $started=$false
    try {
        $started=$process.Start()
        if (!$started) {throw 'Model browser sign-in could not start.'}
        $output=$process.StandardOutput.ReadToEndAsync()
        $errors=$process.StandardError.ReadToEndAsync()
        $deadline=[datetime]::UtcNow.AddSeconds($TimeoutSeconds)
        while (!$process.WaitForExit(200)) {
            if ($ProgressInfo['cancelRequested']) {return @{cancelled=$true;signedIn=$false}}
            if ([datetime]::UtcNow -ge $deadline) {throw 'Model browser sign-in timed out. Close the sign-in tab and try Sign in to model again.'}
        }
        if ($ProgressInfo['cancelRequested']) {return @{cancelled=$true;signedIn=$false}}
        if ($process.ExitCode -ne 0) {
            $reason=[regex]::Match(($errors.GetAwaiter().GetResult()+$output.GetAwaiter().GetResult()),'AADSTS\d+').Value
            throw "Model browser sign-in failed (exit $($process.ExitCode)). $reason Check the configured model tenant and complete Microsoft sign-in, then retry."
        }
        @{cancelled=$false;signedIn=$true}
    } finally {
        if ($started -and !$process.HasExited) {$process.Kill($true);$process.WaitForExit()}
        $process.Dispose()
    }
}
