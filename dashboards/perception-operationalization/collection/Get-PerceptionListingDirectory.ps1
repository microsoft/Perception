param([Parameter(Mandatory)][string]$CheckpointDirectory,[switch]$SavedOnly)
$ErrorActionPreference='Stop'
$pointer=Join-Path $CheckpointDirectory 'listing-generation.json'
$directory=$CheckpointDirectory
if ([IO.File]::Exists($pointer)) {
    $generation=[IO.File]::ReadAllText($pointer) | ConvertFrom-Json -AsHashtable
    if ($generation.directory -cnotmatch '^listing-[a-f0-9]{32}$') {throw 'Invalid Perception listing checkpoint generation.'}
    $directory=Join-Path $CheckpointDirectory $generation.directory
    if (![IO.Directory]::Exists($directory)) {throw 'Perception listing checkpoint generation is missing.'}
}
if ($SavedOnly) {
    $candidates=@($CheckpointDirectory)+@(Get-ChildItem -LiteralPath $CheckpointDirectory -Directory -Filter 'listing-*' |
        Where-Object Name -CMatch '^listing-[a-f0-9]{32}$' | Select-Object -ExpandProperty FullName)
    $mostPages=0
    foreach ($candidate in $candidates) {
        $count=@(Get-ChildItem -LiteralPath $candidate -File -Filter 'page-*.json').Count
        if ($count -gt $mostPages) {$directory=$candidate;$mostPages=$count}
    }
    if (!$mostPages) {throw 'No saved session listing exists for this account and collection scope.'}
}
$directory
