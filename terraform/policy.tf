locals {
  guardrail_controls = merge({
    for category in ["Hate", "Sexual", "Violence", "Selfharm"] : lower(category) => {
      definition_id = "/providers/Microsoft.Authorization/policyDefinitions/930f48f9-f07e-427c-9494-52603581c6a9"
      parameters = {
        effect                         = { value = "Audit" }
        filterName                     = { value = category }
        allowedSeveritiesForPrompt     = { value = ["Low", "Medium"] }
        allowedSeveritiesForCompletion = { value = ["Low", "Medium"] }
        allowedEnabledForPrompt        = { value = ["true"] }
        allowedBlockingForPrompt       = { value = ["true"] }
        allowedEnabledForCompletion    = { value = ["true"] }
        allowedBlockingForCompletion   = { value = ["true"] }
      }
    }
    }, {
    jailbreak = {
      definition_id = "/providers/Microsoft.Authorization/policyDefinitions/f3a9c2e0-7b4d-4d8f-9c3a-2e1f6b9a8d4e"
      parameters = {
        effect                   = { value = "Audit" }
        filterName               = { value = "Jailbreak" }
        allowedEnabledForPrompt  = { value = ["true"] }
        allowedBlockingForPrompt = { value = ["true"] }
      }
    }
  })
}

resource "azurerm_policy_set_definition" "guardrails" {
  name         = "foundry-guardrails-${random_string.unique.result}"
  policy_type  = "Custom"
  display_name = "Foundry demo: minimum guardrails"
  description  = "Audit blocking prompt/completion filters at Medium or stricter and prompt shields."
  metadata     = jsonencode({ category = "Cognitive Services", preview = true })

  dynamic "policy_definition_reference" {
    for_each = local.guardrail_controls
    content {
      policy_definition_id = policy_definition_reference.value.definition_id
      reference_id         = policy_definition_reference.key
      parameter_values     = jsonencode(policy_definition_reference.value.parameters)
    }
  }
}

resource "azurerm_resource_group_policy_assignment" "guardrails" {
  count = var.policy_scope == "resource_group" ? 1 : 0

  name                 = "foundry-demo-guardrails"
  display_name         = "Foundry demo: minimum guardrails"
  resource_group_id    = azurerm_resource_group.this.id
  policy_definition_id = azurerm_policy_set_definition.guardrails.id
}

resource "azurerm_subscription_policy_assignment" "guardrails" {
  count = var.policy_scope == "subscription" ? 1 : 0

  name                 = "foundry-demo-guardrails"
  display_name         = "Foundry demo: minimum guardrails"
  subscription_id      = local.subscription_scope
  policy_definition_id = azurerm_policy_set_definition.guardrails.id
}
