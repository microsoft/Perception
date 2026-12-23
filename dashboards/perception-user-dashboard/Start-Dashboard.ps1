$ErrorActionPreference = 'Stop'
Push-Location $PSScriptRoot
try {
    Write-Host 'Open http://127.0.0.1:47831 in your browser. Press Ctrl+C to stop.'
    & node (Join-Path $PSScriptRoot 'server.mjs')
}
finally { Pop-Location }
