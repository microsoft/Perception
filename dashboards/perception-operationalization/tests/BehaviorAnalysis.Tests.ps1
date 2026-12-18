$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot '..\behavior\Invoke-LocalBehaviorAnalysis.ps1')
$root=[IO.Directory]::CreateTempSubdirectory('v3-behavior-test-').FullName
$server=$null
$tenant='00000000-0000-0000-0000-000000000001'
function Save-Json($Path,$Value) {[IO.File]::WriteAllText($Path,($Value | ConvertTo-Json -Depth 50 -Compress))}
function Wait-Analysis($Url) {
    $deadline=[datetime]::UtcNow.AddSeconds(20)
    do {Start-Sleep -Milliseconds 150;$status=Invoke-RestMethod "$Url/api/behavior-analysis" -NoProxy} while ($status.state -eq 'running' -and [datetime]::UtcNow -lt $deadline)
    if ($status.state -eq 'running') {throw 'Analysis did not finish in time.'}
    $status
}
try {
    foreach ($sub in 'dist\assets','behavior','collection','data') {$null=[IO.Directory]::CreateDirectory((Join-Path $root $sub))}
    foreach ($name in 'Join-PerceptionDefender.ps1','New-InvestigationComparison.ps1','ComparisonSignals.ps1') {
        Copy-Item (Join-Path $PSScriptRoot "..\collection\$name") (Join-Path $root 'collection')
    }
    foreach ($name in 'Start-App.ps1','Get-Workspace.ps1','FoundrySettings.ps1','CollectionSettings.ps1','Test-PerceptionWebAccess.ps1') {Copy-Item (Join-Path $PSScriptRoot "..\$name") $root}
    foreach ($name in 'Invoke-LocalBehaviorAnalysis.ps1','Get-PerceptionConfiguration.ps1','Get-SavedOutcomeAnalysis.ps1','Get-AgentReview.ps1') {
        Copy-Item (Join-Path $PSScriptRoot "..\behavior\$name") (Join-Path $root 'behavior')
    }
    [IO.File]::WriteAllText((Join-Path $root 'dist\index.html'),'Fixture')
    $data=Join-Path $root 'data'
    $native=@{asOf='fixture';incidents=@();comparisons=@();runs=@(@{id='legacy'});notes=@();savedSessions=@(@{id='retained';title='Retained session';status='succeeded';incidentIds=@()})}
    Save-Json (Join-Path $data 'Threat-Workspace.json') $native
    Save-Json (Join-Path $data 'foundry.config.json') @{schemaVersion=1;model=@{endpoint='https://fixture.openai.azure.com/openai/v1/responses';deployment='fixture';tenantId=$tenant;tokenResource='https://ai.azure.com'}}
    $now=[datetimeoffset]::UtcNow
    $run=@{id='new-run';state='succeeded';agent=@{agentDefinitionName='FixtureAgent';displayName='Fixture agent'};createdAt=$now.AddDays(-1).ToString('o');messages=@(@{role='user';type='text';content='Synthetic evidence';author='fixture'});messagesTruncated=$false}
    $failed=@{}+$run;$failed.id='failed';$failed.state='failed'
    $old=@{}+$run;$old.id='old';$old.createdAt=$now.AddDays(-8).ToString('o')
    $undated=@{}+$run;$undated.id='undated';$undated.Remove('createdAt')
    $empty=@{}+$run;$empty.id='empty';$empty.messages=@()
    $source='Threat-Workspace.json'
    $evidence=@{tenantId=$tenant;partial=$true;sessions=@(@{id='session';displayName='Fixture';state='done';runs=@($run,$failed,$old,$undated,$empty,$run)})}
    $native.evidence=$evidence
    Save-Json (Join-Path $data $source) $native
    Save-Json (Join-Path $data 'Perception-Run-Evidence-unowned.json') $evidence
    Save-Json (Join-Path $data 'Perception-Live-Environment.json') $evidence
    $selected=Read-LocalBehaviorEvidence (Join-Path $data $source) $now.AddDays(-7) $now
    if ($selected.counts.runs -ne 1 -or $selected.counts.sessions -ne 1 -or !$selected.partial -or
        $selected.counts.failedRunsSkipped -ne 1 -or $selected.counts.outsideWindowSkipped -ne 1 -or
        $selected.counts.undatedRunsSkipped -ne 1 -or $selected.counts.missingMessagesSkipped -ne 1 -or $selected.counts.duplicateRunsSkipped -ne 1) {throw 'Local evidence filtering or coverage counts failed.'}
    $evidence.tenantId=[guid]::NewGuid().ToString()
    Save-Json (Join-Path $data $source) $native
    if ((Read-LocalBehaviorEvidence (Join-Path $data $source) -SavedContent).counts.items -ne 1) {throw 'Optional tenant metadata blocked local content.'}
    $boundary=@{}+$run;$boundary.createdAt=$now.ToString('o')
    $atStart=@{}+$run;$atStart.id='at-start';$atStart.createdAt=$now.AddDays(-7).ToString('o')
    $boundaryPath=Join-Path $data 'Perception-Run-Evidence-boundary.json'
    Save-Json $boundaryPath @{tenantId=$tenant;evidence=@{tenantId=$tenant;sessions=@(@{id='session';runs=@($boundary,$atStart)})}}
    $window=Read-LocalBehaviorEvidence $boundaryPath $now.AddDays(-7) $now
    if ($window.counts.runs -ne 1 -or $window.sessions[0].runs[0].id -ne 'at-start') {throw 'Seven-day boundary filtering failed.'}
    [IO.File]::Delete($boundaryPath)
    $legacy=@{incidents=@(@{title='Linked case';sessions=@(@{id='detail';title='Saved topic'},@{id='title-only';title='Metadata topic'})})
        comparisons=@(@{sessionId='detail';title='Saved topic';rationale='Original saved comparison detail'})
        runs=@(@{theme='DO-NOT-REUSE';driftScore=99;explanation='DO-NOT-REUSE'})}
    $legacyPath=Join-Path $data 'legacy-fixture.json'
    Save-Json $legacyPath $legacy
    $content=Read-LocalBehaviorEvidence $legacyPath -SavedContent
    if ($content.counts.items -ne 2 -or $content.counts.titleOnlySessions -ne 1 -or $content.counts.withDetailsSessions -ne 1 -or
        ($content | ConvertTo-Json -Depth 50) -match 'DO-NOT-REUSE' -or
        ($content.sessions.contentText -join '') -notmatch 'Original saved comparison detail' -or
        @($content.sessions.runs | Where-Object {$_.createdAt -or $_.messages.Count}).Count) {throw 'Tenant-free legacy content, coverage or source-only normalization failed.'}
    foreach ($name in 'New-PerceptionAgentBehaviorReport.ps1','Get-PerceptionAgentBehaviorAnalysis.ps1','Get-PerceptionAuthentication.ps1','sankey.js') {
        Copy-Item (Join-Path $PSScriptRoot "..\behavior\$name") (Join-Path $root 'behavior')
    }
    [IO.File]::AppendAllText((Join-Path $root 'behavior\Get-PerceptionAgentBehaviorAnalysis.ps1'),@'

function Invoke-AnalysisResponsesJson {
    param($Provider,$Endpoint,$Model,$ApiKey,$AccessToken,$SystemInstruction,$InputObject,$MaximumOutputTokens)
    if ($SystemInstruction -notmatch 'saved Perception session content' -or ($InputObject | ConvertTo-Json -Depth 30) -match 'DO-NOT-REUSE') {throw 'Incorrect content-only model input.'}
    if (@($InputObject.runs | Where-Object {$_.recordKind -ne 'saved-content' -or $_.contentTruncated}).Count) {throw 'Content packets misrepresented.'}
    @{Model='fixture';Output=@{runs=@(foreach ($packet in $InputObject.runs) {
        [pscustomobject]@{runId=$packet.runId;topicTheme='Synthetic saved content topic';keyAspects=@('Saved content only')}
    })}}
}
function Add-RunDriftScores {throw 'Content must not generate run baselines.'}
function Add-AgentConversationThemes {throw 'Content must not generate conversation baselines.'}
function Update-AgentConversationDriftScores {throw 'Content must not score conversation drift.'}
function Add-ConversationDriftExplanations {throw 'Content must not explain conversation drift.'}
'@)
    $env:V3_TEST_MODEL_KEY='fixture'
    try {
        $null=& (Join-Path $root 'behavior\New-PerceptionAgentBehaviorReport.ps1') -InputPath $legacyPath -SavedContent `
            -ConfigurationPath (Join-Path $data 'foundry.config.json') -AnalysisAuthentication ApiKey -AnalysisApiKeyEnvironmentVariable V3_TEST_MODEL_KEY `
            -OutputPath (Join-Path $data 'model-fixture.html') -JsonOutputPath (Join-Path $data 'model-fixture.json') -NoOpen
    } finally {Remove-Item Env:\V3_TEST_MODEL_KEY}
    $modeled=Get-Content (Join-Path $data 'model-fixture.json') -Raw | ConvertFrom-Json
    if ($modeled.analysisScope -ne 'saved-content' -or $modeled.runs.Count -ne 2 -or
        @($modeled.runs | Where-Object {$_.analysis.driftStatus -ne 'not-assessed' -or $null -ne $_.analysis.driftScore -or $_.analysis.evidenceComplete -or $_.createdAt}).Count) {
        throw 'Content report fabricated transcript completeness, execution dates or baseline findings.'
    }
    & {
        . (Join-Path $root 'behavior\Get-PerceptionAgentBehaviorAnalysis.ps1')
        $packet=Get-RunEvidencePacket -Session ([pscustomobject]@{id='long';contentText=('x'*1001);metadataOnly=$false}) `
            -Run ([pscustomobject]@{id='content:long';evidenceKind='saved-content'}) -MaximumCharacters 1000
        if ($packet.content.Length -ne 1000 -or !$packet.contentTruncated -or $packet.recordKind -ne 'saved-content') {throw 'Exact content limit or truncation provenance failed.'}
    }
    $modelWorkspace=& (Join-Path $root 'Get-Workspace.ps1') -DataDirectory $data -BehaviorReportPath (Join-Path $data 'model-fixture.json')
    if ($modelWorkspace.runs.Count -ne 2 -or $modelWorkspace.behaviorAnalysis.scope -ne 'saved-content' -or
        @($modelWorkspace.runs | Where-Object metadataOnly).Count -ne 1) {throw 'Actual content report lost its coverage during workspace normalization.'}
    [IO.File]::Delete($legacyPath)
    & {
        . (Join-Path $root 'behavior\Get-PerceptionAuthentication.ps1')
        $fakeCli=Join-Path $root 'fake-az.ps1'
        @'
param([Parameter(ValueFromRemainingArguments)][string[]]$CliArguments)
$ErrorActionPreference='Stop'
if ($CliArguments[0] -eq 'account') {
    if ($CliArguments[1] -ne 'get-access-token' -or $CliArguments -notcontains 'https://ai.azure.com' -or
        $CliArguments -notcontains '00000000-0000-0000-0000-000000000001' -or
        $env:AZURE_CORE_ENABLE_BROKER_ON_WINDOWS -ne 'false' -or $env:AZURE_CORE_LOGIN_EXPERIENCE_V2 -ne 'off') {throw 'Token lookup did not reuse browser authentication settings.'}
    'synthetic.test.token'
    exit 0
}
if ($CliArguments[0] -ne 'login' -or
    $CliArguments -notcontains 'https://ai.azure.com/.default' -or
    $CliArguments -notcontains '00000000-0000-0000-0000-000000000001' -or
    $CliArguments -notcontains '--allow-no-subscriptions' -or
    $CliArguments -contains '--use-device-code' -or
    $env:AZURE_CORE_ENABLE_BROKER_ON_WINDOWS -ne 'false' -or $env:AZURE_CORE_LOGIN_EXPERIENCE_V2 -ne 'off') {throw 'Wrong browser sign-in arguments or child-only environment.'}
[IO.File]::WriteAllText($env:V3_TEST_SIGNIN_PID,[string]$PID)
switch ($env:V3_TEST_SIGNIN_MODE) {
    'failed' {[Console]::Error.WriteLine('AADSTS65001 Synthetic private diagnostic');exit 7}
    'wait' {Start-Sleep -Seconds 30}
}
exit 0
'@ | Set-Content -LiteralPath $fakeCli
        function Get-Command {
            param($Name,$CommandType,$ErrorAction)
            [pscustomobject]@{Source=$fakeCli}
            [pscustomobject]@{Source=(Join-Path $root 'second-launcher-must-not-be-joined')}
        }
        $env:V3_TEST_SIGNIN_PID=Join-Path $root 'signin.pid'
        $beforeBroker=$env:AZURE_CORE_ENABLE_BROKER_ON_WINDOWS
        $beforeSelector=$env:AZURE_CORE_LOGIN_EXPERIENCE_V2
        try {
            $env:V3_TEST_SIGNIN_MODE='success'
            $progress=[hashtable]::Synchronized(@{cancelRequested=$false})
            $result=Connect-PerceptionModelBrowser -Resource 'https://ai.azure.com' -TenantId $tenant -ProgressInfo $progress
            if (!$result.signedIn -or $result.cancelled -or $env:AZURE_CORE_ENABLE_BROKER_ON_WINDOWS -ne $beforeBroker -or $env:AZURE_CORE_LOGIN_EXPERIENCE_V2 -ne $beforeSelector) {throw 'Browser sign-in changed global configuration or failed.'}
            if ((Get-PerceptionCliToken -Resource 'https://ai.azure.com' -TenantId $tenant) -ne 'synthetic.test.token') {throw 'Model token lookup did not reuse browser sign-in.'}
            $savedCli=$fakeCli
            $fakeCli=Join-Path $root 'missing-cli-launcher'
            try {Connect-PerceptionModelBrowser -Resource 'https://ai.azure.com' -TenantId $tenant -ProgressInfo $progress;throw 'Launcher failure reported sign-in success.'}
            catch {if ($_.Exception.Message -notlike 'Model browser sign-in failed (exit 1).*') {throw}}
            finally {$fakeCli=$savedCli}
            $env:V3_TEST_SIGNIN_MODE='failed'
            try {Connect-PerceptionModelBrowser -Resource 'https://ai.azure.com' -TenantId $tenant -ProgressInfo $progress;throw 'Failed sign-in accepted.'}
            catch {if ($_.Exception.Message -notlike 'Model browser sign-in failed (exit 7). AADSTS65001*' -or $_.Exception.Message -match 'private diagnostic') {throw}}
            $env:V3_TEST_SIGNIN_MODE='wait'
            try {Connect-PerceptionModelBrowser -Resource 'https://ai.azure.com' -TenantId $tenant -ProgressInfo $progress -TimeoutSeconds 2;throw 'Sign-in timeout ignored.'}
            catch {if ($_.Exception.Message -notlike 'Model browser sign-in timed out*') {throw}}
            if (Get-Process -Id ([int][IO.File]::ReadAllText($env:V3_TEST_SIGNIN_PID)) -ErrorAction SilentlyContinue) {throw 'Timed-out sign-in process was left running.'}
            $cancelJob=Start-ThreadJob -ArgumentList $progress -ScriptBlock {param($p);Start-Sleep -Milliseconds 1200;$p.cancelRequested=$true}
            try {
                $result=Connect-PerceptionModelBrowser -Resource 'https://ai.azure.com' -TenantId $tenant -ProgressInfo $progress
                if (!$result.cancelled -or $result.signedIn -or (Get-Process -Id ([int][IO.File]::ReadAllText($env:V3_TEST_SIGNIN_PID)) -ErrorAction SilentlyContinue)) {throw 'Cancelled sign-in process was left running.'}
            } finally {Remove-Job $cancelJob -Force}
        } finally {Remove-Item Env:\V3_TEST_SIGNIN_PID,Env:\V3_TEST_SIGNIN_MODE}
    }
    [IO.File]::AppendAllText((Join-Path $root 'behavior\Get-PerceptionAuthentication.ps1'),@'

function Connect-PerceptionModelBrowser {
    param($Resource,$TenantId,$ProgressInfo,$TimeoutSeconds)
    if ($Resource -ne 'https://ai.azure.com' -or $TenantId -ne '00000000-0000-0000-0000-000000000001') {throw 'Wrong model sign-in scope or tenant.'}
    $data=Join-Path $PSScriptRoot '..\data'
    if (Test-Path (Join-Path $data 'fail-signin')) {throw 'Model browser sign-in failed. Synthetic failure.'}
    if (Test-Path (Join-Path $data 'wait-signin')) {
        while (!$ProgressInfo.cancelRequested) {Start-Sleep -Milliseconds 100}
        return @{cancelled=$true;signedIn=$false}
    }
    Start-Sleep -Seconds 2
    @{cancelled=$false;signedIn=$true}
}
'@)
    @'
param($InputPath,$ConfigurationPath,$JsonOutputPath,$OutputPath,[switch]$NoOpen,$ProgressInfo,$SourceLabel,[switch]$SavedContent,[switch]$DeepenProfiles)
$ErrorActionPreference='Stop'
$doc=Get-Content -LiteralPath $InputPath -Raw | ConvertFrom-Json -AsHashtable
if (!$DeepenProfiles -and !$SavedContent -and ($doc.counts.runs -ne 2 -or $doc.sessions[0].runs[0].id -ne 'new-run' -or $doc.sessions[0].runs[0].messages[0].content -ne 'Synthetic evidence')) {throw 'Unexpected profile model input.'}
if ($SavedContent -and ($doc.analysisScope -ne 'saved-content' -or $doc.counts.runs -ne 1 -or $doc.sessions[0].contentText -notmatch 'Newly collected report' -or $doc.sessions[0].runs[0].messages.Count)) {throw 'Content analysis must use new saved reports, not transcripts or historical findings.'}
Start-Sleep -Seconds 2
if (Test-Path -LiteralPath (Join-Path (Split-Path $InputPath) 'fail-analysis')) {throw 'Synthetic model failure'}
$report=if ($DeepenProfiles) {$doc} else {@{generatedAt=[datetimeoffset]::UtcNow.ToString('o');model='fixture';provider='fixture';agents=@(@{agent='FixtureAgent';thematicProfile=@{overview='Fixture overview';themes=@()}});runs=@(foreach ($run in $doc.sessions[0].runs) {@{
 runId=$run.id;sessionId='session';agent='FixtureAgent';agentDisplayName='Fixture agent';runState='succeeded';createdAt=$run.createdAt
 analysis=@{topicTheme='Synthetic theme';themeTags=@('Synthetic');driftStatus='baseline-building';driftScore=$null;driftExplanation='Synthetic rationale';evidenceComplete=$true}
}})}}
[IO.File]::WriteAllText($JsonOutputPath,($report | ConvertTo-Json -Depth 20))
[IO.File]::WriteAllText($OutputPath,'Fixture report')
'@ | Set-Content -LiteralPath (Join-Path $root 'behavior\New-PerceptionAgentBehaviorReport.ps1')
    [IO.File]::AppendAllText((Join-Path $root 'behavior\Get-SavedOutcomeAnalysis.ps1'),@'

function Invoke-SavedOutcomeExtraction {
    param($DataDirectory,$ProgressInfo)
    $workspace=[IO.File]::ReadAllText((Join-Path $DataDirectory 'Threat-Workspace.json')) | ConvertFrom-Json -AsHashtable -Depth 50
    $source=@(Get-SavedOutcomeReports $workspace)[0]
    Start-Sleep -Seconds 2
    $report=@{schemaVersion=1;tenantId=$workspace['tenantId'];generatedAt='fixture';reports=@(
        @{key=$source.key;sessionId=$source.sessionId;outputId=$source.outputId;hash=$source.hash;items=@(
            @{kind='detection';title='Rule A';detail='Proposed rule';status='proposed';priority='Not stated';excerpt='Proposed rule';sourceLine=1})})}
    $checkpoint=Join-Path $DataDirectory 'Outcome-Extraction-Checkpoint.json'
    if ([IO.File]::Exists((Join-Path $DataDirectory 'fail-outcomes'))) {
        [IO.File]::WriteAllText($checkpoint,($report | ConvertTo-Json -Depth 20))
        $ProgressInfo.counts=@{totalReports=2;completedReports=1;remainingReports=1;reusedReports=0;truncatedReports=0}
        $ProgressInfo.usage=@{requests=2;responses=2;inputTokens=100;outputTokens=20;totalTokens=120;usageMissingResponses=0}
        throw 'Outcome extraction cited text absent from its original report. Previous report retained.'
    }
    [IO.File]::WriteAllText((Join-Path $DataDirectory 'Perception-Outcome-Analysis.json'),($report | ConvertTo-Json -Depth 20))
    if ([IO.File]::Exists($checkpoint)) {[IO.File]::Delete($checkpoint)}
    $report
}
'@)
    [IO.File]::AppendAllText((Join-Path $root 'behavior\Get-AgentReview.ps1'),@'

function Invoke-AgentAlignmentReview {
    param($DataDirectory,$ProgressInfo)
    $workspace=[IO.File]::ReadAllText((Join-Path $DataDirectory 'Threat-Workspace.json')) | ConvertFrom-Json -AsHashtable -Depth 50
    $source=Get-ReviewPacket $workspace.evidence.sessions[0]
    Start-Sleep -Seconds 2
    $saved=@{schemaVersion=1;tenantId=$workspace['tenantId'];generatedAt='fixture';reviews=@(
        @{sessionId=$source.sessionId;hash=$source.hash;review=@{status='no-deviation-observed';summary='Reviewed excerpts only.';findings=@()}})}
    $checkpoint=Join-Path $DataDirectory 'Agent-Review-Checkpoint.json'
    if ([IO.File]::Exists((Join-Path $DataDirectory 'fail-review'))) {
        [IO.File]::WriteAllText($checkpoint,($saved | ConvertTo-Json -Depth 20))
        $ProgressInfo.counts=@{totalSessions=2;completedSessions=1;remainingSessions=1;reusedSessions=0}
        $ProgressInfo.usage=@{requests=2;responses=1;inputTokens=100;outputTokens=20;totalTokens=120;usageMissingResponses=0}
        $failure=[InvalidOperationException]::new('Synthetic private provider response')
        $failure.Data['ModelHttpStatusCode']=401
        throw $failure
    }
    [IO.File]::WriteAllText((Join-Path $DataDirectory 'Perception-Agent-Review.json'),($saved | ConvertTo-Json -Depth 20))
    if ([IO.File]::Exists($checkpoint)) {[IO.File]::Delete($checkpoint)}
}
'@)
    $socket=[Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback,0)
    $socket.Start();$port=$socket.LocalEndpoint.Port;$socket.Stop()
    $server=Start-Process (Join-Path $PSHOME 'pwsh.exe') -PassThru -NoNewWindow -ArgumentList "-NoProfile -File `"$root\Start-App.ps1`" -Port $port -NoOpen"
    $url="http://127.0.0.1:$port"
    $ready=$false
    for ($i=0;$i -lt 30 -and !$ready;$i++) {
        if ($server.HasExited) {throw 'Fixture server exited during startup.'}
        try {$ready=(Invoke-WebRequest "$url/" -NoProxy -TimeoutSec 1).Content.Trim() -eq 'Fixture'}
        catch [Net.Http.HttpRequestException],[OperationCanceledException] {Start-Sleep -Milliseconds 150}
    }
    if (!$ready) {throw 'Fixture server did not start.'}
    $status=Invoke-RestMethod "$url/api/behavior-analysis" -NoProxy
    if ($status.state -ne 'idle' -or $status.sources.Count -ne 1 -or $status.sources[0].id -ne $source) {throw 'Unexpected local evidence source discovery.'}
    $post=@{Uri="$url/api/behavior-analysis";Method='Post';NoProxy=$true;SkipHttpErrorCheck=$true;ContentType='application/json';Headers=@{Origin=$url;'X-Workspace-Analysis'='1'};Body=(@{source=$source;consent=$true}|ConvertTo-Json)}
    if ((Invoke-WebRequest $post.Uri -Method Post -NoProxy -SkipHttpErrorCheck).StatusCode -ne 403) {throw 'Untrusted analysis request accepted.'}
    foreach ($body in @(@{source=$source;consent=$false},@{source='..\v2\Perception-Live-Environment.json';consent=$true})) {
        $invalid=@{}+$post;$invalid.Body=$body|ConvertTo-Json
        if ((Invoke-WebRequest @invalid).StatusCode -ne 400) {throw 'Invalid analysis request accepted.'}
    }
    $signin=@{}+$post;$signin.Body=@{action='signin-model'}|ConvertTo-Json
    $credentialRequest=@{}+$post;$credentialRequest.Body=@{action='signin-model';token='not-a-real-token'}|ConvertTo-Json
    if ((Invoke-WebRequest @credentialRequest).StatusCode -ne 400) {throw 'Model sign-in accepted credentials from the browser.'}
    $snapshotHash=(Get-FileHash (Join-Path $data $source)).Hash
    if ((Invoke-WebRequest @signin).StatusCode -ne 202 -or (Invoke-WebRequest @signin).StatusCode -ne 409 -or (Invoke-WebRequest @post).StatusCode -ne 409) {throw 'Browser sign-in start or operation exclusion failed.'}
    if ((Invoke-WebRequest "$url/" -NoProxy).StatusCode -ne 200 -or
        (Invoke-WebRequest "$url/api/foundry-settings" -Method Post -NoProxy -SkipHttpErrorCheck).StatusCode -ne 409) {throw 'Browser sign-in blocked the server or allowed model settings changes.'}
    $status=Wait-Analysis $url
    if ($status.state -ne 'signedIn' -or $status.operation -ne 'signin-model' -or
        (Get-FileHash (Join-Path $data $source)).Hash -ne $snapshotHash -or
        (Test-Path (Join-Path $data 'Perception-Agent-Behavior-Analysis.json')) -or
        (Invoke-RestMethod "$url/api/workspace" -NoProxy).runs[0].id -ne 'legacy' -or
        ($status|ConvertTo-Json -Depth 10) -match 'access_token|refresh_token|Bearer ') {throw 'Browser sign-in changed evidence/reports, leaked credentials or started analysis.'}
    [IO.File]::WriteAllText((Join-Path $data 'wait-signin'),'fixture')
    if ((Invoke-WebRequest @signin).StatusCode -ne 202) {throw 'Cancellable sign-in did not start.'}
    $cancelSignin=@{}+$post;$cancelSignin.Body=@{action='cancel-model-signin'}|ConvertTo-Json
    if ((Invoke-WebRequest @cancelSignin).StatusCode -ne 202 -or (Wait-Analysis $url).state -ne 'cancelled') {throw 'Pending browser sign-in was not cancelled.'}
    if ((Invoke-WebRequest @cancelSignin).StatusCode -ne 409) {throw 'Cancellation accepted without a pending sign-in.'}
    [IO.File]::Delete((Join-Path $data 'wait-signin'))
    [IO.File]::WriteAllText((Join-Path $data 'fail-signin'),'fixture')
    if ((Invoke-WebRequest @signin).StatusCode -ne 202 -or (Wait-Analysis $url).stage -notlike 'Model browser sign-in failed*') {throw 'Browser sign-in failure was not surfaced.'}
    [IO.File]::Delete((Join-Path $data 'fail-signin'))
    if ((Invoke-WebRequest @post).StatusCode -ne 202) {throw 'Analysis did not start.'}
    if ((Invoke-WebRequest @post).StatusCode -ne 409) {throw 'Duplicate analysis accepted.'}
    $settings=Invoke-WebRequest "$url/api/foundry-settings" -Method Post -NoProxy -SkipHttpErrorCheck
    if ($settings.StatusCode -ne 409 -or ($settings.Content|ConvertFrom-Json).error -notlike 'Wait for the current AI analysis*') {throw 'Concurrent model settings change was not explicitly blocked.'}
    $reload=@{Uri="$url/api/reload-local";Method='Post';NoProxy=$true;SkipHttpErrorCheck=$true;Headers=@{Origin=$url;'X-Workspace-Sync'='1'}}
    if ((Invoke-WebRequest @reload).StatusCode -ne 409 -or (Invoke-RestMethod "$url/api/workspace" -NoProxy).runs[0].id -ne 'legacy') {throw 'Analysis did not preserve the previous workspace while running.'}
    $status=Wait-Analysis $url
    if ($status.state -ne 'complete') {throw "Analysis failed: $($status.stage)"}
    $published=Invoke-RestMethod "$url/api/workspace" -NoProxy
    if ($published.runs.Count -ne 2 -or $published.runs[0].id -ne 'new-run' -or $published.savedSessions[0].id -ne 'retained' -or !$published.behaviorAnalysis.evidence.partial -or $published.behaviorAnalysis.scope -ne 'runs' -or $published.behaviorAnalysis.profiles.Count -ne 1) {throw 'Graph publication lost session data, provenance or profile scope.'}
    $reportPath=Join-Path $data 'Perception-Agent-Behavior-Profiles.json'
    $persisted=& (Join-Path $root 'Get-Workspace.ps1') -DataDirectory $data
    if ($persisted.runs[0].id -ne 'new-run' -or $persisted.behaviorAnalysis.evidence.source -ne $source) {throw 'New report did not override stale embedded rows on reload.'}
    $contentReport=Join-Path $data 'Perception-Agent-Behavior-Analysis.json'
    Save-Json $contentReport @{analysisScope='saved-content';generatedAt='fixture-content';runs=@(@{runId='content-record'})}
    $contentHash=(Get-FileHash $contentReport).Hash
    $deepen=@{}+$post;$deepen.Body=@{action='deepen-profiles';consent=$false}|ConvertTo-Json
    if ((Invoke-WebRequest @deepen).StatusCode -ne 400) {throw 'Deepening accepted without model-use consent.'}
    $deepen.Body=@{action='deepen-profiles';consent=$true}|ConvertTo-Json
    if ((Invoke-WebRequest @deepen).StatusCode -ne 202 -or (Wait-Analysis $url).state -ne 'complete') {throw 'Saved-profile deepening did not publish through the UX API.'}
    $deepened=Invoke-RestMethod "$url/api/workspace" -NoProxy
    if ($deepened.behaviorAnalysis.evidence.scope -ne 'saved-run-analysis-deepening' -or $deepened.savedSessions[0].id -ne 'retained' -or
        (Get-FileHash $contentReport).Hash -ne $contentHash) {throw 'Profile deepening lost its scope, saved sessions or preserved content report.'}
    $hash=(Get-FileHash -LiteralPath $reportPath).Hash
    $native.evidence.sessions[0].markdownOutputs=@(@{path='report.md';content='Proposed rule';error=$null})
    $native.evidence.sessions[0].outcomeReportCandidate=$true
    Save-Json (Join-Path $data $source) $native
    $extract=@{}+$post;$extract.Body=@{action='extract-outcomes';consent=$false}|ConvertTo-Json
    if ((Invoke-WebRequest @extract).StatusCode -ne 400) {throw 'Report extraction accepted without explicit model consent.'}
    $unapprovedExtraction=@{}+$extract
    $extract.Body=@{action='extract-outcomes';consent=$true}|ConvertTo-Json
    $failedExtraction=Join-Path $data 'fail-outcomes'
    [IO.File]::WriteAllText($failedExtraction,'fixture')
    if ((Invoke-WebRequest @extract).StatusCode -ne 202) {throw 'Extraction failure fixture did not start.'}
    $status=Wait-Analysis $url
    if ($status.state -ne 'failed' -or $status.failure.code -ne 'invalid-outcome' -or
        $status.stage -notlike '*cited text absent*1 of 2 eligible reports saved; 1 remaining*Retry report extraction*' -or
        $status.outcomeCheckpoint.savedReports -ne 1 -or $status.usage.responses -ne 2) {throw 'Extraction failure hid its validation reason, saved progress or retry checkpoint.'}
    if ((Invoke-WebRequest @unapprovedExtraction).StatusCode -ne 400) {throw 'Extraction retry bypassed fresh consent.'}
    if ((Invoke-WebRequest @signin).StatusCode -ne 202) {throw 'Model sign-in after extraction failure did not start.'}
    $status=Wait-Analysis $url
    if ($status.state -ne 'signedIn' -or $status.outcomeCheckpoint.savedReports -ne 1) {throw 'Model sign-in lost the outcome retry checkpoint.'}
    [IO.File]::Delete($failedExtraction)
    if ((Invoke-WebRequest @extract).StatusCode -ne 202 -or (Invoke-WebRequest @extract).StatusCode -ne 409 -or
        (Invoke-WebRequest @reload).StatusCode -ne 409) {throw 'Report extraction start or shared operation exclusion failed.'}
    $status=Wait-Analysis $url
    if ($status.state -ne 'complete' -or $status.outcomeCheckpoint -or $status.failure) {throw 'Report extraction retry did not publish or retained stale failure/checkpoint state.'}
    $extracted=Invoke-RestMethod "$url/api/workspace" -NoProxy
    if ($extracted.outcomeAnalysis.reports[0].items[0].title -ne 'Rule A' -or
        $extracted.savedSessions[0].id -ne 'retained' -or $extracted.runs[0].id -ne 'new-run' -or
        (Get-FileHash $reportPath).Hash -ne $hash -or (Get-FileHash $contentReport).Hash -ne $contentHash) {
        throw 'Report extraction lost the saved session view or changed behavior reports.'
    }
    if ((Invoke-WebRequest @reload).StatusCode -ne 202) {throw 'Reload after extraction was blocked.'}
    $deadline=[datetime]::UtcNow.AddSeconds(20)
    do {Start-Sleep -Milliseconds 100;$reloadState=Invoke-RestMethod "$url/api/refresh-status" -NoProxy} while ($reloadState.state -eq 'running' -and [datetime]::UtcNow -lt $deadline)
    if ((Invoke-RestMethod "$url/api/workspace" -NoProxy).behaviorAnalysis.profiles.Count -ne 1) {throw 'Extraction changed the configured behavior-profile report on reload.'}
    $alignment=@{}+$post;$alignment.Body=@{action='review-alignment';consent=$false}|ConvertTo-Json
    if ((Invoke-WebRequest @alignment).StatusCode -ne 400) {throw 'Alignment review accepted without model-use consent.'}
    $beforeReview=Invoke-RestMethod "$url/api/workspace" -NoProxy
    $alignment.Body=@{action='review-alignment';consent=$true}|ConvertTo-Json
    $failedReview=Join-Path $data 'fail-review'
    [IO.File]::WriteAllText($failedReview,'fixture')
    if ((Invoke-WebRequest @alignment).StatusCode -ne 202) {throw 'Alignment failure fixture did not start.'}
    $status=Wait-Analysis $url
    if ($status.state -ne 'failed' -or $status.failure.httpStatus -ne 401 -or
        $status.stage -notlike '*Sign in to model again*1 of 2 reviews saved; 1 remaining*Retry report alignment*' -or
        $status.stage -match 'private provider' -or $status.reviewCheckpoint.savedReviews -ne 1 -or
        $status.usage.requests -ne 2 -or $status.usage.responses -ne 1) {throw "Alignment failure lost actionable diagnostics, saved progress or checkpoint availability: $($status | ConvertTo-Json -Depth 8 -Compress)"}
    $reviewCheckpoint=Join-Path $data 'Agent-Review-Checkpoint.json'
    $checkpointBytes=[IO.File]::ReadAllBytes($reviewCheckpoint)
    foreach ($invalidCheckpoint in 'not JSON','{"schemaVersion":1,"tenantId":"other-tenant","reviews":[]}') {
        [IO.File]::WriteAllText($reviewCheckpoint,$invalidCheckpoint)
        $status=Invoke-RestMethod "$url/api/behavior-analysis" -NoProxy
        if (!$status.reviewCheckpoint.error -or (Invoke-WebRequest "$url/" -NoProxy).StatusCode -ne 200) {throw 'Invalid checkpoint hid its error or stopped the status listener.'}
    }
    [IO.File]::WriteAllBytes($reviewCheckpoint,$checkpointBytes)
    $unapproved=@{}+$alignment;$unapproved.Body=@{action='review-alignment';consent=$false}|ConvertTo-Json
    if ((Invoke-WebRequest @unapproved).StatusCode -ne 400) {throw 'Retry bypassed model-use consent.'}
    if ((Invoke-WebRequest @signin).StatusCode -ne 202) {throw 'Model sign-in after failure did not start.'}
    $status=Wait-Analysis $url
    if ($status.state -ne 'signedIn' -or $status.failure -or $status.reviewCheckpoint.savedReviews -ne 1) {throw 'Model sign-in lost saved review retry availability or retained an old failure.'}
    [IO.File]::Delete($failedReview)
    if ((Invoke-WebRequest @alignment).StatusCode -ne 202 -or (Invoke-WebRequest @alignment).StatusCode -ne 409 -or
        (Invoke-WebRequest @reload).StatusCode -ne 409) {throw 'Alignment review start or operation exclusion failed.'}
    $status=Wait-Analysis $url
    if ($status.state -ne 'complete' -or $status.stage -notlike 'Report-alignment review saved*') {throw "Alignment publication failed: $($status.stage)"}
    $reviewed=Invoke-RestMethod "$url/api/workspace" -NoProxy
    if (!$reviewed.agentReview.rows.Count -or $reviewed.agentReview.rows[0].alignment.status -ne 'no-deviation-observed' -or
        ($reviewed.runs|ConvertTo-Json -Depth 20 -Compress) -cne ($beforeReview.runs|ConvertTo-Json -Depth 20 -Compress) -or
        $reviewed.outcomeMapRuns.Count -ne $beforeReview.outcomeMapRuns.Count -or
        (Get-FileHash $reportPath).Hash -ne $hash -or (Get-FileHash $contentReport).Hash -ne $contentHash) {throw 'Alignment review replaced behavior/map data or did not publish its independent projection.'}
    if ((Invoke-WebRequest @reload).StatusCode -ne 202) {throw 'Reload after alignment was blocked.'}
    $deadline=[datetime]::UtcNow.AddSeconds(20)
    do {Start-Sleep -Milliseconds 100;$reloadState=Invoke-RestMethod "$url/api/refresh-status" -NoProxy} while ($reloadState.state -eq 'running' -and [datetime]::UtcNow -lt $deadline)
    if ((Invoke-RestMethod "$url/api/workspace" -NoProxy).behaviorAnalysis.profiles.Count -ne 1) {throw 'Alignment changed the selected profile report on offline reload.'}
    [IO.File]::WriteAllText((Join-Path $data 'fail-analysis'),'fixture')
    if ((Invoke-WebRequest @post).StatusCode -ne 202) {throw 'Second analysis did not start.'}
    $status=Wait-Analysis $url
    if ($status.state -ne 'failed' -or (Get-FileHash -LiteralPath $reportPath).Hash -ne $hash -or
        (Invoke-RestMethod "$url/api/workspace" -NoProxy).runs[0].id -ne 'new-run') {throw 'Failed analysis replaced the previous successful report.'}
    if (@(Get-ChildItem -LiteralPath $data -File -Force -Filter '.behavior-*').Count) {throw 'Temporary analysis evidence was not cleaned up.'}
    $native.evidence.sessions=@()
    Save-Json (Join-Path $data $source) $native
    if ((Invoke-WebRequest @post).StatusCode -ne 202) {throw 'Empty source validation did not start.'}
    $status=Wait-Analysis $url
    if ($status.state -ne 'failed' -or $status.stage -notlike 'Local evidence contains no eligible dated*' -or (Get-FileHash -LiteralPath $reportPath).Hash -ne $hash) {throw 'Empty evidence did not fail explicitly before model execution.'}
    foreach ($action in 'collect','cancel') {
        $rejected=@{}+$post;$rejected.Body=@{action=$action;consent=$true}|ConvertTo-Json
        $response=Invoke-WebRequest @rejected
        if ($response.StatusCode -ne 400 -or ($response.Content|ConvertFrom-Json).error -notlike 'This endpoint only analyzes saved collector output*') {throw 'Analysis accepted a separate collection action.'}
    }
    if ((Get-FileHash -LiteralPath $reportPath).Hash -ne $hash) {throw 'Rejected collection changed the report.'}
    $native.evidence.sessions=@(
        @{id='session';state='succeeded';displayName='New report session';runs=@();inputs=@();markdownOutputs=@(@{path='new-report';content='Newly collected report: recorded findings.'})},
        @{id='failed-session';state='failed';runs=@();markdownOutputs=@(@{path='failed-report';content='Must not be analyzed'})},
        @{id='metadata-only';state='succeeded';displayName='Must not be analyzed';runs=@();inputs=@(@{kind='defenderIncidentId';value='10'});markdownOutputs=@()})
    Save-Json (Join-Path $data $source) $native
    $contentRequest=@{}+$post;$contentRequest.Body=@{action='analyze-content';source=$source;consent=$false}|ConvertTo-Json
    if ((Invoke-WebRequest @contentRequest).StatusCode -ne 400) {throw 'Content analysis accepted without explicit consent.'}
    $contentRequest.Body=@{action='analyze-content';source=$source;consent=$true}|ConvertTo-Json
    [IO.File]::Delete((Join-Path $data 'fail-analysis'))
    if ((Invoke-WebRequest @contentRequest).StatusCode -ne 202 -or (Wait-Analysis $url).state -ne 'complete') {throw 'New saved-content analysis did not publish.'}
    $contentView=Invoke-RestMethod "$url/api/workspace" -NoProxy
    $persisted=& (Join-Path $root 'Get-Workspace.ps1') -DataDirectory $data
    if ($contentView.behaviorAnalysis.scope -ne 'saved-content' -or $contentView.behaviorAnalysis.evidence.source -ne $source -or
        $contentView.runs.Count -ne 1 -or $contentView.behaviorAnalysis.profiles.Count -or
        $persisted.behaviorAnalysis.scope -ne 'saved-content' -or $persisted.runs.Count -ne 1 -or
        (Get-FileHash $reportPath).Hash -ne $hash) {throw 'Content publication/reload used historical profiles, included failed/metadata-only sessions or overwrote preserved profiles.'}
    if ($contentView.outcomeMapRuns.Count -ne 2 -or $persisted.outcomeMapRuns.Count -ne 2 -or
        $contentView.outcomeMapRuns[0].sessionId -ne 'session') {throw 'Switching to content analysis discarded the separate saved-run map sources.'}
    'Passed: browser model sign-in, audience/tenant selection, cancellation, timeout, failure reporting, responsive server, operation exclusion, saved-content analysis and publication. All authentication and model calls mocked; no real Azure CLI or Perception calls.'
} finally {
    if ($server -and !$server.HasExited) {Stop-Process -Id $server.Id -Force;$server.WaitForExit()}
    Remove-Item -LiteralPath $root -Recurse -Force
}
