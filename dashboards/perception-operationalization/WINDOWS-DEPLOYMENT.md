# Deploy Perception Operationalization Dashboard on Windows Server or a Windows VM

The dashboard keeps the `PerceptionAgentInsights` storage folder for compatibility with existing installations.

Use this guide to run the customer ZIP on an existing Windows host or a new
VM. The analyst connects to the Windows desktop, then runs PowerShell and
the browser **inside that desktop**. No IIS, Azure hosting, Node.js or
database server is required.

**Use a host dedicated to one analyst.** This is not a shared web portal.
Other users on the same machine can reach its local listener, even from
different desktop sessions. Entra sign-in authorizes collection, not access
to saved reports. If the server is shared, use a dedicated VM instead.

## 1. Choose the host (administrator)

| Starting point | What to do |
| --- | --- |
| Existing on-premises Windows Server | Confirm Desktop Experience is installed and interactive browser sign-in is permitted. Do not use Server Core or a domain controller. |
| New Windows VM | In your virtualization platform, create a private VM from an approved, supported Windows desktop or Windows Server Desktop Experience image. Attach encrypted persistent storage, connect to a managed network and start the VM. |

1. Apply security updates, endpoint protection and your organization's Windows baseline.
2. Assign the analyst a named, non-administrator account with a persistent local profile. Limit other access to trusted administrators.
3. Use the console or an approved private remote desktop gateway with MFA. Do not expose RDP to the internet. For a cloud VM, avoid a public IP and use private access or a service such as Azure Bastion.
4. Allow outbound HTTPS (TCP 443) to Microsoft Entra sign-in and Microsoft Graph, including `login.microsoftonline.com`, `graph.microsoft.com` and your organization's required identity endpoints. Foundry is optional.
5. **Do not open inbound port 8766**, forward it, tunnel it or publish the dashboard through a reverse proxy.

## 2. Prepare the desktop

1. Install a maintained [PowerShell 7 release](https://learn.microsoft.com/powershell/scripting/install/installing-powershell-on-windows) (minimum 7.2) and a supported browser such as Microsoft Edge.
2. Sign in as the analyst. Open **PowerShell 7** (`pwsh`), not Windows PowerShell 5.1. Do not run as administrator.
3. Run `$PSVersionTable.PSVersion` to confirm the version. Confirm the browser opens on the host, not on the remote user's device.
4. Obtain the customer ZIP through an approved channel. If the distributor provides a SHA-256 checksum separately, compare it with `Get-FileHash` on the ZIP before extraction. Stop if it differs.

## 3. Extract the package and separate the evidence

For a Git checkout, copy the entire `dashboards\perception-operationalization`
folder to `%LOCALAPPDATA%\PerceptionAgentInsights\Release\v01` (so that
`Start-App.ps1` is directly inside `v01`). Create the sibling evidence directory
`%LOCALAPPDATA%\PerceptionAgentInsights\Evidence`, check permissions as described
below and skip the ZIP commands.

In PowerShell, replace the example ZIP path with the downloaded file's path.
Use a fresh installation folder. The commands keep evidence outside the
application folder so an upgrade does not overwrite the workspace.

```powershell
$zip = 'C:\Downloads\customer.zip'
$root = Join-Path $env:LOCALAPPDATA 'PerceptionAgentInsights'
$install = Join-Path $root 'Release'
$data = Join-Path $root 'Evidence'
Expand-Archive -LiteralPath $zip -DestinationPath $install -ErrorAction Stop
New-Item -ItemType Directory -Path $data -Force
Get-Item "$install\v01\Start-App.ps1"
```

Confirm the script is listed. In File Explorer, check **Properties > Security**
on `%LOCALAPPDATA%\PerceptionAgentInsights`. The analyst needs write access;
unrelated users must not have access. Ask IT to correct broad permissions
before continuing. Do not use a temporary disk, shared drive or synced folder.

## 4. Start the dashboard

Run this block on first launch and after each restart:

```powershell
$root = Join-Path $env:LOCALAPPDATA 'PerceptionAgentInsights'
Set-Location "$root\Release\v01" -ErrorAction Stop
.\Start-App.ps1 -DataDirectory "$root\Evidence"
```

Leave PowerShell open. In the **host's browser**, open
`http://127.0.0.1:8766/`. A new workspace opens **Data & Settings**.
If script execution is blocked, ask IT to approve the package under local
policy. Do not disable execution controls.

## 5. Configure Microsoft Entra access (registration owner)

1. In the [Entra admin center](https://entra.microsoft.com/), select the evidence tenant. Open **Entra ID > App registrations**.
2. Use an approved registration or select **New registration**, name it `Perception Operationalization Dashboard`, choose accounts in this organizational directory only and select **Register**.
3. Under **Authentication**, add a **Web** platform with redirect URI `http://localhost:8766/auth/callback`. Save it. This is not the dashboard address. Do not substitute the server name.
4. Under **API permissions > Add a permission > Microsoft Graph > Delegated permissions**, add `SecurityIncident.Read.All` and `Perception.Read.All`. Have an authorized administrator grant consent. Verify the analyst can read both services.
5. From **Overview**, provide the analyst with the **Directory (tenant) ID** and **Application (client) ID**.
6. Under **Certificates & secrets > Client secrets**, create a secret with an approved expiry. Record its rotation date. Transfer the **Value**, not the secret ID, through an approved secret manager.

## 6. Save credentials and collect (analyst)

1. Open **Data & Settings > Workspace data**. Enter the tenant and client IDs. Check the tenant carefully: saving binds this workspace to that tenant.
2. Enter the value in the masked **Client secret** field and select **Save securely**. Decline browser password saving. Never paste the value into PowerShell.
3. Leave **Refresh scope** at **Since last successful pull**. Choose 1-7 days for the initial collection.
4. Select **Collect / refresh data** and complete Microsoft sign-in inside the same desktop with the authorized work account.
5. Wait for **Collection health** to show completion for **both** Defender and Perception. A partial snapshot is not a successful first run. Check the affected source before using **Retry**.
6. Open **Work & Outcomes > Defender comparison**. Inspect a match if available. No matches can simply mean there was no linked work in the selected period.

Foundry is not required. For optional model setup, see the [customer guide](./README.md).

## 7. Verify restart and plan ongoing operation

1. When collection is idle, press **Ctrl+C** in PowerShell. Repeat step 4 under the same Windows account. Confirm the expected snapshot date and tenant, then select **Refresh** to verify access. Sign in again if prompted.
2. If setup appears unexpectedly, stop and check the account and `-DataDirectory` before saving anything. For redirect errors, compare the Web URI with the one shown in **Workspace data**. If port 8766 is occupied, use `-Port 8767` on every launch and update the registration to the displayed callback.
3. Stop the app before signing out or rebooting. Closing the browser alone does not stop it. This release does not run as an unattended Windows service.
4. Back up the stopped `Evidence` folder to restricted encrypted storage and test restoration. Apply your evidence retention policy: seven days limits collection, not retention. Readiness reviews live in the browser profile, not the evidence backup. Keep the same browser profile, address and port.
5. Windows DPAPI protects the secret under the analyst's profile in `%LOCALAPPDATA%\PerceptionAgentInsights\Credentials`, not the evidence files. On migration, use **Replace secret** rather than copying encrypted credentials. For rotation, verify collection with the new secret before revoking the old one in Entra. **Remove secret** only removes the local copy.
