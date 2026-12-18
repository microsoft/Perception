#requires -Version 7.2
. (Join-Path $PSScriptRoot 'CollectionSettings.ps1')

function Read-RegistrationSecret($Probe) {
    if ($Probe.secretPath -cnotlike 'dpapi:*') {
        return [IO.File]::ReadAllText((Resolve-Path -LiteralPath $Probe.secretPath).Path).Trim()
    }
    $path=Get-CollectionSecretFile $Probe.secretPath
    $entropy=Get-CollectionEntropy $Probe.tenantId $Probe.client $Probe.secretPath
    $plain=[Security.Cryptography.ProtectedData]::Unprotect([IO.File]::ReadAllBytes($path),$entropy,'CurrentUser')
    try {return [Text.Encoding]::UTF8.GetString($plain)}
    finally {[Array]::Clear($plain,0,$plain.Length)}
}

function Start-PerceptionWebProbe {
param([guid]$TenantId,[guid]$ClientId,[string]$SecretPath,[switch]$IncludeDefender,[int]$Port=8766)
$ErrorActionPreference = 'Stop'
$redirect = "http://localhost:$Port/auth/callback"
$authority = "https://login.microsoftonline.com/$TenantId/oauth2/v2.0"
$scope = 'https://graph.microsoft.com/Perception.Read.All'
if ($IncludeDefender) {$scope+=' https://graph.microsoft.com/SecurityIncident.Read.All openid offline_access'}
function Base64Url([byte[]]$Bytes) {
    [Convert]::ToBase64String($Bytes).TrimEnd('=').Replace('+','-').Replace('/','_')
}
$state = Base64Url ([Security.Cryptography.RandomNumberGenerator]::GetBytes(32))
$verifier = Base64Url ([Security.Cryptography.RandomNumberGenerator]::GetBytes(32))
$challenge = Base64Url ([Security.Cryptography.SHA256]::HashData([Text.Encoding]::ASCII.GetBytes($verifier)))
$query = "client_id=$ClientId&response_type=code&redirect_uri=$([uri]::EscapeDataString($redirect))&scope=$([uri]::EscapeDataString($scope))&state=$state&code_challenge=$challenge&code_challenge_method=S256&prompt=select_account"
$file=if ($SecretPath -clike 'dpapi:*') {Get-CollectionSecretFile $SecretPath} else {$SecretPath}
if (!(Test-Path -LiteralPath $file -PathType Leaf)) {throw 'Client secret file not found.'}
    Start-Process "$authority/authorize?$query"
    return @{state=$state;verifier=$verifier;deadline=[datetime]::UtcNow.AddMinutes(5);authority=$authority;redirect=$redirect;scope=$scope;client=$ClientId;secretPath=$SecretPath;tenantId=$TenantId}
}

function Complete-PerceptionWebProbe($probe,$req,[switch]$ForRefresh) {
    $ErrorActionPreference='Stop'
    if (!$req.QueryString['code']) {
        $reason = [regex]::Match([string]$req.QueryString['error_description'],'AADSTS\d+').Value
        throw "Sign-in did not return an authorization code. $reason"
    }
    $body = @{
        client_id=$probe.client.ToString();grant_type='authorization_code';redirect_uri=$probe.redirect
        client_secret=Read-RegistrationSecret $probe
        code=$req.QueryString['code'];code_verifier=$probe.verifier;scope=$probe.scope
    }
    $token = Invoke-RestMethod -Method Post -Uri "$($probe.authority)/token" -Body $body -TimeoutSec 20 -MaximumRedirection 0 -SkipHttpErrorCheck -StatusCodeVariable status
    if ($status -ne 200 -or !$token.access_token) {
        $reason = [regex]::Match([string]$token.error_description,'AADSTS\d+').Value
        throw "Token exchange unsuccessful (HTTP $status). $reason"
    }
    Assert-CollectorTokenScopes ([string]$token.scope) $probe.scope
    if ($ForRefresh) {
        if ($probe.scope -like '*SecurityIncident.Read.All*') {
            $identity=Invoke-RestMethod -Uri 'https://graph.microsoft.com/oidc/userinfo' -Headers @{Authorization="Bearer $($token.access_token)"} -TimeoutSec 20 -MaximumRedirection 0 -SkipHttpErrorCheck -StatusCodeVariable status
            if ($status -ne 200 -or [string]::IsNullOrWhiteSpace($identity.sub)) {throw "Account lookup unsuccessful (HTTP $status). No refresh was started."}
            $probe.accountKey=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($identity.sub)))
        }
        if ('offline_access' -in ($probe.scope -split '\s+')) {
            $seconds=0
            if (![int]::TryParse([string](Get-CollectorTokenField $token 'expires_in'),[ref]$seconds) -or $seconds -le 0 -or
                !(Get-CollectorTokenField $token 'refresh_token')) {throw 'Collection sign-in did not provide renewable credentials and a valid lifetime. Sign in again; no collection started.'}
            $probe.authentication=@{
                accessToken=(ConvertTo-SecureString -String $token.access_token -AsPlainText -Force)
                refreshToken=(ConvertTo-SecureString -String (Get-CollectorTokenField $token 'refresh_token') -AsPlainText -Force)
                expiresAt=[datetimeoffset]::UtcNow.AddSeconds($seconds)
                authority=$probe.authority;client=$probe.client;scope=$probe.scope;secretPath=$probe.secretPath;tenantId=$probe['tenantId']
            }
            return $probe.authentication.accessToken
        }
        return (ConvertTo-SecureString -String $token.access_token -AsPlainText -Force)
    }
    Write-Output 'Delegated sign-in succeeded. No evidence was collected; use the combined collector for Defender and Perception.'
}

    function Get-CollectorTokenField($Token,[string]$Name) {
        if ($Token -is [Collections.IDictionary]) {return $Token[$Name]}
        $property=$Token.PSObject.Properties[$Name]
        if ($property) {return $property.Value}
    }

    function Assert-CollectorTokenScopes([string]$GrantedScope,[string]$RequestedScope) {
        $grantedScopes=$GrantedScope -split '\s+'
        if ($RequestedScope -like '*SecurityIncident.Read.All*' -and 'SecurityIncident.Read.All' -notin $grantedScopes -and 'https://graph.microsoft.com/SecurityIncident.Read.All' -notin $grantedScopes) {
            if (Get-Variable progressInfo -ValueOnly -ErrorAction SilentlyContinue) {$progressInfo.requestDetail='The delegated Defender incident read scope was not granted. Sign in again to resume saved progress.'}
            throw 'The delegated Defender incident read scope was not granted. No collection request was sent.'
        }
        if ('Perception.Read.All' -cnotin $grantedScopes -and 'https://graph.microsoft.com/Perception.Read.All' -cnotin $grantedScopes) {
            if (Get-Variable progressInfo -ValueOnly -ErrorAction SilentlyContinue) {$progressInfo.requestDetail='The delegated Perception read scope was not granted. Sign in again to resume saved progress.'}
            throw 'The delegated Perception read scope was not granted or was absent from the token response. No Graph request was sent.'
        }
    }

    function Get-CollectorAccessToken {
        param([Parameter(Mandatory)][hashtable]$Authentication,[switch]$ForceRefresh)
        $ErrorActionPreference='Stop'
        try {
        if (!$ForceRefresh -and $Authentication.expiresAt -gt [datetimeoffset]::UtcNow.AddMinutes(2)) {return $Authentication.accessToken}
        if (Get-Variable progressInfo -ValueOnly -ErrorAction SilentlyContinue) {
            $progressInfo.requestDetail='Renewing collection sign-in';$progressInfo.updatedAt=[datetimeoffset]::UtcNow
        }
        $probe=$Authentication
        $body=@{client_id=$probe.client.ToString();grant_type='refresh_token';scope=$probe.scope
            client_secret=Read-RegistrationSecret $probe
            refresh_token=[Net.NetworkCredential]::new('',$probe.refreshToken).Password}
        $status=0
        for ($attempt=0;$attempt -lt 3;$attempt++) {
            try {
                $token=Invoke-RestMethod -Method Post -Uri "$($probe.authority)/token" -Body $body -TimeoutSec 20 -MaximumRedirection 0 -SkipHttpErrorCheck -StatusCodeVariable status
            } catch [Net.Http.HttpRequestException],[OperationCanceledException] {
                if ($attempt -eq 2) {throw}
                Write-Warning "Collection sign-in renewal transport failure ($($_.Exception.GetType().Name)); retrying."
                Start-Sleep -Seconds (2 * ($attempt+1))
                continue
            }
            if ($status -notin 429,500,502,503,504 -or $attempt -eq 2) {break}
            Write-Warning "Collection sign-in renewal returned HTTP $status; retrying."
            Start-Sleep -Seconds (2 * ($attempt+1))
        }
        if ($status -ne 200 -or !(Get-CollectorTokenField $token 'access_token')) {
            $reason=[regex]::Match([string](Get-CollectorTokenField $token 'error_description'),'AADSTS\d+').Value
            $message="Collection sign-in renewal unsuccessful (HTTP $status). $reason Sign in again to resume saved progress."
            if (Get-Variable progressInfo -ValueOnly -ErrorAction SilentlyContinue) {$progressInfo.requestDetail=$message}
            throw $message
        }
        Assert-CollectorTokenScopes ([string](Get-CollectorTokenField $token 'scope')) $probe.scope
        $seconds=0
        if (![int]::TryParse([string](Get-CollectorTokenField $token 'expires_in'),[ref]$seconds) -or $seconds -le 0) {
            if (Get-Variable progressInfo -ValueOnly -ErrorAction SilentlyContinue) {$progressInfo.requestDetail='Collection sign-in renewal returned an invalid token lifetime. Sign in again to resume saved progress.'}
            throw 'Collection sign-in renewal returned an invalid token lifetime. Sign in again to resume saved progress.'
        }
        $access=ConvertTo-SecureString -String (Get-CollectorTokenField $token 'access_token') -AsPlainText -Force
        $refresh=Get-CollectorTokenField $token 'refresh_token'
        $Authentication.accessToken.Dispose();$Authentication.accessToken=$access
        if ($refresh) {
            $Authentication.refreshToken.Dispose()
            $Authentication.refreshToken=ConvertTo-SecureString -String $refresh -AsPlainText -Force
        }
        $Authentication.expiresAt=[datetimeoffset]::UtcNow.AddSeconds($seconds)
        $Authentication.accessToken
        } catch {
            $message=if ($_.Exception.Message -match '^(Collection sign-in renewal (unsuccessful|returned an invalid token lifetime)|The delegated (Defender incident|Perception) read scope was not granted)') {
                $_.Exception.Message
            } else {
                $location=if ($_.InvocationInfo.ScriptName) {" at $([IO.Path]::GetFileName($_.InvocationInfo.ScriptName)):$($_.InvocationInfo.ScriptLineNumber)"} else {''}
                "Collection sign-in renewal failed ($($_.Exception.GetType().Name)$location). Sign in again to resume saved progress."
            }
            if (Get-Variable progressInfo -ValueOnly -ErrorAction SilentlyContinue) {$progressInfo.requestDetail=$message;$progressInfo.updatedAt=[datetimeoffset]::UtcNow}
            Write-Warning $message
            $failure=[InvalidOperationException]::new($message)
            $failure.Data['RecoverableCollectionFailure']=$true
            throw $failure
        }
    }

    function Clear-CollectorAuthentication([hashtable]$Authentication) {
        foreach ($name in 'accessToken','refreshToken') {
            if ($Authentication[$name] -is [securestring]) {$Authentication[$name].Dispose();$Authentication.Remove($name)}
        }
    }
