# Subscription-level resources. Apply `entra` first: this root looks the
# groups up by name and fails if they do not exist.
provider "azurerm" {
  features {
    key_vault {
      purge_soft_delete_on_destroy = false
    }
  }
  subscription_id = var.subscription_id
}

provider "azuread" {}

data "azurerm_client_config" "current" {}
data "azurerm_subscription" "current" {}

locals {
  tags = merge({ project = "identity-access" }, var.tags)
}

resource "azurerm_resource_group" "prod_app" {
  name     = "RG-Prod-App"
  location = var.location
  tags     = local.tags
}

resource "azurerm_resource_group" "prod_security" {
  name     = "RG-Prod-Security"
  location = var.location
  tags     = local.tags
}

resource "azurerm_resource_group" "dev" {
  name     = "RG-Dev"
  location = var.location
  tags     = local.tags
}
