# Foundry security, compliance, and Purview demo

An agent-first presenter lab for [Manage compliance and security in Microsoft Foundry](https://learn.microsoft.com/en-us/azure/foundry/control-plane/how-to-manage-compliance-security): run synthetic interactions through managed agents, inspect guardrails, and investigate available Defender and Purview evidence.

**Terraform provisions the Azure foundation.** Tenant licensing, the Foundry Purview toggle, content collection, and Purview compliance policies require the tenant-admin steps in the [walkthrough](docs/walkthrough.md). An Azure Purview Data Map account is not a substitute for Microsoft Purview compliance integration and is intentionally not provisioned.

```mermaid
flowchart LR
    U[Presenter: delegated Entra token] --> R[Python scenario runner]
    R --> A1[Customer intake agent]
    R --> A2[Compliance guide agent]
    R --> A3[Security triage agent]
    A1 --> F[Shared model: strict guardrail]
    A2 --> F
    A3 --> F
    P[Azure Policy: minimum guardrails] -. audit .-> F
    F -. threat detection .-> S[Defender for Cloud]
    F -. tenant integration .-> V[Microsoft Purview]
    V --> A[Audit and SIT classification]
    V --> G[DSPM and data security policies]
    V --> I[Insider Risk and Communication Compliance]
    V --> E[Retention and eDiscovery]
```

## Quick start

Requires Terraform >= 1.11, Azure CLI, Python >= 3.10, Azure deployment/RBAC/Policy permissions, and a licensed Purview demo tenant for the full presentation.

```bash
cp terraform/env.sample terraform/.env
# Edit ARM_SUBSCRIPTION_ID and verify the model/version, region, and quota.
set -a; source terraform/.env; set +a

az login
az account set --subscription "$ARM_SUBSCRIPTION_ID"

# Register only these providers if not already registered.
az provider register --namespace Microsoft.CognitiveServices --wait
az provider register --namespace Microsoft.PolicyInsights --wait
az provider register --namespace Microsoft.Security --wait
az provider register --namespace Microsoft.Network --wait
az provider register --namespace Microsoft.KeyVault --wait
az provider register --namespace Microsoft.Storage --wait
az provider register --namespace Microsoft.Search --wait
az provider register --namespace Microsoft.ContainerService --wait
az provider register --namespace Microsoft.Insights --wait
az provider register --namespace Microsoft.OperationalInsights --wait

terraform -chdir=terraform init
terraform -chdir=terraform plan -out=demo.tfplan
terraform -chdir=terraform apply demo.tfplan

# After RBAC and blocklist propagation (allow at least five minutes):
python3 scripts/demo.py --output artifacts/intake.json run-agent --agent customer-intake
python3 scripts/demo.py --output artifacts/sensitive.json run-agent \
  --agent compliance-guide --scenario sensitive-data
python3 scripts/demo.py --output artifacts/security.json run-agent \
  --agent security-triage --scenario blocklist
python3 scripts/demo.py --output artifacts/compliance-before.json inspect
```

Terraform does not load `.env` automatically: source `terraform/.env` in each new shell and after editing it. The file is git-ignored. If migrating an existing `terraform.tfvars` or `*.auto.tfvars`, move its values into `.env` and remove it from Terraform's configuration directory; tfvars values override `TF_VAR_*` environment variables.

The agents share the strict deployment. A marker block verifies a Foundry content filter, not a Purview DLP rule. Follow the [walkthrough](docs/walkthrough.md) to enable and verify Defender and Purview scenarios.

## Managed-network comparison

The same Terraform also creates a second Foundry account and project (`-mnet` suffix), with its own GPT-6 Luna deployment and the same three guarded prompt agents. `TF_VAR_managed_network_isolation_mode` defaults to `AllowOnlyApprovedOutbound`. Microsoft manages the outbound VNet and required private endpoints; public inbound endpoints remain enabled for workstation access. The original account is unchanged.

The quick start registers the additional resource providers required by managed networking. Allow roughly 30 minutes for managed networking to provision. Both model deployments consume quota.

```bash
mkdir -p artifacts
terraform -chdir=terraform output -json managed_network_demo_config \
  > artifacts/managed-network-config.json
python3 scripts/demo.py --config artifacts/managed-network-config.json \
  run-agent --agent customer-intake --scenario baseline
python3 scripts/demo.py --config artifacts/managed-network-config.json \
  run-agent --agent security-triage --scenario blocklist
```

Default runner commands still target the original account. See [managed-network verification](docs/walkthrough.md#managed-network-comparison) for outbound-rule inspection, isolation limitations, and the Purview boundary.

## Agent tracing

Both projects connect to one workspace-backed Application Insights resource with 30-day retention. Foundry uses each project's managed identity for server-side trace ingestion; presenters configured in Terraform receive query access. In each project, open **Build > Agents > Traces** after running an agent. See [agent tracing](docs/walkthrough.md#agent-tracing) for verification and troubleshooting.

Traces can contain prompts, model outputs, and tool arguments even though the runner's evidence does not. Use synthetic data, restrict access to the shared resource and Terraform state, and account for Azure Monitor ingestion and retention charges.

## Included

| Artifact | Purpose |
| --- | --- |
| [`terraform/`](terraform/) | Two Foundry accounts/projects, one model deployment and three agents per account, shared Application Insights, public vs managed outbound networking, guardrails, RBAC, Azure Policy, optional Defender AI plan |
| [`scripts/demo.py`](scripts/demo.py) | Managed agent requests, direct chat-completion comparison, identity context, compliance/security inspection, JSON evidence |
| [Capability matrix](docs/capabilities.md) | Every capability in the source article, automation boundary, and evidence needed to prove it |
| [Presenter walkthrough](docs/walkthrough.md) | Tenant preparation, demo sequence, policy creation/editing/exceptions, investigation, reset, and teardown |
| [`tests/`](tests/), [`terraform/tests/`](terraform/tests/) | Offline Python behavior tests and mocked Terraform configuration tests |

Terraform follows the [requested style guide](https://github.com/scallighan/maf-harness-workiq/tree/main/terraform): flat responsibility-based files, `this` resources, shared naming/tags/retry locals, pinned AzureRM/AzAPI/random providers, typed variables, and an `env.sample` copied to a git-ignored `.env` with exported `TF_VAR_*` settings. RBAC uses stable role IDs because Foundry role display names changed.

## Validation and boundaries

```bash
terraform fmt -check -recursive
terraform -chdir=terraform init -backend=false -input=false -lockfile=readonly
terraform -chdir=terraform validate
terraform -chdir=terraform test
python3 -m unittest discover -s tests -v
```

CI runs those checks without Azure credentials. Azure deployment and synthetic Foundry requests have also been validated; Defender detection and Purview ingestion still require tenant-specific setup and verification.

The demo has no Python package dependencies. It does not collect real customer data, save tokens, or save prompt/response text in runner evidence. Terraform state still contains principal/resource identifiers; keep state and `artifacts/` private. Standard model usage, private endpoints, Defender, and Purview meters can incur charges. Defender management is opt-in and subscription-wide. The original account is the Purview baseline; Purview support on the managed-network account must be verified separately, not inferred from public inbound access. See the walkthrough before enabling subscription settings or cleaning up.