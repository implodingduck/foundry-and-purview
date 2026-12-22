# Capability coverage and proof

The [source article](https://learn.microsoft.com/en-us/azure/foundry/control-plane/how-to-manage-compliance-security) is the scope, not a promise that every tenant has every preview feature. Three managed prompt agents share one deployment. Verify agent-specific Purview ingestion and enforcement separately from direct chat-completion evidence.

| Article capability | Implementation / presenter action | Required proof |
| --- | --- | --- |
| Policies tab; subscription/project filters | Terraform assigns a guardrail initiative; select the demo subscription/project in Foundry **Operate > Compliance** | Actual applicable policy and scope visible; use Azure Policy as the authoritative fallback if the Foundry portal does not display the custom initiative |
| Minimum prompt/completion filtering | Four references to the native multi-severity built-in require enabled, blocking filters at Low or Medium | Strict policy configuration on `compliant-chat` and actual policy observations |
| Prompt shields | Native prompt-filtering built-in requires enabled/blocking Jailbreak; strict RAI policy also enables Indirect Attack | Live configuration plus actual detector annotations when returned; a model refusal alone is not a detector block |
| Abuse detection / monitoring | Leave service-managed abuse monitoring in place; review available controls in Foundry | Explain classification, pattern capture, and review; no claim that a single prompt triggers an abuse investigation |
| View violations by policy | Policies pane and `demo.py inspect` | Deployment, governing rule, noncompliant settings, observation timestamp |
| View violations by asset; View in Build | Assets pane and deployment's guardrail configuration | Same asset and policy requirements, not only a local comparison |
| Fix now / remediation | Portal navigation when a real violation exists | Updated guardrail, runtime test, and later Azure Policy observation |
| Create guardrail policy | Terraform creates initiative/assignment; walkthrough includes portal authoring exercise | Saved controls and intended scope in the policy details |
| Edit guardrail policy | Update Terraform control parameters or edit a separately named portal exercise policy | Saved requirement changes and subsequent observed reevaluation |
| Resource-group / subscription governance | `TF_VAR_policy_scope` in `.env`, default `resource_group` | Correct assignment scope; subscription option deliberately includes other applicable assets |
| Model-deployment exceptions | Portal exercise on a separately created policy | Assignment exclusion and eventual not-applicable/no assessed violation |
| Resource-group exceptions for subscription policies | Portal exercise on the separately created subscription policy | Excluded demo resource group in the assignment; not falsely labeled remediated |
| Guardrails tab; coverage gaps | Inspect the shared deployment and its controls | Actual configuration and observations, not a manufactured violation |
| Runtime content controls | Both RAI policies keep harm filters blocking; strict adds prompt shields, protected-material filters, custom blocklist | Configuration and annotations; harmless marker supplies a repeatable block without harmful sample text |
| Defender enablement | Optional Terraform `Microsoft.Security/pricings/AI`, `Standard`; portal for existing managed plans | Live pricing, entitlement, enabled plan in Security posture |
| Suspicious prompt evidence | Optional `AIPromptEvidence` extension | Actual extension setting; suspicious snippets appear only if a relevant detection exists |
| Defender posture recommendations / remediation links | Security posture and `demo.py security` | Actual recommendation, affected account, severity and remediation link; zero recommendations is not a fabricated finding |
| Defender jailbreak / user-input alerts | Observational prompt-shield request; alerts in Defender | Actual alert and its timestamp/resource/user context if emitted; no guaranteed alert from a single request |
| Subscription Purview enablement | Tenant admin enables **Powered by Microsoft Purview** in Foundry | Toggle on for the correct subscription, tenant present, licensing/billing verified |
| Microsoft Purview Audit | Send baseline and sensitive-data requests, search Audit | Real event for the account/user/time window; save event identifier |
| Sensitive information type classification | Custom `FAP-SENSITIVE-7E3A` SIT with synthetic marker; built-in credit-card test-number detection must be verified | Observed SIT classification and confidence in Activity explorer, not the runner's assumption |
| DSPM for AI analytics and reporting | Capture enterprise AI interactions and review reports | Real ingested interaction and classification in Enterprise AI apps reports / AI activities |
| Purview data security / DLP enforcement | Licensed tenant-admin-created Foundry policy and delegated user-context request | Expected block **and matching Purview policy event**; marker blocklist is not DLP proof |
| Authentication distinction | Default delegated CLI token plus real token-derived user context; optional application login without user context | Compare actual policy behavior and audit/classification; never add a fake user ID to an app-only request |
| Insider Risk Management | Collection/content capture plus scoped Risky AI usage policy | Configured policy and actual signal/activity; a risk alert is not guaranteed by one event |
| Communication Compliance | Content capture; Enterprise AI apps policy matching the synthetic SIT or marker | A real pending policy match visible to the designated reviewer |
| Data Lifecycle Management | Enterprise AI apps retention policy for the demo user | Correct scope/duration and collected content discoverable in compliance storage; no instant deletion claim |
| eDiscovery | Case, demo user's mailbox search, account item class and run marker | Matching collected interaction; optional review set/export and hold |

## Automation boundaries

Azure Policy governance and runtime RAI policies are different things. The published built-ins use `Microsoft.CognitiveServices.Data` mode and permit **Audit** or **Disabled**, not Deny. This demo references those native definitions rather than inventing ARM aliases that would not evaluate deployment guardrails. String arrays such as `["true"]` are intentional built-in parameter types. Runtime blocking is configured separately on the model.

The initiative is a subscription-level **definition**; the default assignment is limited to the demo resource group. Even the default requires permission to create subscription policy definitions. A custom initiative may appear differently from portal-authored guardrail policies during preview rollout; absence in the Foundry UI is not evidence that an Azure Policy assignment is missing.

The new Foundry-to-Purview toggle and the downstream tenant solution policies are not treated as an ordinary ARM Purview account resource. No unsupported settings API, guessed provider resource, or Terraform `local-exec` portal automation is used. Tenant steps remain explicit and verifiable.

The Defender onboarding documentation also describes an older data-security extension path and warns it is being deprecated. This demo uses the source article's **Foundry Control Plane** integration instead. Do not equate enabling `AIPromptEvidence` with enabling Purview.

Purview documentation also describes an Entra-registered-app DLP path using `processContent` APIs. That is a different integration: a policy scoped to a separate Entra app does not automatically govern requests sent by Azure CLI. This demo does not claim to implement that separate app architecture. Use a tenant policy that actually targets the Foundry managed endpoint integration; verify the event before presenting enforcement.

## Source references

- [Requested Foundry compliance/security article](https://learn.microsoft.com/en-us/azure/foundry/control-plane/how-to-manage-compliance-security)
- [Native multi-severity guardrail definition](https://github.com/Azure/azure-policy/blob/master/built-in-policies/policyDefinitions/Cognitive%20Services/AllowDeploymentMultiSeverityControl_Audit.json)
- [Native prompt-control definition](https://github.com/Azure/azure-policy/blob/master/built-in-policies/policyDefinitions/Cognitive%20Services/AllowDeploymentPromptControl_Audit.json)
- [RAI policy ARM schema](https://learn.microsoft.com/en-us/azure/templates/microsoft.cognitiveservices/2025-06-01/accounts/raipolicies)
- [Blocklist configuration and propagation](https://learn.microsoft.com/en-us/azure/foundry/openai/how-to/use-blocklists)
- [Abuse monitoring](https://learn.microsoft.com/en-us/azure/foundry/openai/concepts/abuse-monitoring)
- [Defender AI onboarding](https://learn.microsoft.com/en-us/azure/defender-for-cloud/ai-onboarding)
- [Defender pricing ARM schema](https://learn.microsoft.com/en-us/azure/templates/microsoft.security/2024-01-01/pricings)
- [Chat completions and AzureUserSecurityContext](https://learn.microsoft.com/en-us/rest/api/microsoft-foundry/azureopenai/chat?view=rest-microsoft-foundry-v1)
- [Purview capabilities and setup for Foundry](https://learn.microsoft.com/en-us/purview/ai-azure-foundry)
- [Content collection policies](https://learn.microsoft.com/en-us/purview/collection-policies-solution-overview)
- [Communication Compliance for AI](https://learn.microsoft.com/en-us/purview/communication-compliance-copilot)
- [Retention for AI apps](https://learn.microsoft.com/en-us/purview/retention-policies-copilot)
