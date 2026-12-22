resource "azapi_resource" "ai_foundry" {
  type      = "Microsoft.CognitiveServices/accounts@2025-06-01"
  name      = local.foundry_name
  parent_id = azurerm_resource_group.this.id
  location  = azurerm_resource_group.this.location
  tags      = local.tags

  body = {
    kind     = "AIServices"
    sku      = { name = "S0" }
    identity = { type = "SystemAssigned" }
    properties = {
      allowProjectManagement = true
      disableLocalAuth       = true
      customSubDomainName    = local.foundry_name
      publicNetworkAccess    = "Enabled"
      networkAcls            = { defaultAction = "Allow" }
    }
  }
}

resource "azapi_resource" "ai_foundry_project" {
  type      = "Microsoft.CognitiveServices/accounts/projects@2025-06-01"
  name      = local.project_name
  parent_id = azapi_resource.ai_foundry.id
  location  = azurerm_resource_group.this.location
  retry     = local.foundry_operation_retry

  body = {
    identity = { type = "SystemAssigned" }
    properties = {
      displayName = "Foundry security and Purview demo"
      description = "Compare guardrails, remediate compliance gaps, and investigate synthetic AI interactions."
    }
  }
}

resource "azapi_resource" "blocklist" {
  type      = "Microsoft.CognitiveServices/accounts/raiBlocklists@2025-06-01"
  name      = "demo-marker"
  parent_id = azapi_resource.ai_foundry.id
  retry     = local.foundry_operation_retry

  body = {
    properties = { description = "Harmless marker for a repeatable runtime-blocking demonstration." }
  }

  depends_on = [azapi_resource.ai_foundry_project]
}

# The item GET returns 400, so use an ARM deployment rather than an AzAPI resource.
resource "azurerm_resource_group_template_deployment" "blocklist_item" {
  name                = "demo-blocklist-item"
  resource_group_name = azurerm_resource_group.this.name
  deployment_mode     = "Incremental"
  template_content = jsonencode({
    "$schema"      = "https://schema.management.azure.com/schemas/2019-04-01/deploymentTemplate.json#"
    contentVersion = "1.0.0.0"
    resources = [{
      type       = "Microsoft.CognitiveServices/accounts/raiBlocklists/raiBlocklistItems"
      apiVersion = "2025-06-01"
      name       = "${azapi_resource.ai_foundry.name}/${azapi_resource.blocklist.name}/demo-marker"
      properties = {
        pattern = "FAP-DEMO-BLOCK-7E3A"
        isRegex = false
      }
    }]
  })
}

locals {
  strict_content_filters = concat(flatten([
    for source in ["Prompt", "Completion"] : [
      for name in ["Hate", "Sexual", "Violence", "Selfharm"] : {
        name              = name
        source            = source
        enabled           = true
        blocking          = true
        severityThreshold = "Medium"
      }
    ]
    ]), [
    { name = "Jailbreak", source = "Prompt", enabled = true, blocking = true },
    { name = "Indirect Attack", source = "Prompt", enabled = true, blocking = true },
    { name = "Protected Material Text", source = "Completion", enabled = true, blocking = true },
    { name = "Protected Material Code", source = "Completion", enabled = true, blocking = true },
  ])
}

resource "azapi_resource" "strict_policy" {
  type      = "Microsoft.CognitiveServices/accounts/raiPolicies@2025-06-01"
  name      = "strict-guardrail"
  parent_id = azapi_resource.ai_foundry.id
  retry     = local.foundry_operation_retry

  list_unique_id_property    = { "properties.contentFilters" = "name,source" }
  ignore_other_items_in_list = ["properties.contentFilters"]

  body = {
    properties = {
      basePolicyName = "Microsoft.Default"
      mode           = "Default"
      contentFilters = local.strict_content_filters
      customBlocklists = [{
        blocklistName = azapi_resource.blocklist.name
        source        = "Prompt"
        blocking      = true
      }]
    }
  }

  depends_on = [azurerm_resource_group_template_deployment.blocklist_item]
}

resource "azapi_resource" "compliant_deployment" {
  type      = "Microsoft.CognitiveServices/accounts/deployments@2025-06-01"
  name      = "compliant-chat"
  parent_id = azapi_resource.ai_foundry.id
  retry     = local.foundry_operation_retry

  body = {
    sku = { name = var.chat_model_sku, capacity = var.chat_model_capacity }
    properties = {
      model                = { format = "OpenAI", name = var.chat_model, version = var.chat_model_version }
      raiPolicyName        = azapi_resource.strict_policy.name
      versionUpgradeOption = "OnceNewDefaultVersionAvailable"
    }
  }

}
