resource "azapi_resource" "defender_ai" {
  count = var.manage_defender ? 1 : 0

  type      = "Microsoft.Security/pricings@2024-01-01"
  name      = "AI"
  parent_id = local.subscription_scope

  body = {
    properties = {
      pricingTier = "Standard"
      extensions = [{
        name      = "AIPromptEvidence"
        isEnabled = var.enable_prompt_evidence ? "True" : "False"
      }]
    }
  }

  lifecycle {
    prevent_destroy = true
  }
}
