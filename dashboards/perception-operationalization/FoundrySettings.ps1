param($Request,$Response,[string]$DataDirectory,[int]$Port)
$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot 'behavior\Get-PerceptionConfiguration.ps1')
$path=Join-Path $DataDirectory 'foundry.config.json'
$Response.ContentType='application/json; charset=utf-8'
function Reply([int]$Status,$Value) {
    $Response.StatusCode=$Status
    $bytes=[Text.Encoding]::UTF8.GetBytes(($Value | ConvertTo-Json -Depth 6 -Compress))
    $Response.OutputStream.Write($bytes,0,$bytes.Length)
}
if ($Request.HttpMethod -ceq 'GET') {
    try {
        $config=if ([IO.File]::Exists($path)) {Get-PerceptionConfiguration -Path $path}
            else {ConvertTo-PerceptionConfiguration ([pscustomobject]@{schemaVersion=1})}
    } catch {Reply 500 @{error='Could not read the saved Foundry configuration.'};return}
    Reply 200 $config.model
    return
}
if ($Request.HttpMethod -cne 'POST') {$Response.Headers['Allow']='GET, POST';$Response.StatusCode=405;return}
$origin=$Request.Headers['Origin']
if (!$Request.IsLocal -or $origin -cnotin "http://localhost:$Port","http://127.0.0.1:$Port" -or $origin -cne $Request.Url.GetLeftPart('Authority') -or $Request.Headers['X-Workspace-Settings'] -cne '1') {$Response.StatusCode=403;return}
if ($Request.ContentType -notmatch '^application/json(?:;|$)' -or $Request.ContentLength64 -notin 1..8192) {Reply 400 @{error='Expected a JSON settings object of at most 8 KiB.'};return}
$reader=[IO.StreamReader]::new($Request.InputStream,[Text.Encoding]::UTF8)
try {
    $model=ConvertFrom-Json -InputObject ($reader.ReadToEnd()) -Depth 5 -ErrorAction Stop
    $config=ConvertTo-PerceptionConfiguration ([pscustomobject]@{schemaVersion=1;model=$model})
    if (!$config.model.endpoint -or $config.model.deployment -notmatch '^[A-Za-z0-9][A-Za-z0-9._-]{0,127}$') {throw 'Invalid endpoint or deployment.'}
} catch {Reply 400 @{error='Check the Azure inference URL, deployment name, API format, tenant GUID and token audience. Credentials are not accepted.'};return}
finally {$reader.Dispose()}
$tmp="$path.$([guid]::NewGuid()).tmp"
try {
    [IO.File]::WriteAllText($tmp,($config | ConvertTo-Json -Depth 5))
    [IO.File]::Move($tmp,$path,$true)
} catch {Reply 500 @{error='Could not write the local Foundry configuration.'};return}
finally {if ([IO.File]::Exists($tmp)){[IO.File]::Delete($tmp)}}
Reply 200 $config.model
