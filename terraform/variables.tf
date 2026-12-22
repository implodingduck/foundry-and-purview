variable "subscription_id" {
  description = "Azure subscription for the demo."
  type        = string

  validation {
    condition     = can(regex("^[0-9a-fA-F-]{36}$", var.subscription_id))
    error_message = "Set subscription_id to an Azure subscription UUID."
  }
}

variable "gh_repo" {
  description = "Repository used for naming and tags, following the reference Terraform style."
  type        = string
  default     = "implodingduck/foundry-and-purview"

  validation {
    condition     = can(regex("^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$", var.gh_repo))
    error_message = "Use an owner/repository name."
  }
}

variable "location" {
  description = "Azure region with quota for the selected chat model."
  type        = string
  default     = "eastus2"
}

variable "chat_model" {
  description = "Azure OpenAI model supporting chat completions and custom blocklists."
  type        = string
  default     = "gpt-6-luna"
}

variable "chat_model_version" {
  description = "Model version available in the selected region; check before applying."
  type        = string
  default     = "2026-09-22"
}

variable "chat_model_sku" {
  description = "Deployment SKU for the selected model."
  type        = string
  default     = "GlobalStandard"
}

variable "chat_model_capacity" {
  description = "Capacity for the shared model deployment."
  type        = number
  default     = 10

  validation {
    condition     = var.chat_model_capacity >= 1 && floor(var.chat_model_capacity) == var.chat_model_capacity
    error_message = "Capacity must be a positive integer in model-specific capacity units."
  }
}

variable "presenter_object_ids" {
  description = "Additional Entra user object IDs granted account-scoped demo access."
  type        = set(string)
  default     = []
}

variable "managed_network_isolation_mode" {
  description = "Outbound mode for the second Foundry account. Azure does not allow disabling isolation or relaxing approved-only to internet outbound."
  type        = string
  default     = "AllowOnlyApprovedOutbound"

  validation {
    condition     = contains(["AllowOnlyApprovedOutbound", "AllowInternetOutbound"], var.managed_network_isolation_mode)
    error_message = "Use AllowOnlyApprovedOutbound or AllowInternetOutbound."
  }
}

variable "policy_scope" {
  description = "Assignment scope. Subscription broadens governance beyond this demo."
  type        = string
  default     = "resource_group"

  validation {
    condition     = contains(["resource_group", "subscription"], var.policy_scope)
    error_message = "Use resource_group or subscription."
  }
}

variable "manage_defender" {
  description = "Take Terraform ownership of subscription-wide Defender AI pricing; import first if already configured."
  type        = bool
  default     = false
}

variable "enable_prompt_evidence" {
  description = "Include suspicious prompt snippets in Defender alerts when managing its plan."
  type        = bool
  default     = false
}
