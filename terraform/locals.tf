locals {
  gh_repo        = substr(split("/", var.gh_repo)[1], 0, 40)
  loc_for_naming = lower(replace(var.location, " ", ""))
  func_name      = "fap${random_string.unique.result}"
  foundry_name   = "aif-${local.func_name}"
  project_name   = "fp-${local.func_name}"

  subscription_scope = "/subscriptions/${var.subscription_id}"
  presenter_ids      = setunion(var.presenter_object_ids, toset([data.azurerm_client_config.current.object_id]))

  foundry_operation_retry = {
    error_message_regex  = ["(?i)Another operation is in progress"]
    interval_seconds     = 5
    max_interval_seconds = 30
  }

  tags = {
    managed_by = "terraform"
    repo       = var.gh_repo
    workload   = "foundry-compliance-demo"
  }

  policy_assignment_id = var.policy_scope == "subscription" ? azurerm_subscription_policy_assignment.guardrails[0].id : azurerm_resource_group_policy_assignment.guardrails[0].id

  demo_config = {
    subscription_id      = var.subscription_id
    tenant_id            = data.azurerm_client_config.current.tenant_id
    resource_group       = azurerm_resource_group.this.name
    account_id           = azapi_resource.ai_foundry.id
    account_name         = azapi_resource.ai_foundry.name
    project_name         = azapi_resource.ai_foundry_project.name
    endpoint             = "https://${local.foundry_name}.openai.azure.com"
    policy_assignment_id = local.policy_assignment_id
    deployments = {
      compliant = azapi_resource.compliant_deployment.name
    }
    project_endpoint = "https://${local.foundry_name}.services.ai.azure.com/api/projects/${azapi_resource.ai_foundry_project.name}"
    agents           = keys(local.agent_instructions)
    blocklist_term   = "FAP-DEMO-BLOCK-7E3A"
  }
}
