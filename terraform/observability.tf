locals {
  trace_projects = {
    original = azapi_resource.ai_foundry_project.id
    managed  = azapi_resource.managed_project.id
  }
}

resource "azurerm_log_analytics_workspace" "traces" {
  name                = "log-${local.func_name}-traces"
  resource_group_name = azurerm_resource_group.this.name
  location            = azurerm_resource_group.this.location
  sku                 = "PerGB2018"
  retention_in_days   = 30
  tags                = local.tags
}

resource "azurerm_application_insights" "traces" {
  name                          = "appi-${local.func_name}-traces"
  resource_group_name           = azurerm_resource_group.this.name
  location                      = azurerm_resource_group.this.location
  workspace_id                  = azurerm_log_analytics_workspace.traces.id
  application_type              = "other"
  retention_in_days             = 30
  local_authentication_disabled = true
  tags                          = local.tags
}

data "azapi_resource" "trace_project" {
  for_each = local.trace_projects

  type                   = "Microsoft.CognitiveServices/accounts/projects@2025-06-01"
  resource_id            = each.value
  response_export_values = ["identity.principalId"]
}

resource "azurerm_role_assignment" "trace_ingestion" {
  for_each = local.trace_projects

  scope                            = azurerm_application_insights.traces.id
  role_definition_id               = "${local.subscription_scope}/providers/Microsoft.Authorization/roleDefinitions/3913510d-42f4-4e42-8a64-420c390055eb"
  principal_id                     = data.azapi_resource.trace_project[each.key].output.identity.principalId
  principal_type                   = "ServicePrincipal"
  skip_service_principal_aad_check = true
}

resource "azurerm_role_assignment" "trace_presenter_reader" {
  for_each = local.presenter_ids

  scope              = azurerm_application_insights.traces.id
  role_definition_id = "${local.subscription_scope}/providers/Microsoft.Authorization/roleDefinitions/73c42c96-874c-492b-b04d-ab87d138a893"
  principal_id       = each.value
}

resource "azapi_resource" "trace_connection" {
  for_each = local.trace_projects

  type      = "Microsoft.CognitiveServices/accounts/projects/connections@2026-05-15-preview"
  name      = "agent-traces"
  parent_id = each.value
  # The AzAPI schema omits the service-supported ProjectManagedIdentity auth type.
  schema_validation_enabled = false
  body = {
    properties = {
      category      = "AppInsights"
      target        = azurerm_application_insights.traces.id
      authType      = "ProjectManagedIdentity"
      isSharedToAll = false
      metadata = {
        ApiType                             = "Azure"
        ResourceId                          = azurerm_application_insights.traces.id
        location                            = azurerm_resource_group.this.location
        ApplicationInsightsConnectionString = azurerm_application_insights.traces.connection_string
      }
    }
  }

  response_export_values = []
  depends_on             = [azurerm_role_assignment.trace_ingestion]
}
