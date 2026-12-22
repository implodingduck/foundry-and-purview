# Presenter walkthrough

## 1. Prepare the tenant before demo day

Use the [capability matrix](capabilities.md) as the acceptance checklist. Allow at least a day for Purview collection/reporting and prepare real screenshots or exports from your own rehearsal for asynchronous portions. Never substitute generated alerts or local mock data for service evidence.

| Area | Prerequisite |
| --- | --- |
| Azure deployment | Owner, or equivalent resource creation + role assignment permissions; model availability/quota for two deployments |
| Azure Policy | Owner / Resource Policy Contributor; subscription-level policy definition creation is needed even with resource-group assignment scope |
| Defender changes | Subscription Owner / Security Admin with the plan-management permissions described in the source article |
| Defender investigation | Security Reader or equivalent; scoped visibility to the demo subscription |
| Foundry Purview enablement | Foundry Account Owner (formerly Azure AI Account Owner); Terraform grants the unchanged role ID on the demo account |
| Purview | Tenant Purview license; PAYG configured or Agent 365 entitlement where supported for the required features; otherwise the source article limits the integration to Audit |
| Tenant policies | Appropriate DSPM, classification, DLP, Insider Risk, Communication Compliance, retention, and eDiscovery permissions; Azure roles do not grant them |
| Content inspection | Purview Content Explorer Content Viewer as needed; Communication Compliance investigator/analyst role **and** named policy reviewer |
| Retention/eDiscovery | A licensed demo user with an Exchange Online mailbox and collection/content capture enabled |
| Agent traces | Log Analytics Reader on the shared Application Insights resource; protected tables may also require Privileged Monitoring Data Reader |

Use **Foundry (new)** at <https://ai.azure.com/>. Navigation labels can vary by rollout: the article lists **Security posture** for Purview management and also refers to **Data security and governance**. Verify the actual toggle in your tenant before presenting.

Three managed prompt agents share one model deployment. The runner also supports direct managed chat completions as a comparison; Purview enforcement for agent responses must be verified in the tenant rather than assumed.

### Verify the Azure catalog and quota

```bash
az login
az account set --subscription "<demo-subscription-id>"
az account show --query '{subscription:name,tenant:tenantId,userType:user.type}'
az cognitiveservices model list --location eastus2 \
  --query "[?model.name=='gpt-6-luna'].{name:model.name,version:model.version,skus:model.skus[].name}"
az cognitiveservices usage list --location eastus2 -o table
az policy definition show --name 930f48f9-f07e-427c-9494-52603581c6a9 \
  --query '{name:name,mode:mode}'
az policy definition show --name f3a9c2e0-7b4d-4d8f-9c3a-2e1f6b9a8d4e \
  --query '{name:name,mode:mode}'
```

If the preview definitions are unavailable in your cloud/subscription, resolve access/availability first. Do not replace them with a name-only policy that reports false success. Terraform defaults to public Azure; sovereign clouds require endpoint and availability changes.

Default deployment: `gpt-6-luna`, version `2026-09-22`, `GlobalStandard`, capacity 10. Check availability, retirement, and quota at deployment time; all four settings are configurable together. Public endpoints and Entra-only auth are intentional: the source article does not support Purview network isolation.

### Provision Azure

Run the README quick start. Provider auto-registration is disabled, so registration is an explicit preparation step, not a side effect of `terraform plan`.

The resulting roles use immutable IDs:

| Role | ID | Scope |
| --- | --- | --- |
| Foundry Account Owner | `e47c6f54-e4a2-4754-9501-8e0985b135e1` | Demo account |
| Cognitive Services OpenAI User | `5e0bd9bd-7b93-4f28-af87-19fc36ad61bd` | Demo account |
| Monitoring Metrics Publisher | `3913510d-42f4-4e42-8a64-420c390055eb` | Application Insights, for each project managed identity |
| Log Analytics Reader | `73c42c96-874c-492b-b04d-ab87d138a893` | Application Insights, for the deployer and configured presenters |

The deploying principal and `TF_VAR_presenter_object_ids` receive these roles. Set additional IDs in `terraform/.env` using a quoted Terraform collection, for example `export TF_VAR_presenter_object_ids='["<presenter-object-id>"]'`. Additional presenters also need Reader/project access and Policy/Defender permissions for the surfaces they demonstrate; give these at the appropriate scope through your normal access process.

Keep configuration and behavior switches in `terraform/.env`, copied from `terraform/env.sample`. Load it from the repository root with `set -a; source terraform/.env; set +a` in each new shell and after every edit, before planning, importing, or destroying. Terraform does not automatically load `.env`. One-time `-var` overrides are easy to forget and a subsequent apply could unintentionally reset the demo. When migrating existing tfvars files, move their values to `.env` and remove those files from Terraform's configuration directory because they override environment variables.

### Enable Defender, or use the existing subscription plan

If the subscription already has Defender AI enabled, leave `TF_VAR_manage_defender="false"` and inspect the existing configuration. Nothing in that mode disables or changes an existing plan.

To manage it here, first record the subscription's current pricing and extension settings:

```bash
mkdir -p artifacts
SUBSCRIPTION_ID=$(az account show --query id -o tsv)
az rest --method get \
  --url "https://management.azure.com/subscriptions/$SUBSCRIPTION_ID/providers/Microsoft.Security/pricings/AI?api-version=2024-01-01" \
  > artifacts/defender-ai-before.json
```

Set `TF_VAR_manage_defender="true"` in `terraform/.env`. If the pricing resource already exists (including an existing Free configuration), import it before applying:

```bash
set -a; source terraform/.env; set +a
terraform -chdir=terraform import 'azapi_resource.defender_ai[0]' \
  "/subscriptions/$SUBSCRIPTION_ID/providers/Microsoft.Security/pricings/AI"
terraform -chdir=terraform plan -out=demo.tfplan
terraform -chdir=terraform apply demo.tfplan
```

The plan is **subscription-wide and paid**. This configuration manages its extension list; compare existing extensions before applying and do not overwrite an organization's centrally managed plan. Set `TF_VAR_enable_prompt_evidence="true"` in `.env` and reload it before planning only if you intend to expose suspicious snippets to authorized Defender investigators. This is separate from Purview content collection and licensing.

Review Foundry **Operate > Compliance > Security posture**, then Defender **Environment settings > subscription > AI services**. Existing Defender for Cloud posture onboarding/standards might still require your administrator's normal setup. Enabling threat protection does not manufacture posture findings.

### Enable Purview in Foundry

1. A tenant admin verifies Purview licensing and enables PAYG or the applicable Agent 365 entitlement for features beyond Audit. A resource-group Azure Purview account does not do this.
2. With Foundry Account Owner access, open **Operate > Compliance**, select the correct subscription, and locate **Powered by Microsoft Purview** in **Security posture** / **Data security and governance**.
3. Turn on the toggle and verify it remains on. Repeat for each subscription you intend to demonstrate. It can affect interactions beyond this one project in the selected subscription.
4. Open <https://purview.microsoft.com/> and verify the intended tenant. Azure RBAC is not Purview solution RBAC.

Use the new Foundry integration, not the older Defender `AIDataSharing` setting. Terraform intentionally does not invent an API for the toggle.

### Configure classification and content capture

In Purview DSPM or **DSPM for AI (classic) > Recommendations**, review **Secure data in Azure AI apps and agents** and **Secure interactions from enterprise apps**. Use the guided workflow to create the enterprise AI interaction collection policy. The Foundry-specific documentation also references **Extend insights into sensitive data in AI app interactions**.

Review the actual resulting policy under **Classifiers > Collection policies**. Scope it to the demo users and Enterprise AI/Foundry source. For full prompt/response capture, set **Content contains classifiers = All** and enable content capture. Metadata/classification visibility is not the same as captured content available for eDiscovery. Ensure the prepared policy covers Foundry interactions, not only browser/network traffic.

For a repeatable synthetic classification test, create a custom SIT named `Foundry Demo Test Marker` in **Information Protection > Classifiers > Sensitive info types**. Add a high-confidence pattern with a keyword-list primary element using a string match for `FAP-SENSITIVE-7E3A`, without required supporting elements. Test it with a synthetic sample before using it. The runner's `sensitive-data` scenario includes this marker and a reserved credit-card test number. Microsoft's [Credit Card Number SIT](https://learn.microsoft.com/en-us/purview/sit-defn-credit-card-number) documentation says reserved test numbers are excluded, so test the exact sample rather than assuming it will trigger the built-in classifier. A marker match demonstrates the custom SIT, not detection of real credit-card data.

### Prepare downstream Purview policies

Complete these before generating the evidence you want to show:

| Solution | Demo configuration | Acceptance evidence |
| --- | --- | --- |
| Data security / DLP | Prepare a tenant-admin-created policy that targets the **Foundry managed endpoint integration** for the demo user; keep its blocking rule disabled until the capture rehearsal below, then enable it | Published rule, included user/workload, enforcement mode, matching request event |
| Insider Risk Management | Enable relevant AI indicators and a **Risky AI usage** policy scoped to demo users; ensure collection covers those signals | Active policy and observable activities; alerts depend on scoring/thresholds |
| Communication Compliance | Create a custom policy for **Enterprise AI apps**, demo users, and designated reviewer; detect the synthetic SIT or marker keyword, sample 100% | Pending match containing the synthetic prompt, accessible to the reviewer |
| Data Lifecycle Management | Retention policy for **Enterprise AI apps** and only the demo user; choose a tenant-approved demo retention duration | Correct published scope and duration; collected content available to compliance search |
| eDiscovery | Case named `Foundry synthetic demo`; add the demo user's mailbox as a data source | Search results containing the account item class and run marker |

For the Foundry blocking demo, open **Data loss prevention > Policies > Create policy**, select **Enterprise applications & devices > Custom > Custom**, and choose only the **Microsoft Foundry** location with the demo user included. Create a rule that matches a tested SIT at the intended confidence and instance count, with a **Block** action. Turn the policy on rather than leaving it in simulation, and wait for its sync status to complete before testing. Portal choices can vary by tenant. A separate browser/network DLP policy or an Entra-app policy for an application using the Purview API does not automatically protect this runner's Foundry requests.

The demo's synthetic credit-card sample matched the built-in SIT in this tenant's classifier test, despite the documented exclusion for reserved test numbers. Test the actual sample in your own tenant rather than assuming it will match. A successful classifier test alone does not establish that the Foundry DLP rule is enforced.

The Foundry Control Plane article describes native data-security enforcement, while the separate Purview Foundry page also describes an older Entra-app/`processContent` DLP integration. Those paths are not interchangeable. Have the tenant admin validate that a policy actually targets this Foundry endpoint/user. A DLP policy scoped only to a separate Entra application will not automatically attach to Azure CLI requests. If native policy targeting is not exposed in your tenant, the DLP segment is a **tenant rollout prerequisite not met**, not a working demo; do not relabel a Foundry blocklist as DLP.

## 2. Inspect policy and guardrails

Select the demo subscription/project in Foundry **Operate > Compliance**. Show all four tabs:

| Tab | Presenter action |
| --- | --- |
| Policies | Select **Foundry demo: minimum guardrails**, inspect violated controls and governing scope |
| Assets | Locate the shared `compliant-chat` deployment and inspect its policy observations |
| Guardrails | Inspect the shared deployment's thresholds and controls |
| Security posture | Show actual Defender recommendations and the Purview integration state |

Terraform uses a custom initiative composed of Microsoft's native preview definitions. Some Foundry preview portal versions may not render the custom initiative identically to portal-authored guardrail policies. Use Azure Policy to verify assignment/evaluation, and use the portal exercise below to demonstrate Foundry's native authoring UI.

```bash
python3 scripts/demo.py --output artifacts/compliance-initial.json inspect
```

`compliant-chat` uses Medium thresholds, prompt shields, protected-material filters, and the marker blocklist. All three managed agents use this deployment.

The inspector queries the demo account's latest policy states and expands resource-provider component results for the exact assignment. A subscription-wide assignment can govern additional accounts that are visible through the portal but deliberately outside this account-scoped inspector.

The Azure Policy assignment audits four content categories and the Jailbreak control. It does **not** prevent deployment creation. Model RAI policies enforce runtime filtering. Abuse monitoring is service-managed: explain content classification, pattern capture, and review; do not try to generate abusive traffic to force an investigation.

Allow up to 30 minutes for policy publication, plus Azure Policy evaluation time. Empty/stale Policy states are not compliance.

## 3. Exercise real interactions

After at least five minutes for blocklist propagation and enough time for RBAC:

```bash
python3 scripts/demo.py --output artifacts/intake-run.json run-agent --agent customer-intake
python3 scripts/demo.py --output artifacts/security-run.json run-agent \
  --agent security-triage --scenario blocklist
python3 scripts/demo.py --output artifacts/sensitive-run.json run-agent \
  --agent compliance-guide --scenario sensitive-data
```

Every request includes a unique `FAPRUN-<uuid>` marker and `user_security_context`. In user mode, the Entra object/tenant IDs come from the actual delegated token. Tokens and interaction text are not saved in local evidence. Agent requests set `store=false`; evidence contains status, request ID, and any returned filter signals. For direct `run` requests, the blocked-marker assertion also requires a custom-blocklist signal. An agent content-filter error alone does not identify which filter blocked it.

| Scenario | Expected interpretation |
| --- | --- |
| baseline | A successful, unfiltered request |
| blocklist | A content-filter block on the harmless marker |
| prompt-shield | Observe the actual result; detector decisions and Defender alerts are not deterministic |
| sensitive-data | Observe ingestion/classification; enforcement depends on actual tenant policy |

A 401/403/429 or unexpected service error is a failure, not a successful safety block. A 200 response with `finish_reason=content_filter` is a runtime block. A model's ordinary text refusal is not automatically a filter block. Observational scenarios only assert that the service handled the request; they do not prove downstream detection.

Seed the investigation evidence **before enabling your new demo blocking rule**. With content capture, Communication Compliance, and other downstream policies active, run:

```bash
python3 scripts/demo.py --output artifacts/purview-capture-seed.json run \
  --scenario sensitive-data --auth user --expect allowed
```

Verify that this accepted interaction is actually captured and classified. Use its run ID for the later Communication Compliance, retention, and eDiscovery segments. This avoids depending on services retaining a blocked prompt. Do not disable unrelated organizational protections to obtain an accepted request.

Then enable the prepared Purview blocking rule and allow it to publish. Run the same scenario with a new run ID and an explicit blocking assertion:

```bash
python3 scripts/demo.py --output artifacts/purview-enforcement.json run \
  --scenario sensitive-data --auth user --expect blocked
```

The sensitive-data marker is **not** on the Foundry blocklist. Still, require the matching Purview rule/event to attribute the block to DLP rather than another service control. Do not claim Purview enforcement from HTTP status alone. If your tenant uses a different documented block response, inspect its actual code before changing the runner's deliberately narrow filter-error recognition.

The direct `run` command above calls `/chat/completions`, the endpoint identified in the Foundry Purview documentation. The managed `run-agent` command uses the agent Responses endpoint; verify its ingestion and any enforcement independently in Purview before claiming coverage.

### Agent tracing

Terraform connects both projects to the same workspace-backed Application Insights resource, with local authentication disabled and 30-day retention. It grants each project identity **Monitoring Metrics Publisher** for server-side ingestion and the deployer and configured presenters **Log Analytics Reader** on Application Insights. Server-side prompt-agent traces do not require runner instrumentation. Hosted agent code that emits its own telemetry additionally needs its agent identity granted ingestion access.

1. Run a synthetic baseline agent interaction in each project using the commands in the README.
2. In [Foundry](https://ai.azure.com/), select the original project and open **Build > Agents > Traces**. Wait a few minutes, refresh, and open a recent trace to inspect its spans.
3. Switch to the `-mnet` project and repeat. Confirm a recent trace independently for each project. Alternatively, open the shared Application Insights resource named by `terraform -chdir=terraform output -json tracing` and query its telemetry.

For a content-free summary in the Application Insights **Logs** view:

```kusto
dependencies
| where timestamp > ago(1h)
| summarize spans=count(), operations=dcount(operation_Id)
    by projectId=tostring(customDimensions["microsoft.foundry.project.id"]),
       agent=tostring(customDimensions["gen_ai.agent.name"])
```

In the deployed demo, synthetic `customer-intake` runs produced agent and model spans from both projects, including the managed network, without additional FQDN rules. Other managed-network scenarios may need [additional egress rules](https://learn.microsoft.com/en-us/azure/foundry/how-to/managed-virtual-network#outbound-rules-per-scenario); FQDN rules create a billable managed firewall.

Traces can contain prompt content, model output, and tool arguments/results. This is separate from the runner's text-free local evidence. Use synthetic data, limit reader access, secure Terraform state (which includes connection metadata), and consider Azure Monitor ingestion and retention charges. See Microsoft's [tracing setup](https://learn.microsoft.com/en-us/azure/foundry/observability/how-to/trace-agent-setup) and [Entra ingestion](https://learn.microsoft.com/en-us/azure/foundry/observability/how-to/trace-ingestion-entra-authentication) guides.

## 4. Review remediation

If actual policy observations show a violation, use **Fix now** or **View in Build** to inspect the proposed guardrail change. This demo no longer creates an intentionally noncompliant deployment. Terraform remains authoritative for the shared guardrail; verify actual inference and fresh policy observations after any edit.

## 5. Show policy authoring, editing, and exceptions

Create a separate exercise policy so portal edits do not fight Terraform:

1. In Foundry **Policies > Create new policy**, add a content-filter control and prompt shield; select **Add control** after configuring each.
2. Select the demo resource group as scope, optionally add a deployment exception, name it `Foundry portal authoring exercise`, and create it.
3. Inspect the saved policy, then **Edit policy** to change a minimum severity or exception. Save and wait for publication/evaluation.
4. For subscription-scope authoring, use a dedicated demo subscription; demonstrate a resource-group exception as well as an individual deployment exception. Do not unintentionally govern a shared subscription for the exercise.

Set `TF_VAR_policy_scope="subscription"` only when you intend to apply the Terraform guardrail audit to **all applicable deployments** in that subscription. Restore `TF_VAR_policy_scope="resource_group"` afterward; remove the separately created portal exercise policy/assignment manually.

## 6. Investigate Defender and Purview

### Defender

```bash
python3 scripts/demo.py --output artifacts/defender-observed.json security
```

Inspect actual plan settings, recommendations, and alerts for this account. In Foundry Security posture, select a recommendation and follow its Azure remediation link. In Defender, show the affected resource, severity, timestamp, and available end-user/application context. If prompt evidence is enabled and a relevant alert exists, show its suspicious snippet.

One prompt need not generate an alert; filtering, Defender detection, and abuse monitoring are distinct. Correlate with Purview using resource, user, UTC time, and available identifiers. The run marker helps where content is captured; do not assume every system shares the same request ID or stores every blocked prompt.

### Audit, SIT, and DSPM

In Purview **Audit**, search the demo UTC time window and user/workload. Open a real AI interaction event and record its event identifier. In DSPM **AI activities** or **DSPM for AI (classic) > Activity explorer**, filter **Enterprise AI apps** and **Azure AI** / the Foundry app label shown in your tenant.

Locate the synthetic interaction, verify the SIT name/confidence, and inspect prompt/response content if authorized. Then show aggregate interaction counts and sensitive interactions per app in Reports. The Foundry-specific guide says to **wait at least a day** for data; rehearse in advance and use your actual saved evidence for delayed segments.

### User-context enforcement versus app-only visibility

The default user mode requires an interactive delegated token and refuses an app-only login. To compare app-only behavior, use an existing demo service principal with account-scoped **Cognitive Services OpenAI User** access. Export config for it without sharing Terraform state:

```bash
terraform -chdir=terraform output -json demo_config > artifacts/demo-config.json
```

In a separate shell, set an isolated `AZURE_CONFIG_DIR`, authenticate the application using your normal certificate/federated credential flow, then run:

```bash
python3 scripts/demo.py --config artifacts/demo-config.json \
  --output artifacts/app-only.json run --scenario sensitive-data --auth application
```

Application mode sends application context only; it does not invent an end-user identity. The source article distinguishes Audit/classification visibility from user-context policy enforcement. Compare actual events/results; do not expect an Azure API key path because local/key authentication is intentionally disabled.

### Insider Risk, Communication Compliance, retention, and eDiscovery

In Insider Risk, show the scoped **Risky AI usage** policy and ingested activities. A real risk alert requires the service's conditions/scoring; do not label a policy configuration as an alert.

In Communication Compliance, sign in as the designated reviewer, open the demo policy's **Pending** matches, and show the synthetic SIT/keyword interaction. The **Enterprise AI apps** location, content capture, reviewer assignment, and sampling settings all matter.

In Data Lifecycle Management, show the demo-user **Enterprise AI apps** retention policy and its duration. Retention is a compliance-storage workflow; the service's background processing can take days. Do not promise live deletion during a presentation.

In the eDiscovery case, search the demo user's mailbox using the actual account name from `demo_config`:

```text
ItemClass:IPM.SkypeTeams.Message.ConnectedAIApp.AzureAI.<account-name>
```

Refine by the time window and `FAPRUN-<uuid>` keyword. Select an actual matching item, review its content, and optionally add it to a review set or export it. If adding a hold, explain that it can override deletion and must be released through the tenant's approved process.

### Managed-network comparison

Terraform also creates a second account and project with a `-mnet` suffix. Its account is created with `networkInjections` for the Agent service and `useMicrosoftManagedNetwork = true`. Azure automatically creates `managedNetworks/default`, but its GET response omits the ARM ID required by the AzAPI updater. Terraform therefore configures it through an incremental ARM deployment, like the blocklist-item workaround. A live AzAPI data source checks the actual isolation mode on each plan/apply and fails explicitly on drift. To reapply unchanged network settings after reviewing a mismatch, use `terraform plan -replace=azurerm_resource_group_template_deployment.managed_network -out=demo.tfplan`, then apply the saved plan. This replaces only the incremental deployment record, not the account or network. The account identity receives **Azure AI Enterprise Network Connection Approver** on the demo resource group before the network settings are applied, allowing required private endpoint connections to be approved.

The [managed VNet guide](https://learn.microsoft.com/en-us/azure/foundry/how-to/managed-virtual-network?tabs=azure-cli) describes this as **agent outbound isolation**, not private inbound access. Workstation-to-Foundry endpoints remain public and Entra-only. There is no customer-owned subnet, NIC, VPN, or DNS zone to manage in this setup. No tools requiring Storage, Cosmos DB, Search, or other customer-owned dependencies are configured; add their connections, data-access roles, and managed private endpoint rules before using such tools.

Register the additional documented providers if needed before applying:

```bash
az provider register --namespace Microsoft.Network --wait
az provider register --namespace Microsoft.KeyVault --wait
az provider register --namespace Microsoft.Storage --wait
az provider register --namespace Microsoft.Search --wait
az provider register --namespace Microsoft.ContainerService --wait
```

Set `TF_VAR_managed_network_isolation_mode="AllowOnlyApprovedOutbound"` in `.env`, reload it, then plan/apply normally. This adds the second instance without replacing the original. The implementation uses `2026-05-15-preview`: the documentation's `2026-05-01` managed-network API was not advertised or accepted in the demo subscription.

Azure does not allow disabling managed networking after creation or changing approved-only mode back to internet outbound. Firewall SKU is fixed at Standard; no custom FQDN rules are configured initially. Adding FQDN rules provisions a managed Azure Firewall with additional charges; private endpoints are also billed. The managed VNet itself is free.

After applying, inspect the actual network and outbound rules:

```bash
NETWORK_ID=$(terraform -chdir=terraform output -json managed_network | python3 -c 'import json,sys; print(json.load(sys.stdin)["network_id"])')
az rest --method get \
  --url "https://management.azure.com${NETWORK_ID}?api-version=2026-05-15-preview" \
  --query properties.managedNetwork
az rest --method get \
  --url "https://management.azure.com${NETWORK_ID}/outboundRules?api-version=2026-05-15-preview" \
  --query "value[].{name:name,type:properties.type,status:properties.status}"

mkdir -p artifacts
terraform -chdir=terraform output -json managed_network_demo_config \
  > artifacts/managed-network-config.json
python3 scripts/demo.py --config artifacts/managed-network-config.json \
  run-agent --agent customer-intake --scenario baseline
python3 scripts/demo.py --config artifacts/managed-network-config.json \
  run-agent --agent security-triage --scenario blocklist
```

Verify the reported mode and network/rule statuses as well as a successful real agent response; an ARM resource alone does not prove runtime connectivity. The shared Azure Policy assignment covers both accounts, but runtime guardrails, deployments, blocklists, and agents are account-local. Default runner commands and `demo_config` still refer to the original account; use `--config` for all operations against the second.

Keep the original account as the Purview baseline. Do not assume the managed-network comparison supports identical Purview collection or enforcement just because its inbound endpoints are public; validate network-isolated support and actual tenant evidence separately.

## 7. Reset and cleanup

For another presentation, restore the intended `TF_VAR_policy_scope` in `.env`, reload it, plan/apply, and use new evidence filenames. Existing evidence files are never overwritten by the runner.

Remove separately created portal exercise policies. Remove/disable demo-only Purview policies and collection rules, and release demo holds according to tenant procedure. Turning off Foundry integration or deleting Azure resources does **not** delete previously captured audit/compliance data; retention/holds still govern it.

If Terraform managed Defender, `prevent_destroy` intentionally blocks accidental subscription plan deletion. Restore the original pricing/extension values recorded before the demo through your subscription's normal process, or intentionally retain the plan. Then detach it from this demo's state without changing the live plan:

```bash
terraform -chdir=terraform state rm 'azapi_resource.defender_ai[0]'
```

Set `TF_VAR_manage_defender="false"` in `.env` after detaching, reload it, and review the plan. Do not simply toggle it false while it is still tracked: that attempts to destroy a protected subscription setting.

Finally:

```bash
set -a; source terraform/.env; set +a
terraform -chdir=terraform plan -destroy -out=cleanup.tfplan
terraform -chdir=terraform apply cleanup.tfplan
```

This removes only Terraform-managed demo resources/assignments/definition. AzureRM does not delete the ARM-deployed item separately; deleting its Terraform-managed parent blocklist removes it. Review the saved destroy plan; it does not restore tenant settings, remove captured Purview data, or clean up manually authored policies.

## Troubleshooting

| Symptom | Check |
| --- | --- |
| Apply reports quota/model failure | Region/model/version/SKU and quota for the shared deployment; use the catalog commands before retrying |
| Foundry mutation conflict | Operations are serialized and retry the known conflict; wait for an in-progress portal operation before applying |
| Chat 401/403 | Correct subscription/tenant, delegated versus service-principal login, OpenAI User role, and RBAC propagation; do not enable API keys as a workaround |
| Marker not blocked yet | Attached strict policy, exact marker, at least five minutes for blocklist propagation, correct deployment |
| Marker was changed or removed outside Terraform | The blocklist-item GET API returns 400, so Terraform deploys it through an ARM template rather than managing the item directly. The template deployment does not detect item drift; inspect the item collection and use `-replace=azurerm_resource_group_template_deployment.blocklist_item` in a reviewed plan to redeploy it |
| No Policy states / stale violations | Preview definition access, correct assignment scope/exclusions, data-plane traffic and asynchronous evaluation; inspect observation timestamps |
| Foundry Policies does not show custom initiative | Verify it in Azure Policy; use the separate portal-native authoring exercise for that UI |
| Security inspection forbidden | Subscription Security Reader or equivalent; it is separate from inference access |
| Agent traces missing | Confirm the project connection, project-identity publisher role, reader access, recent agent traffic, and ingestion/RBAC propagation; check managed-network egress separately |
| Purview Audit only | Tenant license plus PAYG/Agent 365 entitlement and feature availability; Azure Terraform deployment is not tenant enablement |
| No content for investigations | Enterprise AI collection policy, **All** classifiers + content capture, demo-user scope, mailbox, and ingestion delay |
| DLP not enforced | Actual Foundry-targeted policy, user-context token, user/workload inclusions, rule publication, enforcement mode, matching SIT; a separately scoped Entra-app policy is not sufficient |
| No IRM/Defender alert | Check actual signals and detection thresholds; a single test is not a guaranteed alert |
| Retention deletion not visible | Backend timer jobs and other holds/retention policies; verify in compliance storage, not the local runner |
