output "demo_config" {
  description = "Configuration consumed directly by scripts/demo.py; contains no access tokens."
  value       = local.demo_config
}

output "managed_network_demo_config" {
  description = "Second instance configuration for scripts/demo.py --config; the original demo_config remains unchanged."
  value       = local.managed_network_demo_config
}

output "managed_network" {
  description = "Managed outbound network for the second Foundry account; inbound endpoints remain public."
  value = {
    account_name   = azapi_resource.managed_foundry.name
    network_id     = data.azapi_resource.managed_network.id
    isolation_mode = data.azapi_resource.managed_network.output.properties.managedNetwork.isolationMode
  }
}

output "resource_group_name" {
  value = azurerm_resource_group.this.name
}

output "tracing" {
  description = "Shared Application Insights and Log Analytics resource IDs for both Foundry projects."
  value = {
    application_insights_id   = azurerm_application_insights.traces.id
    application_insights_name = azurerm_application_insights.traces.name
    log_analytics_id          = azurerm_log_analytics_workspace.traces.id
  }
}

output "project_endpoint" {
  value = "https://${local.foundry_name}.services.ai.azure.com/api/projects/${local.project_name}"
}

output "portal_urls" {
  value = {
    foundry  = "https://ai.azure.com/"
    defender = "https://portal.azure.com/#view/Microsoft_Azure_Security/SecurityMenuBlade/~/0"
    purview  = "https://purview.microsoft.com/"
    account  = "https://portal.azure.com/#@${data.azurerm_client_config.current.tenant_id}/resource${azapi_resource.ai_foundry.id}/overview"
  }
}
