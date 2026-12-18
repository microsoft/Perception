$ErrorActionPreference='Stop'
$root=[IO.Directory]::CreateTempSubdirectory('v3-profile-test-').FullName
try {
    foreach ($sub in 'behavior','collection','data') {$null=[IO.Directory]::CreateDirectory((Join-Path $root $sub))}
    foreach ($name in 'Join-PerceptionDefender.ps1','New-InvestigationComparison.ps1','ComparisonSignals.ps1') {
        Copy-Item (Join-Path $PSScriptRoot "..\collection\$name") (Join-Path $root 'collection')
    }
    Copy-Item (Join-Path $PSScriptRoot '..\Get-Workspace.ps1') $root
    foreach ($name in 'New-PerceptionAgentBehaviorReport.ps1','Get-PerceptionAgentBehaviorAnalysis.ps1','Get-PerceptionAuthentication.ps1','Get-PerceptionConfiguration.ps1','Get-SavedOutcomeAnalysis.ps1','Get-AgentReview.ps1','Import-PerceptionBehaviorProfiles.ps1','Invoke-LocalBehaviorAnalysis.ps1','sankey.js') {
        Copy-Item (Join-Path $PSScriptRoot "..\behavior\$name") (Join-Path $root 'behavior')
    }
    $data=Join-Path $root 'data'
    function Save-Json($Path,$Value) {[IO.File]::WriteAllText($Path,($Value | ConvertTo-Json -Depth 50))}
    Save-Json (Join-Path $data 'Threat-Workspace.json') @{incidents=@();comparisons=@();runs=@();notes=@()}
    $contentPath=Join-Path $data 'Perception-Agent-Behavior-Analysis.json'
    Save-Json $contentPath @{analysisScope='saved-content';generatedAt='2026-11-24T17:50:20Z';runs=@(@{runId='content-only'})}
    $contentHash=(Get-FileHash $contentPath).Hash
    $runs=@(for ($i=1;$i -le 7;$i++) {
        @{runId="r$i";agent='FixtureAgent';agentDisplayName='Fixture agent';sessionId="s$i";sessionDisplayName="Fixture $i";runState='succeeded';createdAt=$(if ($i -eq 1) {'9/30/2026 12:00:00'} else {"10/$($i - 1)/2026 12:00:00"});
          durationMs=$(if ($i -eq 7) {100000} else {100});messageCount=$(if ($i -eq 7) {1000} else {1});messagesTruncated=$false;
          analysis=@{topicTheme='Saved topic';keyAspects=@('Saved finding');toolAuthors=@($(if ($i -eq 7) {'new-tool'} else {'known-tool'}));
            baselineRunCount=0;baselineThemes=@();driftScore=$null;driftStatus=$(if ($i -eq 7) {'high-deviation'} elseif ($i -eq 6) {'expected'} else {'baseline-building'});
            driftSignals=@();driftExplanation='';metrics=$null;evidenceComplete=$true;themeTags=@();flagTags=@()}}
    })
    $report=@{generatedAt='2026-10-13T12:29:28Z';sessionCount=7;runCount=7;sourceSnapshot='historical-fixture';
        agents=@(@{agent='FixtureAgent';thematicProfile=@{overview='Saved overview';themes=@(@{name='Saved';description='Saved theme';runCount=7;runIds=@($runs.runId)})}});runs=$runs}
    $html=Join-Path $data 'historical.html'
    [IO.File]::WriteAllText($html,("const encodedReport = '"+[Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes(($report|ConvertTo-Json -Depth 50)))+"';"))
    $profilePath=Join-Path $data 'Perception-Agent-Behavior-Profiles.json'
    $import=& (Join-Path $root 'behavior\Import-PerceptionBehaviorProfiles.ps1') -InputPath $html -OutputPath $profilePath
    if ($import.AgentCount -ne 1 -or $import.RunCount -ne 7 -or !$import.Historical) {throw 'Historical profile import failed.'}
    $workspace=& (Join-Path $root 'Get-Workspace.ps1') -DataDirectory $data
    if ($workspace.behaviorAnalysis.profiles -isnot [array] -or $workspace.behaviorAnalysis.profiles.Count -ne 1 -or
        !$workspace.behaviorAnalysis.historical -or $workspace.behaviorAnalysis.savedContent.recordCount -ne 1 -or
        @($workspace.runs|Where-Object driftStatus -eq 'high-deviation').Count -ne 1) {throw 'Historical provenance, singleton profiles or final assessment projection failed.'}
    $profileHash=(Get-FileHash $profilePath).Hash
    [IO.File]::WriteAllText($html,'const encodedReport = "e30=";')
    try {$null=& (Join-Path $root 'behavior\Import-PerceptionBehaviorProfiles.ps1') -InputPath $html -OutputPath $profilePath;throw 'Invalid import accepted'}
    catch {if ($_.Exception.Message -eq 'Invalid import accepted') {throw}}
    if ((Get-FileHash $profilePath).Hash -ne $profileHash) {throw 'Invalid import replaced the prior profiles.'}
    [IO.File]::AppendAllText((Join-Path $root 'behavior\Get-PerceptionAgentBehaviorAnalysis.ps1'),@'

function Invoke-RestMethod {
    param($Method,$Uri,$Headers,$ContentType,$Body,$TimeoutSec,$MaximumRedirection,$ErrorAction)
    $request=$Body | ConvertFrom-Json -Depth 50
    $chat=$null -ne $request.PSObject.Properties['messages']
    $instruction=if ($chat) {$request.messages[0].content} else {$request.input[0].content[0].text}
    $packet=$(if ($chat) {$request.messages[1].content} else {$request.input[1].content[0].text}) | ConvertFrom-Json -Depth 50
    if ($instruction -like '*synthesize stable thematic profiles*') {
        $answer=@{agent=$packet.agent;overview='Deep recurring patterns with one novel run';themes=@(
            @{name='Normal';description='Recurring';runIds=@($packet.runs.runId|Where-Object {$_ -ne 'r7'})},
            @{name='Novel';description='Novel tool and volume';runIds=@('r7')});
            conversations=@(foreach ($run in $packet.runs) {@{runId=$run.runId;themeTags=@($(if ($run.runId -eq 'r7') {'Novel'} else {'Normal'}));flagTags=@($(if ($run.runId -eq 'r7') {'topic-shift'}))}})}
    } elseif ($instruction -like '*Explain deterministic agent-run drift results*') {
        $answer=@{runs=@(foreach ($run in $packet.runs) {@{runId=$run.runId;explanation='Novel theme, tool and volume against the saved rolling baseline.'}})}
    } else {throw 'Deepening must not repeat raw transcript or topic classification.'}
    $result=if ($chat) {
        [pscustomobject]@{model='fixture';usage=[pscustomobject]@{prompt_tokens=100;completion_tokens=20};
            choices=@([pscustomobject]@{message=[pscustomobject]@{content=($answer|ConvertTo-Json -Depth 40 -Compress)}})}
    } else {
        [pscustomobject]@{status='completed';model='fixture';usage=[pscustomobject]@{input_tokens=100;output_tokens=20};
            output=@([pscustomobject]@{content=@([pscustomobject]@{type='output_text';text=($answer|ConvertTo-Json -Depth 40 -Compress)})})}
    }
    if ($env:V3_PROFILE_TEST_MISSING_USAGE) {$result.usage=$null}
    $result
}
'@)
    $config=Join-Path $data 'foundry.config.json'
    Save-Json $config @{schemaVersion=1;model=@{endpoint='https://fixture.openai.azure.com/openai/v1/responses';deployment='fixture';tokenResource='https://ai.azure.com'}}
    $env:V3_PROFILE_TEST_KEY='synthetic'
    $progress=@{}
    $null=& (Join-Path $root 'behavior\New-PerceptionAgentBehaviorReport.ps1') -InputPath $profilePath -DeepenProfiles -ConfigurationPath $config `
        -AnalysisAuthentication ApiKey -AnalysisApiKeyEnvironmentVariable V3_PROFILE_TEST_KEY -ProgressInfo $progress -NoOpen
    $deep=Get-Content $profilePath -Raw | ConvertFrom-Json -AsHashtable -Depth 50
    if ($deep.agents.Count -ne 1 -or $deep.runs.Count -ne 7 -or !$deep.provenance.historical -or !$deep.deepAnalysisAt -or
        ([datetimeoffset]$deep.generatedAt) -ne ([datetimeoffset]$report.generatedAt) -or $deep.agents[0].thematicProfile.themes.Count -ne 2 -or
        @($deep.runs|Where-Object {$_.analysis.driftStatus -eq 'baseline-building'}).Count -ne 5 -or
        @($deep.runs|Where-Object {$_.analysis.driftStatus -eq 'expected'}).Count -ne 1 -or
        $deep.runs[0].analysis.driftStatus -ne 'baseline-building' -or $deep.runs[5].analysis.driftStatus -ne 'expected' -or $deep.runs[6].analysis.baselineRunCount -ne 6 -or
        $deep.runs[6].analysis.driftStatus -ne 'high-deviation' -or $deep.runs[6].analysis.driftScore -ne 100 -or
        $deep.runs[6].analysis.driftExplanation -notlike 'Novel theme*' -or $deep.usage.requests -ne 2 -or $deep.usage.totalTokens -ne 240 -or
        $progress.usage.responses -ne 2 -or (Get-FileHash $contentPath).Hash -ne $contentHash) {throw 'V1 deepening, chronological baseline, flagged explanation, usage or content preservation failed.'}
    if ([IO.File]::ReadAllText((Join-Path $data 'Perception-Agent-Behavior-Profiles.html')) -notmatch 'not a new collection') {throw 'Deepened standalone report lacks its historical source warning.'}
    & {
        . (Join-Path $root 'behavior\Get-PerceptionConfiguration.ps1')
        . (Join-Path $root 'behavior\Get-PerceptionAgentBehaviorAnalysis.ps1')
        $usage=@{requests=0;responses=0;inputTokens=0;outputTokens=0;totalTokens=0;usageMissingResponses=0}
        $args=@{Provider='AzureFoundryGrok';Endpoint='https://fixture.openai.azure.com/openai/v1/chat/completions';Model='fixture';ApiKey='synthetic';
            SystemInstruction='Explain deterministic agent-run drift results';InputObject=@{runs=@(@{runId='r7'})};UsageInfo=$usage}
        $null=Invoke-AnalysisResponsesJson @args
        $env:V3_PROFILE_TEST_MISSING_USAGE='1'
        try {$null=Invoke-AnalysisResponsesJson @args} finally {Remove-Item Env:\V3_PROFILE_TEST_MISSING_USAGE}
        if ($usage.requests -ne 2 -or $usage.responses -ne 2 -or $usage.totalTokens -ne 120 -or $usage.usageMissingResponses -ne 1) {throw 'Grok token mapping or explicit missing-usage accounting failed.'}
    }
    & {
        . (Join-Path $root 'behavior\Get-PerceptionConfiguration.ps1')
        . (Join-Path $root 'behavior\Get-PerceptionAgentBehaviorAnalysis.ps1')
        . (Join-Path $root 'behavior\Invoke-LocalBehaviorAnalysis.ps1')
        function Invoke-RestMethod {
            param($Method,$Uri,$Headers,$ContentType,$Body,$TimeoutSec,$MaximumRedirection,$ErrorAction)
            if ($failureMode -eq 'timeout') {throw [OperationCanceledException]::new('Synthetic private diagnostic')}
            if ($failureMode -eq 'invalid-response') {
                return [pscustomobject]@{choices=@([pscustomobject]@{message=[pscustomobject]@{content='Synthetic private diagnostic: invalid JSON'}})}
            }
            $exception=[Exception]::new('Synthetic private diagnostic: token and provider response must not be exposed')
            $exception | Add-Member -NotePropertyName Response -NotePropertyValue ([pscustomobject]@{StatusCode=[int]$failureMode})
            throw $exception
        }
        foreach ($failureMode in '401','403','429','503','timeout','invalid-response') {
            $usage=@{requests=0;responses=0;inputTokens=0;outputTokens=0;totalTokens=0;usageMissingResponses=0}
            try {
                $null=Invoke-AnalysisResponsesJson -Provider AzureFoundryGrok -Endpoint 'https://fixture.openai.azure.com/openai/v1/chat/completions' `
                    -Model fixture -ApiKey synthetic -SystemInstruction fixture -InputObject @{} -MaximumAttempts 1 -UsageInfo $usage
                throw 'Expected model failure was swallowed.'
            } catch {
                if ($_.Exception.Message -eq 'Expected model failure was swallowed.') {throw}
                $failure=Get-LocalBehaviorFailure $_
            }
            $expectedResponses=if ($failureMode -eq 'invalid-response') {1} else {0}
            if ($usage.requests -ne 1 -or $usage.responses -ne $expectedResponses -or
                ($failure | ConvertTo-Json) -match 'private diagnostic|token and provider' -or
                ($failureMode -match '^\d+$' -and ($failure.httpStatus -ne [int]$failureMode -or $failure.code -ne 'model-http')) -or
                ($failureMode -notmatch '^\d+$' -and $failure.code -ne $failureMode)) {throw "Unsafe or inaccurate model failure reporting for $failureMode."}
        }
    }
    $deep.Remove('provenance');Save-Json $profilePath $deep
    $withoutProvenance=& (Join-Path $root 'Get-Workspace.ps1') -DataDirectory $data
    if ($withoutProvenance.behaviorAnalysis.profiles.Count -ne 1) {throw 'Legacy reports without provenance stopped loading.'}
    . (Join-Path $root 'behavior\Invoke-LocalBehaviorAnalysis.ps1')
    $metadata=Read-LocalBehaviorEvidence (Join-Path $data 'Threat-Workspace.json')
    if ($metadata.counts.runs -ne 0) {throw 'Legacy analyzed rows were substituted for fresh run evidence.'}
    'Passed: historical import/provenance, full assessment dimension, singleton/legacy projection, v1 deepening with two mocked requests, baselines, explanations, usage and preserved content.'
} finally {
    Remove-Item Env:\V3_PROFILE_TEST_KEY -ErrorAction SilentlyContinue
    Remove-Item -LiteralPath $root -Recurse -Force
}
