# Decision: a per-VM shutdown schedule, not an Azure Policy. It is simpler and
# needs no policy remediation. Pass VM IDs in var.dev_vm_ids; empty = nothing created.

resource "azurerm_dev_test_global_vm_shutdown_schedule" "dev" {
  for_each = toset(var.dev_vm_ids)

  virtual_machine_id    = each.value
  location              = azurerm_resource_group.dev.location
  enabled               = true
  daily_recurrence_time = var.dev_shutdown_time
  timezone              = var.dev_shutdown_timezone
  tags                  = local.tags

  notification_settings {
    enabled = false
  }
}
