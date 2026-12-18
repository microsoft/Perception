function Get-CollectionSecretFile([string]$Reference) {
    if ($Reference -cnotmatch '\Adpapi:([a-f0-9]{32})\z') {throw 'Invalid encrypted credential reference.'}
    $base=[Environment]::GetFolderPath('LocalApplicationData')
    if (!$IsWindows -or !$base) {throw 'Encrypted storage requires a Windows user profile.'}
    Join-Path $base "PerceptionAgentInsights\Credentials\$($Matches[1]).bin"
}

function Get-CollectionEntropy([guid]$Tenant,[guid]$Client,[string]$Reference) {
    return ,([Text.Encoding]::UTF8.GetBytes("PerceptionAgentInsights|$Tenant|$Client|$Reference"))
}

function Save-EncryptedRegistration([string]$DataDirectory,[hashtable]$Settings,[string]$Secret) {
    $path=Get-CollectionSecretFile $Settings.secretPath
    $entropy=Get-CollectionEntropy $Settings.tenantId $Settings.clientId $Settings.secretPath
    $plain=[Text.Encoding]::UTF8.GetBytes($Secret)
    try {$cipher=[Security.Cryptography.ProtectedData]::Protect($plain,$entropy,'CurrentUser')}
    finally {[Array]::Clear($plain,0,$plain.Length)}
    $null=[IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($path))
    $stream=[IO.File]::Open($path,'CreateNew','Write','None')
    $saved=$false
    try {
        try {$stream.Write($cipher,0,$cipher.Length)} finally {$stream.Dispose()}
        Save-CollectionSettings $DataDirectory $Settings
        $saved=$true
    } finally {
        if (!$saved) {[IO.File]::Delete($path)}
    }
}

function ConvertTo-CollectionSettings($Value,[string]$WorkspaceTenant,[switch]$RequireRegistration,[switch]$NewSecret) {
    if ($Value -isnot [hashtable] -or $Value['schemaVersion'] -ne 1 -or
        @($Value.Keys | Where-Object {$_ -cnotin 'schemaVersion','tenantId','clientId','secretPath','days','mode'}).Count) {
        throw 'Collection settings require schemaVersion 1 and only tenantId, clientId, secretPath, days and mode. Tokens and secret values are not accepted.'
    }
    $tenant=[guid]::Empty;$client=[guid]::Empty
    if ($Value['tenantId'] -isnot [string] -or ![guid]::TryParse($Value.tenantId,[ref]$tenant) -or $tenant -eq [guid]::Empty -or $tenant -ne [guid]$WorkspaceTenant) {
        throw 'Collection tenant must match the saved workspace tenant.'
    }
    if ($Value['clientId'] -isnot [string] -or ($Value.clientId -and (![guid]::TryParse($Value.clientId,[ref]$client) -or $client -eq [guid]::Empty)) -or
        ($RequireRegistration -and !$Value.clientId)) {throw 'Enter the existing web registration application (client) GUID.'}
    $encrypted=$Value['secretPath'] -is [string] -and $Value.secretPath -cmatch '\Adpapi:[a-f0-9]{32}\z'
    if ($Value['secretPath'] -isnot [string] -or $Value.secretPath -match '[\x00-\x1f\x7f]' -or
        ($Value.secretPath -and !$encrypted -and $Value.secretPath -notmatch '^[A-Za-z]:\\') -or ($RequireRegistration -and !$Value.secretPath)) {
        throw 'Enter the absolute local path to the existing protected client-secret file, not its secret value.'
    }
    if ($RequireRegistration -and !$NewSecret) {
        if ($encrypted) {
            if (![IO.File]::Exists((Get-CollectionSecretFile $Value.secretPath))) {throw 'Encrypted secret unavailable. Replace it for this Windows account.'}
        } elseif (!(Test-Path -LiteralPath $Value.secretPath -PathType Leaf)) {throw 'The protected client-secret file does not exist on this workstation.'}
    }
    if (($Value['days'] -isnot [int] -and $Value['days'] -isnot [long]) -or $Value.days -notin 1..7 -or $Value['mode'] -cnotin 'latest','window') {
        throw 'Choose latest or window refresh and a modified-time window of 1 to 7 days.'
    }
    @{schemaVersion=1;tenantId=$tenant.ToString();clientId=$Value.clientId;secretPath=$Value.secretPath;days=[int]$Value.days;mode=$Value.mode}
}

function Get-CollectionSettings([string]$DataDirectory,[string]$WorkspaceTenant) {
    $path=Join-Path $DataDirectory 'collection.config.json'
    $value=if ([IO.File]::Exists($path)) {[IO.File]::ReadAllText($path) | ConvertFrom-Json -AsHashtable -Depth 5}
        else {@{schemaVersion=1;tenantId=$WorkspaceTenant;clientId='';secretPath='';days=7;mode='latest'}}
    if ($value.days -in 8..180) {$value.days=7}
    if ($value.mode -ceq 'history') {$value.mode='window'}
    if (!$WorkspaceTenant -and !$value.tenantId) {return $value}
    $settingsTenant=if ($WorkspaceTenant) {$WorkspaceTenant} else {$value.tenantId}
    ConvertTo-CollectionSettings $value $settingsTenant
}

function Save-CollectionSettings([string]$DataDirectory,[hashtable]$Settings) {
    $path=Join-Path $DataDirectory 'collection.config.json'
    $temp="$path.$([guid]::NewGuid()).tmp"
    try {
        [IO.File]::WriteAllText($temp,($Settings | ConvertTo-Json -Compress))
        [IO.File]::Move($temp,$path,$true)
    } finally {if ([IO.File]::Exists($temp)) {[IO.File]::Delete($temp)}}
}
