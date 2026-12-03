# Triage Agent Assessment


![Dashboard overview](./dashboard/logo.png)


A community assessment tool to explore how Microsoft Perception's [Triage Agent](https://learn.microsoft.com/en-us/security/agentic-security/triage-agent) could relate to the alerts in your environment.

A read-only PowerShell collector retrieves alerts through Microsoft Graph. An offline dashboard compares the collected alert titles with a bundled snapshot of Microsoft's published supported-alert list. It can also explore optional, experimental links to Defender alert tuning rules.

> **This is a nominal assessment, not an eligibility check.** Title matches identify potential candidates; they do not prove that the agent can or will triage an alert. The tool does not calculate effective coverage, enable the agent, or modify alerts or tuning rules.

## What can I explore?

- **Overview:** collected alerts, estimated scope, potential candidates and their distribution by product and estimated origin.
  ![Assessment overview](./screenshots/overview.png)
- **Perception coverage:** candidate counts and percentages by product and alert title, based on exact title matches.
  ![Perception coverage overview](./screenshots/perception-coverage.png)
- **Open alerts:** a snapshot of alerts marked New or In progress at collection time, limited to alerts created in the collected period.
  ![Open alerts](./screenshots/alerts-coverage.png)
- **Tuning rules (experimental):** observed links between candidate alert IDs and Resolve rules, plus candidates with no observed Resolve link where the comparison is sufficiently complete.
  ![Experimental tuning rules analysis](./screenshots/tuning-rules.png)
- **Explorer Analysis:** filter and explore the collected alert population.
  ![Explorer Analysis alert list](./screenshots/explorer.png)

Results depend on account visibility, retention, collection interval and catalog age. Scope and built-in origin are estimates based on the tool's classification rules, not verified alert provenance.

## Prerequisites

- Windows PowerShell 5.1 or PowerShell 7 for Microsoft Graph collection.
- Microsoft Graph global cloud and the `Microsoft.Graph.Authentication` module.
- Delegated `SecurityAlert.Read.All` permission, consent, and an appropriate role such as Security Reader. Results are limited to what the account can see.
- For optional tuning collection: **Windows PowerShell 5.1** and Microsoft Edge or Google Chrome version **154 or later**, with access to the Defender portal. The collector opens a browser for sign-in and tenant selection.

Install the Graph authentication module if needed:

```powershell
Install-Module Microsoft.Graph.Authentication -Scope CurrentUser
```

Follow your organization's PowerShell execution policy and sign-in requirements.

## Inputs

| Parameter | Required | Type and validation | Default |
| --- | --- | --- | --- |
| `TenantId` | Yes | Microsoft Entra tenant GUID | None |
| `Days` | No | Integer from 1 through 365 | `30` |
| `OutputDirectory` | No | Nonempty directory path; an existing path must be a directory | `output` beside the script |
| `IncludeTuningRules` | No | Switch; enables experimental tuning snapshot collection | Off |
| `IncludeTuningRuleAlerts` | No | Switch; requires `IncludeTuningRules` | Off |

The collector validates the tenant ID as a GUID, enforces the `Days` range, checks the output path, and rejects tuning-association collection unless tuning collection is enabled. `manifest.json` describes these inputs for contribution discovery; PowerShell performs the runtime validation.

## Collect alerts

From the folder containing the script, replace the placeholder with your tenant ID:

**Standard assessment:** The default command collects alerts without any alert-tuning parameters and does not create a `.tuning.json` file. Optional alert-tuning collection is **experimental** because it relies on an unsupported internal Defender portal API, not a Microsoft-supported API; it may change, fail, or return incomplete data.

```powershell
.\Get-TriageAgentAssessment.ps1 -TenantId '<tenant-guid>' -Days 30
```

`-Days` accepts 1 through 365 and defaults to 30. Files are written to `output` beside the script unless you specify `-OutputDirectory`.

To collect an optional tuning-rule snapshot:

```powershell
.\Get-TriageAgentAssessment.ps1 -TenantId '<tenant-guid>' -Days 30 -IncludeTuningRules
```

To also attempt collection of alert IDs associated with each rule:

```powershell
.\Get-TriageAgentAssessment.ps1 -TenantId '<tenant-guid>' -Days 30 -IncludeTuningRules -IncludeTuningRuleAlerts
```

![PowerShell alert collection](./screenshots/powershell-script.png)

Association collection is optional, can be slow, and uses an experimental 180-day portal query; its retention and completeness are not verified. The association query filters by `timeGenerated`, while Graph collection filters by `createdDateTime`. The collections are not an atomic snapshot. If requested tuning collection fails, the script reports an error rather than producing a partial assessment.

## Open the dashboard

1. Open [dashboard/Triage-Assessment-Dashboard.html](./dashboard/Triage-Assessment-Dashboard.html) directly in a browser. Keep the HTML, CSS, JavaScript and images together.
2. Select **Upload files** and load the CSV. Include the matching `.metadata.json` and, if collected, `.tuning.json` files from the same run.
3. Explore the views or export an assessment report.

![Dashboard file upload](./screenshots/upload-files.png)

The dashboard processes files locally in the browser; it does not upload them to a service. Graph collection requires network access and optional tuning collection also connects to the Defender portal. The sidebar's **Info** disclosure contains the author profile and an external LinkedIn link, which opens only when selected.

## Output and data safety

The collector generates:

| File | Contents |
| --- | --- |
| `triage-assessment-<timestamp>.csv` | Collected alert rows |
| `triage-assessment-<timestamp>.metadata.json` | Collection interval, tenant and collection metadata |
| `triage-assessment-<timestamp>.tuning.json` | Optional tuning snapshot and, if requested, observed alert associations |

![Assessment output files](./screenshots/outputs.png)

These files and dashboard exports can contain sensitive tenant information, including alert details and comments. Store them securely. Generated files are not excluded from Git; avoid writing real tenant data into a repository worktree, and review `git status` and staged changes before publishing. Never commit real tenant data.

## Cost implications

The tool does not deploy Azure resources. It makes Microsoft Graph requests and, only when requested, connects to the Defender portal; applicable licensing, service entitlements, throttling and any related costs depend on your tenant and existing agreements. Confirm these with your administrator before use.

## Interpreting coverage and tuning

The dashboard uses exact title matching, ignoring case and surrounding spaces, against its bundled catalog. A match does not verify product support, agent configuration, licensing, permissions, scoping or execution. A missing match does not prove an alert is unsupported; the published list may have changed.

The Triage Agent does not triage alerts already resolved by alert tuning. The experimental tuning view is intended to identify possible overlap and rules to investigate. An observed association does **not** prove which rule resolved an alert or when; a missing association does not establish that the alert is eligible or available to the agent. Review a rule's purpose and operational impact before changing or disabling it.

The bundled catalog is `triage-public-preview-2026-12-02`, based on the Microsoft Learn list consulted on December 2, 2026, including titles marked preview. Its entries are embedded in the dashboard JavaScript.

## Cleanup

The tool does not create cloud resources or change alerts and tuning rules. Securely delete the generated CSV, metadata, optional tuning snapshot and any exported reports when they are no longer needed. Close the PowerShell session after collection; if you continue using that session, run `Disconnect-MgGraph` to clear its Graph authentication context. An administrator can revoke delegated Graph consent if it is no longer needed, after checking whether other applications rely on it.

## Tests and limitations

No automated contribution tests are included. Repository validation checks package structure and metadata but does not execute this collector, call Microsoft Graph, or test the dashboard. Validate the tool in a non-production tenant with authorized access, inspect sanitized results, and do not use real tenant data in public examples or screenshots. See [contribution validation](../../docs/contribution-validation.md) for the scope of repository checks.

## References and attribution

- [Triage Agent documentation and prerequisites](https://learn.microsoft.com/en-us/security/agentic-security/triage-agent)
- [Microsoft Graph: list alerts](https://learn.microsoft.com/en-us/graph/api/security-list-alerts_v2?view=graph-rest-1.0)
- [Defender alert tuning](https://learn.microsoft.com/en-us/defender-xdr/investigate-alerts#tune-an-alert)
- [XDRInternals: Get-XdrConfigurationAlertTuning](https://github.com/MSCloudInternals/XDRInternals/blob/b80a44bf9d4a46125635d9a8760e59a809eb14e8/XDRInternals/functions/Get-XdrConfigurationAlertTuning.ps1)

Parts of the Defender connection approach are based on XDRInternals. Its copyright and MIT permission notice are retained in the PowerShell script. This project is a community tool and is not an official Microsoft product.
