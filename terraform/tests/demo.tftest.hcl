mock_provider "azurerm" {
  mock_data "azurerm_client_config" {
    defaults = {
      object_id       = "11111111-1111-1111-1111-111111111111"
      tenant_id       = "22222222-2222-2222-2222-222222222222"
      subscription_id = "33333333-3333-3333-3333-333333333333"
    }
  }
}

mock_provider "azapi" {
  mock_data "azapi_resource" {
    defaults = {
      output = {
        properties = {
          managedNetwork = { isolationMode = "AllowOnlyApprovedOutbound" }
        }
      }
    }
  }
}
mock_provider "random" {}

variables {
  subscription_id = "33333333-3333-3333-3333-333333333333"
}

override_resource {
  target          = random_string.unique
  override_during = plan
  values          = { id = "demo01", result = "demo01" }
}

run "initial_gap" {
  command = plan

  override_resource {
    target          = azurerm_resource_group.this
    override_during = plan
    values          = { id = "/subscriptions/33333333-3333-3333-3333-333333333333/resourceGroups/demo" }
  }

  override_resource {
    target          = azurerm_application_insights.traces
    override_during = plan
    values = {
      id                = "/subscriptions/33333333-3333-3333-3333-333333333333/resourceGroups/demo/providers/Microsoft.Insights/components/traces"
      connection_string = "InstrumentationKey=00000000-0000-0000-0000-000000000000;IngestionEndpoint=https://example.invalid/"
    }
  }

  assert {
    condition     = azapi_resource.ai_foundry.body.properties.disableLocalAuth == true
    error_message = "The demo must use Entra authentication."
  }
  assert {
    condition     = length(azapi_data_plane_resource.agent) == 3 && alltrue([for agent in azapi_data_plane_resource.agent : agent.body.definition.model == azapi_resource.compliant_deployment.name && agent.body.definition.kind == "prompt"])
    error_message = "The three prompt agents must share the guarded deployment."
  }
  assert {
    condition     = azurerm_resource_group_template_deployment.blocklist_item.deployment_mode == "Incremental" && jsondecode(azurerm_resource_group_template_deployment.blocklist_item.template_content).resources[0].properties.pattern == "FAP-DEMO-BLOCK-7E3A"
    error_message = "The marker must be created by an incremental ARM deployment."
  }
  assert {
    condition = alltrue([
      for filter in azapi_resource.strict_policy.body.properties.contentFilters :
      filter.enabled && filter.blocking && filter.severityThreshold == "Medium"
      if contains(["Hate", "Sexual", "Violence", "Selfharm"], filter.name)
      ]) && anytrue([
      for filter in azapi_resource.strict_policy.body.properties.contentFilters :
      filter.name == "Jailbreak" && filter.source == "Prompt" && filter.enabled && filter.blocking
    ]) && azapi_resource.strict_policy.body.properties.customBlocklists[0].blocking
    error_message = "The strict policy must enforce the governance thresholds, prompt shield, and runtime marker block."
  }
  assert {
    condition     = length(azurerm_policy_set_definition.guardrails.policy_definition_reference) == 5 && length(azurerm_resource_group_policy_assignment.guardrails) == 1 && length(azurerm_subscription_policy_assignment.guardrails) == 0
    error_message = "Five guardrail controls must be assigned only to the demo resource group by default."
  }
  assert {
    condition     = length(azapi_resource.defender_ai) == 0
    error_message = "Subscription-wide Defender billing must be opt-in."
  }
  assert {
    condition = (
      azapi_resource.managed_foundry.name != azapi_resource.ai_foundry.name &&
      azapi_resource.managed_foundry.body.properties.disableLocalAuth &&
      azapi_resource.managed_foundry.body.properties.networkInjections[0].scenario == "agent" &&
      azapi_resource.managed_foundry.body.properties.networkInjections[0].useMicrosoftManagedNetwork &&
      azapi_resource.managed_foundry.body.properties.networkInjections[0].subnetArmId == "" &&
      !can(azapi_resource.ai_foundry.body.properties.networkInjections)
    )
    error_message = "Only the second Entra-only account must enable Microsoft-managed agent networking at creation."
  }
  assert {
    condition = (
      jsondecode(azurerm_resource_group_template_deployment.managed_network.template_content).resources[0].properties.managedNetwork.isolationMode == "AllowOnlyApprovedOutbound" &&
      !can(jsondecode(azurerm_resource_group_template_deployment.managed_network.template_content).resources[0].properties.managedNetwork.outboundRules) &&
      azurerm_role_assignment.managed_network_approver.scope == azurerm_resource_group.this.id &&
      endswith(azurerm_role_assignment.managed_network_approver.role_definition_id, "/b556d68e-0be0-4f35-a333-ad7ee1ce17ea")
    )
    error_message = "The managed network must restrict outbound traffic without replacing system rules and grant private-endpoint approval."
  }
  assert {
    condition = (
      length(azapi_data_plane_resource.managed_agent) == 3 &&
      alltrue([
        for name, agent in azapi_data_plane_resource.managed_agent :
        agent.body.definition.model == azapi_resource.managed_deployment.name &&
        agent.body.definition.instructions == azapi_data_plane_resource.agent[name].body.definition.instructions
      ]) &&
      azapi_resource.managed_strict_policy.body.properties.contentFilters == azapi_resource.strict_policy.body.properties.contentFilters &&
      azapi_resource.managed_deployment.body.properties.raiPolicyName == azapi_resource.managed_strict_policy.name &&
      jsondecode(azurerm_resource_group_template_deployment.managed_blocklist_item.template_content).resources[0].name == "${azapi_resource.managed_foundry.name}/demo-marker/demo-marker"
    )
    error_message = "The second instance must mirror the guarded agents with its own deployment and blocklist."
  }
  assert {
    condition = (
      output.demo_config.account_name == azapi_resource.ai_foundry.name &&
      output.managed_network_demo_config.account_name == azapi_resource.managed_foundry.name &&
      output.managed_network_demo_config.project_name == azapi_resource.managed_project.name &&
      output.managed_network_demo_config.endpoint == "https://${azapi_resource.managed_foundry.name}.openai.azure.com"
    )
    error_message = "The runner outputs must keep the original and managed-network targets separate."
  }
  assert {
    condition = (
      length(azapi_resource.trace_connection) == 2 &&
      alltrue([
        for connection in azapi_resource.trace_connection :
        connection.body.properties.category == "AppInsights" &&
        connection.body.properties.authType == "ProjectManagedIdentity" &&
        !connection.body.properties.isSharedToAll &&
        connection.body.properties.target == azurerm_application_insights.traces.id &&
        connection.body.properties.metadata.ResourceId == azurerm_application_insights.traces.id &&
        connection.body.properties.metadata.ApplicationInsightsConnectionString == azurerm_application_insights.traces.connection_string
      ]) &&
      azurerm_application_insights.traces.local_authentication_disabled &&
      length(azurerm_role_assignment.trace_ingestion) == 2
    )
    error_message = "Both projects must connect to shared Entra-authenticated Application Insights with project-identity ingestion roles."
  }
}

run "managed_internet_outbound" {
  command = plan
  variables {
    managed_network_isolation_mode = "AllowInternetOutbound"
  }
  assert {
    condition     = jsondecode(azurerm_resource_group_template_deployment.managed_network.template_content).resources[0].properties.managedNetwork.isolationMode == "AllowInternetOutbound"
    error_message = "The selected outbound mode must reach the managed-network resource."
  }
  override_data {
    target = data.azapi_resource.managed_network
    values = {
      output = {
        properties = {
          managedNetwork = { isolationMode = "AllowInternetOutbound" }
        }
      }
    }
  }
}

run "managed_network_cannot_be_disabled" {
  command = plan
  variables {
    managed_network_isolation_mode = "Disabled"
  }
  expect_failures = [var.managed_network_isolation_mode]
}

run "subscription_exception" {
  command = plan
  variables {
    policy_scope = "subscription"
  }
  assert {
    condition     = length(azurerm_subscription_policy_assignment.guardrails) == 1 && length(azurerm_resource_group_policy_assignment.guardrails) == 0
    error_message = "Subscription governance must use the requested scope."
  }
}

run "defender_opt_in" {
  command = plan
  variables {
    manage_defender        = true
    enable_prompt_evidence = true
  }
  assert {
    condition     = azapi_resource.defender_ai[0].body.properties.pricingTier == "Standard" && azapi_resource.defender_ai[0].body.properties.extensions[0].isEnabled == "True"
    error_message = "Opt-in must enable the AI plan and requested evidence extension."
  }
}
