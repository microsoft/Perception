# Perception Operationalization Dashboard

Measure agent effectiveness, identify untapped value, and operationalize emerging threat readiness.

**[Download the standalone Windows dashboard v0.1.1 (ZIP)](https://github.com/microsoft/Perception/releases/download/perception-dashboard-v0.1.1/perception-dashboard-v0.1.1.zip)** · [View the GitHub release](https://github.com/microsoft/Perception/releases/tag/perception-dashboard-v0.1.1)

Select **Extract All**, open `v01`, and follow step 1 below. You do not need the full repository or the **Source code** archives.

**Installing on a server or VM?** Follow the [Windows Server and Windows VM deployment guide](./WINDOWS-DEPLOYMENT.md) instead of the workstation quick start.

## First-time setup on Windows

| What you want to do | Steps |
| --- | --- |
| Preview the empty dashboard without signing in | Step 1 only |
| Collect data using an approved registration and credentials | Step 1, then steps 4 and 5 |
| Collect data without an existing registration | Analyst: step 1. Entra administrator: steps 2 and 3. Analyst: steps 4 and 5. |

Use a trusted, single-user Windows workstation with a browser and
[PowerShell 7.2 or newer](https://learn.microsoft.com/powershell/scripting/install/installing-powershell-on-windows).
The interface is already built. **You do not need Node.js, npm, Azure CLI or a
Foundry model to start the dashboard or collect data.**

### 1. Start the dashboard (analyst)

In File Explorer, find the folder for your download:

| What you have | Folder to open |
| --- | --- |
| Git checkout | From the repository root, open `dashboards\perception-operationalization`. |
| GitHub **Code > Download ZIP** | Select **Extract All**, open the extracted repository folder (for example, `Perception-main`), then open `dashboards\perception-operationalization`. |
| Standalone customer ZIP | Select **Extract All**, then open `v01`. |

Keep the whole folder together in a private, writable location. You should see
both `Start-App.ps1` and the `dist` folder. Do not open `index.html` directly.

1. In that folder, click the File Explorer address bar, type `pwsh` and press
   **Enter**. This opens PowerShell 7 in the correct folder.
2. Run the following command and **leave PowerShell open**:

   ```powershell
   .\Start-App.ps1
   ```

3. If the browser does not open, visit [the dashboard](http://127.0.0.1:8766/)
   on the same computer.

**What you should see:** A new workspace opens **Data & Settings > Workspace data**.
The collection button stays disabled until you save a registration. If you see
**Work & Outcomes**, open **Data & Settings** to check the existing workspace.

To collect data you need a work account with access to both Defender and
Perception. If your administrator has supplied the **tenant ID**, **client ID**
and **client secret value** for an approved registration, [skip to step 4](#4-save-the-workspace-analyst).
Otherwise, send steps 2 and 3 to your Entra administrator.

### 2. Configure Microsoft Entra access (administrator)

Use an approved registration if available. The app does not provision access.

1. In the [Microsoft Entra admin center](https://entra.microsoft.com/), select
   the directory that owns the evidence. Go to **Entra ID > App registrations**.
2. Open the approved app, or select **New registration**, enter a name such as
   `Perception Operationalization Dashboard`, choose **Accounts in this organizational
   directory only**, and select **Register**.
3. Under **Authentication**, choose **Add a platform > Web** or edit the
   existing **Web** platform. Add `http://localhost:8766/auth/callback` as
   the redirect URI and save. This is where Microsoft returns the analyst
   after sign-in. **Do not enter the dashboard address here.** For a custom
   port, use the exact URI shown in **Workspace data**.
4. Under **API permissions > Add a permission > Microsoft Graph > Delegated
   permissions**, select `SecurityIncident.Read.All` and `Perception.Read.All`.
   Select **Add permissions**. Have an authorized administrator review and
   grant the required tenant consent. Confirm both permissions are granted
   before collecting. The signed-in analyst also needs access to both services.
5. From **Overview**, record **Directory (tenant) ID** and **Application
   (client) ID**. Do not use the Object ID.

### 3. Provide the credentials (registration owner)

1. If a new secret is needed, open **Certificates & secrets > Client secrets >
   New client secret**. Set an approved expiry and select **Add**.
2. Copy the **Value** immediately. It is shown only once. The **Secret ID**
   cannot be used to sign in.
3. Provide the analyst with both IDs from step 2 and the secret value through
   an approved secure channel. Never put the secret in a command, screenshot,
   support message or repository.

### 4. Save the workspace (analyst)

In the local dashboard, open **Data & Settings > Workspace data**. Expand
**Existing collection sign-in registration** and fill in all three fields:

| Dashboard field | What to enter |
| --- | --- |
| Workspace tenant ID | Directory (tenant) ID |
| Application (client) ID | Application (client) ID |
| Client secret | The application secret value |

Check the tenant ID, then select **Save securely**. Decline browser password
saving. Windows encrypts the secret for your user account; no secret file
is required. Other processes running as that user can also use DPAPI.

**What you should see:** **Collect / refresh data** becomes available. An empty
dashboard is still expected. Saving binds the workspace to this tenant but
does not sign you in or fetch data. For another tenant, use `-DataDirectory`
with a separate empty folder.

<details>
<summary>Optional: replace a secret or use an existing secret file</summary>

The encrypted file is under `%LOCALAPPDATA%\PerceptionAgentInsights\Credentials`.
Settings store only a reference. Use **Replace secret** for rotation or after
changing Windows accounts or machines. **Remove secret** deletes the local
copy and disables collection. Neither action revokes the credential in Entra.

**Advanced: use an existing secret file** retains compatibility with a restricted
local plain-text file. Choose **Use file path instead**, enter the absolute path
and select **Save registration settings**. Never paste the value into the path.
To migrate, choose **Use Windows encryption instead** and enter the value again.
The original file is not deleted. Saving a file path replaces the encrypted copy.

</details>

### 5. Collect and verify the first snapshot (analyst)

1. Leave **Refresh scope** at **Since last successful pull**. For the first
   pull, **Modified within (days)** defaults to 7. Choose 1-7 days for both
   sources. An older incident updated yesterday is eligible.
2. Select **Collect / refresh data** and complete Microsoft sign-in with the
   authorized account in the workspace tenant. Keep the app running.
3. Open **Data & Settings > Collection health**. Verify that **both Defender
   and Perception** finished successfully. If either is partial, review the
   affected source and select **Retry** after resolving the problem. A snapshot
   date alone does not confirm that both sources finished.
4. Open **Work & Outcomes > Defender comparison**. If there are matches, select
   one to inspect **Perception outcome**. An empty comparison does not mean
   collection failed: the saved evidence must link to the same incident.

### Stop, restart and refresh

When collection is idle, press **Ctrl+C** in PowerShell to stop the dashboard.
To reopen the same workspace, repeat step 1 from the same folder under the
same Windows account. If you specified `-DataDirectory`, use the same path.

**Refresh** uses the saved registration and scope, not unsaved edits.
Use **Since last successful pull** for changes or
**Recollect time window** to reread the selected interval. **Reload saved data**
works offline.

### Review emerging threats

Open **Emerging Threat Readiness** after collection. Choose **Saved threats**
or search by name, article title or CVE. Suggestions come from saved titles
and profiles, ranked by sessions with reports, not risk. Full CVEs match
exactly. Check the matching sessions: overlapping names can group unrelated runs.

- **Prepare** records ten tenant-wide checks. Assess user laptops and desktops
  separately from servers, with their own status and evidence. Review shielding
  eligibility, approvals, exclusions, rollback and patch ownership. Mark a control verified only
  with an evidence reference. Each card links to a Microsoft portal and guidance
  in new tabs. Check the signed-in tenant, permissions and licensing. Opening a
  link does not change the assessment. Expand **Review details** for the
  endpoint and shielding checklists.
- **Respond** shows the first 72 hours. The detection target is 1–6 hours after
  publication, overlapping with **Fix or shield** (4–24 hours).
  **All Markdown** opens saved reports without a model. **Formatted** displays
  Markdown tables, lists and JSON fields locally. **Source** shows the original
  text. Section links scroll within the report. Shared reports open locally
  only for an exact match in the same session. Recognized Defender paths and
  web links open in a new tab on request. Review destinations carefully.
  Embedded images and executable HTML remain disabled.
  For phase mapping, optionally approve **AI extraction from
  original reports** under **Work & Outcomes > Intake to outcome map**.
  **View reports** opens sources for a phase. **Find affected assets** and
  **Validate exposure** share Recon reports. Review each asset's reachability;
  the Recon session count is not a count of verified assets. A report can support multiple
  phases; findings do not establish individual authorship or verified protection.
- **Fix or shield** in Respond records patch availability and shielding plan status.
  It shares publication time and two verified milestones with Measure: temporary
  shielding and permanent remediation. Each needs its own evidence reference.
  The original combined time to protection stays separate. Opening a link or
  recording approval does not apply a shield or change Defender settings.
- **Measure** calculates eight readiness measures from analyst-entered UTC times,
  counts and hunt status. Leave unavailable inputs blank.
- **Decisions & gaps** records an owner, deadline, decision, residual risk
  and verification reference for each phase.

Choose **Save local review** before leaving. Reviews are stored in this browser
for the current address, port, tenant and section, and (except Prepare) the
search term. They are not shared or included in workspace backups. Clearing
site data removes them. Use non-sensitive references, not evidence or secrets.

### Optional: connect a Foundry model

Skip this section for collection and comparison. Approved analysis can send
saved evidence to the configured deployment and may incur charges.

1. Install [Azure CLI](https://learn.microsoft.com/cli/azure/install-azure-cli-windows)
   and confirm your account can use the approved deployment.
2. Open **Data & Settings > Foundry AI settings**. Enter the full
   inference endpoint and deployment name supplied by your administrator.
   Match **API format** (Responses or Chat completions), **Entra token audience**
   and, if needed, **Model tenant ID** to that deployment.
3. Select **Save Foundry settings**, then **Sign in to model** in the same panel.
   This sign-in is separate from collection.
4. Open **Agent Behavior Analysis > Agent execution and output review** or the
   extraction panel in **Work & Outcomes**. Review the task and approve only that run. Saving
   settings and signing in do not start analysis.

### Troubleshooting

| Symptom | What to check |
| --- | --- |
| Script will not start | Check `$PSVersionTable.PSVersion` and confirm `Start-App.ps1` is in the current folder. If policy blocks scripts, ask IT to approve the package. |
| Port 8766 is in use | Start with `.\Start-App.ps1 -Port 8767`, open `http://127.0.0.1:8767/` and verify the Web callback shown in the form. |
| Registration will not save | Check both GUIDs and Windows profile access. In file mode, verify the full path and read permissions. |
| Redirect mismatch or invalid client | Compare the displayed callback with the **Web** registration. Check the client ID, expiry and that you used the Value, not the Secret ID. |
| Consent prompt or HTTP 403 | Ask the administrator to verify the tenant, delegated permissions, consent and analyst access. |
| Partial or failed collection | Select **Retry** and sign in with the same account. Retry uses saved settings, not unsaved edits. If the failure persists, record the source, error code and request ID for support. |
| No comparisons after a complete pull | Check the modification window and filters. A triage alert must match an exact saved alert ID with a unique parent incident. |
| Model sign-in fails | Check `az version`, the model tenant, token audience and deployment access. Graph consent does not grant model access. |

The app is read-only against the source services; collection saves sensitive
evidence locally. Use only a trusted, single-user workstation. Do not expose,
tunnel or proxy the listener. This is a preview using the documented supported
Graph payloads, not an assurance of full conversation/tool visibility.

## Cleanup

Stop collection, remove the stored secret in Data & Settings and press Ctrl+C.
Have the registration owner revoke dedicated credentials and unneeded grants.
Remove saved evidence and browser reviews in accordance with retention policy.

## Sharing and rebuilding

Share only the original clean release. After use, `data\` contains tenant evidence,
checkpoints and local settings and must not be forwarded. Never distribute
`node_modules\`, credentials, sign-in caches, logs, or private developer backups.
The `.gitignore` is not a packaging tool. Create another clean copy for a different
customer, rather than copying a populated workspace.

Sources, npm lockfile, build configuration, tests and built `dist\` are included.
To rebuild, install a Node.js release supported by Vite 7 and run `npm ci` followed
by `npm run build`. Run `node --test .\tests\*.Tests.js` and each
`tests\*.Tests.ps1` script in its own PowerShell 7 process. Tests use synthetic
fixtures/mocked authentication and model calls, not your tenant. Stop the local
server before rebuilding because it caches frontend assets at startup.

## Startup and collection reference

Without `-Port`, startup defaults to `http://127.0.0.1:8766/`. The default evidence file is `data\Threat-Workspace.json` relative to the folder containing `Start-App.ps1`. First-time setup is available in **Workspace data** without a command-line initializer. Optional migration from your own approved legacy reports is available with `.\Import-WorkspaceSnapshot.ps1 -SourceDirectory '<your-snapshot-folder>'`; it refuses to overwrite an existing snapshot. Use `-DataDirectory` to select another single-tenant snapshot directory, `-NoOpen` to skip opening the browser, or `-Port` to choose a different port. Stop with Ctrl+C. Use only on a trusted, single-user workstation; do not tunnel or proxy the listener.

The header is text-only. The browser favicon uses `assets\perception-logo.png`.

### Refresh incidents, expanded alerts, and comparisons

Open **Data & Settings > Workspace data** to:

1. Configure the **existing** web registration using Windows encryption or an existing file under Advanced. Register `http://localhost:8766/auth/callback` as a Web redirect, adjusting the port if necessary. Saving these settings does not sign in or collect evidence.
2. Select **Since last successful pull** (the default) or **Recollect time window**, and a lookback of 1-7 days (default 7).
3. Select **Collect / refresh data** and complete the established Microsoft web sign-in. One background collector handles both Defender and Perception; successful publication refreshes the dashboard automatically.

Both sources use last modification, not creation: `lastUpdateDateTime` for Defender and `lastModifiedDateTime` for Perception. Since last successful pull uses eligible cursor overlap within the selected lookback. Recollect time window rereads that window. Older saved evidence stays available.
Perception processes the first page with a valid modification time strictly before the cutoff, then stops listing. Equal timestamps remain eligible; missing timestamps do not trigger the cutoff. This assumes newest-first order, which Graph does not guarantee: a later out-of-order page could be missed. All-history backfill and historical content probes are disabled.
**Reload saved data**, in that same control, is strictly offline. It rereads existing collector output and rebuilds exact incident-ID joins and comparisons from the saved inputs/reports without sign-in, API calls or evidence publication. Registration IDs, protected-file path and chosen options persist in `data\collection.config.json`; tokens and secret contents do not. Existing startup web-registration arguments override the saved registration for that process. Merely configuring the server no longer starts sign-in.

`collection\Update-ThreatWorkspace.ps1` is the only evidence-collection entry point. Its two internal Graph readers share the existing delegated web sign-in. Collection requests `offline_access` so the worker can renew its access token before expiry during long backfills. Access and refresh tokens stay in memory only and are disposed when the worker finishes; neither is saved in settings or checkpoints. Both readers retry an HTTP 401 once with renewed credentials. Renewal retries transient transport/HTTP failures at most three times; failures report the HTTP/AADSTS code or exception type and source location without exposing token, secret or raw provider-error text. Another explicit sign-in may be required to resume the saved checkpoint.

Perception collection runs **before Defender**, saving sessions and files without needing a Defender inventory. A recoverable request/sign-in failure in either source does not block the other source. If one succeeds, the available evidence publishes with explicit per-source `collectionCoverage` and `collectionComplete = false`; a failed Defender refresh retains previously saved Defender rows instead of publishing a truncated inventory. Local joins use those saved rows with source-age/incomplete-coverage caveats. If both sources fail, the previous snapshot is retained and completed checkpoint files remain on disk. Provenance, malformed responses and unexpected non-request errors still fail closed.

Perception request failures include validated session/request GUIDs and a sanitized Graph error code when available, never the raw error message or credentials. HTTP 403 is not treated as an expired token or a successfully checked session; it stops that source with partial coverage. A retry with renewed sign-in resumes the same saved work and exposes those diagnostics if access is still denied.

Failed Perception sessions retain **listing metadata only** (identity, title, failed status and modification time). Their detail/input/agent-run/output requests are skipped, and their reports are excluded from AI outcome extraction and the outcome map's recorded deliverables. The saved listing is their checkpoint, so retry does not create or download per-session payloads. Previously downloaded failed-session checkpoints remain on disk until the collection completes, but are not reused as outcome evidence. Successful sessions with mixed agent-run results are still collected fully.

For **other Perception sessions in the selected scope**, independent of Defender links or workflow titles, collection saves:

- The complete supported Graph session record under `evidence.sessions[].session`, without a field-limiting select on the detail request.
- All session inputs, full agent-run metadata (`agentRuns`), and output metadata.
- Every output's complete bytes, base64-encoded under `outputContents` with its opaque output ID and content type. Output IDs are never decoded into local paths.
- Readable UTF-8 Markdown/text under `markdownOutputs`, including reports served as `application/octet-stream`. Binary/non-UTF-8 files retain their complete bytes and an explicit text-unavailability reason.

The local join matches `defenderIncidentId` directly or resolves `defenderTriageAlertId` through an exact, case-sensitive saved alert ID with a unique parent incident. Duplicate links produce one comparison per session and incident. Defender comparison shows the matched alert IDs and any recorded TriageAgent run IDs in its rationale; the link itself does not establish a verdict. Unmatched or ambiguous alerts do not create links. Startup, offline reload and collection use the same join, without additional Graph or model requests.

Each successful session-detail, input, agent-run, output-metadata and output-content phase is checkpointed. Retry resumes missing phases instead of downloading completed work again. Complete published payloads with unchanged listing timestamps are reused; **Recollect time window** explicitly bypasses that cross-pull reuse. Legacy checkpoints missing the fuller payload are upgraded, not treated as complete. Previously saved raw sessions/reports are retained as historical even if absent from the current listing. Consumers never repair gaps by querying APIs themselves. The workspace API omits raw evidence payloads.

Defender also checkpoints **every validated page** under `defender-page-N.json`, not just the finished baseline. `collection-request.json` pins the collection window across retries; each page is checked against its tenant, time interval, query and continuation chain before reuse. Retrying fetches only missing Defender pages and Perception phases. A source's failed cursor does not advance; Perception's cursor advances only after both sources complete, keeping partial collection bound to the same resumable checkpoint. Checkpoints are removed only after complete collection, never after a partial publication.

The supported Graph session payload is **not a full conversation transcript**. Session details and agent-run metadata are collected, but conversation messages are unavailable through the verified Graph APIs. This is recorded as `evidence.coverage.runMessagesCollected = false` and on each session. Normalized run entries have empty message arrays marked truncated/unavailable; they cannot produce transcript-based behavioral profiles. Session names, statuses, summaries and old behavior scores must not be presented as run-message evidence. Any future transcript capability belongs in this collector, not another script, view or sign-in flow.

To inspect an interrupted collection in the interactive dashboard, pass `-DisplayCheckpoint <checkpoint-directory>` for the same tenant and account as the workspace. **Reload saved data** rereads that checkpoint and the local snapshot. Without a selected checkpoint it rereads the published snapshot only. Neither path requests tokens, looks up missing links online or overwrites the incident inventory.

Retry resumes eligible checkpoints only; expired or incompatible windows start fresh.

After a failed or partial collection, choose **Retry** and sign in with the same account. Retry repeats normal collection using the saved registration and scope, not unsaved form edits. It reuses eligible checkpoints and starts a current window if the old checkpoint has expired. It does not switch to status-filtered discovery.

If Graph rejects a session-list continuation with HTTP 400, the collector re-reads the preceding page once, whether it was loaded from disk or downloaded in the current run. It follows the returned continuation only if the session IDs still match in order and the destination is valid. If the check fails, keep the checkpoint and use the reported page and request ID for support.

If Graph rejects a Perception list page with HTTP 400 during combined sync, the collector stops that pagination chain but still processes the sessions already listed. A 400 fetching session details, inputs, agent runs or outputs leaves that session incomplete; it does not erase its earlier evidence or completed checkpoint phases. Completed Defender data and saved sources can publish with **partial** Perception coverage, including the rejected operation. Authentication/request failures are isolated by source as described above; provenance and unexpected non-request errors still stop publication.

Combined sync requests `openid` and uses Microsoft's UserInfo endpoint to bind resumable work to the signed-in account. If that lookup fails, collection does not start.

For scripted startup, `-RefreshThreatData` still starts the same collector with the same web authentication; it is not a second collection implementation. Without that flag startup remains offline. `-DashboardSync` is retained for compatibility and does not start collection.

After web sign-in, collection runs in a background worker. The dashboard and workspace API continue serving the previous snapshot on port 8766. **Workspace data** and `/api/refresh-status` show progress, explicit renewal diagnostics and final source coverage. Failed collection of both sources does not replace the previous snapshot; single-source success can publish a clearly marked partial snapshot. Online publication shows the new canonical snapshot.

During sync, **listed** is the number of sessions discovered; collection progress counts sessions processed, including completed payloads reused from disk and failed sessions retained as metadata only. Progress separately counts failed sessions skipped; evidence coverage distinguishes these from fully verified payloads. Intentional metadata-only exclusions do not mark the overall collection incomplete. Joining is a subsequent local-only stage, not another session-checking API pass. To retry online explicitly, restart with `-RefreshThreatData` and the same account, registration, data directory and day window. Protect checkpoint directories like the snapshot: they contain incident and session evidence.


For scripted collection use `-RefreshThreatData` with the existing web registration. Delegated permissions are `SecurityIncident.Read.All` and `Perception.Read.All`. Select `-Days` from 1 to 7. Collection is read-only against Graph.


Defender updates replace saved rows by incident ID. The update query does not report hard deletions. A partial refresh retains prior evidence and reports incomplete coverage.

## Views

The former `-RefreshPerception` and `-SavePerceptionLinks` paths are explicitly rejected. There is no independent Graph PowerShell, Azure CLI/device-code or legacy Perception collector. Authentication probes only exchange tokens and account identity; they do not fetch session evidence.

The navigation contains **Work & Outcomes**, **Agent Behavior Analysis**, [Emerging Threat Readiness](#review-emerging-threats) and **Data & Settings**. On smaller screens the same icon-and-label links appear above the content.

- **Work & Outcomes:** use **Defender comparison** to inspect linked sessions with saved comparisons and compare status, severity, classification, and determination side by side. A recorded verdict is not evidence that remediation succeeded.

In Defender comparison, a triage-linked session shows the value under the saved
Markdown report's **Alert Classification** heading. **True Positive** and
**False Positive** are alert-level outcomes, not verdicts on the parent incident.
An explicit **Not set** is distinct from a missing report.
The comparison result row and the selected record's **Perception outcome**
show the alert classification directly, separate from the incident comparison verdict.
The comparison summary counts unique triage-linked alerts after filtering,
not sessions or incidents. Missing, unset or conflicting conclusions count
under **No conclusion** unless an otherwise unclassified alert has a single
uncontested classification in another matching report. Benign positives are shown separately when present.

- **Agent Behavior Analysis:** opens with **Off-track review**, separating free execution checks from optional AI report alignment. Its Sankey is **agent → execution check → session report assessment** and scales to the available page width without internal scrolling. The run queue also avoids a nested scrollbar on narrow screens; normal page scrolling and run pagination remain available. Band widths count agent runs, not unique findings: a report assessment is session-level context shared across participating agents, never proof of individual authorship. Filter by agent or assessment and select a path to inspect a contributing run, signals, gaps and exact report citations. **Previous topic / profile analyses** preserves the former themes/baseline view. Opening, collecting or reloading never starts AI.

Execution signals include failed runs, repeated agent executions (not proven loops), completed fully collected sessions with no recorded outputs (session-level only), and durations above both 30 seconds and three times the median of at least five **earlier** successful runs of the same agent and title-derived workflow. Unknown role expectations and missing dates/durations/baselines are evidence gaps, not clean results. These checks do not infer missing agents or hidden actions. Raw `agent.definitionName` identifies agents; the legacy key is only a fallback, so existing saved raw metadata works without recollection.

The Sankey's middle column shares one node per execution category across agents, rather than repeating the same label for each agent. Gray means limited evidence, amber means a signal to review, and green means no signal observed. Limited evidence is not a negative behavior verdict. Aggregated bands retain run counts and open a contributing run; they do not prove an individual agent caused a session-level report finding. Previous topic/profile charts retain their separate per-agent topics.

**Agent execution and output review** is collapsed by default; expand it to access model sign-in, analysis tasks and consent controls. **Review report alignment with task and roles** is the default AI task. It reads only saved non-failed sessions in `Threat-Workspace.json`. The title is a task proxy, not full user instructions; configured role expectations are not retrieved system prompts. Up to ten readable reports contribute beginning/section/tail snippets, at most 7,000 excerpt characters and 14,000 actual serialized payload characters per request, plus fixed review instructions. Coverage is explicitly sampled. Verdicts are potential report deviation (requiring exact supporting quotes), no deviation observed in reviewed excerpts, or insufficient evidence. No verdict establishes appropriate intermediate behavior, tool use or verified implementation without traces.

Explicit consent starts at most **50 changed-session requests per invocation**, one request per session, up to 1,200 output tokens each and no automatic retries/deeper pass. Character limits are not guaranteed token estimates; provider usage is shown. Unchanged source hashes reuse validated reviews for the same endpoint/deployment/review version; altered sources are hidden until reviewed again. Results save separately to `Perception-Agent-Review.json`; successful responses checkpoint in `Agent-Review-Checkpoint.json` for an explicitly approved retry. Invalid responses/citations fail without replacing the published review. Deferred sessions remain insufficient/unreviewed. Protect these files like the evidence. Neither selected topic/profile reports nor outcome-map coverage are replaced.

An interrupted alignment review shows saved/total/remaining session counts separately from request attempts and responses. **Retry report alignment** requires fresh model-use consent and reuses validated unchanged reviews; only missing or changed sessions for the configured model are requested. Saved checkpoint availability remains visible after a server restart or model sign-in. Safe failure details distinguish HTTP authentication/access errors, rate limits, service failures, timeouts and invalid responses without exposing provider response bodies or credentials. If HTTP 401 is reported, use **Sign in to model**, then approve and retry. A failed operation does not replace the published review.

**Analyze newly collected reports and content** remains available. It reads only the current local `Threat-Workspace.json`, excludes failed sessions and sessions without readable reports or successful-run messages, and requires explicit model-use consent. Reports and supporting metadata produce session content themes/findings, not agent execution baselines or transcript-based behavior. The existing content pipeline limits each session packet to 6,000 characters and marks truncation explicitly. Content results save to `Perception-Agent-Behavior-Analysis.json`/`.html`; historical agent profiles remain separately preserved. Startup and offline reload select the most recently saved topic/profile analysis unless `-BehaviorReportPath` explicitly pins a report. **Deeper analysis of saved agent profiles** remains a separate task and never substitutes old findings for new reports.

**Work & Outcomes** opens with **Intake to outcome map** first by default; incident-specific links still open their comparisons. The full graph scales to the available viewport height without an internal vertical scrollbar. Narrow screens retain horizontal panning. Threat-led categories use explicitly named profile types (for example Activity, Actor, Tool, OSINT or Vulnerability) from saved session titles, with the full named target retained in path details. They are not inferred Defender tactics; linked incident categories remain separate. Unknown types remain unrecorded.

Map coverage is independent of the selected Agent Behavior analysis. Its dedicated `outcomeMapRuns` projection combines saved collector run metadata with separately preserved agent-profile sources, deduplicated by session/run identity. Current collector metadata wins overlapping identities without carrying old AI findings forward as new outcomes. Historical-only paths and summaries retain their provenance. Changing between content analysis and historical profiles does not replace the map population. This does not restore sessions absent from all currently saved sources or infer workflow labels for unclassified sessions.

Recorded outcomes include intelligence assessments, reconnaissance findings, Detection Authoring proposals and Posture Prioritization recommendations when the saved run analysis explicitly describes a recorded output. Use the **Recorded outcome** filter to inspect each kind. Assessments/reconnaissance require a completed run (when its state is recorded) and explicit report production or concrete findings, not simply agent participation, planned work or retrieval activity. These remain clearly labeled saved/historical **AI summaries**, including failure and incomplete-evidence caveats; they are not original artifacts or independently verified findings/implementation. Analysis-only sessions absent from the current session catalog retain their provenance. No additional collection or model call is made.

The final Sankey column is **Outcome / evidence coverage**. It no longer groups all missing results under "No outcome retained": paths distinguish original reports not saved, reports saved but not classified, partial/complete report classification, classification from truncated text, running sessions without saved outputs, failed metadata-only sessions, and collected sessions with no readable output. The **Evidence coverage** filter and path details expose saved report counts, classified counts, long reports, truncated extractions and collection timestamps independently of any recorded outcome. These are snapshot states, not live status. Older summaries may describe an outcome while original-report coverage remains unavailable. Coverage never creates an outcome, and failed sessions do not expose retained outputs.

### Operational Value

**Work & Outcomes → Operational Value** builds an evidence-labeled report from the loaded snapshot, current published original-report extractions, saved agent-run metadata and recorded Defender comparisons. Opening it makes no model request. The extraction controls reuse the existing consent-gated workflow; checkpoint-only results are progress, not published outcomes. Successful extraction publication refreshes the tab through the existing analysis status polling.

The report retains the overview's recorded output-claim count but omits the Outcome verification section, its lifecycle/risk cards, reported-change details and source-claim inspector. Saved extraction data is unchanged. Counts describe extracted records, not unique threats/assets or independent verification, and multiple incident links do not multiply a session's report claims.

Successful agent-run elapsed time is reported as a median with duration coverage, not analyst effort avoided or end-to-end investigation time. The report omits the efficiency/consumption tables and workspace AI token usage. Estimated analyst time saved, its workflow chart and editable assumptions remain available; they do not establish financial savings or verified risk reduction.

The overview shows **Response readiness — Unknown**, not a universal time-to-action figure. **Response readiness and timing** separates three stages, all currently **Unknown**: intake to decision-ready evidence (usable findings and a recommended action meeting agreed readiness criteria); decision delay (queueing, ownership and approval); and execution time (approved decision to completed, verified action, including external systems). Report generation alone does not prove readiness. Like-for-like comparisons require similar workflows, threat type/severity and tag/policy groups, using context recorded at the time of each case rather than current mutable tags. No timing comparison or tag-based grouping is calculated without that evidence. Estimated capacity hours and agent-run durations are not converted into hours of faster response or verified risk reduction.

An accessible **Accumulated estimated capacity by workflow** time chart beneath the overview replaces the conceptual readiness pathway. Each specialist workflow has its own cumulative line, distinguished by color and line pattern, and a legend showing its dated hours and any undated hours/packages. It plots daily cumulative net analyst hours by recorded successful completion date (UTC), using the same current assumptions and eligible specialist packages as the capacity total. A specialist is credited once per completed session on its earliest dated successful completion; retries and whole-threat summaries do not multiply value. Native `completedDateTime` and normalized `completedAt` metadata are safely projected to the UI without exposing raw evidence or invalidating AI report-review caches. Missing/invalid completions, completions before creation, and timestamps without a timezone remain undated; creation plus duration and report/collection dates are never substituted. Workflows with only undated packages appear in the legend but are not plotted as zero-valued lines. The chart separately reconciles dated and undated hours/packages across workflows against the overall estimate and offers an inspectable daily table broken down by workflow. Negative component estimates reduce the corresponding workflow's cumulative curve. Dates use actual calendar spacing, with a zero origin before the first dated completion day, not a claimed lifetime balance or continuous observation. Changing a workflow baseline recalculates only that workflow's curve retrospectively and updates the combined estimate; it is not a historical ledger of realized savings, cash ROI or faster response. It scrolls horizontally on smaller screens and makes no data-collection or model request.

**Workflow capacity scenarios** is collapsed by default; expand its heading to inspect or edit assumptions. Capacity totals remain calculated while it is collapsed. It uses **component-based calculation** for alert triage, alert/attack investigation, intelligence, reconnaissance, detection engineering packages and posture prioritization, including specialists inside whole-threat assessments. Each specialist receives **research-informed default model** inputs where no saved override exists. Whole-threat rows are component summaries, not additional estimates. All values are estimates, not measured customer effort or guaranteed Perception savings. Customers can override manual analyst minutes, remaining human review/follow-up/rework minutes, source/assumption and date after reviewing, approving and saving that specialist baseline. Editable **hypothetical low/base/high** alternatives remain available; their minutes are illustrative planning assumptions, not research findings or confidence intervals.

The versioned default model dated 2026-12-02 uses [Forrester's Microsoft-commissioned Security Copilot TEI](https://tei.forrester.com/go/Microsoft/SecurityCopilot/?lang=en-us) (November 2024; four interviewees and 307 survey respondents) for reported task-specific time-reduction percentages. Triage uses 20 manual minutes / 41% reduction (alert-summary proxy); investigation 90 / 37% (incident prioritization, investigation and response); intelligence 60 / 23% (threat intelligence assessment); reconnaissance 120 / 33% (threat-hunting proxy); detection package 120 / 35% (KQL-querying proxy); posture 120 / 25% (vulnerability-assessment proxy). The previous whole-threat 240-minute / 33% assumption is inactive: saved values remain compatible and preserved but no longer affect totals or appear as an editable baseline. **All active manual minutes are planning assumptions except investigation's 90-minute anchor**, which is the midpoint of one interviewee's 1-2 hour manual identity/access-log correlation task in the [commissioned Forrester Spotlight](https://tei.forrester.com/go/Microsoft/SecurityCopilotSpotlight/?lang=en-us), extrapolated to a broader investigation workflow. Remaining human minutes equal manual minutes multiplied by one minus the reported reduction, rounded to two decimals. This is modeled total remaining human effort, not measured review time. Proxies and transfers from Security Copilot research to Perception require customer validation. Each specialist row exposes its assumptions, source links and date; a derivation table shows every active calculation. Controlled-study and hunt-duration links remain context, not absolute labor baselines. No salary, cash savings or risk-reduction claim is imported.

**Estimate basis: foundational research and limits**, inside the collapsed workflow section, separates **Sources used in default calculations** from **Additional research - context only**. The first retains the Forrester inputs and every existing derivation. The second links Microsoft's January 2024 randomized task study, [November 2024 observational incident-resolution study](https://arxiv.org/abs/2411.03116), [March 2025 follow-up paper submitted to arXiv in April](https://arxiv.org/abs/2504.08805), [Google's December 2, 2026 summary of IDC interviews and Omdia's technical first look](https://cloud.google.com/blog/products/identity-security/customers-cite-319-percent-roi-with-gemini-in-google-security-operations), the [Rezilion-sponsored Ponemon vulnerability-management survey](https://www.prnewswire.com/news-releases/rezilion-and-ponemon-release-new-report-finds-thousands-of-hours-lost-to-vulnerability-backlog-management-due-to-lack-of-prioritization-and-automation-301623779.html), and the existing SANS survey. Each entry identifies evidence type, relevant workflows, findings and transfer limitations, including slower response-task completion in the controlled study. Elapsed resolution times, alert counts, efficiency claims, hunt durations and per-vulnerability survey answers are not converted into per-package labor savings. The 60-minute intelligence baseline remains explicitly unsupported by a published minutes-per-report benchmark in these sources. The added research does not change model values, customer overrides, storage or calculated hours, and does not establish that the combined estimate is conservative.

Capacity is **the sum, per specialist, of distinct completed-session packages × (manual analyst minutes − remaining human minutes) ÷ 60**. Both a successful saved session state and a successful matching specialist run are required; a workflow name alone cannot establish specialist work. A session with multiple supported successful specialist roles contributes one package to each applicable role. Repeated runs, reports, rules, recommendations and assets do not multiply a package. Sessions without a supported successful specialist, including main-agent-only sessions, are excluded with a visible count. The top-level session denominator is distinct across specialists; package counts may be higher. Whole-threat summaries sum only the eligible component estimates in their own sessions, label that sum as already included, and are never added to the grand total. Missing component baselines remain explicitly unestimated, including partial bundle summaries. Negative components reduce both summary and grand totals. Component baselines assume non-overlapping human tasks and need customer validation; no orchestration overhead is inferred or added.

**Observed specialist work** is shown separately from **Eligible sessions** on every specialist row. Detection Authoring and posture hours are calculated directly from their own packages, including runs inside whole-threat assessments. Saved run identities are deduplicated by session/run; repeated successful runs count as observed activity, not extra packages. Each row shows successful runs, distinct successful-run sessions, its own capacity allocation and how many packages also appear in the whole-threat summary. Failed/noncompleted runs and runs in noncompleted sessions remain inspectable with exclusion reasons instead of disappearing. **Inspect session report claims** opens the existing cited claims view filtered to that session and relevant claim kind; the session filter can be cleared. Claims are session-level evidence, not proven authorship by the selected run, and absent published claims do not imply absent agent results. These controls do not collect data, call AI or change evidence.

Zero remaining effort must be explicitly entered in customer overrides; missing values are not treated as zero. Negative workflow rows reduce the total and negative totals show additional human effort, never silently clamped to savings. Agent elapsed time is not subtracted. Estimates are not observed savings or proof of time reinvestment. Numeric inputs accept 0–1,440 minutes. Overrides are stored only in this browser's local storage, separated by tenant and collection-window boundaries; they are not shared across browsers or written to evidence files. Existing triage-only and multi-workflow inputs retain their values, including explicit zeros; defaults fill only missing workflows. Opening the report does not write storage. **Restore selected default** removes only that workflow's override; **Reset all baselines to defaults** removes all overrides for the current scope. Reloading reproduces the default estimates, not unknown/blank rows. Save/load/reset failures are visible; invalid stored input disables estimates until explicitly reset, rather than silently replacing customer values. Missing tenant/window identity also prevents applying or persisting scoped estimates.

Classification agreement requires known classifications and complete saved evidence on both sides. Unknown/missing labels and incomplete sources are not counted as disagreements; no comparable pairs means unknown agreement, not 0% accuracy. Recorded agreement is not an accuracy benchmark. Report-alignment assessments count distinct sessions, not agent rows or human reviews. Intake counts cover the saved evidence cohort only; the session catalog and partial collection do not provide eligible-alert, workload, autonomy or budget denominators. **Observed**, **Estimated**, **Verified** and **Unknown** are defined explicitly; a report claim never becomes an independently verified result.

### Untapped value

The **Sankey is the first panel** under Untapped value. Only a compact essential caveat and any errors remain expanded above the chart. Supporting totals/interpretation, weekly demand controls and counts, scope assumptions, incident filters and the paginated incident list start collapsed below it. Active incident filters remain identified above the chart even when their controls are collapsed. Weekly demand calculation still runs while its disclosure is closed; errors and save/reset feedback remain outside the disclosure.

**Weekly demand vs actual completed workflows** compares a seven-day demand scenario with saved, dated completed workflow sessions. Expand it for the comparison period and count cards; the supplementary count chart has its own disclosure. The editable period defaults to the end of the **Perception** source window, not the workspace publication time or fresher Defender cursor. Period boundaries are UTC, start-inclusive/end-exclusive. Incident search/severity filters do not change this separate weekly comparison.

The starting scenario uses the lower end of a [published practitioner workload example](https://t34ch.tech/articles/llm-threat-intel-triage/): **250 incoming reports/week**, with explicitly illustrative **10% relevance** and **20% follow-up** assumptions, producing **25 standalone TI assessments and 5 whole-threat investigations/week**. The article illustrates 250–3,750 reports/week for a hypothetical mid-sized team; it is **not a measured industry average or a peer-reviewed benchmark**. Relevance and follow-up rates are planning assumptions, not research findings. The source and derivation start collapsed. Customer inputs are validated, explicitly saved locally per tenant and retained across collection-window changes; invalid saved inputs disable the comparison with a visible error until corrected or reset.

Actuals require a succeeded saved session plus a succeeded **MainAgent** execution with a recognized workflow name and valid recorded completion timestamp. TI names reuse the existing `intelligence` capacity workflow aliases; follow-up investigations reuse the `threat-assessment` aliases. Sessions count once at their earliest valid successful matching completion. A session matching both groups counts only in whole-threat investigations; embedded specialists, outputs and retries do not multiply counts. Failed/running sessions, unsupported workflows and specialist-only evidence are not counted. Qualifying sessions with missing/invalid completion times and sessions outside the selected period are disclosed separately. Counts describe workflow sessions, not unique articles or proven article-to-investigation conversion.

The gap is `max(0, scenario demand - observed completed sessions)`, **not proven unmet work**. Partial/unknown Perception coverage and periods beyond the source window are prominently flagged; even a complete listing does not establish complete saved workflow evidence. Observed counts are lower bounds.

The **Untapped analyst-time opportunity Sankey** now includes the weekly gap as a separate forecast lane alongside the saved unlinked-incident inventory, in one responsive SVG without internal scrolling. Lanes have **independent, explicitly labeled scales** so a small weekly scenario remains visible beside a large incident inventory; compare labeled hours, not band widths across lanes. Both retain negative hypothetical-opportunity labels and **separate, non-additive subtotals**: overlap and time-scope equivalence are unknown, so there is no combined grand total. Incident filters affect only the inventory lane; weekly controls affect only the forecast lane. Either available lane can render independently.

Forecast hours use the shared scoped Operational Value component baselines and customer overrides: one `intelligence` package per missing standalone TI assessment, and one each of `reconnaissance`, `detection` and `posture` per missing whole-threat follow-up. This follow-up mix is an explicit planning assumption, not observed required work. TI effort is excluded from follow-ups to avoid charging it twice; inactive whole-threat and alert-investigation baselines are not substituted. Per component the forecast is `-gap * (manualMinutes - reviewMinutes) / 60`. At defaults, gaps of 12 TI assessments and 2 follow-ups yield **-2.76 h** and **-3.72 h**, respectively: **-6.48 h weekly forecast opportunity**, not earned savings. Zero gaps/savings create no bands. Missing component assumptions or a component with negative savings disable the affected forecast cohort with a visible explanation rather than ignoring additional effort; any remaining subtotal is explicitly labeled an available modeled portion. The collapsed component table preserves counts, rates, source/date and hours for reconciliation.

Neither scenario changes earned Operational Value, and there is no financial conversion. Opening the view does not write defaults or initiate collection, agents or AI.

**Scope and investigation assumptions** starts collapsed and contains the introduction, inventory/scoped totals and per-incident baseline explanation. Baseline errors and the Sankey remain outside disclosures; filters and the incident list are available under **Incident filters and details**.

**Work & Outcomes → Untapped value** lists unique saved incidents with **no linked Perception session**, including resolved incidents. A direct link or triage of even one alert excludes the entire incident from the list, inventory Sankey and estimated hours, even without a classification. The filter checks incident sessions, saved session references and comparisons. Alert IDs must match exactly and identify a unique parent. Running and failed linked sessions remain excluded. Missing linkage is not proof of no processing elsewhere. Value is hypothetical investigation savings, not verified or earned savings. The severity-ordered list supports ID/title search, severity filtering, 25-row pagination and saved incident details.

The inventory lane shows **severity → saved Defender alert category → saved Defender classification → estimated missed savings**. The weekly lane shows **demand type → assumed component → model basis → weekly forecast opportunity**. The separate severity bar chart and its breakdown are omitted. Width uses the absolute magnitude of negative opportunity hours; labels retain negative signs, and each incident contributes once across all stages, not once per stage. Repeated alert categories are deduplicated per incident; multiple distinct categories split that incident's weight equally, preserving the total estimate. Missing categories remain `Not recorded`, and future category names remain visible without inferred ATT&CK mappings. Saved `unknown` and missing (`Not recorded`) classifications remain distinct; no classification is inferred, and false positives do not automatically count as avoidable work. Its flow table shows allocated incident equivalents (fractional shares for multiple categories) and negative hours. Search/severity filters apply to the full incident cohort, independent of list pagination. Empty scopes and unavailable/nonpositive savings baselines do not produce inventory bands.

The Sankey scales to the available page width without an internal scrollbar. Compact labels retain full names and values in tooltips and the flow table.

The negative value is a hypothetical missed-savings opportunity: one investigation package per incident, using the same scoped investigation baseline and overrides as Operational Value. Per incident, it is `-(manualMinutes - reviewMinutes) / 60`; totals use the full inventory or filtered scope, never just the visible page. This is not actual lost time, a response delay, a financial cost or a deduction from earned savings. It does not establish that every incident needs investigation or is agent-eligible. Unavailable/invalid baselines disable estimates visibly; a baseline with no positive saving is not presented as a missed benefit. Opening the view never writes baselines or starts agents, collection or AI.

### ATT&CK evidence and outputs

**Estimate basis and loaded evidence** starts collapsed. Expand it for the estimate reconciliation, source limits, catalog provenance and category-matching explanation; filters and the Sankey remain outside this disclosure.

The same Sankey includes **Defender attack categories in the first column**. Camel/Pascal-case boundaries (including acronym boundaries), underscores, hyphens and repeated whitespace are normalized into words. An exact case-insensitive match against a bundled catalog tactic name shares its tactic node and filter; unmatched categories display a spaced `Defender category:` label. No fuzzy matching or taxonomy substitution is applied (for example, Defense Evasion is not automatically mapped to Stealth). New labels remain visible, and matching uses the catalog dynamically rather than a hardcoded category list. Equivalent label variants are deduplicated before allocating hours; original labels remain in the source drilldown. Incident paths pass through **Technique not recorded** in the existing technique column, then the completed workflow package and intended value. Matching a tactic name does not infer a technique or verify semantic applicability. Distinct category paths remain separate despite sharing the visible placeholder label. Packages already allocated to source-cited techniques are never counted again: only otherwise-unallocated positive packages with actual incident-session/category links enter these paths. Their hours split equally across distinct linked incident/category pairs before filtering/pagination; repeated alerts or links do not multiply hours. Technique + category + remaining unallocated positive hours - additional human effort reconcile to the unchanged overall net estimate. Select a placeholder-to-output band to inspect incident/session identities and saved comparison assessments. Incident categories do not prove category-specific agent work, report authorship, accuracy or resolution.

**Work & Outcomes → ATT&CK evidence** is a separate, read-only **tactic group / category → technique/subtechnique → evidence/output type → intended security value Sankey**, with a collapsed matrix for exact evidence counts; it does not change the intake Sankey or operational-value calculations. **Band width represents allocated estimated analyst time saved**, not evidence counts or measured elapsed response acceleration. It uses the same scoped customer overrides and research defaults as Operational Value. Each eligible successful specialist package in a completed session contributes modeled manual minutes minus remaining human minutes, once per workflow/session. Positive savings are divided equally across the package's distinct active source-cited techniques for the corresponding output kind. Repeated claims, reports, runs and multi-tactic associations do not multiply the estimate. This is an explanatory allocation, not measured effort per technique or proof of applicability. Allocation precedes filters, so hidden techniques never transfer hours to visible ones. Technique-to-output bands support mouse and keyboard source inspection. It uses a bundled, pinned **Enterprise ATT&CK v20.1** catalog from [MITRE's official STIX release](https://raw.githubusercontent.com/mitre-attack/attack-stix-data/master/enterprise-attack/enterprise-attack-20.1.json). Source SHA-256, copyright, license and terms are available in the view. Catalog IDs, names, tactic associations and revoked/deprecated flags are retained in the generated `attackCatalog.js`; no runtime catalog download, collection or AI call is made.

Agent names are omitted from the flow but remain in source drilldowns as associated workflow roles, not verified report authorship. The final stage describes intended benefits: threat understanding, exposure understanding, detection readiness, remediation prioritization, or investigation readiness for Defender alerts. These explanatory mappings are not new observations, measured improvements, proven coverage or verified risk reduction. Selecting a technique-to-output band shows the intended benefit alongside the original evidence.

The Sankey shows all positively weighted technique/category paths in one chart, ordered by estimated saved hours, without chart pagination or internal scrolling. Its band totals describe the full filtered allocation. The chart scales to the available page width, with compact spacing and shortened labels; full labels and values remain in tooltips and evidence drilldowns. The matrix retains filtered technique evidence, including references without an eligible savings package. Defender alert counts themselves receive no savings allocation; category paths allocate completed specialist packages instead. Packages without either a supported cited-technique or linked-category mapping, and negative estimates, reconcile separately. Zero-saving packages are not drawn. Invalid or unavailable baselines disable time estimates without removing evidence. The view and catalog load as a separate local application chunk, with a visible error if loading fails; no external catalog service is called.

The Operational Value time chart is labeled **Accumulated estimated analyst time saved by workflow**. Its six cumulative series retain the existing completion dates and estimates; saved time means modeled manual effort minus remaining human effort, including review/follow-up. Less human effort can support faster investigation and response, but neither chart measures elapsed incident-response acceleration, realized savings or financial ROI.

Rows represent active, exact catalog technique/subtechnique IDs. Report columns count distinct sessions per technique and output kind, using only IDs literally present in the published claim's original-source excerpt. Repeated mentions, claims and reports do not multiply that session count. Unknown, revoked/deprecated and AI-only references remain inspectable outside the matrix; an unknown subtechnique is never rolled up to its parent. Withheld claims and failed-session claims do not contribute. A valid ID confirms catalog identity, not semantic applicability or the truth of a report claim; excerpts can describe context, limitations or negative findings.

The Defender column separately counts distinct alerts with recorded `mitreTechniques` on incidents linked to Perception sessions. The collector and legacy snapshot projection preserve that metadata when available. They do not infer techniques from alert categories. Old snapshots that discarded this field remain unknown; this feature does not recollect them. Defender alerts and report sessions are different cohorts and denominators, not necessarily matching cases, and counts cannot be added across columns or techniques. Missing, empty and malformed metadata are distinguished in the coverage notice. Tactics come from the pinned catalog, not a reconstruction of historical taxonomy.

Search by ID/name and filter by tactic or evidence source. A review filter highlights intelligence references without detection-output references **in the saved evidence**, not proven coverage gaps or recommendations to deploy a rule. Select a nonzero cell to inspect contributing records; report drilldowns reuse exact source citations, line numbers, source hashes and partial-extraction notices. Reported implementation is labeled not independently verified. These are session-owned reports, not proven attribution to an individual specialist run. No detection-coverage percentage, deployment status, verification score or ATT&CK-based capacity multiplier is inferred.

### Saved report outcomes

The unified collector downloads complete report/output files for **every selected non-failed session**, even without a Defender incident input or a recognized workflow title. Original readable Markdown remains in `Threat-Workspace.json` under `evidence.sessions[].markdownOutputs`, with complete output bytes alongside it; the map never fetches reports itself. Agent-run metadata does not establish per-file authorship. Conversation transcripts remain unavailable.

After collection, configure **Foundry AI settings** and sign into the model in **Data & Settings**. Open **Work & Outcomes → Intake to outcome map → AI extraction from original reports**, approve sending original reports, then select **Extract report outcomes**. AI eligibility is separate from collection: existing Engineer candidates, Threat Intelligence/Recon agent metadata (preferring raw definition names over opaque keys), and recognized intelligence/recon workflow titles are eligible. Agent presence makes a report eligible, not a proven outcome. Other outputs remain saved but are not automatically sent for this extraction. Collection, navigation and reload never call the model. There is one request per new/changed report; unchanged successful extractions are reused for the same endpoint, deployment and extraction version. The expanded four-kind extraction uses version 2, separate from old Engineer-only checkpoints. The UI shows provider-reported usage. This is report extraction, not a new behavior-profile analysis.

Extraction retains up to 12 intelligence/reconnaissance/detection/remediation items per report: named assessment/finding/rule/action, source-backed detail and caveats, reported priority and status. Intelligence/reconnaissance use reported/withheld/not-stated, never implemented status; detection/remediation retain proposed/recommended/validated/withheld/reported-implemented/not-stated. Each item cites its source session, output ID, content SHA-256, line number and exact supporting excerpt. New requests send numbered verbatim passages, split at line boundaries and at most 1,200 characters without splitting Unicode surrogate pairs or CRLF line endings; concatenating them reproduces the submitted report exactly. The model selects a passage ID and the application copies its original text and location into the citation, rather than trusting model-retyped Markdown or rearranged table cells. Unknown or invalid passage references fail validation. Previously validated version-2 quotations remain reusable without another request. Intelligence maps to Understand, reconnaissance to Discover, and detection/remediation to Engineer without implying individual authorship. Findings, exploitation and implementation are not independently verified. Original-report items take precedence over same-category historical AI summaries on the same path, without multiplying path counts.

Results persist separately in `data\Perception-Outcome-Analysis.json`. Changed or unavailable source reports are hidden until extraction is repeated. Reports over 60,000 characters are included using at most their first 60,000 characters, without splitting a Unicode surrogate pair. The model is told that later content was not reviewed, and exact citations must occur within the submitted prefix, not merely somewhere in the full report. Per-report metadata records truncation and submitted/original character counts; progress, path details and coverage labels identify partial text coverage. Original reports remain intact and hashes still cover the full source, so changes outside the prefix invalidate the cache too. Existing unchanged short-report extractions remain reusable. Missing raw reports, invalid model output and unsupported excerpts fail explicitly without replacing the published extraction. Successfully validated reports from an interrupted operation are checkpointed for retry in `data\Outcome-Extraction-Checkpoint.json`, then removed from that checkpoint after successful publication. Protect both files like the original evidence.

**Retry report extraction** requires fresh model-use consent and reuses validated unchanged reports for the configured model. Saved checkpoint availability remains visible after server restart or model sign-in. Progress includes long reports in saved/remaining totals and separately counts prefix-limited reports and model request/response counts. A received response is not a completed extraction until its fields and exact supporting quotes validate and its checkpoint is saved. Validation failures identify the rejected condition without exposing report contents. Behavior report-alignment reviews are separate results and never populate this outcome extraction.

**Scope and evidence coverage** describes the filter and gaps in the loaded sources. Missing detail is not a negative finding. Raw report files are not served or copied into the UI bundle.

## Regenerate Agent Behavior Analysis (optional)

Use the single **Workspace data** control for evidence collection and refresh. Agent Behavior Analysis never collects evidence; its browser sign-in is only for the model. The behavior API rejects collection actions.

Save **Foundry AI settings**, select the analysis task, and check the separate model-use approval. **Run deeper analysis** reuses saved agent-run findings and metrics through the v1 pipeline: durable agent themes/overviews, per-agent rolling baselines (20 earlier runs, minimum 5), and AI explanations of flagged deviations. It skips transcript/topic reclassification, requesting one thematic synthesis per agent and explanations only for flagged runs. It remains analysis of the original cohort, not a fresh observation. The UI shows request attempts and provider-reported input/output tokens; missing usage is identified rather than estimated.

**Build fresh profiles** reads only `data\Threat-Workspace.json`, using collector-owned `evidence.sessions` with dated, agent-attributed, non-failed runs containing saved messages. All available history up to the current time is eligible, without a seven-day cutoff or tenant filter. Missing identity, dates or messages are skipped and counted. Titles, linked comparisons and previous AI findings are not substituted for raw run evidence. Insufficient evidence fails before model authentication and inference; the existing Graph collector does not currently capture run transcripts, so metadata-only snapshots cannot produce fresh behavioral profiles.

The view renders actual agent profile cards, thematic descriptions, scores, flagged reasons and expandable contributing runs, plus agent → thematic cluster → final assessment. Historical imports are explicitly labeled, with the original generation date retained. Deeper analysis records a separate generation date without changing the source date. Saved-content topic reports remain available separately and are never presented as behavioral baselines.

Model authentication uses Azure CLI and the tenant and audience in Foundry settings. **Sign in to model** opens Microsoft browser sign-in; no terminal login command or new app registration is required. This requests only the configured model audience, not Graph/Perception access. Azure CLI manages credentials and does not return them to the dashboard.

Browser sign-in runs in the background, can be cancelled in the app, and expires after five minutes. It disables Windows broker and terminal subscription-selection prompts for its child process only, without modifying global CLI configuration. It uses Azure CLI's normal credential cache; the workspace creates no additional token files. Settings changes, local reload and duplicate operations are blocked until sign-in/analysis finishes. Errors retain the previous graph and report. Successful profile analysis atomically replaces `data\Perception-Agent-Behavior-Profiles.json`, with standalone HTML alongside it. The profile report takes precedence on reload/restart. The completed `data\Perception-Agent-Behavior-Analysis.json` and `.html` content reports are not overwritten. No sign-in or model request starts just by opening the page.

Open **Data & Settings → Foundry AI settings** to save your approved inference URL, deployment name, API format and Entra settings. The form does not accept credentials, contact Foundry or enable automatic analysis during sync. The behavior report generator uses `data\foundry.config.json` by default when present; an explicit `-ConfigurationPath` overrides it. For a custom dashboard data directory, pass its `foundry.config.json` explicitly.

The dashboard renders saved analysis without credentials. The analysis engine, authentication/configuration helpers, standalone report generator and shared chart renderer live in `behavior/`. `-DeepenProfiles` accepts a saved profile JSON and defaults to the dedicated profile filenames; without that switch, the generator supports saved run evidence. `-SavedContent` remains an explicit CLI-only topic-analysis mode and writes the separate content-report filenames.

Historical profile HTML can be explicitly imported offline, without running its JavaScript or calling a model:

```powershell
.\behavior\Import-PerceptionBehaviorProfiles.ps1 -InputPath '<approved historical report.html>'
```

For deeper analysis with an approved model:

```powershell
.\behavior\New-PerceptionAgentBehaviorReport.ps1 `
  -InputPath .\data\Perception-Agent-Behavior-Profiles.json `
  -ConfigurationPath .\data\foundry.config.json -DeepenProfiles -NoOpen
```

For **fresh content analysis**, run the following from the folder containing `Start-App.ps1` only with an approved snapshot and deployment. This command sends saved Perception content and linked incident/comparison context to that model and may incur charges. It uses the Azure CLI sign-in by default; credentials are never required by the browser.

```powershell
.\behavior\New-PerceptionAgentBehaviorReport.ps1 `
  -InputPath .\data\Threat-Workspace.json `
  -ConfigurationPath .\data\foundry.config.json -SavedContent -NoOpen
```

Input may also be an explicit, locally filtered collector payload. There is no implicit HTML or parent-folder fallback. `AzureFoundryGrok` (chat completions) and `AzureOpenAIResponses` are supported. For key authentication, specify `-AnalysisAuthentication ApiKey -AnalysisApiKeyEnvironmentVariable <variable-name>`, not a literal key. The command writes JSON and standalone HTML under `data/`. To display the new analysis, restart the server with the report for the **intended saved content**, retaining any current checkpoint arguments. Tenant metadata is not a local report filter:

```powershell
.\Start-App.ps1 -BehaviorReportPath .\data\Perception-Agent-Behavior-Analysis.json
```

### Build

The production bundle is included. To rebuild after editing the React interface, use Node.js 22.12+:

```powershell
npm ci
npm run build
```

Restart the PowerShell server to pick up the new bundle.
The existing web flow accepts either the short or Graph-qualified `Perception.Read.All` scope in the token response. A scope-check failure occurs before collection; verify the registration's delegated permissions and consent before changing its redirect or credential.
- **Intake to outcome map** (Work & Outcomes): the Sankey groups saved paths by intake, threat category, workstream and outcome. Threat labels use the incident category or the distinct saved alert categories, never the incident name. Each path counts once. Expand the supporting paths to inspect incidents by severity and see alert status. Discover is a workstream under the alert-led objective, not a separate intake type. No Graph or Foundry call is needed.
- **Investigate Attack** maps to the alert-led objective and the **Understand** workstream. Where only an Attack Investigation agent run is recorded, the same objective is inferred unless an explicit objective is present.
- Intake mapping uses the saved objective first, then a recognized workflow label (including labels followed by case details), then an unambiguous agent role. Threat Intelligence indicates threat-led work; Posture Prioritization indicates exposure-led work. Generic agent names alone do not establish an objective.
- The intake Sankey only displays the five supported objectives. Unmapped paths and MainAgent-only orchestration are counted separately outside the chart. A specialist participating alongside MainAgent remains eligible.
