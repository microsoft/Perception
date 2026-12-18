param([Parameter(Mandatory)][string]$Path,[Parameter(Mandatory)]$Value)
$temp="$Path.$([guid]::NewGuid()).tmp"
try {
    [IO.File]::WriteAllText($temp,(ConvertTo-Json -InputObject $Value -Compress -Depth 50))
    [IO.File]::Move($temp,$Path,$true)
} finally { [IO.File]::Delete($temp) }
