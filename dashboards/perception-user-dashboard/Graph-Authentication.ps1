function Get-PerceptionIdentityLibraries {
    # Graph loads its dependencies in an isolated assembly context.
    $null = Get-MgContext
    $assembly = [AppDomain]::CurrentDomain.GetAssemblies() |
        Where-Object { $_.GetName().Name -eq 'Microsoft.Graph.Authentication.Core' } |
        Select-Object -First 1
    if ($null -eq $assembly) { throw 'Microsoft Graph authentication libraries were not loaded.' }
    $loader = [Runtime.Loader.AssemblyLoadContext]::GetLoadContext($assembly)
    @{
        Identity = $loader.LoadFromAssemblyName([Reflection.AssemblyName]::new('Azure.Identity'))
        Broker = $loader.LoadFromAssemblyName([Reflection.AssemblyName]::new('Azure.Identity.Broker'))
        Core = $loader.LoadFromAssemblyName([Reflection.AssemblyName]::new('Azure.Core'))
    }
}

function Update-PerceptionAccessToken {
    if ($null -eq $script:PerceptionCredential) { return }
    if ($null -ne $script:PerceptionTokenExpiry -and
        $script:PerceptionTokenExpiry -gt [DateTimeOffset]::UtcNow.AddMinutes(5)) { return }
    try {
        $token = $script:PerceptionCredential.GetToken(
            $script:PerceptionTokenRequest, [Threading.CancellationToken]::None)
        $secureToken = ConvertTo-SecureString -String $token.Token -AsPlainText -Force
        $null = Connect-MgGraph -AccessToken $secureToken -NoWelcome -ErrorAction Stop
        $script:PerceptionTokenExpiry = $token.ExpiresOn
    }
    catch {
        throw "Silent Graph authentication failed. Run Connect-Dashboard.ps1 again, then retry the pull. $($_.Exception.Message)"
    }
}

function New-PerceptionSilentCredential {
    param([object]$Libraries, [object]$Options)
    [Activator]::CreateInstance(
        $Libraries.Identity.GetType('Azure.Identity.InteractiveBrowserCredential', $true), [object[]]@($Options))
}

function Initialize-PerceptionGraphAuthentication {
    param([Parameter(Mandatory)][string]$DataDirectory)
    $script:PerceptionCredential = $null
    $script:PerceptionTokenExpiry = $null
    $script:PerceptionTokenRequest = $null
    $context = Get-MgContext
    if ($null -ne $context -and $context.AuthType -eq 'Delegated' -and
        ('Perception.Read.All' -in @($context.Scopes) -or 'Perception.Manage.All' -in @($context.Scopes))) {
        return $context
    }

    $recordPath = Join-Path $DataDirectory 'auth-record.json'
    if (-not (Test-Path -LiteralPath $recordPath)) {
        $recordPath = Join-Path ([Environment]::GetFolderPath('UserProfile')) '.mg\mg.authrecord.json'
    }
    if (-not (Test-Path -LiteralPath $recordPath)) {
        throw 'No persisted sign-in record was found. Run Connect-Dashboard.ps1 once, then retry the pull.'
    }
    $libraries = Get-PerceptionIdentityLibraries
    $stream = [IO.File]::OpenRead($recordPath)
    try {
        $recordType = $libraries.Identity.GetType('Azure.Identity.AuthenticationRecord', $true)
        $record = $recordType.GetMethod('Deserialize').Invoke(
            $null, @($stream, [Threading.CancellationToken]::None))
    }
    finally { $stream.Dispose() }

    $options = [Activator]::CreateInstance(
        $libraries.Broker.GetType('Azure.Identity.Broker.InteractiveBrowserCredentialBrokerOptions', $true),
        [object[]]@([IntPtr]::Zero))
    $options.ClientId = $record.ClientId
    $options.TenantId = $record.TenantId
    $options.AuthenticationRecord = $record
    $options.DisableAutomaticAuthentication = $true
    $cache = [Activator]::CreateInstance($libraries.Identity.GetType('Azure.Identity.TokenCachePersistenceOptions', $true))
    $cache.Name = 'mg.msal.cache'
    $options.TokenCachePersistenceOptions = $cache
    $script:PerceptionCredential = New-PerceptionSilentCredential -Libraries $libraries -Options $options
    $requestType = $libraries.Core.GetType('Azure.Core.TokenRequestContext', $true)
    $constructor = $requestType.GetConstructor([type[]]@([string[]], [string]))
    $script:PerceptionTokenRequest = $constructor.Invoke(
        [object[]]@([string[]]@('https://graph.microsoft.com/Perception.Read.All'), $null))
    Update-PerceptionAccessToken
    if ($recordPath -ne (Join-Path $DataDirectory 'auth-record.json')) {
        Copy-Item -LiteralPath $recordPath -Destination (Join-Path $DataDirectory 'auth-record.json')
    }
    return @{
        TenantId = $record.TenantId; ClientId = $record.ClientId; Account = $record.Username
        AuthType = 'Delegated'; Scopes = @('Perception.Read.All')
    }
}
