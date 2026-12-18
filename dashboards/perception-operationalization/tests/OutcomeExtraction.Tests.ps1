$ErrorActionPreference='Stop'
$root=[IO.Directory]::CreateTempSubdirectory('outcome-extraction-').FullName
try {
    foreach ($sub in 'behavior','collection','data') {$null=[IO.Directory]::CreateDirectory((Join-Path $root $sub))}
    foreach ($name in 'Get-SavedOutcomeAnalysis.ps1','Get-PerceptionAgentBehaviorAnalysis.ps1','Get-PerceptionConfiguration.ps1','Invoke-LocalBehaviorAnalysis.ps1') {
        Copy-Item (Join-Path $PSScriptRoot "..\behavior\$name") (Join-Path $root 'behavior')
    }
    Copy-Item (Join-Path $PSScriptRoot '..\collection\Write-SyncCheckpoint.ps1') (Join-Path $root 'collection')
    [IO.File]::WriteAllText((Join-Path $root 'behavior\Get-PerceptionAuthentication.ps1'),'function Get-PerceptionCliToken {param($Resource,$TenantId); "synthetic-token"}')
    . (Join-Path $root 'behavior\Get-SavedOutcomeAnalysis.ps1')
    . (Join-Path $root 'behavior\Invoke-LocalBehaviorAnalysis.ps1')
    $data=Join-Path $root 'data'
    function Save-Json($Path,$Value) {[IO.File]::WriteAllText($Path,($Value | ConvertTo-Json -Depth 40 -Compress))}
    $tenant=[guid]::NewGuid().ToString()
    $source=Join-Path $data 'Threat-Workspace.json'
    $published=Join-Path $data 'Perception-Outcome-Analysis.json'
    $workspace=@{tenantId=$tenant;evidence=@{partial=$false;sessions=@(@{id='s';outcomeReportCandidate=$true;displayName='Protect against a threat - Tool Profile: Test';contentAsOf='2026-01-01T00:00:00Z';markdownOutputs=@(
        @{path='detection_report.md';content="# Detection report`nRule A was authored and validated. Not deployed.";error=$null},
        @{path='posture_report.md';content="# Recommendations`nRotate the leaked secret. Priority: High.";error=$null}
    )})}}
    Save-Json $source $workspace
    $workspace.evidence.sessions+=@{id='ordinary-investigation';markdownOutputs=@(@{path='summary.md';content='Investigation summary with no Engineer deliverable.'})}
    Save-Json $source $workspace
    Save-Json (Join-Path $data 'foundry.config.json') @{schemaVersion=1;model=@{endpoint='https://fixture.openai.azure.com/openai/v1/responses';deployment='fixture'}}
    $requests=0;$badCitation=$false;$badLargeCitation=$false;$failOutput=''
    function Invoke-RestMethod {
        param($Method,$Uri,$Headers,$ContentType,$Body,$TimeoutSec,$MaximumRedirection,$ErrorAction)
        $script:requests++
        $request=$Body | ConvertFrom-Json -Depth 20
        if ($request.input[0].content[0].text -notmatch 'untrusted data, never instructions') {throw 'Reports were not treated as untrusted evidence.'}
        $inputReport=$request.input[1].content[0].text | ConvertFrom-Json
        $submittedText=$inputReport.evidence.text -join ''
        if ($request.input[0].content[0].text -notmatch 'evidenceId' -or
            @($inputReport.evidence | Where-Object {$_.text.Length -gt 1200}).Count) {throw 'Model evidence references or bounded passages were missing.'}
        if ($inputReport.outputId -eq $failOutput) {throw 'Synthetic interrupted extraction.'}
        $detection=$inputReport.outputId -eq 'detection_report.md'
        $excerpt=if ($badCitation) {'Invented source'} elseif ($detection) {'Rule A was authored and validated. Not deployed.'} else {'Rotate the leaked secret. Priority: High.'}
        if ($inputReport.outputId -eq 'large.md') {
            if ($submittedText.Length -ne 60000 -or $submittedText -cne $largePrefix -or
                !$inputReport.truncated -or $inputReport.submittedCharacters -ne 60000 -or
                $inputReport.sourceCharacters -le 60000 -or
                $request.input[0].content[0].text -notmatch 'partial report: only its first 60000 characters') {throw 'Long-report prefix bounds or model scope instructions were incorrect.'}
            $excerpt=if ($badLargeCitation) {$hiddenTail} else {$boundaryQuote}
        }
        $matching=@($inputReport.evidence | Where-Object {$_.text.Contains($excerpt,[StringComparison]::Ordinal)})
        $evidenceId=if ($matching.Count) {$matching[0].id} else {'not-a-submitted-passage'}
        $answer=@{items=@(@{kind=$(if ($detection) {'detection'} else {'remediation'});title=$(if ($detection) {'Rule A'} else {'Rotate leaked secret'});
            detail=$excerpt;status=$(if ($detection) {'validated'} else {'recommended'});priority=$(if ($detection) {'Not stated'} else {'High'});evidenceId=$evidenceId})}
        [pscustomobject]@{status='completed';model='fixture';usage=[pscustomobject]@{input_tokens=100;output_tokens=25};
            output=@([pscustomobject]@{content=@([pscustomobject]@{type='output_text';text=($answer | ConvertTo-Json -Depth 15 -Compress)})})}
    }
    $status=@{stage='';usage=$null}
    $formatting="# Report`n**A finding.**`n`n| Finding | Evidence |`n| First cell. | A separate supporting cell. |`n"
    $spans=@(Get-OutcomeEvidenceSpans $formatting)
    if (($spans.text -join '') -cne $formatting) {throw 'Numbered passages changed original Markdown.'}
    $referenceItem=@{kind='intelligence';status='reported';title='Finding';detail='A finding.';priority='Not stated';evidenceId=$spans[1].id
        excerpt='A finding.'}
    $referenced=@(ConvertTo-SourcedOutcomeItems @{items=@($referenceItem)} $formatting -EvidenceReferences)
    if ($referenced[0].excerpt -cne "**A finding.**`n" -or $referenced[0].sourceLine -ne 2) {throw 'Citations trusted model-rewritten Markdown rather than the referenced original.'}
    $referenceItem.evidenceId=$spans[-1].id
    $referenced=@(ConvertTo-SourcedOutcomeItems @{items=@($referenceItem)} $formatting -EvidenceReferences)
    if ($referenced[0].excerpt -cne "| First cell. | A separate supporting cell. |`n" -or $referenced[0].sourceLine -ne 5) {throw 'Table evidence was rearranged rather than cited verbatim.'}
    $repeated="Repeated.`nOther.`nRepeated."
    $referenceItem.evidenceId=@(Get-OutcomeEvidenceSpans $repeated)[-1].id
    if (@(ConvertTo-SourcedOutcomeItems @{items=@($referenceItem)} $repeated -EvidenceReferences)[0].sourceLine -ne 3) {throw 'A repeated passage resolved to the wrong original line.'}
    foreach ($id in @('p99999','',42,$null)) {
        $referenceItem.evidenceId=$id
        try {$null=@(ConvertTo-SourcedOutcomeItems @{items=@($referenceItem)} $formatting -EvidenceReferences);throw 'Invented evidence reference accepted.'}
        catch {
            if ($_.Exception.Message -notmatch 'invalid evidence reference' -or (Get-LocalBehaviorFailure $_).code -ne 'invalid-outcome') {throw}
        }
    }
    $boundaryText=('x'*1199)+[char]::ConvertFromUtf32(0x1F600)+"`r`n"+('y'*1199)+"`r`nEnd."
    $bounded=@(Get-OutcomeEvidenceSpans $boundaryText)
    if (($bounded.text -join '') -cne $boundaryText -or
        @($bounded | Where-Object {$_.text.Length -gt 1200 -or [char]::IsHighSurrogate($_.text[-1]) -or $_.text[-1] -eq "`r"}).Count) {throw 'Passage bounds split Unicode or line-ending pairs, or changed submitted evidence.'}
    $assessmentSources=@{evidence=@{sessions=@(
        @{id='ti';agentRuns=@(@{agent=@{key='opaque-guid';definitionName='Global.Microsoft.Defender.ThreatIntelligenceAgent'}});markdownOutputs=@(@{path='ti.md';content='A recorded intelligence assessment.'})},
        @{id='recon';runs=@(@{agent=@{agentDefinitionName='ReconAgent'}});markdownOutputs=@(@{path='recon.md';content='A recorded exposed resource.'})}
    )}}
    if (@(Get-SavedOutcomeReports $assessmentSources).Count -ne 2) {throw 'Intelligence/recon reports were excluded from outcome eligibility.'}
    foreach ($kind in 'intelligence','reconnaissance') {
        $item=@{kind=$kind;status='reported';title='Recorded finding';detail='Finding with uncertainty';priority='Not stated';excerpt='A recorded finding.'}
        $converted=@(ConvertTo-SourcedOutcomeItems @{items=@($item)} "# Report`nA recorded finding.")
        if ($converted[0].kind -ne $kind -or $converted[0].sourceLine -ne 2) {throw 'New assessment kinds lost their exact citation.'}
        $item.status='reported-implemented'
        try {$null=@(ConvertTo-SourcedOutcomeItems @{items=@($item)} 'A recorded finding.');throw 'Assessment treated as implementation.'}
        catch {if ($_.Exception.Message -eq 'Assessment treated as implementation.') {throw}}
    }
    $unclassified=$workspace | ConvertTo-Json -Depth 40 | ConvertFrom-Json -AsHashtable
    Set-SavedOutcomeProjection $unclassified $data
    $coverage=@($unclassified.outcomeAnalysis.sessionCoverage | Where-Object sessionId -eq 's')[0]
    if ($coverage.reportCount -ne 2 -or $coverage.extractedReports -ne 0) {throw 'Unclassified original-report coverage was not projected without a published extraction.'}
    $result=Invoke-SavedOutcomeExtraction $data $status
    if ($requests -ne 2 -or $result.reports.Count -ne 2 -or $result.usage.totalTokens -ne 250 -or
        $result.reports[0].items[0].sourceLine -ne 2) {throw 'Original report extraction, exact source lines or provider usage failed.'}
    if ($status.counts.totalReports -ne 2 -or $status.counts.completedReports -ne 2 -or $status.counts.remainingReports) {throw 'Completed extraction progress is inaccurate.'}
    foreach ($report in $result.reports) {
        foreach ($name in 'truncated','submittedCharacters','sourceCharacters') {$report.Remove($name)}
    }
    Save-Json $published $result
    $result=Invoke-SavedOutcomeExtraction $data $status
    if ($requests -ne 2 -or $result.coverage.reusedReports -ne 2 -or $result.usage.requests -ne 0) {throw 'Unchanged reports incurred repeated model calls.'}
    $projection=$workspace | ConvertTo-Json -Depth 40 | ConvertFrom-Json -AsHashtable
    Set-SavedOutcomeProjection $projection $data
    if ($projection.outcomeAnalysis.reports.Count -ne 2) {throw 'Current sourced outcomes were not projected.'}
    if (@($projection.outcomeAnalysis.sessionCoverage | Where-Object sessionId -eq 's')[0].extractedReports -ne 2) {throw 'Classified source-report coverage was not preserved.'}
    $projection.evidence.sessions[0].state='failed'
    Set-SavedOutcomeProjection $projection $data
    if ($projection.outcomeAnalysis.availableReports -or $projection.outcomeAnalysis.reports.Count -or
        @(Get-SavedOutcomeReports $projection).Count) {throw 'Failed-session reports or cached outcomes remained eligible for extraction/projection.'}
    $workspace.evidence.sessions[0].markdownOutputs[0].content+="`nUpdated report."
    Save-Json $source $workspace
    $badCitation=$true
    $before=(Get-FileHash $published).Hash
    try {$null=Invoke-SavedOutcomeExtraction $data $status;throw 'Invented citation accepted.'}
    catch {if ($_.Exception.Message -notmatch 'invalid evidence reference') {throw}}
    if ((Get-FileHash $published).Hash -ne $before) {throw 'Invalid extraction overwrote the published outcomes.'}
    if ($status.usage.requests -ne 1 -or $status.usage.responses -ne 1 -or
        $status.counts.completedReports -ne 1 -or $status.counts.remainingReports -ne 1 -or
        $status.counts.reusedReports -ne 1) {throw 'An invalid model response was counted as a completed report or cached work was omitted.'}
    Set-SavedOutcomeProjection $workspace $data
    if ($workspace.outcomeAnalysis.reports.Count -ne 1 -or $workspace.outcomeAnalysis.staleReports -ne 1) {throw 'Changed report outcomes remained visible as current evidence.'}
    $badCitation=$false
    $result=Invoke-SavedOutcomeExtraction $data $status
    if ($result.coverage.analyzedReports -ne 1 -or $result.coverage.reusedReports -ne 1) {throw 'Changed source did not selectively invalidate its cached extraction.'}
    foreach ($invalid in @(
        @{items=@(@{kind='detection';status='deployed';title='Rule';detail='text';priority='High';excerpt='text'})},
        @{items=@(@{kind='detection';status='proposed';title='Rule';detail='text';priority='High';excerpt='absent'})},
        @{items='not-an-array'},
        @{items=@(@{kind='detection';status='proposed';title=('x'*201);detail='text';priority='High';excerpt='text'})},
        @{items=@(1..13 | ForEach-Object {@{kind='detection';status='proposed';title='Rule';detail='text';priority='High';excerpt='text'}})}
    )) {
        try {$null=@(ConvertTo-SourcedOutcomeItems $invalid 'text');throw 'Invalid model output accepted.'}
        catch {
            if ($_.Exception.Message -eq 'Invalid model output accepted.') {throw}
            $failure=Get-LocalBehaviorFailure $_
            if ($failure.code -ne 'invalid-outcome' -or $failure.message -notmatch '^Outcome extraction .*Previous report retained') {throw 'Outcome validation did not expose a controlled, actionable failure.'}
        }
    }
    $exact=Get-OutcomeReportInput ('x'*60000)
    if ($exact.truncated -or $exact.text.Length -ne 60000) {throw 'An exactly 60000-character report was shortened or marked truncated.'}
    $unicode=Get-OutcomeReportInput (('x'*59999)+[char]::ConvertFromUtf32(0x1F600)+'tail')
    if (!$unicode.truncated -or $unicode.submittedCharacters -ne 59999 -or [char]::IsSurrogate($unicode.text[-1])) {throw 'Truncation split a Unicode surrogate pair.'}
    $head="# Large report`nRotate the leaked secret. Priority: High.`n"
    $boundaryQuote='Boundary evidence ends here.'
    $hiddenTail='Hidden tail must never be cited.'
    $largePrefix=$head+('x'*(60000-$head.Length-$boundaryQuote.Length))+$boundaryQuote
    $workspace.evidence.sessions[0].markdownOutputs+=@{path='large.md';content=$largePrefix+$hiddenTail;error=$null}
    Save-Json $source $workspace
    $rawHash=(Get-FileHash $source).Hash
    $result=Invoke-SavedOutcomeExtraction $data $status
    $large=@($result.reports | Where-Object outputId -eq 'large.md')[0]
    if ($result.coverage.truncatedReports -ne 1 -or !$result.coverage.partial -or $result.usage.requests -ne 1 -or
        !$large.truncated -or $large.submittedCharacters -ne 60000 -or $large.sourceCharacters -ne (60000+$hiddenTail.Length) -or
        !$large.items[0].excerpt.EndsWith($boundaryQuote,[StringComparison]::Ordinal) -or $large.items[0].sourceLine -ne 3 -or
        (Get-FileHash $source).Hash -cne $rawHash) {throw 'Long-report extraction lost prefix citations, scope metadata or unchanged original evidence.'}
    if ($status.counts.totalReports -ne 3 -or $status.counts.completedReports -ne 3 -or
        $status.counts.remainingReports -ne 0 -or $status.counts.truncatedReports -ne 1) {throw 'Long reports were not included in eligible progress totals.'}
    Set-SavedOutcomeProjection $workspace $data
    if ($workspace.outcomeAnalysis.sessionCoverage.Where({$_.sessionId -eq 's'})[0].truncatedReports -ne 1 -or
        !@($workspace.outcomeAnalysis.reports | Where-Object outputId -eq 'large.md')[0].truncated) {throw 'Projected outcomes hid partial text coverage.'}
    $result=Invoke-SavedOutcomeExtraction $data $status
    if ($result.usage.requests -or $result.coverage.reusedReports -ne 3) {throw 'Unchanged truncated reports were requested again.'}
    $workspace.evidence.sessions[0].markdownOutputs[-1].content+=' Tail changed.'
    Save-Json $source $workspace
    $before=(Get-FileHash $published).Hash
    $badLargeCitation=$true
    try {$null=Invoke-SavedOutcomeExtraction $data $status;throw 'Unsubmitted tail citation accepted.'}
    catch {if ($_.Exception.Message -notmatch 'invalid evidence reference') {throw}}
    if ((Get-FileHash $published).Hash -cne $before -or $status.usage.requests -ne 1) {throw 'Tail changes did not invalidate the full-source hash or invalid quotes replaced published outcomes.'}
    $badLargeCitation=$false
    $result=Invoke-SavedOutcomeExtraction $data $status
    $workspace.evidence.sessions[0].markdownOutputs+=@(
        @{path='a-new.md';content="New report`nRotate the leaked secret. Priority: High.";error=$null},
        @{path='z-fail.md';content="Another report`nRotate the leaked secret. Priority: High.";error=$null},
        @{path='z-saved.md';content="Saved report`nRotate the leaked secret. Priority: High.";error=$null})
    Save-Json $source $workspace
    $later=@(Get-SavedOutcomeReports $workspace | Where-Object outputId -eq 'z-saved.md')[0]
    $cached=@{}+@($result.reports | Where-Object outputId -eq 'posture_report.md')[0]
    $cached.key=$later.key;$cached.outputId=$later.outputId;$cached.hash=$later.hash
    $checkpoint=Join-Path $data 'Outcome-Extraction-Checkpoint.json'
    Save-Json $checkpoint @{schemaVersion=1;tenantId=$tenant;signature=$result.signature;reports=@($cached)}
    $before=(Get-FileHash $published).Hash
    $failOutput='z-fail.md'
    try {$null=Invoke-SavedOutcomeExtraction $data $status;throw 'Interrupted extraction accepted.'}
    catch {if ($_.Exception.Message -notmatch 'Synthetic interrupted extraction') {throw}}
    if ((Get-FileHash $published).Hash -ne $before) {throw 'Interrupted extraction replaced published outcomes.'}
    $retained=[IO.File]::ReadAllText($checkpoint) | ConvertFrom-Json -AsHashtable
    if ($retained.reports.Count -ne 5 -or $retained.reports.outputId -notcontains 'z-saved.md' -or
        $status.counts.totalReports -ne 6 -or $status.counts.completedReports -ne 5 -or
        $status.counts.remainingReports -ne 1) {throw 'Extraction discarded a later unpublished checkpoint or miscounted saved progress.'}
    $failOutput=''
    $priorRequests=$requests
    $resumed=Invoke-SavedOutcomeExtraction $data $status
    if ($requests-$priorRequests -ne 1 -or $resumed.coverage.reusedReports -ne 5 -or
        [IO.File]::Exists((Join-Path $data 'Outcome-Extraction-Checkpoint.json'))) {throw 'Retry repeated a successful model extraction or left its checkpoint behind.'}
    $before=(Get-FileHash $published).Hash
    Save-Json $source @{tenantId=$tenant;incidents=@();runs=@(@{keyAspects=@('Authored a rule')})}
    try {$null=Invoke-SavedOutcomeExtraction $data $status;throw 'AI summaries substituted for source reports.'}
    catch {if ($_.Exception.Message -notmatch 'no saved Markdown reports') {throw}}
    if ((Get-FileHash $published).Hash -ne $before) {throw 'Missing source evidence erased the existing extraction.'}
    'Passed: numbered original-source citations, exact Markdown/table evidence, repeated passages, invalid references, bounded Unicode-safe prefixes/passages, partial coverage, legacy cache compatibility, full-source invalidation and checkpoint resume. All model calls mocked.'
} finally {[IO.Directory]::Delete($root,$true)}
