locals {
  managed_foundry_name = "${local.foundry_name}-mnet"
  managed_project_name = "${local.project_name}-mnet"

  managed_network_demo_config = merge(local.demo_config, {
    account_id       = azapi_resource.managed_foundry.id
    account_name     = azapi_resource.managed_foundry.name
    project_name     = azapi_resource.managed_project.name
    endpoint         = "https://${local.managed_foundry_name}.openai.azure.com"
    project_endpoint = "https://${local.managed_foundry_name}.services.ai.azure.com/api/projects/${azapi_resource.managed_project.name}"
    deployments      = { compliant = azapi_resource.managed_deployment.name }
    agents           = keys(azapi_data_plane_resource.managed_agent)
  })
}

resource "azapi_resource" "managed_foundry" {
  type      = "Microsoft.CognitiveServices/accounts@2026-05-15-preview"
  name      = local.managed_foundry_name
  parent_id = azurerm_resource_group.this.id
  location  = azurerm_resource_group.this.location
  tags      = merge(local.tags, { network_profile = "managed-vnet" })

  identity {
    type = "SystemAssigned"
  }

  body = {
    kind = "AIServices"
    sku  = { name = "S0" }
    properties = {
      allowProjectManagement = true
      disableLocalAuth       = true
      customSubDomainName    = local.managed_foundry_name
      publicNetworkAccess    = "Enabled"
      networkAcls            = { defaultAction = "Allow" }
      networkInjections = [{
        scenario                   = "agent"
        subnetArmId                = ""
        useMicrosoftManagedNetwork = true
      }]
    }
  }
}

resource "azurerm_role_assignment" "managed_network_approver" {
  scope                            = azurerm_resource_group.this.id
  role_definition_id               = "${local.subscription_scope}/providers/Microsoft.Authorization/roleDefinitions/b556d68e-0be0-4f35-a333-ad7ee1ce17ea"
  principal_id                     = azapi_resource.managed_foundry.identity[0].principal_id
  principal_type                   = "ServicePrincipal"
  skip_service_principal_aad_check = true
}

# The auto-created child's GET omits its ARM ID, so AzAPI cannot update it.
resource "azurerm_resource_group_template_deployment" "managed_network" {
  name                = "demo-managed-network"
  resource_group_name = azurerm_resource_group.this.name
  deployment_mode     = "Incremental"
  template_content = jsonencode({
    "$schema"      = "https://schema.management.azure.com/schemas/2019-04-01/deploymentTemplate.json#"
    contentVersion = "1.0.0.0"
    resources = [{
      type       = "Microsoft.CognitiveServices/accounts/managedNetworks"
      apiVersion = "2026-05-15-preview"
      name       = "${azapi_resource.managed_foundry.name}/default"
      properties = {
        managedNetwork = {
          isolationMode = var.managed_network_isolation_mode
          firewallSku   = "Standard"
        }
      }
    }]
  })

  timeouts {
    create = "60m"
    update = "60m"
    delete = "60m"
  }

  depends_on = [azurerm_role_assignment.managed_network_approver]
}

data "azapi_resource" "managed_network" {
  type                   = "Microsoft.CognitiveServices/accounts/managedNetworks@2026-05-15-preview"
  name                   = "default"
  parent_id              = azapi_resource.managed_foundry.id
  response_export_values = ["properties.managedNetwork"]

  lifecycle {
    postcondition {
      condition     = self.output.properties.managedNetwork.isolationMode == var.managed_network_isolation_mode
      error_message = "The live managed-network mode differs from .env. Review the mode and redeploy the managed_network ARM deployment; do not assume outbound isolation is enforced."
    }
  }

  depends_on = [azurerm_resource_group_template_deployment.managed_network]
}

resource "azapi_resource" "managed_project" {
  type      = "Microsoft.CognitiveServices/accounts/projects@2025-06-01"
  name      = local.managed_project_name
  parent_id = azapi_resource.managed_foundry.id
  location  = azurerm_resource_group.this.location
  retry     = local.foundry_operation_retry

  body = {
    identity = { type = "SystemAssigned" }
    properties = {
      displayName = "Foundry managed network comparison"
      description = "The same prompt agents and guardrails with Microsoft-managed outbound network isolation."
    }
  }

  depends_on = [data.azapi_resource.managed_network]
}

resource "azurerm_role_assignment" "managed_presenter_account_owner" {
  for_each = local.presenter_ids

  scope              = azapi_resource.managed_foundry.id
  role_definition_id = "${local.subscription_scope}/providers/Microsoft.Authorization/roleDefinitions/e47c6f54-e4a2-4754-9501-8e0985b135e1"
  principal_id       = each.value
}

resource "azurerm_role_assignment" "managed_presenter_inference" {
  for_each = local.presenter_ids

  scope              = azapi_resource.managed_foundry.id
  role_definition_id = "${local.subscription_scope}/providers/Microsoft.Authorization/roleDefinitions/5e0bd9bd-7b93-4f28-af87-19fc36ad61bd"
  principal_id       = each.value
}

resource "azapi_resource" "managed_blocklist" {
  type      = "Microsoft.CognitiveServices/accounts/raiBlocklists@2025-06-01"
  name      = "demo-marker"
  parent_id = azapi_resource.managed_foundry.id
  retry     = local.foundry_operation_retry
  body      = azapi_resource.blocklist.body

  depends_on = [azapi_resource.managed_project]
}

resource "azurerm_resource_group_template_deployment" "managed_blocklist_item" {
  name                = "demo-managed-blocklist-item"
  resource_group_name = azurerm_resource_group.this.name
  deployment_mode     = "Incremental"
  template_content = jsonencode({
    "$schema"      = "https://schema.management.azure.com/schemas/2019-04-01/deploymentTemplate.json#"
    contentVersion = "1.0.0.0"
    resources = [{
      type       = "Microsoft.CognitiveServices/accounts/raiBlocklists/raiBlocklistItems"
      apiVersion = "2025-06-01"
      name       = "${azapi_resource.managed_foundry.name}/${azapi_resource.managed_blocklist.name}/demo-marker"
      properties = {
        pattern = local.demo_config.blocklist_term
        isRegex = false
      }
    }]
  })
}

resource "azapi_resource" "managed_strict_policy" {
  type      = "Microsoft.CognitiveServices/accounts/raiPolicies@2025-06-01"
  name      = "strict-guardrail"
  parent_id = azapi_resource.managed_foundry.id
  retry     = local.foundry_operation_retry

  list_unique_id_property    = { "properties.contentFilters" = "name,source" }
  ignore_other_items_in_list = ["properties.contentFilters"]

  body = {
    properties = {
      basePolicyName = "Microsoft.Default"
      mode           = "Default"
      contentFilters = local.strict_content_filters
      customBlocklists = [{
        blocklistName = azapi_resource.managed_blocklist.name
        source        = "Prompt"
        blocking      = true
      }]
    }
  }

  depends_on = [azurerm_resource_group_template_deployment.managed_blocklist_item]
}

resource "azapi_resource" "managed_deployment" {
  type      = "Microsoft.CognitiveServices/accounts/deployments@2025-06-01"
  name      = "compliant-chat"
  parent_id = azapi_resource.managed_foundry.id
  retry     = local.foundry_operation_retry

  body = {
    sku = { name = var.chat_model_sku, capacity = var.chat_model_capacity }
    properties = {
      model                = { format = "OpenAI", name = var.chat_model, version = var.chat_model_version }
      raiPolicyName        = azapi_resource.managed_strict_policy.name
      versionUpgradeOption = "OnceNewDefaultVersionAvailable"
    }
  }
}

resource "azapi_data_plane_resource" "managed_agent" {
  for_each = local.agent_instructions

  type      = "Microsoft.Foundry/agents@v1"
  name      = each.key
  parent_id = "${local.managed_foundry_name}.services.ai.azure.com/api/projects/${azapi_resource.managed_project.name}"
  body = {
    name = each.key
    definition = {
      kind         = "prompt"
      model        = azapi_resource.managed_deployment.name
      instructions = each.value
    }
  }

  depends_on = [
    azurerm_role_assignment.managed_presenter_account_owner,
    azapi_resource.managed_deployment,
  ]
}
