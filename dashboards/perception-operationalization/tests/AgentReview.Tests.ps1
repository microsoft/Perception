$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot '..\behavior\Get-AgentReview.ps1')
function Assert($Condition,[string]$Message) {if (!$Condition) {throw $Message}}
function Save($Path,$Value) {[IO.File]::WriteAllText($Path,($Value | ConvertTo-Json -Depth 40 -Compress))}
function Session([string]$Id,[string]$Title='Threat: Test',[int]$Day=1,[int]$Duration=10000) {
    $created=([datetimeoffset]'2026-01-01T00:00:00Z').AddDays($Day)
    @{id=$Id;displayName=$Title;state='succeeded';agentRunsCollected=$true;collectionComplete=$true;outputMetadataCollected=$true
      outputs=@(@{id='report'});contentAsOf='fixture';agentRuns=@(@{id="run-$Id";status='succeeded'
        createdDateTime=$created.ToString('o');completedDateTime=$created.AddMilliseconds($Duration).ToString('o');durationInMilliseconds=$Duration
        agent=@{key='opaque-guid';definitionName='Global.Microsoft.Defender.MainAgent';displayName='Main'}})
      markdownOutputs=@(@{path="report-$Id";content="# Summary`nA proposal for the requested threat. Not deployed.`n# Validation`nValidation is limited."})}
}
$root=[IO.Directory]::CreateTempSubdirectory('agent-review-test-').FullName
try {
    foreach ($sub in 'data','behavior','collection') {$null=[IO.Directory]::CreateDirectory((Join-Path $root $sub))}
    $data=Join-Path $root 'data'
    $session=Session 'rich'
    Assert (@(Get-ReviewRuns $session)[0].completedAt -eq $session.agentRuns[0].completedDateTime) 'Native completion metadata was lost.'
    $normalized=@(Get-ReviewRuns @{runs=@(@{id='legacy';state='succeeded';completedAt='2026-01-01T01:00:00Z'})})[0]
    Assert ($normalized.completedAt -eq '2026-01-01T01:00:00Z') 'Normalized completion metadata was lost.'
    Assert ($null -eq @(Get-ReviewRuns @{runs=@(@{id='undated';state='succeeded';createdAt='2026-01-01T01:00:00Z';durationMs=1000})})[0].completedAt) 'Missing completion was inferred from creation or duration.'
    $session.markdownOutputs=@(1..6 | ForEach-Object {
        @{path="opaque-$_";content=("# Summary`n"+('Summary evidence. '*100)+"`n# Validation`n"+('Validation evidence. '*100)+"`n"+('Other text. '*500)+"`nTail evidence is retained.")}
    })
    $packet=Get-ReviewPacket $session
    Assert ($packet.reviewedReports -eq 6) 'Sampling lost a report in a six-report session.'
    Assert (($packet.packet | ConvertTo-Json -Depth 15 -Compress).Length -le 14000) 'Serialized packet exceeded its actual character bound.'
    Assert (($packet.packet.snippets.excerpt -join '').Contains('Tail evidence')) 'Sampling omitted the report tails.'
    Assert (($packet.packet.snippets | Measure-Object -Property {$_.excerpt.Length} -Sum).Sum -le 7000) 'Excerpts exceeded their separate character budget.'
    Assert ($packet.packet.agents[0].agentKey -eq 'Global.Microsoft.Defender.MainAgent') 'Agent definition lost to opaque key.'
    $stableHash=$packet.hash
    [array]::Reverse($session.markdownOutputs)
    Assert ((Get-ReviewPacket $session).hash -ceq $stableHash) 'Reordered outputs changed the source fingerprint.'
    $quote=$packet.packet.snippets[0]
    $valid=@{status='potential-deviation';summary='A scoped concern';findings=@(@{reason='Inspect this claim';outputId=$quote.outputId;excerpt=$quote.excerpt.Substring(0,30)})}
    Assert ((ConvertTo-AlignmentReview $valid $packet).findings[0].sourceLine -eq $quote.sourceLine) 'Citation line was not tied to submitted text.'
    $valid.findings[0].excerpt='Invented evidence not in this report.'
    try {$null=ConvertTo-AlignmentReview $valid $packet;throw 'Invalid citation accepted.'}
    catch {if ($_.Exception.Message -notlike '*absent from the submitted*') {throw}}
    $session.markdownOutputs[0].content+=' Changed.'
    Assert ((Get-ReviewPacket $session).hash -cne $stableHash) 'Changes outside excerpts did not invalidate the cache.'
    $workspace=@{tenantId='fixture';evidence=@{sessions=@(
        foreach ($day in 1..6) {Session "peer-$day" 'Threat: Test' $day}
        Session 'boundary' 'Threat: Test' 7 30000
        Session 'outlier' 'Threat: Test' 8 40000
        Session 'future' 'Threat: Test' 9 100000000
        Session 'other-workflow' 'Posture: Test' 1 100
    )}}
    $failed=Session 'failed';$failed.state='failed';$workspace.evidence.sessions+=$failed
    Set-AgentReviewProjection $workspace $data
    $boundary=@($workspace.agentReview.rows | Where-Object runId -eq 'run-boundary')[0]
    Assert ($boundary.completedAt -eq ([datetimeoffset]$boundary.createdAt).AddMilliseconds($boundary.durationMs).ToString('o')) 'Completion timestamp was omitted from the safe workspace projection.'
    $outlier=@($workspace.agentReview.rows | Where-Object runId -eq 'run-outlier')[0]
    Assert ($boundary.executionStatus -eq 'no-signal' -and $outlier.executionStatus -eq 'review') 'Threshold boundary, earlier-only baseline or workflow isolation failed.'
    Assert ($workspace.agentReview.failedSessionsMetadataOnly -eq 1 -and $workspace.agentReview.rows.Count -eq 10) 'Failed session was treated as execution evidence.'
    Assert ($boundary.alignment.status -eq 'insufficient-evidence') 'Unreviewed content looked clean.'
    $repeat=Session 'repeat';$repeat.agentRuns+=@{}+$repeat.agentRuns[0];$repeat.agentRuns[1].id='repeat-2'
    $workspace.evidence.sessions=@($repeat);Set-AgentReviewProjection $workspace $data
    Assert (@($workspace.agentReview.rows | Where-Object executionStatus -eq 'review').Count -eq 2) 'Repeated runs were not surfaced.'
    $unknown=Session 'unknown';$unknown.agentRuns[0].agent.definitionName='Unconfigured';$unknown.agentRuns[0].Remove('createdDateTime')
    $workspace.evidence.sessions=@($unknown);Set-AgentReviewProjection $workspace $data
    Assert ($workspace.agentReview.rows[0].executionStatus -eq 'insufficient-evidence' -and $workspace.agentReview.rows[0].gaps.Count -ge 2) 'Unknown roles or unavailable metadata looked clean.'
    $unknown.agentRuns[0].agent=@{};$unknown.agentRuns+=@{}+$unknown.agentRuns[0];$unknown.agentRuns[1].id='unidentified-2'
    Set-AgentReviewProjection $workspace $data
    Assert (@($workspace.agentReview.rows | Where-Object executionStatus -eq 'review').Count -eq 0) 'Unidentified runs were incorrectly treated as repeated executions of one agent.'

    foreach ($name in 'Get-AgentReview.ps1','Get-SavedOutcomeAnalysis.ps1','Get-PerceptionConfiguration.ps1') {
        Copy-Item (Join-Path $PSScriptRoot "..\behavior\$name") (Join-Path $root 'behavior')
    }
    Copy-Item (Join-Path $PSScriptRoot '..\collection\Write-SyncCheckpoint.ps1') (Join-Path $root 'collection')
    [IO.File]::WriteAllText((Join-Path $root 'behavior\Get-PerceptionAuthentication.ps1'),'function Get-PerceptionCliToken {param($Resource,$TenantId); "synthetic-token"}')
    [IO.File]::WriteAllText((Join-Path $root 'behavior\Get-PerceptionAgentBehaviorAnalysis.ps1'),@'
function Invoke-AnalysisResponsesJson {
    param($Provider,$Endpoint,$Model,$AccessToken,$SystemInstruction,$InputObject,$MaximumOutputTokens,$MaximumAttempts,$UsageInfo,$ProgressInfo)
    if ($MaximumAttempts -ne 1 -or $MaximumOutputTokens -ne 1200 -or ($InputObject | ConvertTo-Json -Depth 15 -Compress).Length -gt 14000) {throw 'Request budget violated.'}
    $UsageInfo.requests++
    $dir=Join-Path $PSScriptRoot '..\data'
    [IO.File]::AppendAllText((Join-Path $dir 'calls'),"$($InputObject.objective)`n")
    if ([IO.File]::Exists((Join-Path $dir 'reject')) -and $InputObject.objective -eq 'Task 02') {throw 'Synthetic model failure'}
    $UsageInfo.responses++;$UsageInfo.inputTokens+=100;$UsageInfo.outputTokens+=20;$UsageInfo.totalTokens+=120
    @{Output=@{status='no-deviation-observed';summary='No deviation in the supplied excerpts.';findings=@()}}
}
'@)
    . (Join-Path $root 'behavior\Get-PerceptionConfiguration.ps1')
    . (Join-Path $root 'behavior\Get-AgentReview.ps1')
    $tenant='00000000-0000-0000-0000-000000000001'
    Save (Join-Path $data 'foundry.config.json') @{schemaVersion=1;model=@{endpoint='https://fixture.openai.azure.com/openai/v1/responses';deployment='fixture';tenantId=$tenant;tokenResource='https://ai.azure.com'}}
    $workspace=@{tenantId=$tenant;evidence=@{sessions=@(foreach ($i in 1..51) {Session ($i.ToString('00')) "Task $($i.ToString('00'))"})}}
    $native=Join-Path $data 'Threat-Workspace.json';Save $native $workspace
    $sourceHash=(Get-FileHash $native).Hash
    $progress=@{stage='';usage=$null}
    Invoke-AgentAlignmentReview $data $progress
    $path=Join-Path $data 'Perception-Agent-Review.json'
    $saved=[IO.File]::ReadAllText($path) | ConvertFrom-Json -AsHashtable
    Assert ($saved.reviews.Count -eq 50 -and $saved.deferred -eq 1 -and $saved.usage.requests -eq 50) 'Per-invocation request cap failed.'
    Assert ($progress.counts.totalSessions -eq 51 -and $progress.counts.completedSessions -eq 50 -and $progress.counts.remainingSessions -eq 1) 'Deferred reviews were counted as complete.'
    Invoke-AgentAlignmentReview $data $progress
    $saved=[IO.File]::ReadAllText($path) | ConvertFrom-Json -AsHashtable
    Assert ($saved.reviews.Count -eq 51 -and $saved.reused -eq 50 -and $saved.usage.requests -eq 1 -and $saved.deferred -eq 0) 'Cached review continuation repeated model calls or lost deferred sessions.'
    Assert ((Get-FileHash $native).Hash -eq $sourceHash) 'Review mutated the raw evidence.'
    Set-AgentReviewProjection $workspace $data
    Assert (@($workspace.agentReview.rows | Where-Object {$_.alignment.status -ne 'no-deviation-observed'}).Count -eq 0) 'Published review was not projected.'
    $workspace.evidence.sessions[0].markdownOutputs[0].content+=' changed first.'
    $workspace.evidence.sessions[1].markdownOutputs[0].content+=' changed second.'
    Save $native $workspace
    Set-AgentReviewProjection $workspace $data
    Assert ($workspace.agentReview.staleReviews -eq 2 -and $workspace.agentReview.rows[0].alignment.status -eq 'insufficient-evidence') 'Changed reviews were not hidden.'
    $publishedHash=(Get-FileHash $path).Hash
    [IO.File]::WriteAllText((Join-Path $data 'reject'),'fixture')
    try {Invoke-AgentAlignmentReview $data $progress;throw 'Failure was swallowed.'}
    catch {if ($_.Exception.Message -ne 'Synthetic model failure') {throw}}
    Assert ((Get-FileHash $path).Hash -eq $publishedHash) 'Failed operation replaced published results.'
    Assert ([IO.File]::Exists((Join-Path $data 'Agent-Review-Checkpoint.json'))) 'Completed model response was not checkpointed.'
    Assert ($progress.usage.requests -eq 2 -and $progress.usage.responses -eq 1 -and
        $progress.counts.completedSessions -eq 50 -and $progress.counts.remainingSessions -eq 1 -and
        $progress.counts.reusedSessions -eq 49) 'Failed request was confused with a completed review or cached work was omitted.'
    [IO.File]::Delete((Join-Path $data 'reject'))
    Invoke-AgentAlignmentReview $data $progress
    $saved=[IO.File]::ReadAllText($path) | ConvertFrom-Json -AsHashtable
    Assert ($saved.usage.requests -eq 1 -and $saved.reused -eq 50 -and ![IO.File]::Exists((Join-Path $data 'Agent-Review-Checkpoint.json'))) 'Resume repeated completed responses or did not clean its checkpoint.'
    $workspace.evidence.sessions=@(foreach ($i in 0..3) {Session ($i.ToString('00')) "Task $($i.ToString('00'))"})
    Save $native $workspace
    $lastSource=Get-ReviewPacket $workspace.evidence.sessions[3]
    $checkpoint=Join-Path $data 'Agent-Review-Checkpoint.json'
    Save $checkpoint @{schemaVersion=1;tenantId=$tenant;signature=$saved.signature;reviews=@(
        @{sessionId=$lastSource.sessionId;hash=$lastSource.hash;reviewedAt='fixture';review=@{
            status='no-deviation-observed';summary='Previously checkpointed review.';findings=@()}})}
    [IO.File]::WriteAllText((Join-Path $data 'reject'),'fixture')
    try {Invoke-AgentAlignmentReview $data $progress;throw 'Failure was swallowed.'}
    catch {if ($_.Exception.Message -ne 'Synthetic model failure') {throw}}
    $retained=[IO.File]::ReadAllText($checkpoint) | ConvertFrom-Json -AsHashtable
    Assert ($retained.reviews.Count -eq 3 -and $retained.reviews.sessionId -contains '03' -and
        $progress.counts.totalSessions -eq 4 -and $progress.counts.completedSessions -eq 3 -and
        $progress.counts.remainingSessions -eq 1) 'New earlier sessions discarded a later unpublished checkpoint review.'
    [IO.File]::Delete((Join-Path $data 'reject'))
    Invoke-AgentAlignmentReview $data $progress
    $saved=[IO.File]::ReadAllText($path) | ConvertFrom-Json -AsHashtable
    Assert ($saved.usage.requests -eq 1 -and $saved.reused -eq 3 -and $progress.counts.remainingSessions -eq 0) 'Explicit retry repeated an already completed checkpoint review.'
    Invoke-AgentAlignmentReview $data $progress
    Assert ($progress.usage.requests -eq 0 -and $progress.counts.completedSessions -eq 4 -and
        $progress.counts.reusedSessions -eq 4) 'An already completed retry made model requests.'
    'Passed: multi-report/tail sampling, actual payload bounds, exact citations, canonical identities, earlier-only duration baselines, gaps, failed/repeated runs, request cap, cache invalidation and checkpoint resume. All model calls mocked.'
} finally {
    Remove-Item -LiteralPath $root -Recurse -Force
}
