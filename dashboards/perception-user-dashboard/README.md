# Perception user dashboard

A Windows-local dashboard for Microsoft Graph agentic security session activity.
Explore playbooks, sessions, agent runs, recorded initiators, and execution trends.
The Graph collector uses read-only GET requests. It does not start, cancel, or
modify remote sessions.

This contribution lives in `dashboards\perception-user-dashboard`. Run the
commands below from that folder, not the repository root.

This is a standalone sample, not an official Microsoft product or support
commitment. It uses documented Microsoft Graph **beta** APIs, which can change.
Live access requires an eligible work or school tenant and access to the
underlying Perception resources. The synthetic demo needs no tenant or sign-in.

**Known service limitation:** session-list pagination can return sustained HTTP
504 / GatewayTimeout responses. This package does not fix that service issue.
Failed pulls leave the previous saved local dataset intact. Per-session detail
404s are reported as warnings rather than failing the whole pull; the dashboard
distinguishes the last saved pull from the last complete pull.

## Recent changes

- Per-session detail 404s no longer stop healthy sessions from being collected.
  The collector checks whether the parent session is still available.
- A skipped-item report identifies missing resources and retained cached data;
  affected sessions are marked stale/incomplete.
- Warning-only pulls preserve complete-scan/reconciliation checkpoints and
  retain complete cached detail bundles instead of saving half-fetched details.
- Saved-pull timestamps allow the dashboard to refresh warning-only results
  without labeling them as a complete successful scan.

See [Missing sessions or details](#missing-sessions-or-details-http-404) and
[Performance and delta limitations](#performance-and-delta-limitations).

## Requirements

| Component | Requirement |
| --- | --- |
| Operating system | Windows with Windows Web Account Manager (WAM) for live sign-in |
| Node.js | 22 or newer, available as `node` |
| PowerShell | 7.4 or newer, available as `pwsh` |
| Graph module | Microsoft.Graph.Authentication 2.41.2 or newer; live collection only |
| Live access | An Entra public-client app, delegated `Perception.Read.All`, required tenant consent, and resource access |

Use **PowerShell 7**, not Windows PowerShell 5.1 (`powershell.exe`), for live
connection, collection, scheduling, and tests. The relevant scripts check the
minimum version before execution. Check your tools:

```powershell
node --version
pwsh -NoProfile -Command '$PSVersionTable.PSVersion'
```

Install missing prerequisites from the official [Node.js](https://nodejs.org/)
and [PowerShell for Windows](https://learn.microsoft.com/powershell/scripting/install/installing-powershell-on-windows)
instructions.

## Quick start: synthetic demo

1. Download and extract this repository, or clone it.
2. Open a terminal in the folder containing `server.mjs`.
3. Start the dashboard:

   ```powershell
   pwsh -NoProfile -File .\Start-Dashboard.ps1
   ```

4. Open **http://127.0.0.1:47831** and select **Demo / synthetic data**.

The demo is generated in memory with fictional session IDs and numbered demo
analysts. No Graph module, tenant IDs, credentials, or npm installation is
needed for the demo. There are no runtime npm dependencies.

Keep the server terminal open; press **Ctrl+C** to stop. The server binds only to
the local loopback interface. This is not a GitHub Pages site, hosted service,
or remotely accessible team dashboard.

## Set up live access

### 1. Register a public-client application

Use an app you control in the same Entra tenant as the resources. Follow the
official [Microsoft Graph PowerShell custom application instructions](https://learn.microsoft.com/powershell/microsoftgraph/authentication-commands#use-custom-application).

For a new registration:

1. In the [Microsoft Entra admin center](https://entra.microsoft.com/), open
   **App registrations** and create a single-tenant registration.
2. Record its **Directory (tenant) ID** and **Application (client) ID** for
   your local sign-in command. Do not put their actual values in this repository.
3. Configure the **Mobile and desktop applications** / public-client platform
   with `http://localhost` and the WAM broker redirect URI:

   ```text
   ms-appx-web://Microsoft.AAD.BrokerPlugin/<YOUR_APP_CLIENT_ID>
   ```

   Replace the placeholder with that registration's client ID.
4. Enable public-client flows as required by the registration configuration.
5. Add the Microsoft Graph **delegated** permission `Perception.Read.All` and
   obtain the consent your tenant requires. Do not add a client secret or
   certificate; this sample does not use either.
6. Use an account that can access the underlying resources. Consent alone does
   not grant resource access. If the permission or product is unavailable in
   your tenant, use the demo rather than requesting unrelated permissions.

### 2. Install the Graph authentication module

Run this in your own Windows user context:

```powershell
pwsh -NoProfile -Command 'Install-Module Microsoft.Graph.Authentication -MinimumVersion 2.41.2 -Scope CurrentUser'
```

### 3. Sign in

From the project folder, replace these placeholders locally:

```powershell
pwsh -NoProfile -File .\Connect-Dashboard.ps1 -TenantId "<tenant-guid>" -ClientId "<app-guid>"
```

Complete the WAM sign-in prompt. The application writes local authentication
record metadata under `data`; tokens are managed through the Graph SDK's
protected Windows authentication cache and process memory.

### 4. Choose history and collect

1. Start the dashboard if it is not already running.
2. Select **Live collected data**.
3. Under **History & incremental sync**, choose all available history, an
   initial 30/90-day window, or a specific UTC start date.
4. Click **Save import settings**, then **Pull now**.

No live pull happens automatically on launch. A clean checkout contains no
saved import choice or tenant data. The `data` directory is created locally
when settings are saved or live sign-in/collection is used.

### Inputs and authentication boundaries

| Input | Where supplied | Behavior |
| --- | --- | --- |
| Tenant ID and public-client application ID | `Connect-Dashboard.ps1 -TenantId ... -ClientId ...` | GUIDs required only for live sign-in; keep their actual values local. |
| History mode | Dashboard import settings | Choose `all`, `30days`, `90days`, or `custom` before a live pull. |
| Custom start date | Dashboard import settings | A real UTC `YYYY-MM-DD` date no later than today; required only for `custom`. |
| Full refresh | **Full refresh now** or `-FullRefresh` | Refetch eligible details rather than relying on normal incremental reuse. |
| Schedule | Dashboard or `Set-CollectionSchedule.ps1` | Off by default; optional hourly, daily, or weekly collection under the signed-in Windows user. |
| Local TCP port | `PORT` environment variable | Optional available port from 1 through 65535; defaults to `47831`. The bind address remains loopback. |

This solution authenticates to **Microsoft Graph** at
`https://graph.microsoft.com` with delegated `Perception.Read.All`. It does not
authenticate to a direct Perception API endpoint and needs no direct-service
API key, app-only credential, or client secret. The Graph destination is fixed
in the collector, not supplied by an imported manifest or browser input.

The scripts reject invalid tenant/client GUIDs. Import settings reject unknown
history modes, missing/invalid/future custom dates, and reconciliation intervals
other than seven days. The local API validates schedule values and request
types, rejects unconfigured collection, and requires the expected loopback
host, origin, and per-process anti-forgery token for state-changing requests.
These checks do not replace tenant consent or account-level resource access.

## Use the dashboard

- Select a playbook and expand sessions to inspect agent runs.
- Filter by recorded initiator, session status, creation date, or search text.
- Group trends by UTC day, Monday-start week, or calendar month.
- Inspect agent-run initiators separately from parent-session initiators.
- Use **Export sessions** to download the currently filtered session data.
  Live exports can contain personal and customer data; do not publish them.
- Use **Full refresh now** to refetch all eligible session details.

Counts reflect session creation dates and the **latest observed** statuses, not
historical status transitions. Missing identities remain "Not recorded".
Session and agent-run statuses are interpreted separately; unknown values are
not treated as success. Undated sessions are excluded when a date filter is set.

### Expected results

The offline demo displays **DEMO DATA** and 96 synthetic sessions with fictional
identities. It makes no Graph calls. Live collection displays only saved activity
available to the collecting account, with saved/complete timestamps and an
itemized warning report when individual details are unavailable. A hard failure
does not replace the previous saved dataset. No result should be interpreted as
a tenant-wide audit or an historical record of every status transition.

## Schedule collection

Choose **Every hour**, **Every day**, or **Every week** in the dashboard and click
**Save schedule**. Use **Verify scheduled task** to read the registered task.
Times use the computer's local timezone. The Windows user must remain signed in
and the computer must be on; locking Windows is fine.

Equivalent commands from the project folder:

```powershell
pwsh -NoProfile -File .\Set-CollectionSchedule.ps1 -Frequency hourly
pwsh -NoProfile -File .\Set-CollectionSchedule.ps1 -Frequency daily -Time "09:00"
pwsh -NoProfile -File .\Set-CollectionSchedule.ps1 -Frequency weekly -Time "09:00" -Day Monday
pwsh -NoProfile -File .\Set-CollectionSchedule.ps1 -Frequency status
pwsh -NoProfile -File .\Set-CollectionSchedule.ps1 -Frequency off
```

Tasks are scoped to this folder and use the current user's interactive logon
token. They do not store passwords or use app-only credentials. Silent token
refresh can fail when tenant policy requires interaction; sign in again when
that happens. Before moving or deleting the folder, turn its schedule off.
Logged-out unattended execution is not supported.

## Costs and deployment effects

The dashboard creates no Azure resources and deploys no cloud service. The demo
runs locally without a tenant. Live use requires existing Perception access,
the applicable product licensing, and tenant consent; this sample does not
provision entitlements or promise free service usage.

Collection consumes Graph requests, workstation CPU/network, and local disk.
Full reconciliation and frequent schedules increase that work and may encounter
service throttling. Local history is retained rather than automatically pruned.
Scheduling creates a folder-scoped Windows scheduled task, and sign-in creates
local authentication metadata and uses the SDK's protected authentication cache.
The only remote operations performed by the collector are read-only Graph GETs.

## Cleanup

1. Before moving or removing the folder, disable its collection schedule:

   ```powershell
   pwsh -NoProfile -File .\Set-CollectionSchedule.ps1 -Frequency off
   ```

2. Stop the dashboard server with **Ctrl+C**. Do not remove files during a pull.
3. Delete this dashboard's local `data` directory and any exported activity when
   no longer required, then remove the dashboard folder if desired.
4. If you no longer need Graph sign-in, run `Disconnect-MgGraph` from PowerShell
   in your Windows user context. Do not manually delete shared Windows/SDK token
   caches or browser installations; other applications may use them.
5. If you created an app registration solely for this dashboard, ask its owner
   to remove its consent/registration when no longer needed. Do not remove a
   shared registration used by another solution.

Removing the dashboard does not delete or alter remote Perception sessions.

## Collection and retained history

The collector reads these documented Graph endpoints:

```text
GET /beta/security/agenticSecurity/sessions
GET /beta/security/agenticSecurity/sessions/{id}
GET /beta/security/agenticSecurity/sessions/{id}/playbookDefinition
GET /beta/security/agenticSecurity/sessions/{id}/agentRuns
```

Every pull follows every returned session-list `@odata.nextLink` unchanged,
including empty pages. The API does not provide creation-date filters or delta
tracking. An initial history choice limits which newly discovered details are
fetched locally; it does not reduce session-list enumeration.

New, changed, unfinished, incomplete, or unversioned sessions need fresh
details. Unchanged completed sessions with usable modification metadata can
reuse details. Every seven days, the next pull performs a full reconciliation
because child changes might not update the parent timestamp. You can also force it:

```powershell
pwsh -NoProfile -File .\Collect-PerceptionData.ps1 -FullRefresh
```

Initial 30/90-day windows become fixed boundaries after the first saved
import, including an import completed with warnings. Expanding the range
backfills history; narrowing it never deletes retained history. Undated sessions
are included conservatively.

A complete-scan/reconciliation checkpoint advances only after all required
pages and details succeed. Warning-only pulls can save healthy results and
explicitly stale/incomplete records without advancing those checkpoints.
Any other failed pull keeps the previous saved store intact.
Cross-process locking prevents simultaneous manual and scheduled writes.
Previously collected sessions are retained even if later absent from the API.
"All available" means what the collecting account can retrieve, not unlimited
service retention, tenant-wide visibility, or a point-in-time snapshot.

### Missing sessions or details (HTTP 404)

If a playbook definition or any agent-run page returns 404, the collector checks
the parent session:

- If the parent also returns 404, skip the session and retain any cached
  observation, marked stale/unavailable. A new unavailable session with no cache
  is omitted from the store but remains in the skipped-item report.
- If the parent exists, retain its header and mark the details unavailable.
  Keep the previous complete detail bundle and fetch timestamp when available.
  A new incomplete session has no fabricated detail-fetch timestamp.

A partially fetched playbook/run bundle never replaces complete cached details.
A 404 means unavailable to the collecting account; it is not proof of deletion.

The collector continues and labels the saved pull **Completed with warnings**.
Under **History & incremental sync**, expand
**Completed with warnings: N session(s) skipped** for session IDs/names, missing
resources, parent availability, cache retention, and check times. Retained
affected sessions show a **Stale / incomplete** badge.

Console warnings and the final summary report skips. `data\state.json` contains
the latest attempted pull's `skippedItems`; the saved pull's report is also
stored in `data\store.json` under `sync.lastScan.skippedItems`.

`lastSaved` advances when results and warning metadata are saved. `lastSuccess`
and complete-scan/full-reconciliation checkpoints do not advance when sessions
are skipped. A first pull with every session unavailable reports warnings
without creating a fictitious successful baseline. Skipped details are retried
rather than reused as unchanged completed details.

Only per-session detail 404s and a confirming parent 404 are tolerated.
Session-list/pagination failures, explicit authentication or permission errors
(401/403), invalid responses, and exhausted server-error retries still fail the
pull without replacing the saved store.

### Performance and delta limitations

The API does not support delta tracking or creation-date filtering. Every pull
must enumerate every session-list page; choosing a shorter initial history
window does not avoid that enumeration. Normal incremental pulls reuse
unchanged completed details, but detail retrieval is currently sequential.

An incomplete full reconciliation stays pending. In this version, the next
pull attempts that full reconciliation again, including already refreshed
sessions. Recurring 404s can therefore cause repeated full-detail work.
Per-session resumable reconciliation, bounded parallel detail fetching, and a
single combined SDK/collector retry budget are **not implemented** in this
release. Do not expect this update to resolve persistent service timeouts or
remove the cost of full reconciliation.

## Local data and privacy

`data\store.json` contains session activity and recorded identities.
`state.json` contains progress/errors and skipped-item reports,
`collection-config.json` contains import preferences, `schedule.json` contains
scheduling metadata, and `auth-record.json` contains account/application
authentication metadata. These are all local files under `data`, inherit the
folder's Windows permissions, and must not be published.

The source package contains no collected tenant data, sign-in record, actual
tenant/client IDs, logs, or dependency binaries. Test fixtures use synthetic
IDs, the reserved `example.invalid` domain, and explicitly fake tokens. The
`127.0.0.1` address in source is the standard loopback address, not a private
organization's IP address.

Keep the dashboard local; do not expose the port through a proxy or tunnel.
See [SECURITY.md](SECURITY.md) for reporting and redaction guidance and
[PUBLISHING.md](PUBLISHING.md) before publishing or sharing your own copy.

## Troubleshooting

| Symptom | Action |
| --- | --- |
| Required PowerShell version / three-argument `Move` overload error | Run through `pwsh -NoProfile -File`, not Windows PowerShell 5.1. |
| `pwsh` or `node` not found | Install the prerequisite and open a new terminal. |
| WAM sign-in or permission error | Check the custom app's broker redirect URI, delegated permission, consent, product availability, and account resource access. |
| Silent refresh requires interaction | Run `Connect-Dashboard.ps1` again with `pwsh`. |
| Tenant/account/application changed | Use a separate folder and data directory for a different identity; do not merge caches. |
| HTTP 429 | Allow backoff and the service's `Retry-After` delay; avoid overlapping pulls. |
| HTTP 404 for a session's playbook or agent-run details | The collector checks the parent, continues with other sessions, and reports skipped items. Expand the warning report; do not assume the session was deleted. |
| HTTP 504 / GatewayTimeout on a continuation page | This can be a persistent Graph service failure. Retries are bounded but can take several minutes because the SDK also retries. The previous saved local store is preserved. If repeated, provide request IDs and UTC times privately to the appropriate service support channel. More retries or smaller pages are not a guaranteed fix. |
| Port already in use | Stop only the dashboard instance you started, or start with a different `PORT` environment variable. |

Do not post raw logs, continuation URLs, authentication records, live exports,
or screenshots with identity/customer details in public issues.

## Development and validation

Runtime launch does not need `npm install`. To install the public development
dependency and browser for tests:

```powershell
npm ci --registry=https://registry.npmjs.org
npx playwright install chromium
npm run check
npm test
pwsh -NoProfile -File .\tests\runtime.tests.ps1
pwsh -NoProfile -File .\tests\collector.tests.ps1
pwsh -NoProfile -File .\tests\sync.tests.ps1
pwsh -NoProfile -File .\tests\authentication.tests.ps1
pwsh -NoProfile -File .\tests\schedule.tests.ps1
```

PowerShell authentication tests require the Graph authentication module.
Tests use synthetic fixtures; Graph requests and Task Scheduler registration
are mocked. Browser tests start a temporary loopback server and use a temporary
data directory. The runtime test checks Windows PowerShell rejection when that
executable is available. Tests do not require a live tenant or actual sign-in.

## Public references

- [Microsoft Graph agentic security overview](https://learn.microsoft.com/graph/api/resources/agenticsecurity-apioverview?view=graph-rest-beta)
- [List sessions and supported query options](https://learn.microsoft.com/graph/api/agenticsecurityroot-list-sessions?view=graph-rest-beta)
- [Session resource](https://learn.microsoft.com/graph/api/resources/investigationsession?view=graph-rest-beta)
- [Agent-run resource](https://learn.microsoft.com/graph/api/resources/agentrun?view=graph-rest-beta)
- [Microsoft Graph PowerShell authentication](https://learn.microsoft.com/powershell/microsoftgraph/authentication-commands)

## Publication and licensing

This contribution follows the repository's [MIT license](../../LICENSE) and
[contribution process](../../CONTRIBUTING.md), including the CLA check. It is
community sample content, separate from the Perception product. Third-party
development dependencies retain their own licenses and are installed from public
npm; their source/binaries are not bundled in this contribution.
