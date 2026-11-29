locals {
  backend_common = <<-EOT
    resource_group_name  = "${azurerm_resource_group.tfstate.name}"
    storage_account_name = "${azurerm_storage_account.tfstate.name}"
    container_name       = "${azurerm_storage_container.tfstate.name}"
    use_azuread_auth     = true
    subscription_id      = "${var.subscription_id}"
  EOT
}

output "backend_hcl_entra" {
  description = "Contents for entra/backend.hcl"
  value       = "${local.backend_common}key                  = \"entra.tfstate\"\n"
}

output "backend_hcl_azure" {
  description = "Contents for azure/backend.hcl"
  value       = "${local.backend_common}key                  = \"azure.tfstate\"\n"
}
