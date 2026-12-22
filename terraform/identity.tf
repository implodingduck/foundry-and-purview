resource "azurerm_role_assignment" "presenter_account_owner" {
  for_each = local.presenter_ids

  scope              = azapi_resource.ai_foundry.id
  role_definition_id = "${local.subscription_scope}/providers/Microsoft.Authorization/roleDefinitions/e47c6f54-e4a2-4754-9501-8e0985b135e1"
  principal_id       = each.value
}

resource "azurerm_role_assignment" "presenter_inference" {
  for_each = local.presenter_ids

  scope              = azapi_resource.ai_foundry.id
  role_definition_id = "${local.subscription_scope}/providers/Microsoft.Authorization/roleDefinitions/5e0bd9bd-7b93-4f28-af87-19fc36ad61bd"
  principal_id       = each.value
}
