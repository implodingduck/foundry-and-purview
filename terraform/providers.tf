terraform {
  required_version = ">= 1.11.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "=4.67.0"
    }
    azapi = {
      source  = "azure/azapi"
      version = "=2.13.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "=3.1.0"
    }
  }
}

provider "azurerm" {
  features {
    # The Terraform-managed parent blocklist removes the ARM-deployed item.
    template_deployment {
      delete_nested_items_during_deletion = false
    }
  }
  subscription_id                 = var.subscription_id
  resource_provider_registrations = "none"
}

provider "azapi" {
  subscription_id            = var.subscription_id
  skip_provider_registration = true
}

data "azurerm_client_config" "current" {}
