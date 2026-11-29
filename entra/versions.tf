terraform {
  required_version = ">= 1.6"

  required_providers {
    azuread = {
      source  = "hashicorp/azuread"
      version = "~> 3.0"
    }
  }

  # Values come from backend.hcl: terraform init "-backend-config=backend.hcl"
  backend "azurerm" {}
}
