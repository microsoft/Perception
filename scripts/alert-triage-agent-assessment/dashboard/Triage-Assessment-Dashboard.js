'use strict';

const defaultCatalogDefinition = {
    "SchemaVersion":  "1.0",
    "Id":  "triage-public-preview-2026-12-02",
    "CatalogDate":  "2026-12-02",
    "CatalogSource":  "https://learn.microsoft.com/en-us/security/agentic-security/triage-agent",
    "SupportStatus":  "PublicPreview",
    "Notes":  [
                  "Single bundled catalog from the Microsoft Learn Supported alerts section, retrieved on 2026-12-02; includes published alerts marked preview.",
                  "Contains only titles published in the referenced section; no unpublished titles or inferred aliases.",
                  "Trailing (preview) annotations in the documentation indicate availability and are not included in alert titles. Other spelling, punctuation and capitalization are retained.",
                  "Matching remains exact after trimming and case folding. A title match is a nominal candidate, not confirmation of agent eligibility.",
                  "Existing Graph service/detection-source scope conventions are retained, including Entra, App Governance and MDA policy sources. Workload categories are not Graph product identifiers.",
                  "Tuning impact, licensing, permissions and operational prerequisites are not verified by this catalog."
              ],
    "Provenance":  {
                       "SourceKind":  "MicrosoftLearn",
                       "SourceSection":  "Supported alerts",
                       "DocumentUpdatedAt":  "2026-12-01T23:32:00Z",
                       "DocumentCommitId":  "8b7c00c73103e3647c10994acd10ab358fdda219",
                       "RetrievedOn":  "2026-12-02",
                       "PublishedTitleCount":  142,
                       "PreviewAnnotatedTitleCount":  58,
                       "CatalogTitleCount":  142,
                       "AddedAliases":  []
                   },
    "Scope":  {
                  "Label":  "Assessment-scope alerts",
                  "Rules":  [
                                {
                                    "ServiceSources":  [
                                                           "microsoftDefenderForEndpoint",
                                                           "microsoftDefenderForIdentity",
                                                           "microsoftDefenderForCloudApps",
                                                           "microsoftDefenderForOffice365",
                                                           "microsoft365Defender",
                                                           "microsoftDefenderForCloud",
                                                           "microsoftSecurityForAI"
                                                       ],
                                    "DetectionSources":  [

                                                         ],
                                    "ExcludedDetectionSources":  [
                                                                     "manual",
                                                                     "customTi",
                                                                     "nrtAlerts",
                                                                     "scheduledAlerts",
                                                                     "appGovernancePolicy",
                                                                     "cloudAppSecurity",
                                                                     "customDetection"
                                                                 ]
                                },
                                {
                                    "ServiceSources":  [
                                                           "azureAdIdentityProtection"
                                                       ],
                                    "DetectionSources":  [

                                                         ],
                                    "ExcludedDetectionSources":  [
                                                                     "manual",
                                                                     "customTi",
                                                                     "nrtAlerts",
                                                                     "scheduledAlerts",
                                                                     "appGovernancePolicy",
                                                                     "cloudAppSecurity",
                                                                     "customDetection"
                                                                 ]
                                },
                                {
                                    "ServiceSources":  [
                                                           "microsoftAppGovernance"
                                                       ],
                                    "DetectionSources":  [
                                                             "appGovernanceDetection"
                                                         ],
                                    "ExcludedDetectionSources":  [

                                                                 ]
                                },
                                {
                                    "ServiceSources":  [
                                                           "microsoftDefenderForCloudApps"
                                                       ],
                                    "DetectionSources":  [
                                                             "cloudAppSecurity"
                                                         ],
                                    "ExcludedDetectionSources":  [

                                                                 ]
                                }
                            ]
              },
    "TitlesByWorkload":  {
                             "CloudApp":  [
                                              "Suspicious OAuth app registration",
                                              "Suspicious OAuth app registered through Azure CLI or PowerShell",
                                              "Malicious OAuth application added by a compromised user",
                                              "Suspicious OAuth app-related activity by a compromised user",
                                              "Suspicious creation of OAuth app by compromised user",
                                              "Compromised user granting consent or adding malicious service principal to a legitimate application",
                                              "Suspicious addition of app role assignments to service principal",
                                              "Suspicious Service Principal sign in following credential addition",
                                              "Suspicious service principal sign-in following credential addition",
                                              "Suspicious application activity after Service Principal credential addition",
                                              "Malicious OAuth application sign-in by an emerging threat actor",
                                              "Malicious OAuth application sign-in by known threat actor Flax Typhoon",
                                              "Suspicious consent given to a rare high-privilege OAuth app followed by a risky sign-in",
                                              "Newly added OAuth application accessing Teams Messages folder via email client",
                                              "Suspicious email forwarding rule created by third-party app",
                                              "OAuth application activity from an uncommonly visited ISP",
                                              "Newly registered application accessed mailbox via Graph API",
                                              "OAuth application exhibiting anomalous Graph API activity",
                                              "Suspicious mail access activity by OAuth application following role assignment",
                                              "Suspicious service principal account used for SharePoint activities",
                                              "Teams access via graph api followed by application or service principal creation",
                                              "Suspicious Teams access via Graph API"
                                          ],
                             "Cloud":  [
                                           "A command line executed within a container contains a suspicious DNS",
                                           "A command line executed within a container contains a suspicious IP address",
                                           "A drift binary detected executing in the container",
                                           "Access to cloud metadata service detected",
                                           "Access to kubelet kubeconfig file detected",
                                           "Account added to sudo group",
                                           "An uncommon connection attempt detected",
                                           "Anonymity network activity",
                                           "Attempt to create a new Linux namespace from a container detected",
                                           "Blocked binary drift executing in the container",
                                           "Command within a container accessed ld.so.preload",
                                           "Command within a container running with high privileges",
                                           "Communication with possible phishing domain",
                                           "Communication with suspicious domain identified by threat intelligence",
                                           "Communication with suspicious random domain name",
                                           "Detected file download from a known malicious source",
                                           "Detected possible disabling of security tools",
                                           "Detected possible tampering of security configurations",
                                           "Detected suspicious termination of security process",
                                           "Digital currency mining activity",
                                           "Digital currency mining related behavior detected",
                                           "Docker build operation detected on a Kubernetes node",
                                           "Kubernetes CPU optimization detected.",
                                           "Kubernetes crypto-miner process kills detected",
                                           "Kubernetes penetration testing tool detected",
                                           "Malicious Axios supply chain activity detected",
                                           "Microsoft Defender for Cloud Kubernetes Malware execution blocked.",
                                           "Microsoft Defender for Cloud Kubernetes Malware execution detected.",
                                           "Microsoft Defender for Cloud Malware execution blocked test alert (not a threat).",
                                           "Microsoft Defender for Cloud test alert (not a threat).",
                                           "Microsoft Defender for Cloud test alert (not a threat): Communication with test domain identified by threat intelligence",
                                           "Network Scanning Tool Detected",
                                           "Permissions to run a binary from a suspicious folder has been granted after download",
                                           "Possible access to a cryptocurrency mining pool detected",
                                           "Possible AI Tools Reconnaissance Detected",
                                           "Possible attack tool detected",
                                           "Possible credential access tool detected",
                                           "Possible Cryptocoinminer download detected",
                                           "Possible executable detected in a command line, encoded in Base64",
                                           "Possible exploitation of java based program has been detected",
                                           "Possible Impairing of Command History Logging",
                                           "Possible Log Tampering Activity Detected",
                                           "Possible malicious web shell detected",
                                           "Possible Post-Compromise Activity Detected in CICD Runner",
                                           "Possible Secret Reconnaissance Detected",
                                           "Possible web service exploitation by using path traversal",
                                           "Possible Web Shell Activity Detected",
                                           "Potential backdoor installations from running processes",
                                           "Potential Backdoor Utilities or Proxy Binaries Detected",
                                           "Potential base64 encoded shell script execution",
                                           "Potential port forwarding to external IP address",
                                           "Potential React2Shell command injection detected",
                                           "Potential reverse shell detected",
                                           "Process associated with digital currency mining detected",
                                           "Process Invocation By a DB Process Detected",
                                           "Process seen accessing the SSH authorized keys file in an unusual way",
                                           "Sensitive Files Access Detected",
                                           "Sha1-Hulud Campaign Detected: Possible command injection to exfiltrate credentials",
                                           "SSH server is running inside a container",
                                           "Suspicious access to workload identity token or service account token detected",
                                           "Suspicious Bind Mount Used to Hide Process Artifacts on Container Detected",
                                           "Suspicious Cloudflare Tunnel Activity Detected",
                                           "Suspicious Cron operations in command line detected",
                                           "Suspicious download using curl and wget with public IP",
                                           "Suspicious file attribute changes using chattr detected",
                                           "Suspicious file timestamp modification",
                                           "Suspicious Netcat activity detected on a Kubernetes node",
                                           "Suspicious PHP execution detected",
                                           "Suspicious Proxyware or Traffic monetizers detected in command line",
                                           "Suspicious request to Kubernetes API",
                                           "Suspicious unpacking of container images detected",
                                           "Suspicious usage of shred command on hidden files detected",
                                           "Timestamp Reverted to a DateTime value in the past: Possible Tampering Detected",
                                           "Unusual access to bash history file",
                                           "Usage of OAST domain detected"
                                       ],
                             "Email":  [
                                           "Email reported by user as malware or phish",
                                           "A user clicked through to a potentially malicious URL",
                                           "A potentially malicious URL click was detected"
                                       ],
                             "Endpoint":  [
                                              "Suspicious PowerShell command line"
                                          ],
                             "Identity":  [
                                              "Password spray",
                                              "Possible BEC-related inbox rule",
                                              "Account compromised following a password-spray attack",
                                              "Anomalous email-sending activity from a risky user",
                                              "Compromised user account identified in AiTM activity",
                                              "Compromised user account identified in BEC activity",
                                              "Compromised user account identified in Password Spray activity",
                                              "Compromised user account identified in anomalous authentication pattern activity",
                                              "Compromised user account identified in credential compromise activity",
                                              "Malicious sign in from recognized attacker infrastructure",
                                              "Device registration after potential device code phishing",
                                              "Compromised user account identified in Phishing activity",
                                              "Compromised user account identified in known threat actor activity",
                                              "Compromised user account identified in session cookie theft activity",
                                              "Anomalous Microsoft Graph API activity after potential device code phishing",
                                              "Suspicious behavior: Multiple failed login attempts",
                                              "Anomalous Token",
                                              "Anonymous IP address",
                                              "Authentication with compromised credentials",
                                              "Atypical travel",
                                              "Malicious IP address",
                                              "Verified threat actor IP",
                                              "Suspicious Browser",
                                              "Threat Intelligence Session",
                                              "Unfamiliar sign-in properties",
                                              "Compromised user sign-in",
                                              "Authentication from password-spraying infrastructure",
                                              "Malicious Azure sign-in through session cookie hijacking",
                                              "User compromised through session cookie hijack",
                                              "Malicious sign in from an IP address associated with recognized attacker infrastructure",
                                              "User exhibiting spike in distinct application-resource access combinations",
                                              "Suspicious addition of default third_party MFA method to user account",
                                              "Suspicious Entra device join or registration",
                                              "Suspicious Entra Graph API query observed",
                                              "Anomalous Microsoft Teams login from web client",
                                              "Potential user account compromise identified through attack analysis",
                                              "Compromised user account in a recognized attack pattern",
                                              "Mass delete",
                                              "Impossible travel activity",
                                              "Malicious sign-in signature from known AiTM infrastructure",
                                              "Account compromise through anomalous password spray or credential compromise activity"
                                          ]
                         }
};

const $ = id => document.getElementById(id);
const defaultCatalog = parseCatalog(JSON.stringify(defaultCatalogDefinition));
const state = {
  rows: null, assessmentRows: null, catalog: defaultCatalog, visibleRows: null, csvName: '',
  metadata: null, validMetadata: null, metadataName: '', page: 0, openPage: 0, rawPage: 0,
  tuning: null, tuningName: '', tuningCount: null, tuningPage: 0, drilldown: null, openDrilldown: null,
  shown: { coverage: [], open: [], raw: [], tuning: [] },
  sorts: { coverage: { field: 'Count', direction: -1 }, open: { field: 'Count', direction: -1 }, raw: { field: '', direction: 1 }, tuning: { field: 'Id', direction: 1 } }
};
const openPanel = $('openPanel');
[...$('nominalPanel').children].forEach(child => openPanel.append(child.cloneNode(true)));
openPanel.querySelectorAll('[id]').forEach(element => { element.id = 'open-' + element.id; });
openPanel.querySelectorAll('[data-clear]').forEach(element => { element.dataset.clear = 'open'; });
openPanel.querySelectorAll('[data-export]').forEach(element => { element.dataset.export = 'open'; });
const coverageElement = (kind, id) => $(kind === 'open' ? 'open-' + id : id);
const openNotice = document.createElement('p'); openNotice.id = 'openSnapshotNote'; openNotice.className = 'card-sub catalog-info';
openPanel.prepend(openNotice);
openPanel.querySelector('h2').textContent = 'Open alerts at collection';
coverageElement('open', 'productCoverageDescription').textContent = 'Open alerts by product, including products outside the assessment scope.';
coverageElement('open', 'coverageProductFlowDescription').textContent = 'Open in-scope alerts and potential candidates at collection, based on exact title matches. Zero-candidate branches are omitted. Grey products, including Security for AI, have no dedicated workload in the published alert list. Eligibility and tuning impact are not confirmed.';
const openTableDescription = coverageElement('open', 'coverageView').closest('.details').querySelector('.section-heading p');
openTableDescription.textContent = 'Open in-scope alerts. Table filters do not change summaries. Group shares use all open alerts and open in-scope alerts. Tuning impact not assessed.';
coverageElement('open', 'total').previousElementSibling.querySelector('span').textContent = 'Open in-scope alerts';
coverageElement('open', 'total').nextElementSibling.textContent = 'Selected scope, open at collection';
coverageElement('open', 'donutValue').nextElementSibling.textContent = 'of open in-scope alerts';
const fmt = new Intl.NumberFormat('en-US');
const labels = { TitleMatch: 'Potentially analyzable', NotInCatalog: 'No title match', Unknown: 'Missing title' };
const coverageOf = row => row.NominalCoverage === 'TitleMatch' || row.NominalCoverage === 'NotInCatalog' ? row.NominalCoverage : 'Unknown';
const productNames = new Map([
  ['microsoftdefenderforendpoint', 'Microsoft Defender for Endpoint'],
  ['microsoftdefenderforidentity', 'Microsoft Defender for Identity'],
  ['microsoftdefenderforcloudapps', 'Microsoft Defender for Cloud Apps'],
  ['microsoftdefenderforoffice365', 'Microsoft Defender for Office 365'],
  ['microsoft365defender', 'Microsoft Defender XDR'],
  ['microsoftdefenderforcloud', 'Microsoft Defender for Cloud'],
  ['azureadidentityprotection', 'Microsoft Entra ID Protection'],
  ['microsoftappgovernance', 'Microsoft Defender for Cloud Apps - App Governance'],
  ['datalossprevention', 'Microsoft Purview Data Loss Prevention'],
  ['microsoftdatalossprevention', 'Microsoft Purview Data Loss Prevention'],
  ['microsoftinsiderriskmanagement', 'Microsoft Purview Insider Risk Management'],
  ['microsoftsentinel', 'Microsoft Sentinel'],
  ['microsoftthreatintelligence', 'Microsoft Defender Threat Intelligence'],
  ['microsoftsecurityforai', 'Microsoft Defender Security for AI']
]);
const detectionNames = new Map([
  ['unknown', 'Unknown source'],
  ['unknownfuturevalue', 'Unknown future source'],
  ['antivirus', 'Antivirus'],
  ['smartscreen', 'Microsoft Defender SmartScreen'],
  ['customti', 'Custom threat intelligence'],
  ['automatedinvestigation', 'Automated investigation'],
  ['microsoftthreatexperts', 'Microsoft Threat Experts'],
  ['customdetection', 'Custom detection'],
  ['cloudappsecurity', 'Cloud App Security'],
  ['manual', 'Manual detection'],
  ['appgovernancepolicy', 'App governance policy'],
  ['appgovernancedetection', 'App governance detection'],
  ['microsoftdefenderforiot', 'Microsoft Defender for IoT'],
  ['microsoftdefenderforservers', 'Microsoft Defender for Servers'],
  ['microsoftdefenderforstorage', 'Microsoft Defender for Storage'],
  ['microsoftdefenderfordns', 'Microsoft Defender for DNS'],
  ['microsoftdefenderfordatabases', 'Microsoft Defender for Databases'],
  ['microsoftdefenderforcontainers', 'Microsoft Defender for Containers'],
  ['microsoftdefenderfornetwork', 'Microsoft Defender for Network'],
  ['microsoftdefenderforappservice', 'Microsoft Defender for App Service'],
  ['microsoftdefenderforkeyvault', 'Microsoft Defender for Key Vault'],
  ['microsoftdefenderforresourcemanager', 'Microsoft Defender for Resource Manager'],
  ['microsoftdefenderforapimanagement', 'Microsoft Defender for API Management'],
  ['nrtalerts', 'Microsoft Sentinel NRT alerts'],
  ['scheduledalerts', 'Microsoft Sentinel scheduled alerts'],
  ['microsoftdefenderthreatintelligenceanalytics', 'Microsoft Sentinel threat intelligence alerts'],
  ['builtinml', 'Microsoft Sentinel built-in ML'],
  ['microsoftdefenderforaiservices', 'Microsoft Defender for AI Services'],
  ['securitycopilot', 'Microsoft Security Copilot']
]);
const defenderSources = new Set([
  'microsoftdefenderforendpoint', 'microsoftdefenderforidentity', 'microsoftdefenderforcloudapps',
  'microsoftdefenderforoffice365', 'microsoft365defender', 'microsoftdefenderforcloud', 'microsoftsecurityforai'
]);
const defenderProducts = new Set([...defenderSources, 'microsoftappgovernance', 'microsoftthreatintelligence']);
const noDedicatedFlowWorkload = new Set(['microsoftsentinel', 'datalossprevention', 'microsoftinsiderriskmanagement', 'microsoftsecurityforai']);
const excludedProducts = new Set(['datalossprevention', 'microsoftdatalossprevention', 'microsoftinsiderriskmanagement', 'azureadidentityprotection', 'microsoftsentinel']);
const isOriginProduct = row => {
  const source = (row.ServiceSource || '').toLowerCase();
  return defenderProducts.has(source) || source === 'azureadidentityprotection';
};
const customSources = new Set(['manual', 'customti', 'nrtalerts', 'scheduledalerts', 'appgovernancepolicy', 'cloudappsecurity', 'customdetection']);
function classifyAlert(row) {
  const source = (row.DetectionSource || '').toLowerCase();
  const service = (row.ServiceSource || '').toLowerCase();
  if (service === 'azureadidentityprotection') return 'builtIn';
  if (service === 'microsoftdefenderforcloudapps' && source === 'cloudappsecurity') return 'builtIn';
  if (customSources.has(source)) return 'custom';
  if (defenderProducts.has(service)) return 'builtIn';
  return 'unclassified';
}
const coverageRows = () => state.assessmentRows === null ? null : state.assessmentRows.filter(row => row.AssessmentInScope);
const statusAtCollection = row => (row.StatusAtCollection || '').trim().toLowerCase();
const isOpenAtCollection = row => ['new', 'inprogress'].includes(statusAtCollection(row));
const openAssessmentRows = () => state.assessmentRows === null ? null : state.assessmentRows.filter(isOpenAtCollection);
const coverageRowsFor = kind => kind === 'open' ?
  (openAssessmentRows() === null ? null : openAssessmentRows().filter(row => row.AssessmentInScope)) : coverageRows();
const productLabel = source => source ? productNames.get(source.toLowerCase()) || source : '(Source unavailable)';
function groupAlertProducts(rows) {
  const groups = new Map();
  for (const row of rows || []) {
    const source = (row.ServiceSource || '').toLowerCase();
    const key = source === 'microsoftdatalossprevention' ? 'datalossprevention' : source;
    if (!groups.has(key)) groups.set(key, {
      source: key, name: productLabel(row.ServiceSource || ''), total: 0,
      split: isOriginProduct(row), custom: 0, builtIn: 0
    });
    const group = groups.get(key);
    group.total++;
    if (group.split) group[classifyAlert(row)]++;
  }
  return [...groups.values()].sort((a, b) => b.total - a.total || a.name.localeCompare(b.name));
}
function detectionLabel(source) {
  if (!source) return '(Unavailable)';
  const key = source.toLowerCase();
  if (detectionNames.has(key)) return detectionNames.get(key);
  if (productNames.has(key)) return productNames.get(key);
  if (/^\d+$/.test(source)) return 'Unrecognized code (' + source + ')';
  return source.replace(/([a-z0-9])([A-Z])/g, '$1 $2').replace(/([A-Z])([A-Z][a-z])/g, '$1 $2').replace(/^./, char => char.toUpperCase());
}
function parseCsv(text) {
  text = text.replace(/^\uFEFF/, '');
  const records = []; let record = [], field = '', quoted = false, closed = false, atStart = true;
  for (let i = 0; i < text.length; i++) {
    const c = text[i];
    if (quoted) {
      if (c === '"') {
        if (text[i + 1] === '"') { field += '"'; i++; } else { quoted = false; closed = true; }
      } else field += c;
    } else if (c === ',') {
      record.push(field); field = ''; atStart = true; closed = false;
    } else if (c === '\n' || c === '\r') {
      if (c === '\r' && text[i + 1] === '\n') i++;
      record.push(field); records.push(record); record = []; field = ''; atStart = true; closed = false;
    } else if (c === '"' && atStart && !closed) {
      quoted = true; atStart = false;
    } else {
      if (closed || c === '"') throw new Error('Invalid CSV format: unexpected quotation mark.');
      field += c; atStart = false;
    }
  }
  if (quoted) throw new Error('Invalid CSV format: unclosed quotation mark.');
  if (field !== '' || record.length || closed) { record.push(field); records.push(record); }
  if (!records.length) throw new Error('The CSV is empty.');
  const headers = records.shift();
  if (new Set(headers).size !== headers.length) throw new Error('The CSV contains duplicate headers.');
  for (const required of ['AlertId', 'Title', 'ServiceSource', 'Severity', 'StatusAtCollection']) {
    if (!headers.includes(required)) throw new Error('Missing required column: ' + required);
  }
  return records.map((values, i) => {
    if (values.length !== headers.length) throw new Error('Invalid column count in row ' + (i + 2) + '.');
    const row = Object.create(null);
    headers.forEach((name, j) => { row[name] = values[j]; });
    return row;
  });
}
function parseCatalog(text) {
  const profile = JSON.parse(text.replace(/^\uFEFF/, ''));
  const object = value => value !== null && typeof value === 'object' && !Array.isArray(value);
  const cleanString = value => typeof value === 'string' && value.trim() !== '' && value === value.trim();
  if (!object(profile) || profile.SchemaVersion !== '1.0' || typeof profile.Id !== 'string' || !/^[A-Za-z0-9][A-Za-z0-9._-]*$/.test(profile.Id)) {
    throw new Error('Invalid catalog schema version or ID.');
  }
  const date = typeof profile.CatalogDate === 'string' && /^\d{4}-\d{2}-\d{2}$/.test(profile.CatalogDate) ? new Date(profile.CatalogDate + 'T00:00:00Z') : new Date(NaN);
  if (Number.isNaN(date.getTime()) || date.toISOString().slice(0, 10) !== profile.CatalogDate ||
    typeof profile.CatalogSource !== 'string' || !/^https:\/\//i.test(profile.CatalogSource) || !URL.canParse(profile.CatalogSource)) {
    throw new Error('Catalog requires a valid CatalogDate (yyyy-MM-dd) and HTTPS CatalogSource.');
  }
  if (!object(profile.Scope) || !cleanString(profile.Scope.Label) || !Array.isArray(profile.Scope.Rules) || !profile.Scope.Rules.length) {
    throw new Error('Catalog requires a scope label and at least one scope rule.');
  }
  const rules = profile.Scope.Rules.map(rule => {
    const fields = ['ServiceSources', 'DetectionSources', 'ExcludedDetectionSources'];
    if (!object(rule) || Object.keys(rule).some(name => !fields.includes(name))) throw new Error('Invalid catalog scope rule.');
    const values = fields.map(field => {
      if (!Array.isArray(rule[field]) || (field === 'ServiceSources' && !rule[field].length) || !rule[field].every(cleanString)) {
        throw new Error('Catalog scope lists must be arrays of non-empty strings; ServiceSources must not be empty.');
      }
      const set = new Set(rule[field].map(value => value.toLowerCase()));
      if (set.size !== rule[field].length) throw new Error('Duplicate value in catalog scope ' + field + '.');
      return set;
    });
    const [services, detections, excluded] = values;
    if ([...detections].some(value => excluded.has(value))) throw new Error('A scope rule cannot both include and exclude the same detection source.');
    return { services, detections, excluded };
  });
  if (!object(profile.TitlesByWorkload)) throw new Error('Catalog requires TitlesByWorkload.');
  const titles = new Map();
  Object.entries(profile.TitlesByWorkload).forEach(([workload, list]) => {
    if (!cleanString(workload) || !Array.isArray(list)) throw new Error('Each catalog workload must contain an array of titles.');
    list.forEach(title => {
      if (!cleanString(title)) throw new Error('Catalog titles must be non-empty strings without leading or trailing whitespace.');
      const key = title.toLowerCase();
      if (titles.has(key)) throw new Error('Duplicate catalog title: ' + title);
      titles.set(key, workload);
    });
  });
  if (!titles.size) throw new Error('Catalog must contain at least one title.');
  if (profile.SupportStatus !== undefined && !cleanString(profile.SupportStatus)) throw new Error('Catalog SupportStatus must be a non-empty string when supplied.');
  return { id: profile.Id, date: profile.CatalogDate, source: profile.CatalogSource, scopeLabel: profile.Scope.Label, supportStatus: profile.SupportStatus || '', rules, titles };
}
function scopeDecision(row, catalog) {
  const service = (row.ServiceSource || '').toLowerCase(), detection = (row.DetectionSource || '').toLowerCase();
  const relevant = catalog.rules.map((rule, index) => ({ rule, index })).filter(entry => entry.rule.services.has(service));
  const match = relevant.find(({ rule }) => (!rule.detections.size || rule.detections.has(detection)) && !rule.excluded.has(detection));
  if (match) return { included: true, rule: match.index + 1, reason: 'Included by scope rule ' + (match.index + 1) + ': product and detection constraints match.' +
    (!detection ? ' Detection source is missing; this rule permits it, but origin is not verified.' : '') };
  if (!service) return { included: false, rule: null, reason: 'Missing service source prevents scope assessment.' };
  if (!relevant.length) return { included: false, rule: null, reason: 'No scope rule includes this product.' };
  return { included: false, rule: null, reason: relevant.map(({ rule, index }) => 'Rule ' + (index + 1) + ': ' +
    (rule.excluded.has(detection) ? 'detection source is explicitly excluded' : 'detection source is not in the allowed list')).join('; ') + '.' };
}
function assessRows(rows, catalog) {
  if (rows === null) return null;
  return rows.map(row => {
    const title = (row.Title || '').trim(), workload = catalog.titles.get(title.toLowerCase());
    const scope = scopeDecision(row, catalog);
    const coverage = !title ? 'Unknown' : workload !== undefined ? 'TitleMatch' : 'NotInCatalog';
    return {
      ...row,
      NominalCoverage: coverage,
      CatalogWorkload: workload || '',
      CoverageReason: coverage === 'Unknown' ? 'Missing title' : coverage === 'TitleMatch' ?
        'Exact title match only; alert type, source and prerequisites require verification' : 'Title not found in the selected catalog; variants and later additions require review',
      AssessmentSchemaVersion: '1.0',
      AssessmentCatalogId: catalog.id,
      AssessmentScopeLabel: catalog.scopeLabel,
      AssessmentInScope: scope.included,
      AssessmentScopeRule: scope.rule,
      AssessmentScopeReason: scope.reason
    };
  });
}
function refreshAssessment() {
  state.assessmentRows = assessRows(state.rows, state.catalog);
  state.drilldown = null;
  $('alertDetails').close();
  state.page = 0; $('search').value = ''; $('coverageFilter').value = 'all';
  coverageSourceFilters.forEach(filter => { $(filter.id).open = false; });
  populateFilters(coverageSourceFilters, coverageRows());
  state.openPage = 0; state.openDrilldown = null;
  coverageElement('open', 'search').value = ''; coverageElement('open', 'coverageFilter').value = 'all';
  populateFilters(openSourceFilters, coverageRowsFor('open'));
}
function error(message) { $('error').textContent = message; $('error').classList.toggle('hidden', !message); }
function setText(id, value) { $(id).textContent = value; }
const percentage = (part, total) => total ? (part / total * 100).toLocaleString('en-US', { maximumFractionDigits: 1 }) + '%' : '—';
const catalogStatusText = catalog => catalog === defaultCatalog ?
  catalog.supportStatus === 'PublicPreview' ? 'Bundled catalog · public preview' : 'Bundled catalog · nominal only' :
  'Imported catalog · nominal only';
function assessmentStats(rows) {
  const scoped = (rows || []).filter(row => row.AssessmentInScope);
  return { total: (rows || []).length, scoped: scoped.length, matched: scoped.filter(row => coverageOf(row) === 'TitleMatch').length,
    notFound: scoped.filter(row => coverageOf(row) === 'NotInCatalog').length, missingTitle: scoped.filter(row => coverageOf(row) === 'Unknown').length };
}
function groupByTitle(rows, denominatorRows = state.assessmentRows) {
  const groups = new Map(), stats = assessmentStats(denominatorRows);
  rows.forEach(row => {
    const key = JSON.stringify([(row.Title || '').trim().toLowerCase(), (row.ServiceSource || '').toLowerCase()]);
    if (!groups.has(key)) groups.set(key, { Title: (row.Title || '').trim(), ServiceSource: row.ServiceSource || '',
      NominalCoverage: row.NominalCoverage, Count: 0, Key: key });
    groups.get(key).Count++;
  });
  return [...groups.values()].map(group => ({ ...group, ShareOfCollected: stats.total ? group.Count / stats.total * 100 : null,
    ShareOfScope: stats.scoped ? group.Count / stats.scoped * 100 : null }));
}
function productCoverage(rows) {
  const groups = new Map();
  (rows || []).forEach(row => {
    const key = (row.ServiceSource || '').toLowerCase();
    if (!groups.has(key)) groups.set(key, { ServiceSource: row.ServiceSource || '', Collected: 0, InScope: 0, Matches: 0 });
    const group = groups.get(key); group.Collected++;
    if (row.AssessmentInScope) { group.InScope++; if (coverageOf(row) === 'TitleMatch') group.Matches++; }
  });
  return [...groups.values()].sort((a, b) => b.Collected - a.Collected || a.ServiceSource.localeCompare(b.ServiceSource));
}
function qualityMetrics(rows) {
  const ids = new Set(); let duplicates = 0;
  (rows || []).forEach(row => { const id = (row.AlertId || '').trim(); if (id) { if (ids.has(id)) duplicates++; ids.add(id); } });
  return [
    ['Missing titles', (rows || []).filter(row => !(row.Title || '').trim()).length],
    ['Missing products', (rows || []).filter(row => !(row.ServiceSource || '').trim()).length],
    ['Missing detection sources', (rows || []).filter(row => !(row.DetectionSource || '').trim()).length],
    ['Missing / invalid creation dates', (rows || []).filter(row => !Number.isFinite(Date.parse(row.CreatedDateTime))).length],
    ['Missing alert IDs', (rows || []).filter(row => !(row.AlertId || '').trim()).length],
    ['Duplicate alert ID rows', duplicates]
  ];
}
function dailyMatches(rows, metadata) {
  const counts = new Map(), start = metadata ? Date.parse(metadata.StartInclusiveUtc) : null, end = metadata ? Date.parse(metadata.EndExclusiveUtc) : null;
  let omitted = 0;
  const fill = metadata && end > start && end - start <= 366 * 86400000;
  if (fill) for (let time = Math.floor(start / 86400000) * 86400000; time < end; time += 86400000) counts.set(new Date(time).toISOString().slice(0, 10), 0);
  rows.forEach(row => {
    const time = Date.parse(row.CreatedDateTime);
    if (!Number.isFinite(time) || (metadata && (time < start || time >= end))) { omitted++; return; }
    const day = new Date(time).toISOString().slice(0, 10); counts.set(day, (counts.get(day) || 0) + 1);
  });
  return { entries: [...counts].sort((a, b) => a[0].localeCompare(b[0])), omitted, filled: Boolean(fill) };
}
function severityCounts(rows) {
  const counts = new Map();
  rows.forEach(row => { const name = row.Severity || '(Unavailable)'; counts.set(name, (counts.get(name) || 0) + 1); });
  return sortCounts([...counts]);
}
function appendCells(body, values) {
  const tr = document.createElement('tr');
  values.forEach(value => { const td = document.createElement('td'); td.textContent = value; tr.append(td); });
  body.append(tr); return tr;
}
function renderContext() {
  const stats = assessmentStats(state.assessmentRows), loaded = state.rows !== null, matched = (coverageRows() || []).filter(row => coverageOf(row) === 'TitleMatch');
  setText('activeCatalog', state.catalog.id);
  setText('catalogStatus', catalogStatusText(state.catalog));
  setText('catalogInfo', 'Catalog date: ' + state.catalog.date + ' · ' + fmt.format(state.catalog.titles.size) + ' titles');
  $('catalogStatus').classList.toggle('catalog-notice', state.catalog !== defaultCatalog || state.catalog.supportStatus === 'PublicPreview');
  $('exportReport').disabled = !loaded;
  const notices = ['error', 'metadataError', 'tuningError'].filter(id => !$(id).classList.contains('hidden')).map(id => $(id).textContent);
  setText('workspaceNotice', notices.join(' ')); $('workspaceNotice').classList.toggle('hidden', !notices.length);
  const show = value => loaded ? fmt.format(value) : '—';
  setText('overviewCollected', show(stats.total)); setText('overviewScoped', show(stats.scoped)); setText('overviewMatches', show(stats.matched));
  setText('overviewScopeShare', loaded ? percentage(stats.scoped, stats.total) + ' of collected alerts' : 'Selected catalog rules');
  setText('overviewMatchShare', loaded ? percentage(stats.matched, stats.scoped) + ' of scope · ' + percentage(stats.matched, stats.total) + ' of collected' : 'Exact title matches only');
  const days = state.validMetadata ? (Date.parse(state.validMetadata.EndExclusiveUtc) - Date.parse(state.validMetadata.StartInclusiveUtc)) / 86400000 : null;
  setText('overviewDaily', loaded && days > 0 ? (stats.matched / days).toLocaleString('en-US', { maximumFractionDigits: 1 }) : '—');
  setText('overviewDailyNote', days > 0 ? 'Candidates / ' + days.toLocaleString('en-US', { maximumFractionDigits: 2 }) + ' requested days; not measured savings' : 'Matching metadata required; no inferred duration');
  const takeaway = loaded ? `${fmt.format(stats.matched)} / ${fmt.format(stats.scoped)} in-scope alerts are potentially analyzable by Perception (${percentage(stats.matched, stats.scoped)}); ${fmt.format(stats.matched)} / ${fmt.format(stats.total)} of all collected alerts (${percentage(stats.matched, stats.total)}). Based on exact title matches; eligibility is not confirmed.` : 'Load your collection to identify potential Perception candidates.';
  setText('assessmentTakeaway', takeaway); setText('coverageDenominators', takeaway);
  const incidents = new Set(matched.map(row => (row.IncidentId || '').trim()).filter(Boolean)), missingIncidents = matched.filter(row => !(row.IncidentId || '').trim()).length;
  setText('incidentContext', `${fmt.format(matched.length)} potential candidates in scope reference ${fmt.format(incidents.size)} distinct incident IDs; ${fmt.format(missingIncidents)} have no incident ID. These are not verified independent triage tasks.`);
  const concentrated = groupByTitle(matched).sort((a, b) => b.Count - a.Count).slice(0, 5).reduce((sum, group) => sum + group.Count, 0);
  setText('concentrationContext', 'Top 5 title/product groups contain ' + fmt.format(concentrated) + ' / ' + fmt.format(matched.length) + ' potential candidates in scope (' + percentage(concentrated, matched.length) + ').');
  const daily = dailyMatches(matched, state.validMetadata);
  setText('dailyTrendNote', (daily.filled ? 'UTC creation days; zero-count days in the requested period included.' : 'Observed UTC creation days only; missing days are not filled.') +
    ' ' + fmt.format(daily.omitted) + ' candidate rows omitted for missing/invalid dates or dates outside the applied period. No completeness inferred.');
  renderBars('dailyTrend', daily.entries, loaded ? 'No dated matches to display.' : 'Load a CSV to get started.');
  renderBars('matchedSeverity', severityCounts(matched), loaded ? 'No matches in selected scope.' : 'Load a CSV to get started.');
  const products = $('productCoverageBody'); products.replaceChildren();
  productCoverage(state.assessmentRows).forEach(group => appendCells(products, [productLabel(group.ServiceSource), fmt.format(group.Collected), fmt.format(group.InScope), fmt.format(group.Matches), percentage(group.Matches, group.InScope)]));
  $('productCoverageEmpty').classList.toggle('hidden', loaded && stats.total > 0);
  setText('productCoverageEmpty', loaded ? 'No alerts in the CSV.' : 'Load a CSV to get started.');
}
function renderBars(id, entries, emptyMessage) {
  const container = $(id); container.replaceChildren();
  if (!entries.length) { const empty = document.createElement('div'); empty.className = 'empty'; empty.textContent = emptyMessage; container.append(empty); return; }
  const max = entries.reduce((largest, entry) => Math.max(largest, entry[1]), 0);
  entries.forEach(([label, count]) => {
    const item = document.createElement('div'); item.className = 'bar-row';
    const name = document.createElement('span'); name.className = 'bar-label'; name.textContent = label; name.title = label;
    const number = document.createElement('span'); number.className = 'bar-count'; number.textContent = fmt.format(count);
    const track = document.createElement('div'); track.className = 'bar-track';
    const bar = document.createElement('div'); bar.className = 'bar-fill'; bar.style.width = (max ? count / max * 100 : 0) + '%';
    track.append(bar); item.append(name, number, track); container.append(item);
  });
}
const sortCounts = entries => entries.sort((a, b) => b[1] - a[1] || a[0].localeCompare(b[0]));
function topTitleCounts(rows) {
  const grouped = new Map();
  (rows || []).forEach(row => { const name = row.Title || '(Missing title)'; grouped.set(name, (grouped.get(name) || 0) + 1); });
  return sortCounts([...grouped]).slice(0, 5);
}
const pageSizeFor = kind => Number((kind === 'open' ? coverageElement(kind, 'coveragePageSize') : $(kind + 'PageSize')).value);
function sortedRows(rows, kind, calculated = {}) {
  const { field, direction } = state.sorts[kind];
  if (!field) return rows.slice();
  const value = row => {
    if (Object.prototype.hasOwnProperty.call(calculated, field)) return calculated[field](row);
    if (field === 'MatchingAlertsCount') return matchingAlertCount(row[field]);
    if (field === 'CreatedDateTime' || field === 'UpdateTime') { const time = Date.parse(row[field]); return Number.isFinite(time) ? time : null; }
    if (field === 'ServiceSource') return productLabel(row[field]);
    if (field === 'DetectionSource') return detectionLabel(row[field]);
    if (field === 'NominalCoverage') return labels[row[field]];
    if (field === 'Severity') return ({ informational: 0, low: 1, medium: 2, high: 3 })[(row[field] || '').toLowerCase()] ?? null;
    return row[field] === '' || row[field] === undefined ? null : row[field];
  };
  return rows.slice().sort((a, b) => {
    const left = value(a), right = value(b);
    if (left === null || right === null) return left === right ? 0 : left === null ? 1 : -1;
    return direction * (typeof left === 'number' && typeof right === 'number' ? left - right :
      String(left).localeCompare(String(right), 'en', { numeric: true, sensitivity: 'base' }));
  });
}
function renderHeaders(id, kind, columns) {
  const head = $(id), tr = document.createElement('tr'); head.replaceChildren(tr);
  columns.forEach(([label, field, hint]) => {
    const th = document.createElement('th');
    if (field) {
      const active = state.sorts[kind].field === field;
      th.setAttribute('aria-sort', active ? (state.sorts[kind].direction === 1 ? 'ascending' : 'descending') : 'none');
      const button = document.createElement('button'); button.type = 'button'; button.className = 'sort-button';
      button.dataset.sort = field; button.dataset.table = kind;
      button.textContent = label + (active ? state.sorts[kind].direction === 1 ? ' ↑' : ' ↓' : '');
      button.title = (hint ? hint + ' ' : '') + 'Sort by ' + label; th.append(button);
    } else {
      th.textContent = label;
      if (hint) th.title = hint;
    }
    tr.append(th);
  });
}
function renderFilterChips(kind) {
  const isCoverage = kind === 'coverage' || kind === 'open';
  const container = isCoverage ? coverageElement(kind, 'coverageChips') : $(kind + 'Chips'); container.replaceChildren();
  const add = (label, clear) => {
    const button = document.createElement('button'); button.type = 'button'; button.className = 'filter-chip';
    button.textContent = label + ' ×'; button.setAttribute('aria-label', 'Remove filter: ' + label);
    button.addEventListener('click', () => { clear(); rerenderTable(kind); }); container.append(button);
  };
  const search = isCoverage ? coverageElement(kind, 'search') : $(kind === 'raw' ? 'rawSearch' : 'tuningSearch');
  if (search.value) add('Search: ' + search.value, () => { search.value = ''; });
  const filters = kind === 'raw' ? rawFilters : kind === 'coverage' ? coverageSourceFilters : kind === 'open' ? openSourceFilters : [];
  filters.forEach(filter => {
    if (filter.multiple) $(filter.id).querySelectorAll('input:checked').forEach(input => add(filter.label(input.value), () => { input.checked = false; updateMultiLabel(filter); }));
    else if ($(filter.id).value) add(filter.label(JSON.parse($(filter.id).value)), () => { $(filter.id).value = ''; });
  });
  const selects = isCoverage ? [coverageElement(kind, 'coverageFilter').id] : kind === 'tuning' ? ['tuningReviewFilter', 'tuningFilter', 'tuningActionFilter', 'tuningSourceFilter'] : [];
  selects.forEach(id => {
    if ($(id).value !== 'all') add($(id).selectedOptions[0].textContent, () => { $(id).value = 'all'; });
  });
  const dates = kind === 'raw' ? [['rawCreatedFrom', 'From'], ['rawCreatedTo', 'To']] :
    kind === 'tuning' ? [['tuningMatchMin', 'Snapshot minimum'], ['tuningMatchMax', 'Snapshot maximum']] : [];
  dates.forEach(([id, label]) => { if ($(id).value !== '') add(label + ': ' + $(id).value, () => { $(id).value = ''; }); });
  const drilldownKey = kind === 'open' ? 'openDrilldown' : 'drilldown';
  if (isCoverage && state[drilldownKey]) add('Selected title/product group', () => { state[drilldownKey] = null; });
  document.querySelector('[data-export="' + kind + '"]').disabled = !state.shown[kind].length;
}
function rerenderTable(kind) {
  if (kind === 'coverage') { state.page = 0; renderTable(); }
  else if (kind === 'open') { state.openPage = 0; renderTable('open'); }
  else if (kind === 'raw') { state.rawPage = 0; renderRawTable(); }
  else { state.tuningPage = 0; renderTuning(); }
}
function clearTableFilters(kind) {
  if (kind === 'coverage' || kind === 'open') {
    coverageElement(kind, 'search').value = ''; coverageElement(kind, 'coverageFilter').value = 'all';
    state[kind === 'open' ? 'openDrilldown' : 'drilldown'] = null;
  } else if (kind === 'raw') {
    ['rawSearch', 'rawCreatedFrom', 'rawCreatedTo'].forEach(id => { $(id).value = ''; });
    rawFilters.filter(filter => !filter.multiple).forEach(filter => { $(filter.id).value = ''; });
  } else {
    ['tuningSearch', 'tuningMatchMin', 'tuningMatchMax'].forEach(id => { $(id).value = ''; });
    ['tuningReviewFilter', 'tuningFilter', 'tuningActionFilter', 'tuningSourceFilter'].forEach(id => { $(id).value = 'all'; });
  }
  const filters = kind === 'raw' ? rawFilters.filter(filter => filter.multiple) : kind === 'coverage' ? coverageSourceFilters : kind === 'open' ? openSourceFilters : [];
  filters.forEach(filter => {
    $(filter.id).querySelectorAll('input:checked').forEach(input => { input.checked = false; });
    $(filter.id).open = false; updateMultiLabel(filter);
  });
  rerenderTable(kind);
}
function openAlertDetails(row) {
  const assessed = assessRows([row], state.catalog)[0], body = $('alertDetailsBody'); body.replaceChildren();
  const fields = [['Title', assessed.Title || '(Missing title)'], ['Alert ID', assessed.AlertId || '(Unavailable)'],
    ['Product', productLabel(assessed.ServiceSource)], ['Detection source', detectionLabel(assessed.DetectionSource)],
    ['Scope', assessed.AssessmentInScope ? 'In selected scope' : 'Outside selected scope'],
    ['Scope explanation', assessed.AssessmentScopeReason],
    ['Title result (independent of scope)', assessed.NominalCoverage === 'TitleMatch' ? 'Title matches published alerts' : labels[assessed.NominalCoverage]],
    ['Title explanation', assessed.CoverageReason], ['Catalog workload (not Graph product)', assessed.CatalogWorkload || '(No title match)'],
    ['Catalog', state.catalog.id + ' · ' + catalogStatusText(state.catalog)],
    ['Created (UTC)', assessed.CreatedDateTime || '(Unavailable)'], ['Severity / status', (assessed.Severity || '(Unavailable)') + ' / ' + (assessed.StatusAtCollection || '(Unavailable)')],
    ['Incident ID', assessed.IncidentId || '(Unavailable)'], ['Possible tuning associations', tuningAlertDescription(assessed)]];
  if (assessed.AssessmentScopeRule) {
    const rule = state.catalog.rules[assessed.AssessmentScopeRule - 1];
    fields.splice(6, 0, ['Applied rule', 'Products: ' + [...rule.services].join(', ') + '; allowed detections: ' +
      ([...rule.detections].join(', ') || 'any') + '; excluded detections: ' + ([...rule.excluded].join(', ') || 'none')]);
  }
  fields.forEach(([label, value]) => { const dt = document.createElement('dt'), dd = document.createElement('dd'); dt.textContent = label; dd.textContent = value; body.append(dt, dd); });
  $('alertDetails').showModal();
}
function appendAlertTitle(tr, row) {
  const td = document.createElement('td'); td.className = 'title';
  const button = document.createElement('button'); button.type = 'button'; button.className = 'text-button'; button.textContent = row.Title || '(Missing title)';
  button.addEventListener('click', () => openAlertDetails(row));
  const id = document.createElement('div'); id.className = 'card-sub'; id.textContent = row.AlertId;
  td.append(button, id); tr.append(td);
}
function flowProductGroups(rows) {
  return groupAlertProducts(rows).sort((a, b) =>
    Number(a.split) - Number(b.split) || b.total - a.total || a.name.localeCompare(b.name));
}
function builtInFlowCandidates(rows) {
  return assessRows(rows, state.catalog).filter(row => isOriginProduct(row) && classifyAlert(row) === 'builtIn' &&
    row.AssessmentInScope && coverageOf(row) === 'TitleMatch').length;
}
function mobileFlowCount(name, count, className) {
  const item = document.createElement('div'), label = document.createElement('span'), value = document.createElement('strong');
  item.className = className; label.textContent = name; value.textContent = fmt.format(count);
  item.append(label, value); return item;
}
function renderScopeFlow(rows) {
  const container = $('scopeFlow'), legend = $('scopeLegend');
  container.replaceChildren(); legend.replaceChildren(); $('mobileFlow').replaceChildren();
  if (rows === null || rows.length === 0) {
    const empty = document.createElement('div'); empty.className = 'empty';
    empty.textContent = rows === null ? 'Load a CSV to get started.' : 'No alerts in the CSV.';
    container.append(empty); $('mobileFlow').append(empty.cloneNode(true)); return;
  }
  const groups = flowProductGroups(rows);
  const total = rows.length;
  const custom = groups.reduce((sum, group) => sum + group.custom, 0);
  const builtIn = groups.reduce((sum, group) => sum + group.builtIn, 0);
  const candidates = builtInFlowCandidates(rows);
  const unsplit = groups.filter(group => !group.split).reduce((sum, group) => sum + group.total, 0);
  const hasDefender = groups.some(group => group.split);
  $('mobileFlow').append(mobileFlowCount('Total alerts', total, 'mobile-flow-total'));
  groups.forEach(group => {
    const item = document.createElement('section'); item.className = 'mobile-flow-product' + (noDedicatedFlowWorkload.has(group.source) ? ' no-dedicated-workload' : '');
    item.append(mobileFlowCount(group.name, group.total, 'mobile-flow-heading'));
    $('mobileFlow').append(item);
  });
  if (hasDefender) {
    const origins = document.createElement('section'), heading = document.createElement('h3');
    origins.className = 'mobile-flow-origins'; heading.textContent = 'Estimated origin';
    const totals = document.createElement('div'); totals.className = 'mobile-flow-summary';
    totals.append(mobileFlowCount('Custom', custom, 'flow-custom'),
      mobileFlowCount('Estimated built-in', builtIn, 'flow-built-in'),
      mobileFlowCount('Potential Perception candidates (from built-in)', candidates, 'flow-candidate'));
    origins.append(heading, totals); $('mobileFlow').append(origins);
  }
  [
    ['Custom (Defender)', custom, '#ba6b29'],
    ['Estimated built-in (Defender and Entra)', builtIn, '#5275ca'],
    ['Products without split', unsplit, '#7b889e']
  ].forEach(([label, count, color]) => {
    const item = document.createElement('span'), dot = document.createElement('i');
    dot.style.backgroundColor = color; dot.setAttribute('aria-hidden', 'true');
    item.append(dot, document.createTextNode(label + ': ' + fmt.format(count))); legend.append(item);
  });
  const note = document.createElement('span'), dot = document.createElement('i');
  dot.style.backgroundColor = '#9caabd'; dot.setAttribute('aria-hidden', 'true');
  note.append(dot, document.createTextNode('Grey: no dedicated workload in the published alert list')); legend.append(note);
  container.append(buildProductFlowSvg(groups, total, candidates));
}
function createProductFlowChart(height, label, arrowId, markUnlisted) {
  const ns = 'http://www.w3.org/2000/svg', svg = document.createElementNS(ns, 'svg');
  svg.setAttribute('viewBox', `0 0 1300 ${height}`); svg.setAttribute('class', 'flow-chart product-flow-chart');
  svg.setAttribute('role', 'img'); svg.setAttribute('aria-label', label);
  const make = (name, attributes, text) => {
    const element = document.createElementNS(ns, name);
    Object.entries(attributes).forEach(([key, value]) => element.setAttribute(key, value));
    if (text !== undefined) element.textContent = text;
    return element;
  };
  const defs = make('defs', {}), marker = make('marker', { id: arrowId, viewBox: '0 0 10 10', refX: 9, refY: 5, markerWidth: 6, markerHeight: 6, orient: 'auto' });
  marker.append(make('path', { d: 'M 0 0 L 10 5 L 0 10 Z', fill: '#6383c7' })); defs.append(marker);
  const links = make('g', { class: 'product-flow-links' }), nodes = make('g', {});
  svg.append(defs, links, nodes);
  const measure = document.createElement('canvas').getContext('2d');
  if (!measure) throw new Error('Unable to measure product labels.');
  const branch = (name, count, x1, y1, x2, y2, category, source) => {
    const middle = (x1 + x2) / 2;
    const path = make('path', {
      d: `M ${x1} ${y1} C ${middle} ${y1}, ${middle} ${y2}, ${x2} ${y2}`,
      class: category, 'data-flow': name, 'data-count': count
    });
    if (category === 'candidate') path.setAttribute('marker-end', 'url(#' + arrowId + ')');
    if (source !== undefined) path.setAttribute('data-product', source);
    path.append(make('title', {}, `${name}: ${fmt.format(count)} alerts`));
    links.append(path);
  };
  const node = (name, count, x, y, width, category, source) => {
    const compact = category !== 'total', nodeHeight = compact ? 32 : 76;
    const unlisted = markUnlisted && category === 'product' && noDedicatedFlowWorkload.has((source || '').toLowerCase());
    const group = make('g', { class: 'product-flow-node ' + category + (unlisted ? ' no-dedicated-workload' : ''), 'data-node': category, 'data-count': count });
    if (source !== undefined) group.setAttribute('data-product', source);
    group.append(make('title', {}, `${name}: ${fmt.format(count)} alerts` + (unlisted ? '; no dedicated workload in the published alert list' : '')),
      make('rect', { x, y: y - nodeHeight / 2, width, height: nodeHeight, rx: 8 }));
    if (compact) {
      let label = name;
      if (category === 'product') {
        measure.font = '700 14px "Segoe UI", system-ui, sans-serif';
        const available = width - 36 - measure.measureText(fmt.format(count)).width;
        measure.font = '12px "Segoe UI", system-ui, sans-serif';
        while (name.length && measure.measureText(label).width > available) {
          name = name.slice(0, -1); label = name + '...';
        }
      }
      group.append(make('text', { x: x + 12, y: y + 4 }, label),
        make('text', { x: x + width - 12, y: y + 4, 'text-anchor': 'end', class: 'flow-count' }, fmt.format(count)));
    } else {
      const lines = name.match(/.{1,36}(?:\s|$)|.{1,36}/g) || [name];
      lines.slice(0, 2).forEach((line, index) => group.append(make('text',
        { x: x + 12, y: y - 15 + index * 17 }, line.trim() + (index === 1 && lines.length > 2 ? '...' : ''))));
      group.append(make('text', { x: x + 12, y: y + 23, class: 'flow-count' }, fmt.format(count)));
    }
    nodes.append(group);
  };
  const headings = columns => columns.forEach(([label, x]) => svg.append(make('text', { x, y: 18, class: 'flow-column-heading' }, label)));
  return { svg, branch, node, headings };
}
function buildProductFlowSvg(groups, total, candidates) {
  const custom = groups.reduce((sum, group) => sum + group.custom, 0);
  const builtIn = groups.reduce((sum, group) => sum + group.builtIn, 0);
  const hasDefender = groups.some(group => group.split);
  const rowSpacing = 40, height = Math.max(192, groups.length * rowSpacing + 40), center = height / 2;
  const label = `Product branches: ${fmt.format(total)} total alerts. ` + groups.map(group =>
    `${group.name}: ${fmt.format(group.total)}; ` + (group.split ? 'flows to shared origin totals.' : 'stops at product.')).join(' ') +
    ` Estimated origin totals for Defender and Entra: ${fmt.format(custom)} custom; ${fmt.format(builtIn)} estimated built-in. ` +
    `${fmt.format(candidates)} potential Perception candidates from estimated built-in alerts; exact title and scope estimate, not confirmed eligibility. ` +
    'Grey products have no dedicated workload in the published alert list; assessment scope is unchanged.';
  const { svg, branch, node, headings } = createProductFlowChart(height, label, 'product-flow-arrow', true);
  headings([['Total alerts', 16], ['Products', 300], ['Estimated origin', 800], ['Perception', 1100]]);
  node('Total alerts', total, 16, center, 165, 'total');
  groups.forEach((group, index) => {
    const y = 56 + index * rowSpacing;
    branch(group.name, group.total, 181, center, 300, y, 'product');
    node(group.name, group.total, 300, y, 380, 'product', group.source);
    if (group.split) {
      if (group.custom) branch(group.name + ' / Custom', group.custom, 680, y, 800, center - 46, 'custom', group.source);
      if (group.builtIn) branch(group.name + ' / Estimated built-in', group.builtIn, 680, y, 800, center + 46, 'built-in', group.source);
    }
  });
  if (hasDefender) {
    node('Custom', custom, 800, center - 46, 200, 'custom');
    node('Estimated built-in', builtIn, 800, center + 46, 200, 'built-in');
    branch('Potential Perception candidates from estimated built-in', candidates, 1000, center + 46, 1100, center + 46, 'candidate');
    node('Candidates', candidates, 1100, center + 46, 184, 'candidate');
  }
  return svg;
}
function coverageProductGroups(rows) {
  return productCoverage(rows).filter(group => group.InScope > 0)
    .sort((a, b) => b.InScope - a.InScope || a.ServiceSource.localeCompare(b.ServiceSource));
}
function buildCoverageProductFlowSvg(groups, kind = 'coverage') {
  const total = groups.reduce((sum, group) => sum + group.InScope, 0);
  const rowSpacing = 40, height = Math.max(192, groups.length * rowSpacing + 40), center = height / 2;
  const scopeName = kind === 'open' ? 'Open in-scope alerts' : 'In-scope alerts';
  const label = `${fmt.format(total)} ${scopeName.toLowerCase()} by product. ` + groups.map(group =>
    `${productLabel(group.ServiceSource)}: ${fmt.format(group.InScope)} in scope, ${fmt.format(group.Matches)} potential candidates.`).join(' ') +
    ' Grey products have no dedicated workload in the published alert list. Candidates are exact title matches, not confirmed eligibility.';
  const { svg, branch, node, headings } = createProductFlowChart(height, label, kind === 'open' ? 'open-coverage-flow-arrow' : 'coverage-flow-arrow', true);
  svg.setAttribute('viewBox', `0 0 800 ${height}`);
  headings([[kind === 'open' ? 'Open scope' : 'Assessment scope', 16], ['Products in scope', 220], ['Perception', 620]]);
  node(scopeName, total, 16, center, 150, 'total');
  groups.forEach((group, index) => {
    const y = 56 + index * rowSpacing, name = productLabel(group.ServiceSource);
    branch(name + ' / In scope', group.InScope, 166, center, 220, y, 'product', group.ServiceSource);
    node(name, group.InScope, 220, y, 290, 'product', group.ServiceSource);
    if (group.Matches) {
      branch(name + ' / Potential candidates', group.Matches, 510, y, 620, y, 'candidate', group.ServiceSource);
      node('Candidates', group.Matches, 620, y, 164, 'candidate', group.ServiceSource);
    }
  });
  return svg;
}
function renderCoverageProductFlow(rows, kind) {
  const container = coverageElement(kind, 'coverageProductFlow'), mobile = coverageElement(kind, 'coverageProductFlowMobile');
  container.replaceChildren(); mobile.replaceChildren();
  if (!rows || !rows.length) {
    const empty = document.createElement('div'); empty.className = 'empty';
    empty.textContent = rows === null ? 'Load a CSV to get started.' :
      kind === 'open' ? 'No open alerts in the selected assessment scope.' : 'No alerts in the selected assessment scope.';
    container.append(empty); mobile.append(empty.cloneNode(true)); return;
  }
  const groups = coverageProductGroups(rows);
  container.append(buildCoverageProductFlowSvg(groups, kind));
  mobile.append(mobileFlowCount(kind === 'open' ? 'Open in-scope alerts' : 'In-scope alerts', rows.length, 'mobile-flow-total'));
  groups.forEach(group => {
    const item = document.createElement('section'), summary = document.createElement('div');
    item.className = 'mobile-flow-product' + (noDedicatedFlowWorkload.has(group.ServiceSource.toLowerCase()) ? ' no-dedicated-workload' : '');
    summary.className = 'mobile-flow-summary';
    item.append(mobileFlowCount(productLabel(group.ServiceSource), group.InScope, 'mobile-flow-heading'));
    if (group.Matches) { summary.append(mobileFlowCount('Potential candidates', group.Matches, 'flow-candidate')); item.append(summary); }
    mobile.append(item);
  });
}
function renderOverview() {
  renderScopeFlow(state.rows);
  renderSourceBreakdown(state.rows);
  renderOtherProducts(state.rows);
}
function renderSourceBreakdown(rows) {
  const container = $('sourceBreakdown'), table = $('sourceTable'), details = $('sourceDetails');
  container.replaceChildren(); table.replaceChildren();
  $('sourceLegend').classList.toggle('hidden', !rows || !rows.length);
  details.classList.toggle('hidden', !rows || !rows.length);
  if (!rows || !rows.length) {
    const empty = document.createElement('div'); empty.className = 'empty';
    empty.textContent = rows ? 'No alerts in the CSV.' : 'Load a CSV to get started.';
    container.append(empty); return;
  }
  const groups = groupAlertProducts(rows);
  const entries = groups.filter(group => group.split).map(group => ({ ...group, otherProducts: 0 }));
  const otherProducts = groups.filter(group => !group.split).reduce((sum, group) => sum + group.total, 0);
  if (otherProducts) entries.push({ name: 'Other products', total: otherProducts, builtIn: 0, custom: 0, otherProducts });
  entries.sort((a, b) => b.total - a.total || a.name.localeCompare(b.name));
  const max = entries[0].total;
  const categories = [
    ['builtIn', 'Estimated built-in', '#5275ca'],
    ['custom', 'Custom', '#ba6b29'],
    ['otherProducts', 'Other products', '#7b889e']
  ];
  entries.forEach(group => {
    const item = document.createElement('div'); item.className = 'bar-row';
    const label = document.createElement('span'); label.className = 'bar-label'; label.textContent = group.name; label.title = group.name;
    const count = document.createElement('span'); count.className = 'bar-count'; count.textContent = fmt.format(group.total);
    const track = document.createElement('div'); track.className = 'source-track'; track.style.gridColumn = '1 / -1';
    track.setAttribute('role', 'img');
    track.setAttribute('aria-label', `${group.name}: ${fmt.format(group.total)} total; ${fmt.format(group.builtIn)} estimated built-in, ${fmt.format(group.custom)} custom, ${fmt.format(group.otherProducts)} other products.`);
    categories.forEach(([key, name, color]) => {
      if (!group[key]) return;
      const segment = document.createElement('span'); segment.className = 'source-segment';
      segment.style.width = (group[key] / max * 100) + '%'; segment.style.backgroundColor = color;
      segment.title = name + ': ' + fmt.format(group[key]);
      track.append(segment);
    });
    item.append(label, count, track); container.append(item);
    const tr = document.createElement('tr');
    [group.name, group.total, group.builtIn, group.custom, group.otherProducts].forEach(value => {
      const cell = document.createElement('td'); cell.textContent = typeof value === 'number' ? fmt.format(value) : value; tr.append(cell);
    });
    table.append(tr);
  });
}
function renderOtherProducts(rows) {
  const groups = new Map();
  let total = 0;
  if (rows !== null) rows.forEach(row => {
    if (isOriginProduct(row)) return;
    const source = (row.ServiceSource || '').toLowerCase();
    const key = source === 'microsoftdatalossprevention' ? 'datalossprevention' : source;
    if (!groups.has(key)) groups.set(key, [productLabel(row.ServiceSource || ''), 0]);
    groups.get(key)[1]++; total++;
  });
  setText('otherProductTotal', rows === null ? 'NO FILE' : fmt.format(total) + ' ALERTS');
  renderBars('otherProductBreakdown', sortCounts([...groups.values()]), rows === null ? 'Load a CSV to get started.' : 'No alerts from other products.');
}
function renderRawSummary() {
  const rows = state.rows, products = new Map(), detections = new Map();
  setText('rawTotal', rows === null ? 'NO FILE' : fmt.format(rows.length) + ' ALERTS');
  if (rows !== null) rows.forEach(row => {
    const product = row.ServiceSource || '', detection = row.DetectionSource || '';
    products.set(product, (products.get(product) || 0) + 1);
    detections.set(detection, (detections.get(detection) || 0) + 1);
  });
  const empty = rows === null ? 'Load a CSV to get started.' : 'No alerts in the CSV.';
  renderBars('rawProducts', sortCounts([...products].map(([source, count]) => [productLabel(source), count])), empty);
  renderBars('rawDetections', sortCounts([...detections].map(([source, count]) => [detectionLabel(source), count])), empty);
}
const rawFilters = [
  { id: 'rawProductFilter', field: 'ServiceSource', all: 'All products', name: 'Products', multiple: true, label: productLabel },
  { id: 'rawDetectionFilter', field: 'DetectionSource', all: 'All detection sources', name: 'Detection sources', multiple: true, label: detectionLabel },
  { id: 'rawSeverityFilter', field: 'Severity', all: 'All severities', label: value => value || '(Unavailable)' },
  { id: 'rawStatusFilter', field: 'StatusAtCollection', all: 'All statuses', label: value => value || '(Unavailable)' }
];
const coverageSourceFilters = [
  { id: 'coverageProductFilter', field: 'ServiceSource', all: 'All sources', name: 'Sources', multiple: true, label: productLabel },
  { id: 'coverageDetectionFilter', field: 'DetectionSource', all: 'All detection sources', name: 'Detection sources', multiple: true, label: detectionLabel }
];
const openSourceFilters = coverageSourceFilters.map(filter => ({ ...filter, id: 'open-' + filter.id }));
function populateFilters(filters, rows) {
  filters.forEach(filter => {
    const control = $(filter.id);
    const values = new Set((rows || []).map(row => row[filter.field] || ''));
    if (filter.multiple) {
      control.open = false;
      control.querySelector('summary').textContent = filter.all;
      control.querySelector('.multi-choices').replaceChildren();
    } else {
      const all = document.createElement('option');
      all.value = ''; all.textContent = filter.all; control.replaceChildren(all);
    }
    [...values].sort((a, b) => filter.label(a).localeCompare(filter.label(b))).forEach(value => {
      if (filter.multiple) {
        const label = document.createElement('label'), checkbox = document.createElement('input');
        checkbox.type = 'checkbox'; checkbox.value = value;
        label.append(checkbox, document.createTextNode(filter.label(value)));
        control.querySelector('.multi-choices').append(label);
      } else {
        const option = document.createElement('option');
        option.value = JSON.stringify(value); option.textContent = filter.label(value); control.append(option);
      }
    });
  });
}
function updateMultiLabel(filter) {
  const selected = [...$(filter.id).querySelectorAll('input:checked')];
  $(filter.id).querySelector('summary').textContent = selected.length === 0 ? filter.all :
    filter.name + ': ' + (selected.length === 1 ? filter.label(selected[0].value) : selected.length + ' selected');
}
const selectedMultiValues = filter => new Set([...$(filter.id).querySelectorAll('input:checked')].map(input => input.value));
function bindMultiFilter(filter, onChange) {
  const control = $(filter.id);
  control.addEventListener('change', () => { updateMultiLabel(filter); onChange(); });
  control.querySelector('button').addEventListener('click', () => {
    control.querySelectorAll('input:checked').forEach(input => { input.checked = false; });
    updateMultiLabel(filter); onChange();
  });
}
function renderRawTable() {
  const query = $('rawSearch').value.trim().toLocaleLowerCase();
  const selected = rawFilters.map(filter => ({ ...filter, value: filter.multiple ?
    selectedMultiValues(filter) : $(filter.id).value }));
  const from = $('rawCreatedFrom').value, to = $('rawCreatedTo').value;
  const invalidDates = from && to && from > to;
  $('rawDateError').classList.toggle('hidden', !invalidDates);
  const start = from ? Date.parse(from + 'T00:00:00Z') : -Infinity;
  const end = to ? Date.parse(to + 'T00:00:00Z') + 86400000 : Infinity;
  const rows = (state.rows || []).filter(row =>
    !invalidDates &&
    (!query || (row.Title + ' ' + row.AlertId).toLocaleLowerCase().includes(query)) &&
    selected.every(filter => filter.multiple ?
      filter.value.size === 0 || filter.value.has(row[filter.field] || '') :
      !filter.value || JSON.stringify(row[filter.field] || '') === filter.value) &&
    (!(from || to) || (Number.isFinite(Date.parse(row.CreatedDateTime)) &&
      Date.parse(row.CreatedDateTime) >= start && Date.parse(row.CreatedDateTime) < end)));
  const ordered = sortedRows(rows, 'raw'), pageSize = pageSizeFor('raw');
  state.shown.raw = ordered;
  renderHeaders('rawHead', 'raw', [['Title / ID · details', 'Title'], ['Product', 'ServiceSource'], ['Detection source', 'DetectionSource'], ['Severity', 'Severity'], ['Current status', 'StatusAtCollection'], ['Created', 'CreatedDateTime']]);
  const pages = Math.ceil(ordered.length / pageSize);
  state.rawPage = Math.max(0, Math.min(state.rawPage, pages - 1));
  const body = $('rawBody'); body.replaceChildren();
  ordered.slice(state.rawPage * pageSize, (state.rawPage + 1) * pageSize).forEach(row => {
    const tr = document.createElement('tr');
    appendAlertTitle(tr, row);
    [productLabel(row.ServiceSource), detectionLabel(row.DetectionSource), row.Severity, row.StatusAtCollection, row.CreatedDateTime].forEach(value => {
      const cell = document.createElement('td'); cell.textContent = value || '—'; tr.append(cell);
    });
    body.append(tr);
  });
  const empty = $('rawEmpty'); empty.classList.toggle('hidden', rows.length > 0);
  empty.textContent = state.rows === null ? 'No file loaded.' : 'No alerts match the filters.';
  setText('rawTableCount', fmt.format(rows.length) + ' results' + (pages ? ' · page ' + (state.rawPage + 1) + ' of ' + pages : ''));
  $('rawPrev').disabled = state.rawPage === 0;
  $('rawNext').disabled = state.rawPage >= pages - 1;
  renderFilterChips('raw');
}
function describeMetadata() {
  const meta = state.metadata;
  state.validMetadata = null;
  $('metadataError').classList.add('hidden');
  $('sampleBadge').classList.add('hidden');
  $('period').title = '';
  setText('period', state.rows ? 'METADATA NOT LOADED' : 'NO FILE');
  setText('metaInfo', 'Metadata not loaded');
  if (!meta) return;
  const expected = state.csvName.replace(/\.csv$/i, '.metadata.json');
  if (!state.rows || state.metadataName.toLowerCase() !== expected.toLowerCase() || meta.UniqueAlertCount !== state.rows.length) {
    setText('metaInfo', 'Metadata not applied');
    setText('metadataError', 'Metadata does not match the CSV file name or row count. Select the .metadata.json file generated with the CSV.');
    $('metadataError').classList.remove('hidden');
    return;
  }
  const start = new Date(typeof meta.StartInclusiveUtc === 'string' ? meta.StartInclusiveUtc : NaN);
  const end = new Date(typeof meta.EndExclusiveUtc === 'string' ? meta.EndExclusiveUtc : NaN);
  if (Number.isNaN(start.getTime()) || Number.isNaN(end.getTime()) || end <= start) {
    setText('metaInfo', 'Metadata not applied');
    setText('metadataError', 'Metadata does not contain a valid time range.');
    $('metadataError').classList.remove('hidden');
    return;
  }
  state.validMetadata = meta;
  const wholeDays = start.getTime() % 86400000 === 0 && end.getTime() % 86400000 === 0;
  const date = d => d.toLocaleString('en-GB', { timeZone: 'UTC', dateStyle: 'medium', ...(wholeDays ? {} : { timeStyle: 'short' }) });
  setText('period', date(start) + ' – ' + date(wholeDays ? new Date(end.getTime() - 1) : end) + ' · UTC');
  $('period').title = 'Requested collection interval: ' + start.toISOString() + ' inclusive to ' + end.toISOString() + ' exclusive. Not proof of retention completeness.';
  setText('metaInfo', 'Collection metadata loaded' + (meta.GraphUsedOffsetFallback === true ? ' · offset pagination' : ''));
  $('sampleBadge').classList.toggle('hidden', meta.AssessmentIsSubset !== true && meta.AssessmentIsSynthetic !== true);
}
function renderCoverageLabels(scopeLabel) {
  setText('scopeFlowHeading', 'Alerts by product and origin');
  setText('scopeFlowDescription', 'The Perception branch counts estimated built-in alerts in scope with a published title match. Grey products have no dedicated workload in the published alert list; the assessment scope is unchanged. Built-in origin and eligibility are not verified.');
  setText('coverageScopeLabel', scopeLabel);
  setText('coverageScopeDescription', 'Potential Perception candidates within ' + scopeLabel + ', based on exact title matches. Eligibility and tuning impact are not confirmed.');
  setText('coverageDistributionDescription', 'Estimated potential Perception candidates in ' + scopeLabel + '.');
  setText('coverageTopDescription', 'Top 5 titles by volume among ' + scopeLabel);
}
function openSnapshotDescription(rows, metadata) {
  const stats = assessmentStats((rows || []).filter(isOpenAtCollection));
  const unknown = (rows || []).filter(row => !['new', 'inprogress', 'resolved'].includes(statusAtCollection(row))).length;
  const timestamp = metadata && metadata.CollectedAtUtc;
  const collected = timestamp && Number.isFinite(Date.parse(timestamp)) ? new Date(timestamp).toISOString() : 'unavailable';
  return `Snapshot, not live: ${fmt.format(stats.total)} alerts were New or In progress at collection (${collected}). ${fmt.format(unknown)} alerts have missing or unrecognized status and are excluded. Results cover only the collected creation interval; tuning impact and eligibility are not verified.`;
}
function renderSummary(kind = 'coverage') {
  const rows = coverageRowsFor(kind), available = rows !== null;
  const element = id => coverageElement(kind, id);
  const text = (id, value) => { element(id).textContent = value; };
  const scopeLabel = state.catalog.scopeLabel;
  renderCoverageProductFlow(rows, kind);
  if (kind === 'coverage') renderCoverageLabels(scopeLabel);
  else {
    text('coverageScopeDescription', 'Potential Perception candidates among open alerts in ' + scopeLabel + ', based on exact title matches. Eligibility and tuning impact are not confirmed.');
    text('coverageDistributionDescription', 'Estimated potential Perception candidates among open in-scope alerts.');
    text('coverageTopDescription', 'Top 5 titles among open in-scope alerts.');
  }
  const counts = { TitleMatch: 0, NotInCatalog: 0, Unknown: 0 };
  if (available) rows.forEach(row => counts[coverageOf(row)]++);
  element('unknownCard').classList.toggle('hidden', counts.Unknown === 0);
  element('unknownLegend').classList.toggle('hidden', counts.Unknown === 0);
  element('coverageMetrics').classList.toggle('has-unknown', counts.Unknown > 0);
  const show = value => available ? fmt.format(value) : '—';
  text('total', show(available ? rows.length : 0));
  text('matched', show(counts.TitleMatch)); text('unknown', show(counts.Unknown));
  text('legendMatch', show(counts.TitleMatch)); text('legendNot', show(counts.NotInCatalog)); text('legendUnknown', show(counts.Unknown));
  const percent = available && rows.length ? counts.TitleMatch / rows.length * 100 : 0;
  const endNot = available && rows.length ? (counts.TitleMatch + counts.NotInCatalog) / rows.length * 100 : 0;
  text('matchPercentage', available ? percentage(counts.TitleMatch, rows.length) : '—');
  text('matchPercentageFoot', available && rows.length ?
    fmt.format(counts.TitleMatch) + ' / ' + fmt.format(rows.length) + (kind === 'open' ? ' open in-scope alerts' : ' in-scope alerts') :
    kind === 'open' ? 'Potential candidates / open in-scope alerts' : 'Potential candidates / in-scope alerts');
  text('donutValue', available ? (rows.length ? percent.toLocaleString('en-US', { maximumFractionDigits: 1 }) + '%' : '—') : '—');
  text('matchedFoot', available && rows.length ? fmt.format(counts.TitleMatch) + ' / ' + fmt.format(rows.length) + ' · ' + percentage(counts.TitleMatch, rows.length) + ' of scope' : 'Candidates, not confirmed');
  element('donut').style.background = available && rows.length ? 'conic-gradient(#526de5 0% ' + percent + '%, #e8ba6e ' + percent + '% ' + endNot + '%, #bdc7d5 ' + endNot + '% 100%)' : '#eef1f6';
  renderBars(element('topTitles').id, topTitleCounts(rows), available ? 'No alerts in the selected assessment scope.' : 'Load a CSV to get started.');
  if (kind === 'open') {
    const open = openAssessmentRows(), stats = assessmentStats(open);
    setText('openSnapshotNote', available ?
      openSnapshotDescription(state.rows, state.validMetadata) :
      'Load a CSV to assess alerts that were New or In progress at collection. This view is not live.');
    text('coverageDenominators', available ?
      `${fmt.format(stats.matched)} / ${fmt.format(stats.scoped)} open in-scope alerts are potentially analyzable by Perception (${percentage(stats.matched, stats.scoped)}); ${fmt.format(stats.matched)} / ${fmt.format(stats.total)} of all open alerts (${percentage(stats.matched, stats.total)}). Based on exact title matches; eligibility is not confirmed.` :
      'Load a CSV to identify potential Perception candidates among open alerts.');
    const products = element('productCoverageBody'); products.replaceChildren();
    productCoverage(open).forEach(group => appendCells(products, [productLabel(group.ServiceSource), fmt.format(group.Collected), fmt.format(group.InScope), fmt.format(group.Matches), percentage(group.Matches, group.InScope)]));
    element('productCoverageEmpty').classList.toggle('hidden', available && stats.total > 0);
    text('productCoverageEmpty', available ? 'No open alerts in the CSV.' : 'No file loaded.');
  }
}
function renderTable(kind = 'coverage') {
  const element = id => coverageElement(kind, id), pageKey = kind === 'open' ? 'openPage' : 'page';
  const drilldownKey = kind === 'open' ? 'openDrilldown' : 'drilldown';
  const query = element('search').value.trim().toLocaleLowerCase(), filter = element('coverageFilter').value;
  const selected = (kind === 'open' ? openSourceFilters : coverageSourceFilters).map(sourceFilter => ({ ...sourceFilter, value: selectedMultiValues(sourceFilter) }));
  const rows = (coverageRowsFor(kind) || []).filter(row => (filter === 'all' || coverageOf(row) === filter) &&
    (!query || (row.Title + ' ' + row.AlertId).toLocaleLowerCase().includes(query)) &&
    selected.every(sourceFilter => sourceFilter.value.size === 0 || sourceFilter.value.has(row[sourceFilter.field] || '')) &&
    (!state[drilldownKey] || JSON.stringify([(row.Title || '').trim().toLowerCase(), (row.ServiceSource || '').toLowerCase()]) === state[drilldownKey]));
  const grouped = element('coverageView').value === 'titles';
  const ordered = sortedRows(grouped ? groupByTitle(rows, kind === 'open' ? openAssessmentRows() : state.assessmentRows) : rows, kind), pageSize = pageSizeFor(kind);
  state.shown[kind] = ordered;
  renderHeaders(element('coverageHead').id, kind, grouped ?
    [['Title · view alerts', 'Title'], ['Product', 'ServiceSource'], ['Result', 'NominalCoverage'], ['Alerts', 'Count'], [kind === 'open' ? '% open' : '% collected', 'ShareOfCollected'], ['% scope', 'ShareOfScope']] :
    [['Title / ID · details', 'Title'], ['Result', 'NominalCoverage'], ['Product', 'ServiceSource'], ['Detection source', 'DetectionSource'], ['Severity', 'Severity'], [kind === 'open' ? 'Status at collection' : 'Current status', 'StatusAtCollection']]);
  const pages = Math.ceil(ordered.length / pageSize);
  state[pageKey] = Math.max(0, Math.min(state[pageKey], pages - 1));
  const body = element('tableBody'); body.replaceChildren();
  ordered.slice(state[pageKey] * pageSize, (state[pageKey] + 1) * pageSize).forEach(row => {
    const tr = document.createElement('tr');
    if (grouped) {
      const td = document.createElement('td'); td.className = 'title';
      const button = document.createElement('button'); button.className = 'text-button'; button.type = 'button'; button.textContent = row.Title || '(Missing title)';
      button.title = 'View ' + fmt.format(row.Count) + ' filtered alerts in this title/product group';
      button.addEventListener('click', () => { state[drilldownKey] = row.Key; element('coverageView').value = 'alerts'; state.sorts[kind] = { field: 'Title', direction: 1 }; state[pageKey] = 0; renderTable(kind); });
      td.append(button); tr.append(td);
      const product = document.createElement('td'); product.textContent = productLabel(row.ServiceSource); tr.append(product);
    } else appendAlertTitle(tr, row);
    const coverage = document.createElement('td'); const badge = document.createElement('span'); const type = coverageOf(row);
    badge.className = 'badge' + (type === 'TitleMatch' ? ' match' : type === 'NotInCatalog' ? ' not' : ''); badge.textContent = labels[type]; coverage.append(badge); tr.append(coverage);
    const values = grouped ? [fmt.format(row.Count), row.ShareOfCollected === null ? '—' : row.ShareOfCollected.toLocaleString('en-US', { maximumFractionDigits: 1 }) + '%',
      row.ShareOfScope === null ? '—' : row.ShareOfScope.toLocaleString('en-US', { maximumFractionDigits: 1 }) + '%'] :
      [productLabel(row.ServiceSource), detectionLabel(row.DetectionSource), row.Severity, row.StatusAtCollection];
    values.forEach(value => { const cell = document.createElement('td'); cell.textContent = value || '—'; tr.append(cell); });
    body.append(tr);
  });
  const empty = element('emptyTable'); empty.classList.toggle('hidden', rows.length > 0);
  empty.textContent = state.rows === null ? 'No file loaded.' : 'No alerts match the filters.';
  element('tableCount').textContent = fmt.format(ordered.length) + (grouped ? ' title/product groups · ' + fmt.format(rows.length) + ' alerts' : ' alerts') + (pages ? ' · page ' + (state[pageKey] + 1) + ' of ' + pages : '');
  element('prev').disabled = state[pageKey] === 0; element('next').disabled = state[pageKey] >= pages - 1;
  renderFilterChips(kind);
}
const tuningState = rule => rule.IsEnabled === true ? 'enabled' : rule.IsEnabled === false ? 'disabled' : 'unknown';
const tuningLabels = { enabled: 'Enabled', disabled: 'Disabled', unknown: 'Unknown' };
const tuningText = value => typeof value === 'string' || typeof value === 'number' ? String(value) : '';
const tuningSource = value => value === 0 ? 'custom' : value === 1 ? 'builtIn' : 'unknown';
const tuningActionGroup = value => value === 1 ? 'hide' : value === 2 ? 'resolve' : value === 3 ? 'behavior' : 'other';
function tuningSourceLabel(value) {
  if (tuningSource(value) === 'custom') return 'Custom';
  if (tuningSource(value) === 'builtIn') return 'Built-in';
  return value === null || value === undefined || value === '' ? 'Unavailable' : 'Unclassified';
}
function tuningAction(value) {
  if (value === 1) return 'Hide alert';
  if (value === 2) return 'Resolve alert';
  if (value === 3) return 'Set as behavior';
  return value === null || value === undefined || value === '' ? 'Unavailable' : 'Unverified';
}
function matchingAlertCount(value) {
  if (typeof value !== 'number' && !(typeof value === 'string' && /^\d+$/.test(value.trim()))) return null;
  const count = Number(value);
  return Number.isSafeInteger(count) && count >= 0 ? count : null;
}
const tuningTitleKey = value => typeof value === 'string' ? value.trim().toLowerCase() : '';
function tuningTitleAnalysis(rows, rules) {
  if (rows === null || rules === null) return null;
  const collectedByTitle = new Map(), candidatesByTitle = new Map(), resolvedByTitle = new Map(), rulesByTitle = new Map();
  rows.forEach(row => {
    const key = tuningTitleKey(row.Title);
    if (!key) return;
    collectedByTitle.set(key, (collectedByTitle.get(key) || 0) + 1);
    if (row.AssessmentInScope && coverageOf(row) === 'TitleMatch') {
      candidatesByTitle.set(key, (candidatesByTitle.get(key) || 0) + 1);
      if (statusAtCollection(row) === 'resolved') resolvedByTitle.set(key, (resolvedByTitle.get(key) || 0) + 1);
    }
  });
  rules.forEach(rule => {
    const key = tuningTitleKey(rule.AlertTitle);
    if (!key || tuningState(rule) !== 'enabled') return;
    if (!rulesByTitle.has(key)) rulesByTitle.set(key, []);
    rulesByTitle.get(key).push(rule);
  });
  const matchingRules = rules.filter(rule => tuningState(rule) === 'enabled' &&
    collectedByTitle.has(tuningTitleKey(rule.AlertTitle)));
  const matchingRows = rows.filter(row => rulesByTitle.has(tuningTitleKey(row.Title)));
  const candidateRules = rules.filter(rule => tuningState(rule) === 'enabled' &&
    candidatesByTitle.has(tuningTitleKey(rule.AlertTitle)));
  const resolveRules = candidateRules.filter(rule => tuningActionGroup(rule.Action) === 'resolve');
  const resolveTitles = new Set(resolveRules.map(rule => tuningTitleKey(rule.AlertTitle)));
  const resolveCandidates = rows.filter(row => row.AssessmentInScope && coverageOf(row) === 'TitleMatch' &&
    resolveTitles.has(tuningTitleKey(row.Title)));
  return { collectedByTitle, candidatesByTitle, resolvedByTitle, rulesByTitle, matchingRules, matchingRows, candidateRules, resolveRules, resolveCandidates,
    resolvedCandidates: resolveCandidates.filter(row => statusAtCollection(row) === 'resolved'),
    candidates: matchingRows.filter(row => row.AssessmentInScope && coverageOf(row) === 'TitleMatch') };
}
function tuningIdAnalysis(rows, rules) {
  if (rows === null || rules === null) return null;
  const alertIdKey = value => typeof value === 'string' ? value.trim() : '';
  const rowsById = new Map(), missing = [], duplicates = [];
  rows.forEach(row => {
    const key = alertIdKey(row.AlertId);
    if (!key) missing.push(row);
    else if (rowsById.has(key)) duplicates.push(row);
    else rowsById.set(key, row);
  });
  if (missing.length || duplicates.length) return { missing: missing.length, duplicates: duplicates.length, byRule: new Map() };
  const byRule = new Map(), resolveIds = new Set(), unknownIds = new Set();
  let invalidRules = 0;
  rules.forEach(rule => {
    if (!Array.isArray(rule.alertsId) || rule.alertsId.some(id => typeof id !== 'string' || !id.trim())) {
      invalidRules++; return;
    }
    const ids = new Set(rule.alertsId.map(alertIdKey));
    const linked = [...ids].filter(id => rowsById.has(id));
    const candidates = linked.filter(id => {
      const row = rowsById.get(id);
      return row.AssessmentInScope && coverageOf(row) === 'TitleMatch';
    });
    byRule.set(rule, { linked, candidates });
    const action = tuningActionGroup(rule.Action);
    if (action === 'resolve') linked.forEach(id => resolveIds.add(id));
    else if (action === 'other') linked.forEach(id => unknownIds.add(id));
  });
  resolveIds.forEach(id => unknownIds.delete(id));
  const isCandidate = id => {
    const row = rowsById.get(id);
    return row.AssessmentInScope && coverageOf(row) === 'TitleMatch';
  };
  const overlap = [...resolveIds].filter(isCandidate);
  const uncertain = [...unknownIds].filter(isCandidate);
  return { missing: 0, duplicates: 0, rowsById, byRule, invalidRules, resolveIds, unknownIds, overlap, uncertain };
}
function tuningIdContext(analysis, rules) {
  if (state.assessmentRows === null || rules === null) return { available: false, complete: false,
    message: 'Load the assessment CSV, matching metadata and tuning JSON to compare observed alert IDs.' };
  if (analysis.missing || analysis.duplicates) return { available: false, complete: false,
    message: 'ID comparison unavailable: the CSV contains ' + fmt.format(analysis.missing) + ' missing IDs and ' +
      fmt.format(analysis.duplicates) + ' duplicate ID rows. Correct the CSV before comparing.' };
  const meta = state.validMetadata, issues = [];
  const collected = meta && meta.TuningAssociationCollection === 'ExperimentalCollected';
  const available = analysis.byRule.size > 0 || (rules.length === 0 && collected && meta.TuningAssociationRuleCount === 0);
  if (!available) return { available: false, complete: false,
    message: 'No usable rule-to-alert ID collection found. Run the collector with -IncludeTuningRules -IncludeTuningRuleAlerts and load its CSV, metadata and tuning JSON.' };
  if (analysis.invalidRules) issues.push(fmt.format(analysis.invalidRules) + ' rules have missing or malformed ID lists');
  if (!meta) issues.push('matching collection metadata is unavailable');
  else {
    if (!collected || meta.TuningAssociationTimestampField !== 'timeGenerated') issues.push('the metadata does not confirm the experimental ID collection and time filter');
    if (meta.TuningAssociationRuleCount !== rules.length) issues.push('the collected rule count does not match the tuning file');
    if (meta.TuningAssociationStartsBeforePortalLookback !== false) issues.push('the assessment may extend beyond the portal lookback or the lookback is unverified');
  }
  if (state.tuningName.toLowerCase() !== state.csvName.replace(/\.csv$/i, '.tuning.json').toLowerCase())
    issues.push('the tuning file name does not match the CSV');
  if (state.tuningCount !== null && state.tuningCount !== rules.length) issues.push('the tuning file declares a different rule count');
  const message = (issues.length ? 'Partial or unverified comparison: ' + issues.join('; ') +
    '. The count and rules shown include only observed links in usable lists. ' :
    'Observed links do not prove closure or timing; results can be incomplete. ') +
    (analysis.uncertain.length ? fmt.format(analysis.uncertain.length) +
      ' candidate(s) have only links to rules with unverified actions and are not included in the Resolve count. ' : '') +
    'Matching file names do not prove the same tenant.';
  return { available: true, complete: issues.length === 0, message };
}
function tuningFlowOutcomes(candidates, analysis, context) {
  if (candidates === null) return null;
  const total = candidates.length, linked = context.available ? analysis.overlap.length : null;
  const unverified = context.complete ? analysis.uncertain.length : total - (linked || 0);
  return { total, linked, unverified, notObserved: context.complete ? total - linked - unverified : null };
}
function renderTuningFlow(outcomes) {
  const container = $('tuningDiagram'), legend = $('tuningDiagramLegend');
  container.replaceChildren(); legend.replaceChildren();
  setText('tuningDiagramTotal', outcomes === null ? '—' : fmt.format(outcomes.total));
  if (outcomes === null) {
    const empty = document.createElement('div'); empty.className = 'empty';
    empty.textContent = 'Load an assessment CSV to view the candidate flow.'; container.append(empty); return;
  }
  const items = [
    { key: 'linked', label: 'Linked to Resolve rules', count: outcomes.linked, color: '#c88a38' },
    { key: 'not-observed', label: 'No Resolve link observed', count: outcomes.notObserved, color: '#5275ca' },
    { key: 'unverified', label: 'Not verifiable', count: outcomes.unverified, color: '#98a7bb' }
  ];
  items.forEach(item => {
    const row = document.createElement('div'), dot = document.createElement('i'), label = document.createElement('span'), value = document.createElement('strong');
    row.className = 'tuning-diagram-item'; row.dataset.outcome = item.key;
    dot.style.backgroundColor = item.color; dot.setAttribute('aria-hidden', 'true');
    label.textContent = item.label; value.textContent = item.count === null ? '—' : fmt.format(item.count);
    row.append(dot, label, value); legend.append(row);
  });
  if (!outcomes.total) {
    const empty = document.createElement('div'); empty.className = 'empty';
    empty.textContent = 'No Perception candidates in the CSV.'; container.append(empty); return;
  }
  const ns = 'http://www.w3.org/2000/svg', make = (name, attributes) => {
    const element = document.createElementNS(ns, name);
    Object.entries(attributes).forEach(([key, value]) => element.setAttribute(key, value));
    return element;
  };
  const svg = make('svg', { viewBox: '0 0 600 220', role: 'img', 'aria-label':
    'Candidate flow: ' + fmt.format(outcomes.total) + ' candidates. ' +
      items.map(item => item.label + ': ' + (item.count === null ? 'unavailable' : fmt.format(item.count))).join('. ') + '.' });
  const active = items.filter(item => item.count > 0), gap = 45, height = 120;
  const sourceTop = (220 - height) / 2, targetTop = (220 - height - gap * (active.length - 1)) / 2;
  let sourceY = sourceTop, targetY = targetTop;
  const defs = make('defs', {}); svg.append(defs);
  svg.append(make('rect', { x: 8, y: sourceTop, width: 10, height, rx: 3, fill: '#7857d8' }));
  active.forEach(item => {
    const thickness = height * item.count / outcomes.total;
    const gradient = make('linearGradient', { id: 'tuning-flow-' + item.key, x1: '0%', y1: '0%', x2: '100%', y2: '0%' });
    gradient.append(make('stop', { offset: '0%', 'stop-color': '#7857d8', 'stop-opacity': '.55' }),
      make('stop', { offset: '100%', 'stop-color': item.color, 'stop-opacity': '.7' }));
    defs.append(gradient);
    const endY = targetY + thickness, sourceEnd = sourceY + thickness;
    const path = make('path', { d: `M 18 ${sourceY} C 270 ${sourceY}, 330 ${targetY}, 582 ${targetY} L 582 ${endY} C 330 ${endY}, 270 ${sourceEnd}, 18 ${sourceEnd} Z`,
      fill: 'url(#tuning-flow-' + item.key + ')', 'data-outcome': item.key, 'data-count': item.count });
    const title = make('title', {}); title.textContent = item.label + ': ' + fmt.format(item.count); path.append(title);
    svg.append(path, make('rect', { x: 582, y: targetY, width: 10, height: thickness, rx: 2, fill: item.color }));
    sourceY = sourceEnd; targetY = endY + gap;
  });
  container.append(svg);
}
function appendLinkedAlerts(cell, ids, candidateIds, analysis) {
  if (!ids.length) return;
  const details = document.createElement('details'); details.className = 'tuning-matched-titles tuning-linked-alerts';
  const summary = document.createElement('summary'); summary.textContent = 'View CSV alerts';
  const list = document.createElement('ul');
  details.addEventListener('toggle', () => {
    if (!details.open || list.childElementCount) return;
    const candidates = new Set(candidateIds);
    ids.forEach(id => {
      const row = analysis.rowsById.get(id), item = document.createElement('li');
      item.textContent = id + ' — ' + (row.Title || '(Missing title)') +
        (candidates.has(id) ? ' · Potential Perception candidate' : '');
      list.append(item);
    });
  });
  details.append(summary, list); cell.append(details);
}
function renderCandidateRules(rules, analysis, context, candidates) {
  const body = $('tuningCandidateRulesBody'); body.replaceChildren();
  const matching = context.available ? rules.filter(rule => tuningActionGroup(rule.Action) === 'resolve' &&
    analysis.byRule.has(rule) && analysis.byRule.get(rule).candidates.length > 0) : [];
  matching.sort((a, b) => analysis.byRule.get(b).candidates.length - analysis.byRule.get(a).candidates.length ||
    tuningText(a.RuleTitle).localeCompare(tuningText(b.RuleTitle)));
  matching.forEach(rule => {
    const tr = document.createElement('tr');
    const title = document.createElement('td'); title.className = 'title'; title.textContent = tuningText(rule.RuleTitle) || '(Name unavailable)';
    const id = document.createElement('div'); id.className = 'card-sub'; id.textContent = tuningText(rule.Id); title.append(id);
    const status = document.createElement('td'), badge = document.createElement('span');
    badge.className = 'badge'; badge.textContent = tuningLabels[tuningState(rule)]; status.append(badge);
    const linkedCandidates = analysis.byRule.get(rule).candidates, count = document.createElement('td');
    count.textContent = fmt.format(linkedCandidates.length);
    const bar = document.createElement('div'), track = document.createElement('div'), fill = document.createElement('div');
    bar.className = 'tuning-rule-bar'; bar.setAttribute('aria-hidden', 'true');
    track.className = 'bar-track'; fill.className = 'bar-fill';
    fill.style.width = (100 * linkedCandidates.length / candidates.length) + '%';
    track.append(fill); bar.append(track); count.append(bar);
    appendLinkedAlerts(count, linkedCandidates, linkedCandidates, analysis);
    tr.append(title, status, count); body.append(tr);
  });
  const empty = $('tuningCandidateRulesEmpty'); empty.classList.toggle('hidden', matching.length > 0);
  empty.textContent = !context.available ? 'Candidate rule associations are unavailable. See the status above.' :
    context.complete ? 'No Resolve rule associations were observed for Perception candidates in these files.' :
      'No candidate associations were observed in the usable lists; the comparison is incomplete.';
}
function tuningAlertDescription(row) {
  if (state.tuning === null) return 'Load tuning rules to compare explicit alert titles. Tuning impact is not assessed.';
  const key = tuningTitleKey(row.Title);
  if (!key) return 'The alert has no title to compare. Tuning impact is not assessed.';
  const matches = state.tuning.filter(rule => tuningState(rule) === 'enabled' && tuningTitleKey(rule.AlertTitle) === key);
  if (!matches.length) return 'No enabled rule has this explicit title in the snapshot; other rules and past configurations are not assessed.';
  const details = matches.map(rule => {
    const count = matchingAlertCount(rule.MatchingAlertsCount);
    return (tuningText(rule.RuleTitle) || '(Name unavailable)') + ' — ' + tuningAction(rule.Action) +
      '; snapshot matching alerts: ' + (count === null ? 'unavailable' : fmt.format(count));
  });
  return details.join(' | ') + '. Exact title only; rule conditions, scope and historical state are not verified. Counts may overlap and are not tied to this alert or CSV period.';
}
function renderTuning() {
  const rules = state.tuning;
  const titleAnalysis = tuningTitleAnalysis(state.assessmentRows, rules);
  const idAnalysis = tuningIdAnalysis(state.assessmentRows, rules);
  const idContext = tuningIdContext(idAnalysis, rules);
  const candidates = state.assessmentRows === null ? null : state.assessmentRows.filter(row =>
    row.AssessmentInScope && coverageOf(row) === 'TitleMatch');
  const outcomes = tuningFlowOutcomes(candidates, idAnalysis, idContext);
  setText('tuningFlowCandidates', candidates === null ? '—' : fmt.format(candidates.length));
  setText('tuningFlowOverlap', idContext.available ? fmt.format(idAnalysis.overlap.length) : '—');
  setText('tuningOverlapFoot', idContext.available ?
    fmt.format(idAnalysis.overlap.length) + ' of ' + fmt.format(candidates.length) + ' candidates · unique IDs' :
    'Observed unique alert IDs');
  setText('tuningFlowNoResolve', outcomes === null || outcomes.notObserved === null ? '—' :
    percentage(outcomes.notObserved, outcomes.total));
  setText('tuningNoResolveFoot', outcomes === null || outcomes.notObserved === null ? 'Comparison unavailable or incomplete' :
    outcomes.total === 0 ? 'No candidates to compare' :
      fmt.format(outcomes.notObserved) + ' of ' + fmt.format(outcomes.total) + ' candidates · unique IDs');
  setText('tuningFlowStatus', idContext.message);
  renderTuningFlow(outcomes);
  renderCandidateRules(rules, idAnalysis, idContext, candidates);
  const counts = { enabled: 0, disabled: 0, unknown: 0 };
  if (rules) rules.forEach(rule => counts[tuningState(rule)]++);
  const actions = new Map(), sources = new Map();
  if (rules) rules.forEach(rule => {
    const action = tuningAction(rule.Action), source = tuningSourceLabel(rule.RuleSource);
    actions.set(action, (actions.get(action) || 0) + 1);
    sources.set(source, (sources.get(source) || 0) + 1);
  });
  const emptySummary = rules === null ? 'Load a tuning file to get started.' : 'No rules in the file.';
  renderBars('tuningActions', sortCounts([...actions]), emptySummary);
  renderBars('tuningSources', sortCounts([...sources]), emptySummary);
  setText('tuningStats', rules === null ? 'No tuning file loaded.' :
    fmt.format(rules.length) + ' rules · ' + fmt.format(counts.enabled) + ' enabled · ' + fmt.format(counts.disabled) + ' disabled · ' + fmt.format(counts.unknown) + ' unknown status');
  const warnings = [];
  if (rules !== null && state.rows !== null && state.tuningName.toLowerCase() !== state.csvName.replace(/\.csv$/i, '.tuning.json').toLowerCase()) {
    warnings.push('The tuning file name does not match the CSV. Check that they come from the same collection; the name does not guarantee the tenant.');
  }
  if (rules !== null && state.tuningCount !== null && state.tuningCount !== rules.length) {
    warnings.push('The count declared in the tuning file does not match the number of rules.');
  }
  setText('tuningError', warnings.join(' '));
  $('tuningError').classList.toggle('hidden', warnings.length === 0);
  const query = $('tuningSearch').value.trim().toLocaleLowerCase(), filter = $('tuningFilter').value;
  const actionFilter = $('tuningActionFilter').value, sourceFilter = $('tuningSourceFilter').value;
  const minInput = $('tuningMatchMin'), maxInput = $('tuningMatchMax');
  const min = minInput.value === '' ? null : matchingAlertCount(minInput.value);
  const max = maxInput.value === '' ? null : matchingAlertCount(maxInput.value);
  const invalid = !minInput.validity.valid || !maxInput.validity.valid ||
    (minInput.value !== '' && min === null) || (maxInput.value !== '' && max === null) ||
    (min !== null && max !== null && min > max);
  $('tuningMatchError').classList.toggle('hidden', !invalid);
  $('tuningMatchFilter').querySelector('summary').textContent = 'Snapshot count: ' + (invalid ? 'Invalid range' :
    min !== null && max !== null ? fmt.format(min) + ' - ' + fmt.format(max) :
    min !== null ? '\u2265 ' + fmt.format(min) : max !== null ? '\u2264 ' + fmt.format(max) : 'All');
  const countMatches = rule => {
    const count = matchingAlertCount(rule.MatchingAlertsCount);
    return !invalid && ((min === null && max === null) ||
      (count !== null && (min === null || count >= min) && (max === null || count <= max)));
  };
  const reviewFilter = $('tuningReviewFilter').value;
  const filtered = (rules || []).filter(rule => (filter === 'all' || tuningState(rule) === filter) &&
    (reviewFilter === 'all' || (reviewFilter === 'observed' ?
      idContext.available && tuningActionGroup(rule.Action) === 'resolve' && idAnalysis.byRule.has(rule) && idAnalysis.byRule.get(rule).linked.length > 0 :
      titleAnalysis !== null && (reviewFilter === 'resolve' ? titleAnalysis.resolveRules : titleAnalysis.candidateRules).includes(rule))) &&
    countMatches(rule) &&
    (actionFilter === 'all' || tuningActionGroup(rule.Action) === actionFilter) &&
    (sourceFilter === 'all' || tuningSource(rule.RuleSource) === sourceFilter) &&
    (!query || [rule.RuleTitle, rule.AlertTitle, rule.Id, ...(Array.isArray(rule.alertTitlesMatched) ? rule.alertTitlesMatched : [])].map(tuningText).join(' ').toLocaleLowerCase().includes(query)));
  const linkedForRule = rule => idContext.available ? idAnalysis.byRule.get(rule) : null;
  const ordered = sortedRows(filtered, 'tuning', {
    MatchedAlertCount: rule => { const linked = linkedForRule(rule); return linked ? linked.linked.length : null; },
    PerceptionCandidateCount: rule => { const linked = linkedForRule(rule); return linked ? linked.candidates.length : null; }
  }), pageSize = pageSizeFor('tuning');
  state.shown.tuning = ordered;
  renderHeaders('tuningHead', 'tuning', [['Rule / ID', 'Id', 'Sort by rule ID.'], ['Declared status', 'IsEnabled'], ['Action', 'Action'], ['Rule source', 'RuleSource'],
    ['Matched alerts', 'MatchedAlertCount', 'Distinct IDs observed for this rule that also occur in the CSV; counts may overlap across rules.'],
    ['Perception candidates', 'PerceptionCandidateCount', 'In-scope potential Perception candidates among matched alerts; percentage uses matched alerts for this rule as its denominator. Sort by candidate count, not percentage.'],
    ['Alert title', 'AlertTitle']]);
  const pages = Math.ceil(ordered.length / pageSize);
  state.tuningPage = Math.max(0, Math.min(state.tuningPage, pages - 1));
  const body = $('tuningBody'); body.replaceChildren();
  ordered.slice(state.tuningPage * pageSize, (state.tuningPage + 1) * pageSize).forEach(rule => {
    const tr = document.createElement('tr');
    const title = document.createElement('td'); title.className = 'title'; title.textContent = tuningText(rule.RuleTitle) || '(Name unavailable)';
    const id = document.createElement('div'); id.className = 'card-sub'; id.textContent = tuningText(rule.Id); title.append(id); tr.append(title);
    const status = document.createElement('td'); const badge = document.createElement('span');
    badge.className = 'badge'; badge.textContent = tuningLabels[tuningState(rule)]; status.append(badge); tr.append(status);
    const action = document.createElement('td'); action.textContent = tuningAction(rule.Action); tr.append(action);
    const source = document.createElement('td'); source.textContent = tuningSourceLabel(rule.RuleSource); tr.append(source);
    const linked = linkedForRule(rule);
    const linkedCell = document.createElement('td'); linkedCell.textContent = linked ? fmt.format(linked.linked.length) : '—';
    if (linked) appendLinkedAlerts(linkedCell, linked.linked, linked.candidates, idAnalysis);
    tr.append(linkedCell);
    const linkedCandidates = document.createElement('td');
    linkedCandidates.textContent = linked ? fmt.format(linked.candidates.length) + ' (' + percentage(linked.candidates.length, linked.linked.length) + ')' : '—'; tr.append(linkedCandidates);
    const alertTitle = document.createElement('td'); alertTitle.textContent = tuningText(rule.AlertTitle) || '—';
    if (Array.isArray(rule.alertTitlesMatched) && rule.alertTitlesMatched.every(title => typeof title === 'string')) {
      const details = document.createElement('details'); details.className = 'tuning-matched-titles';
      const summary = document.createElement('summary'); summary.textContent = fmt.format(rule.alertTitlesMatched.length) + ' distinct portal titles';
      const list = document.createElement('ul');
      rule.alertTitlesMatched.forEach(value => { const item = document.createElement('li'); item.textContent = value; list.append(item); });
      details.append(summary, list); alertTitle.append(details);
    }
    tr.append(alertTitle);
    body.append(tr);
  });
  const empty = $('emptyTuning'); empty.classList.toggle('hidden', filtered.length > 0);
  empty.textContent = rules === null ? 'Load the .tuning.json file to view rules.' :
    rules.length === 0 ? 'No rules in the file.' : 'No rules match the filters.';
  setText('tuningCount', fmt.format(filtered.length) + ' results' + (pages ? ' · page ' + (state.tuningPage + 1) + ' of ' + pages : ''));
  $('tuningPrev').disabled = state.tuningPage === 0; $('tuningNext').disabled = state.tuningPage >= pages - 1;
  renderFilterChips('tuning');
}
function csvText(rows) {
  if (!rows.length) throw new Error('No rows to export.');
  const headers = [...new Set(rows.flatMap(row => Object.keys(row)))];
  const quote = value => {
    let text = value === null || value === undefined ? '' : typeof value === 'object' ? JSON.stringify(value) : String(value);
    if (/^[\s\u0000-\u001f]*[=+\-@]/.test(text)) text = "'" + text;
    return '"' + text.replace(/"/g, '""') + '"';
  };
  return '\uFEFF' + [headers, ...rows.map(row => headers.map(header => row[header]))].map(row => row.map(quote).join(',')).join('\r\n');
}
function exportRows(kind) {
  const context = { AssessmentCatalogId: state.catalog.id, AssessmentScopeLabel: state.catalog.scopeLabel, CatalogStatus: catalogStatusText(state.catalog),
    CollectionRows: (state.rows || []).length, ScopeRows: assessmentStats(state.assessmentRows).scoped };
  const rows = state.shown[kind];
  if (kind === 'tuning') return rows.map(row => ({ ...row, CountInterpretation: 'Snapshot only; not unique alert history or the CSV period; overlapping counts must not be summed.' }));
  if (kind === 'open') {
    const stats = assessmentStats(openAssessmentRows());
    const openContext = { ...context, OpenRows: stats.total, OpenScopeRows: stats.scoped,
      StatusInterpretation: 'New or inProgress at collection; not live. Other or missing statuses excluded.' };
    if (coverageElement('open', 'coverageView').value === 'titles') return rows.map(({ Key, ShareOfCollected, ...row }) =>
      ({ ...row, ShareOfOpen: ShareOfCollected, ...openContext, FilteredCounts: true }));
    return assessRows(rows, state.catalog).map(row => ({ ...row, ...openContext }));
  }
  if (kind === 'coverage' && $('coverageView').value === 'titles') return rows.map(({ Key, ...row }) => ({ ...row, ...context, FilteredCounts: true }));
  return assessRows(rows, state.catalog).map(row => ({ ...row, ...context }));
}
const escapeHtml = value => String(value === null || value === undefined ? '' : value).replace(/[&<>"']/g, char => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[char]));
function assessmentReport() {
  if (state.rows === null) throw new Error('Load a CSV before exporting an assessment.');
  const stats = assessmentStats(state.assessmentRows), quality = qualityMetrics(state.rows);
  const table = (headers, rows) => '<table><thead><tr>' + headers.map(value => '<th>' + escapeHtml(value) + '</th>').join('') +
    '</tr></thead><tbody>' + (rows.length ? rows.map(row => '<tr>' + row.map(value => '<td>' + escapeHtml(value) + '</td>').join('') + '</tr>').join('') :
      '<tr><td colspan="' + headers.length + '">No data.</td></tr>') + '</tbody></table>';
  const productRows = rows => productCoverage(rows).map(row =>
    [productLabel(row.ServiceSource), fmt.format(row.Collected), fmt.format(row.InScope), fmt.format(row.Matches), percentage(row.Matches, row.InScope)]);
  const productHeaders = ['Product', 'Collected', 'In scope', 'Potential candidates', 'Candidates / scope'];
  const coverageSection = (rows, open) => {
    const summary = assessmentStats(rows), scoped = rows.filter(row => row.AssessmentInScope);
    const groups = groupByTitle(scoped, rows).sort((a, b) => b.Count - a.Count || a.Title.localeCompare(b.Title) || a.ServiceSource.localeCompare(b.ServiceSource));
    const groupRows = list => list.map(row => [row.Title || '(Missing title)', productLabel(row.ServiceSource),
      labels[row.NominalCoverage], fmt.format(row.Count), percentage(row.Count, summary.total), percentage(row.Count, summary.scoped)]);
    const headers = ['Title', 'Product', 'Result', 'Alerts', open ? '% open' : '% collected', '% scope'];
    const metric = (name, value, note) => '<div class="metric"><span>' + escapeHtml(name) + '</span><strong>' +
      escapeHtml(value) + '</strong><small>' + escapeHtml(note) + '</small></div>';
    const distribution = [
      [labels.TitleMatch, summary.matched, '#526de5'],
      [labels.NotInCatalog, summary.notFound, '#e8ba6e'],
      ['Missing title', summary.missingTitle, '#aab6c9']
    ];
    let offset = 0;
    const segments = distribution.map(([, count, color]) => {
      const length = summary.scoped ? count / summary.scoped * 100 : 0, start = offset;
      offset += length;
      return '<circle cx="60" cy="60" r="44" pathLength="100" fill="none" stroke="' + color +
        '" stroke-width="14" stroke-dasharray="' + length + ' ' + (100 - length) + '" stroke-dashoffset="' + (-start) + '"/>';
    }).join('');
    const donut = '<svg class="donut" viewBox="0 0 120 120" role="img" aria-label="Potentially analyzable: ' +
      escapeHtml(percentage(summary.matched, summary.scoped)) + ' of scope"><circle cx="60" cy="60" r="44" fill="none" stroke="#edf0f6" stroke-width="14"/>' +
      '<g transform="rotate(-90 60 60)">' + segments + '</g><text x="60" y="58" text-anchor="middle" class="donut-value">' +
      escapeHtml(percentage(summary.matched, summary.scoped)) + '</text><text x="60" y="74" text-anchor="middle" class="donut-label">of scope</text></svg>';
    const legend = '<div class="distribution-legend">' + distribution.map(([name, count, color]) =>
      '<div><span class="dot" style="background:' + color + '"></span>' + escapeHtml(name) + '<strong>' + fmt.format(count) + '</strong></div>').join('') + '</div>';
    const titles = topTitleCounts(scoped), max = titles.length ? titles[0][1] : 0;
    const bars = titles.length ? titles.map(([name, count]) => '<div class="title-row"><div><span>' + escapeHtml(name) +
      '</span><strong>' + fmt.format(count) + '</strong></div><div class="track"><div class="fill" style="width:' +
      (max ? count / max * 100 : 0) + '%"></div></div></div>').join('') : '<p>No in-scope alerts.</p>';
    const matchedGroups = groups.filter(row => row.NominalCoverage === 'TitleMatch');
    const otherGroups = groups.filter(row => row.NominalCoverage !== 'TitleMatch');
    return '<section data-report-section="' + (open ? 'open' : 'coverage') + '"><h2>' + (open ? 'Open alerts at collection' : 'Potential Perception coverage') + '</h2>' +
      (open ? '<p class="notice">' + escapeHtml(openSnapshotDescription(state.rows, state.validMetadata)) + '</p>' : '') +
      '<div class="metrics">' +
      metric(open ? 'Open in-scope alerts' : 'Assessment-scope alerts', fmt.format(summary.scoped), 'Selected catalog scope') +
      metric('Potentially analyzable by Perception', fmt.format(summary.matched), fmt.format(summary.matched) + ' / ' + fmt.format(summary.scoped) + ' in scope') +
      metric('Potentially analyzable / scope', percentage(summary.matched, summary.scoped), 'Exact title matches only') + '</div>' +
      '<p>' + fmt.format(summary.matched) + ' / ' + fmt.format(summary.scoped) + ' in-scope alerts are potentially analyzable by Perception (' +
      percentage(summary.matched, summary.scoped) + '); ' + fmt.format(summary.matched) + ' / ' + fmt.format(summary.total) +
      (open ? ' open alerts' : ' collected alerts') + ' (' + percentage(summary.matched, summary.total) + '). Based on exact title matches; eligibility is not confirmed.</p>' +
      '<h3>In-scope alerts by product</h3><p>' + (open ? 'Open alerts at collection. ' : '') +
      'Potential candidates are exact title matches; eligibility is not confirmed. Zero-candidate branches are omitted. Grey products, including Security for AI, have no dedicated workload in the published alert list. Table filters do not apply.</p>' +
      (summary.scoped ? buildCoverageProductFlowSvg(coverageProductGroups(rows), open ? 'open' : 'coverage').outerHTML :
        '<p>No ' + (open ? 'open ' : '') + 'alerts in the selected assessment scope.</p>') +
      '<div class="analysis"><div class="card"><h3>Distribution</h3><p>Exact title results within scope</p><div class="distribution">' +
      donut + legend + '</div></div><div class="card"><h3>Most frequent alert titles</h3><p>Top 5 titles by volume among in-scope alerts</p>' +
      bars + '</div></div><h3>Coverage by product</h3>' + table(productHeaders, productRows(rows)) +
      '<h3>In-scope alert analysis: potential candidates</h3><p>All title/product groups; shares use the full ' +
      (open ? 'open-alert' : 'collection') + ' and in-scope denominators. Table filters do not apply.</p>' +
      table(headers, groupRows(matchedGroups)) + '<h3>Other in-scope title results</h3>' + table(headers, groupRows(otherGroups)) + '</section>';
  };
  const flowGroups = flowProductGroups(state.rows);
  const flow = flowGroups.length ? buildProductFlowSvg(flowGroups, state.rows.length, builtInFlowCandidates(state.rows)).outerHTML : '<p>No alerts in the CSV.</p>';
  const originTotals = [
    ['Custom (Defender)', flowGroups.reduce((sum, group) => sum + group.custom, 0), '#ba6b29'],
    ['Estimated built-in (Defender and Entra)', flowGroups.reduce((sum, group) => sum + group.builtIn, 0), '#5275ca'],
    ['Products without split', flowGroups.filter(group => !group.split).reduce((sum, group) => sum + group.total, 0), '#7b889e']
  ];
  const flowLegend = flowGroups.length ? '<div class="flow-legend">' + originTotals.map(([name, count, color]) =>
    '<span><i class="dot" style="background:' + color + '"></i>' + escapeHtml(name) + ': ' + fmt.format(count) + '</span>').join('') +
    '<span><i class="dot" style="background:#9caabd"></i>Grey: no dedicated workload in the published alert list</span></div>' : '';
  const originRows = flowGroups.map(group => [group.name, fmt.format(group.total), group.split ? fmt.format(group.custom) : '—',
    group.split ? fmt.format(group.builtIn) : '—']);
  const matched = (coverageRows() || []).filter(row => row.NominalCoverage === 'TitleMatch');
  const trend = dailyMatches(matched, state.validMetadata);
  const tuningTitles = tuningTitleAnalysis(state.assessmentRows, state.tuning);
  const tuningReport = tuningTitles === null ? '<p>No tuning rules loaded; title associations unavailable.</p>' :
    '<p>Enabled rules in the current snapshot with an explicit alert title equal to a collected title, ignoring case and surrounding whitespace. ' +
    'Conditions, source scope and historical rule state are not evaluated. Matches do not prove rule application or alert closure; rules without an explicit title are not compared. Action labels use an unverified mapping.</p>' +
    '<h3>Potential overlap with resolve rules</h3>' +
    table(['Perception candidates with a matching resolve rule', 'Already resolved at collection', 'Enabled matching resolve rules'],
      [[fmt.format(tuningTitles.resolveCandidates.length), fmt.format(tuningTitles.resolvedCandidates.length), fmt.format(tuningTitles.resolveRules.length)]]) +
    '<p>Resolved status does not establish why an alert was resolved. Each alert is counted once even if multiple rules match.</p>' +
    '<h3>All enabled rule title associations</h3>' +
    table(['Collected alerts with a matching rule', 'Perception candidates with a matching rule', 'Enabled rules with matching titles'],
      [[fmt.format(tuningTitles.matchingRows.length), fmt.format(tuningTitles.candidates.length), fmt.format(tuningTitles.matchingRules.length)]]) +
    '<p>Snapshot matching counts are per rule and may cover a different period from the CSV. Snapshot and collected title counts may overlap across rules and must not be summed. Collected title matches do not establish which alerts a rule affected.</p>' +
    table(['Rule', 'Action', 'Alert title', 'Snapshot matching alerts', 'Collected title matches', 'Perception candidates', 'Resolved candidates'],
      tuningTitles.matchingRules.map(rule => {
        const count = matchingAlertCount(rule.MatchingAlertsCount), key = tuningTitleKey(rule.AlertTitle);
        return [tuningText(rule.RuleTitle) || '(Name unavailable)', tuningAction(rule.Action), rule.AlertTitle,
          count === null ? 'Unavailable' : fmt.format(count), fmt.format(tuningTitles.collectedByTitle.get(key)),
          fmt.format(tuningTitles.candidatesByTitle.get(key) || 0), fmt.format(tuningTitles.resolvedByTitle.get(key) || 0)];
      }));
  const warnings = ['error', 'metadataError', 'tuningError'].filter(id => !$(id).classList.contains('hidden')).map(id => $(id).textContent);
  const days = state.validMetadata ? (Date.parse(state.validMetadata.EndExclusiveUtc) - Date.parse(state.validMetadata.StartInclusiveUtc)) / 86400000 : null;
  return '<!doctype html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">' +
    '<meta http-equiv="Content-Security-Policy" content="default-src \'none\'; style-src \'unsafe-inline\'; base-uri \'none\'; form-action \'none\'">' +
    `<title>Triage Agent assessment report</title><style>
    *{box-sizing:border-box}body{font:15px/1.6 "Segoe UI",system-ui,sans-serif;color:#17243a;max-width:1100px;margin:32px auto;padding:0 20px}
    h2{margin:36px 0 10px}h3{margin:24px 0 8px}p{color:#526078}table{width:100%;border-collapse:collapse;font-size:13px;margin:12px 0 20px}
    th,td{text-align:left;vertical-align:top;padding:9px;border-bottom:1px solid #dfe5ef;overflow-wrap:anywhere}th{background:#f4f6fb}
    .warning,.notice{padding:14px;border:1px solid #e8c98e;border-radius:8px;background:#fff6e8;color:#654719}
    .metrics,.analysis{display:grid;grid-template-columns:repeat(3,minmax(0,1fr));gap:14px}.metric,.card{border:1px solid #e0e6f0;border-radius:10px;padding:18px}
    .metric{border-top:3px solid #667be7}.metric span,.metric small{display:block;color:#64748b;font-size:12px}.metric strong{display:block;font-size:30px}
    .analysis{grid-template-columns:minmax(0,1fr) minmax(0,1.3fr)}.card h3{margin:0}.card p{font-size:12px;margin:3px 0 16px}
    .distribution{display:flex;align-items:center;gap:14px}.donut{width:145px;flex:none}.donut-value{font-size:17px;font-weight:700;fill:#17243a}.donut-label{font-size:8px;fill:#64748b}
    .distribution-legend{flex:1;font-size:12px}.distribution-legend div,.title-row>div:first-child{display:flex;align-items:center;gap:7px}.distribution-legend strong,.title-row strong{margin-left:auto}
    .dot{width:8px;height:8px;border-radius:50%;flex:none}.title-row{font-size:12px;margin:11px 0}.title-row span{overflow-wrap:anywhere}.track{height:7px;background:#edf0f6;border-radius:6px;margin-top:4px}.fill{height:100%;background:#6879df;border-radius:6px}
    .flow-legend{display:flex;flex-wrap:wrap;gap:8px 20px;font-size:12px;color:#526078}.flow-legend span{display:inline-flex;align-items:center;gap:6px}
    .product-flow-chart{display:block;width:100%;height:auto}.product-flow-chart text{font:12px "Segoe UI",system-ui,sans-serif;fill:#43536c}
    .product-flow-links path{fill:none;stroke:#b6a8d1;stroke-width:2}.product-flow-links .custom{stroke:#c99467}.product-flow-links .built-in{stroke:#8ca5e0}.product-flow-links .candidate{stroke:#6383c7}
    .product-flow-node rect{fill:#fff;stroke:#dce2ed}.product-flow-node.total rect{fill:#f0ebfa;stroke:#b7a5d6}.product-flow-node.custom rect{fill:#fff6ee;stroke:#e4c3a5}
    .product-flow-node.built-in rect{fill:#eef3ff;stroke:#b4c6ee}.product-flow-node.candidate rect{fill:#eef8f3;stroke:#9bcbb5}.product-flow-node.no-dedicated-workload rect{fill:#dfe4eb;stroke:#9caabd}.product-flow-chart .flow-count{font-weight:700;fill:#243650}.product-flow-node.total .flow-count{font-size:18px}
    .product-flow-node.product .flow-count{font-size:14px}.product-flow-chart .flow-column-heading{font-weight:600;fill:#64748b}
    @media(max-width:650px){.metrics,.analysis{grid-template-columns:1fr}.distribution{flex-wrap:wrap}table{font-size:11px}th,td{padding:5px}}
    @media print{body{margin:0;max-width:none}*{-webkit-print-color-adjust:exact;print-color-adjust:exact}thead{display:table-header-group}tr,.metric,.card{break-inside:avoid}h2,h3{break-after:avoid}}
    </style></head><body>` +
    '<h1>Triage Agent assessment</h1><p>Community assessment · generated ' + escapeHtml(new Date().toISOString()) + '. Use browser Print / Save as PDF to share.</p>' +
    '<p><strong>' + escapeHtml(catalogStatusText(state.catalog)) + '</strong> · Catalog: ' + escapeHtml(state.catalog.id) + ' · Date: ' + escapeHtml(state.catalog.date) +
    '<br>Scope: ' + escapeHtml(state.catalog.scopeLabel) + '<br>Catalog reference: ' + escapeHtml(state.catalog.source) + '</p>' +
    '<p>Collection period: ' + escapeHtml($('period').textContent) + (state.validMetadata ? '<br>Exact interval: ' + escapeHtml(state.validMetadata.StartInclusiveUtc) + ' inclusive to ' + escapeHtml(state.validMetadata.EndExclusiveUtc) + ' exclusive.' : '') + '</p>' +
    (state.validMetadata && (state.validMetadata.AssessmentIsSynthetic === true || state.validMetadata.AssessmentIsSubset === true) ? '<p class="warning">Demonstration / subset data: these results do not necessarily represent the original environment.</p>' : '') +
    (warnings.length ? '<p class="warning">' + warnings.map(escapeHtml).join('<br>') + '</p>' : '') +
    '<p class="warning">Exact title matching is nominal, not confirmed eligibility or official support. Tuning impact, operational readiness and time savings are not assessed. Requested dates do not prove retention or collection completeness. Report uses the full collection, independent of table filters.</p>' +
    table(['Collected rows', 'In scope', 'Potential candidates in scope', 'Candidates / scope', 'Candidates / collected', 'Candidates / requested day'],
      [[stats.total, stats.scoped, stats.matched, percentage(stats.matched, stats.scoped), percentage(stats.matched, stats.total), days > 0 ? (stats.matched / days).toFixed(1) : 'Unavailable without applied metadata']]) +
    '<h2>Alerts by product and origin</h2><p>The Perception branch counts estimated built-in alerts in scope with a published title match. Grey products have no dedicated workload in the published alert list; the assessment scope is unchanged. Built-in origin and eligibility are not verified.</p>' +
    flow + flowLegend + '<h3>Product origin counts</h3><p>Complete product names and counts; dashes indicate products without an origin split.</p>' +
    table(['Product', 'Total', 'Custom', 'Estimated built-in'], originRows) +
    coverageSection(state.assessmentRows, false) + coverageSection(openAssessmentRows(), true) +
    '<h2>Daily potential candidates</h2><p>' + (trend.filled ? 'Zero-count days in the requested period included.' : 'Observed creation days only; missing days are not filled.') +
    ' Rows omitted for invalid/missing or out-of-period dates: ' + trend.omitted + '.</p>' + table(['UTC creation day', 'Potential candidates in scope'], trend.entries) +
    '<h2>Severity of potential candidates</h2>' + table(['Severity', 'Potential candidates in scope'], severityCounts(matched)) +
    '<h2>Incident context</h2><p>' + escapeHtml($('incidentContext').textContent) + '</p><p>' + escapeHtml($('concentrationContext').textContent) + '</p>' +
    '<h2>Possible tuning associations</h2>' + tuningReport +
    '<h2>Data quality</h2>' + table(['Check', 'Rows / status'], [...quality, ['Metadata', state.validMetadata ? 'Applied' : 'Not applied'], ['Tuning rules loaded', state.tuning === null ? 'Not loaded' : state.tuning.length]]) +
    '<p>Duplicate IDs are reported, not silently removed. Snapshot MatchingAlertsCount values can overlap between rules and may cover a different period; they are not subtracted from potential candidates.</p></body></html>';
}
function downloadText(text, filename, type) {
  const url = URL.createObjectURL(new Blob([text], { type })), anchor = document.createElement('a');
  anchor.href = url; anchor.download = filename; document.body.append(anchor);
  try { anchor.click(); } finally { anchor.remove(); setTimeout(() => URL.revokeObjectURL(url), 1000); }
}
function performExport(action) {
  setText('exportError', ''); $('exportError').classList.add('hidden');
  try { action(); } catch (error) {
    setText('exportError', 'Export failed: ' + error.message); $('exportError').classList.remove('hidden');
  }
}
const tabs = ['overviewTab', 'nominalTab', 'openTab', 'tuningTab', 'rawTab'];
function selectTab(id, focus) {
  if ($(id).disabled) return;
  tabs.forEach(tabId => {
    const tab = $(tabId), selected = tabId === id;
    tab.setAttribute('aria-selected', String(selected)); tab.tabIndex = selected ? 0 : -1;
    $(tab.getAttribute('aria-controls')).classList.toggle('hidden', !selected);
  });
  const nav = document.querySelector('.sidebar'), closingMenu = !focus && nav.classList.contains('nav-open');
  if (!focus) {
    nav.classList.remove('nav-open');
    $('toggleNav').setAttribute('aria-expanded', 'false');
  }
  if (focus) $(id).focus();
  else if (closingMenu) $($(id).getAttribute('aria-controls')).focus({ preventScroll: true });
}
tabs.forEach((id, index) => {
  $(id).addEventListener('click', () => selectTab(id, false));
  $(id).addEventListener('keydown', event => {
    let next;
    if (event.key === 'ArrowDown' || event.key === 'ArrowRight' || event.key === 'ArrowUp' || event.key === 'ArrowLeft') {
      const step = event.key === 'ArrowDown' || event.key === 'ArrowRight' ? 1 : -1;
      for (let offset = 1; offset <= tabs.length; offset++) {
        const candidate = tabs[(index + step * offset + tabs.length) % tabs.length];
        if (!$(candidate).disabled) { next = candidate; break; }
      }
    }
    else if (event.key === 'Home') next = tabs.find(tabId => !$(tabId).disabled);
    else if (event.key === 'End') next = [...tabs].reverse().find(tabId => !$(tabId).disabled);
    else return;
    if (next) { event.preventDefault(); selectTab(next, true); }
  });
});
function updateTuningTab() {
  const tab = $('tuningTab'), disabled = state.tuning === null;
  tab.disabled = disabled;
  tab.setAttribute('aria-disabled', String(disabled));
  if (disabled && tab.getAttribute('aria-selected') === 'true') selectTab('overviewTab', false);
}
function renderAll() { updateTuningTab(); describeMetadata(); renderOverview(); renderRawSummary(); renderRawTable(); renderSummary(); renderTable(); renderSummary('open'); renderTable('open'); renderTuning(); renderContext(); }
function updateFileStatusVisibility() {
  $('fileStatus').classList.toggle('hidden', state.rows === null && state.metadata === null && state.tuning === null);
}
function showSplash(show) {
  $('splash').classList.toggle('hidden', !show);
  $('workspace').classList.toggle('hidden', show);
  $('continueAssessment').classList.toggle('hidden', state.rows === null);
  updateFileStatusVisibility();
  if (show) $('filesInput').focus();
  else {
    const activeTab = document.querySelector('.tab[aria-selected="true"]');
    (activeTab.getClientRects().length ? activeTab : $(activeTab.getAttribute('aria-controls'))).focus({ preventScroll: true });
  }
}
$('manageFiles').addEventListener('click', () => showSplash(true));
$('continueAssessment').addEventListener('click', () => showSplash(false));
let loadSequence = 0;
$('filesInput').addEventListener('change', async event => {
  const files = Array.from(event.target.files); event.target.value = '';
  if (!files.length) return;
  const sequence = ++loadSequence, selected = {}, problems = [];
  for (const file of files) {
    const name = file.name.toLowerCase();
    const type = name.endsWith('.csv') ? 'csv' : name.endsWith('.metadata.json') ? 'metadata' : name.endsWith('.tuning.json') ? 'tuning' : null;
    if (!type) problems.push('Unrecognized file type. Use .csv, .metadata.json or .tuning.json.');
    else if (selected[type]) problems.push('Select only one ' + type + ' file at a time.');
    else selected[type] = file;
  }
  if (problems.length) { error(problems.join(' ')); return; }
  $('filesInput').disabled = true;
  $('continueAssessment').disabled = true;
  const results = await Promise.all(Object.entries(selected).map(async ([type, file]) => {
    try {
      const text = await file.text();
      if (type === 'csv') return { type, file, value: parseCsv(text) };
      const value = JSON.parse(text.replace(/^\uFEFF/, ''));
      if (type === 'metadata') {
        if (!value || Array.isArray(value) || typeof value !== 'object' || value.SchemaVersion !== '1.0' || !Number.isInteger(value.UniqueAlertCount) || value.UniqueAlertCount < 0) throw new Error('Unrecognized metadata format.');
        return { type, file, value };
      }
      const rules = Array.isArray(value) ? value : value && typeof value === 'object' && Array.isArray(value.value) ? value.value : null;
      if (!rules || rules.some(rule => !rule || typeof rule !== 'object' || Array.isArray(rule))) throw new Error('Unrecognized rules format.');
      return { type, file, value: rules, count: !Array.isArray(value) && Number.isInteger(value.Count) ? value.Count : null };
    } catch (e) { return { type, file, message: e.message }; }
  }));
  if (sequence !== loadSequence) return;
  $('filesInput').disabled = false;
  $('continueAssessment').disabled = false;
  error('');
  if (selected.csv) {
    $('tuningMatchMin').value = ''; $('tuningMatchMax').value = ''; $('tuningMatchFilter').open = false;
    state.rows = null; state.assessmentRows = null; state.visibleRows = null; state.csvName = ''; state.page = 0; state.rawPage = 0; state.metadata = null; state.validMetadata = null; state.metadataName = '';
    state.tuning = null; state.tuningName = ''; state.tuningCount = null; state.tuningPage = 0;
    $('search').value = ''; $('coverageFilter').value = 'all'; $('coverageView').value = 'titles'; state.sorts.coverage = { field: 'Count', direction: -1 };
    coverageElement('open', 'coverageView').value = 'titles'; state.sorts.open = { field: 'Count', direction: -1 };
    $('rawSearch').value = ''; $('rawCreatedFrom').value = ''; $('rawCreatedTo').value = ''; $('tuningSearch').value = ''; $('tuningReviewFilter').value = 'all'; $('tuningFilter').value = 'all'; $('tuningActionFilter').value = 'all'; $('tuningSourceFilter').value = 'all';
  }
  for (const result of results) {
    if (result.type === 'metadata') { state.metadata = null; state.metadataName = ''; }
    if (result.type === 'tuning') { state.tuning = null; state.tuningName = ''; state.tuningCount = null; state.tuningPage = 0; }
    if (result.message) { problems.push('Unable to read ' + result.type + ' data: ' + result.message); continue; }
    if (result.type === 'csv') {
      state.rows = result.value;
      state.visibleRows = result.value.filter(row => !excludedProducts.has((row.ServiceSource || '').toLowerCase()));
      state.csvName = result.file.name;
    }
    else if (result.type === 'metadata') { state.metadata = result.value; state.metadataName = result.file.name; }
    else { state.tuning = result.value; state.tuningName = result.file.name; state.tuningCount = result.count; }
  }
  if (selected.csv) {
    populateFilters(rawFilters, state.rows);
    refreshAssessment();
  }
  setText('fileName', state.rows === null ? 'Select the CSV generated by the PowerShell script.' : 'Assessment loaded · ' + fmt.format(state.rows.length) + ' alerts');
  setText('tuningInfo', state.tuning === null ? 'Tuning not loaded' : 'Tuning loaded · ' + fmt.format(state.tuning.length) + ' rules');
  updateFileStatusVisibility();
  error(problems.join(' ')); renderAll();
  $('continueAssessment').classList.toggle('hidden', state.rows === null);
  if (state.rows !== null && ['error', 'metadataError', 'tuningError'].every(id => $(id).classList.contains('hidden'))) showSplash(false);
});
['search', 'coverageFilter'].forEach(id => $(id).addEventListener(id === 'search' ? 'input' : 'change', () => { state.page = 0; renderTable(); }));
coverageSourceFilters.forEach(filter => bindMultiFilter(filter, () => { state.page = 0; renderTable(); }));
['search', 'coverageFilter'].forEach(id => coverageElement('open', id).addEventListener(id === 'search' ? 'input' : 'change', () => { state.openPage = 0; renderTable('open'); }));
openSourceFilters.forEach(filter => bindMultiFilter(filter, () => { state.openPage = 0; renderTable('open'); }));
$('rawSearch').addEventListener('input', () => { state.rawPage = 0; renderRawTable(); });
rawFilters.forEach(filter => {
  const control = $(filter.id);
  const onChange = () => { state.rawPage = 0; renderRawTable(); };
  if (filter.multiple) bindMultiFilter(filter, onChange);
  else control.addEventListener('change', onChange);
});
document.addEventListener('click', event => {
  [...rawFilters.filter(filter => filter.multiple), ...coverageSourceFilters, ...openSourceFilters, { id: 'tuningMatchFilter' }].forEach(filter => {
    const control = $(filter.id);
    if (!control.contains(event.target)) control.open = false;
  });
});
document.addEventListener('keydown', event => {
  if (event.key !== 'Escape') return;
  const control = event.target.closest('.multi-filter[open]');
  if (control) { control.open = false; control.querySelector('summary').focus(); }
});
['rawCreatedFrom', 'rawCreatedTo'].forEach(id => $(id).addEventListener('change', () => { state.rawPage = 0; renderRawTable(); }));
['tuningSearch', 'tuningReviewFilter', 'tuningFilter', 'tuningActionFilter', 'tuningSourceFilter', 'tuningMatchMin', 'tuningMatchMax'].forEach(id => $(id).addEventListener(['tuningSearch', 'tuningMatchMin', 'tuningMatchMax'].includes(id) ? 'input' : 'change', () => { state.tuningPage = 0; renderTuning(); }));
$('clearTuningMatch').addEventListener('click', () => {
  $('tuningMatchMin').value = ''; $('tuningMatchMax').value = ''; state.tuningPage = 0; renderTuning();
});
$('prev').addEventListener('click', () => { state.page--; renderTable(); });
$('next').addEventListener('click', () => { state.page++; renderTable(); });
coverageElement('open', 'prev').addEventListener('click', () => { state.openPage--; renderTable('open'); });
coverageElement('open', 'next').addEventListener('click', () => { state.openPage++; renderTable('open'); });
$('rawPrev').addEventListener('click', () => { state.rawPage--; renderRawTable(); });
$('rawNext').addEventListener('click', () => { state.rawPage++; renderRawTable(); });
$('tuningPrev').addEventListener('click', () => { state.tuningPage--; renderTuning(); });
$('tuningNext').addEventListener('click', () => { state.tuningPage++; renderTuning(); });
$('toggleNav').addEventListener('click', () => {
  const open = document.querySelector('.sidebar').classList.toggle('nav-open');
  $('toggleNav').setAttribute('aria-expanded', String(open));
});
$('coverageView').addEventListener('change', () => {
  state.drilldown = null;
  state.sorts.coverage = $('coverageView').value === 'titles' ? { field: 'Count', direction: -1 } : { field: 'Title', direction: 1 };
  rerenderTable('coverage');
});
coverageElement('open', 'coverageView').addEventListener('change', () => {
  state.openDrilldown = null;
  state.sorts.open = coverageElement('open', 'coverageView').value === 'titles' ? { field: 'Count', direction: -1 } : { field: 'Title', direction: 1 };
  rerenderTable('open');
});
coverageElement('open', 'coveragePageSize').addEventListener('change', () => rerenderTable('open'));
['coverage', 'raw', 'tuning'].forEach(kind => {
  $(kind + 'PageSize').addEventListener('change', () => rerenderTable(kind));
});
document.addEventListener('click', event => {
  const sort = event.target.closest('button[data-sort]');
  if (sort) {
    const kind = sort.dataset.table, field = sort.dataset.sort, current = state.sorts[kind];
    state.sorts[kind] = { field, direction: current.field === field ? -current.direction : 1 };
    rerenderTable(kind);
    document.querySelector('button[data-table="' + kind + '"][data-sort="' + field + '"]').focus({ preventScroll: true });
  }
  const clear = event.target.closest('button[data-clear]');
  if (clear) clearTableFilters(clear.dataset.clear);
  const exported = event.target.closest('button[data-export]');
  if (exported) performExport(() => downloadText(csvText(exportRows(exported.dataset.export)), 'assessment-' + exported.dataset.export + '.csv', 'text/csv;charset=utf-8'));
});
$('exportReport').title = 'Download a standalone, printable report of the full collection; table filters do not apply.';
$('exportReport').addEventListener('click', () => performExport(() => downloadText(assessmentReport(), 'triage-agent-assessment.html', 'text/html;charset=utf-8')));
renderAll();
