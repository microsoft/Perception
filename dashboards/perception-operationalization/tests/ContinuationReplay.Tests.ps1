$ErrorActionPreference='Stop'
$collector=Join-Path $PSScriptRoot '..\collection\Get-GraphPerceptionEvidence.ps1'
$endpoint='https://graph.microsoft.com/beta/security/agenticSecurity/sessions'
$expired="${endpoint}?cursor=original"
$replacement="${endpoint}?cursor=reissued"
foreach ($case in 'advance','changed','blocked') {
  foreach ($startCached in $true,$false) {
    $folder=[IO.Directory]::CreateTempSubdirectory('replay-test-')
    try {
        $cached=@{value=@(@{id='first';status='failed'});'@odata.nextLink'=$expired}
        $file=Join-Path $folder.FullName 'page-1.json'
        if ($startCached) {
            & "$PSScriptRoot\..\collection\Write-SyncCheckpoint.ps1" $file $cached
            $hash=(Get-FileHash $file).Hash
        }
        $calls=[Collections.Generic.List[string]]::new()
        function Invoke-WebRequest($Uri) {
            $calls.Add($Uri)
            if ($Uri -ceq $expired -or ($case -eq 'blocked' -and $Uri -ceq $replacement)) {
                return @{StatusCode=400;Headers=@{};Content='{"error":{"code":"badRequest"}}'}
            }
            $body=if (!$startCached -and $calls.Count -eq 1) {$cached}
            elseif ($Uri -ceq $replacement) {@{value=@()}}
            elseif ($Uri -like '*?$select=*') {@{value=@(@{id=if ($case -eq 'changed') {'different'} else {'first'}});'@odata.nextLink'=$replacement}}
            else {throw 'Unexpected request'}
            @{StatusCode=200;Content=($body|ConvertTo-Json -Depth 6)}
        }
        $coverage=@{partial=$false;rejectedRequests=0}
        $null=& $collector -TenantId ([guid]::NewGuid()) -WebAccessToken (ConvertTo-SecureString 'fixture' -AsPlainText -Force) -CheckpointDirectory $folder.FullName -LinkCoverage $coverage
        if (($startCached -and (Get-FileHash $file).Hash -ne $hash) -or (Test-Path (Join-Path $folder.FullName 'page-2.json')) -ne ($case -eq 'advance')) {throw "Incorrect checkpoint update: $case"}
        if ($calls.Count -ne ($(if ($case -eq 'changed') {2} else {3})+[int](!$startCached)) -or ($case -eq 'changed' -and $calls.Contains($replacement))) {throw "Incorrect replay sequence: $case"}
        if ($coverage.partial -ne ($case -ne 'advance') -or ($coverage.partial -and $coverage.lastFailure -notlike '*page 2 blocked*')) {throw "Incorrect coverage: $case"}
    } finally {$folder.Delete($true)}
  }
}
'Passed: reissued continuation advances, changed predecessor stops, repeated rejection remains partial; original page preserved.'
