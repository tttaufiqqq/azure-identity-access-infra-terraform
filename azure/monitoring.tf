resource "azurerm_monitor_action_group" "security" {
  name                = "ag-role-changes"
  resource_group_name = azurerm_resource_group.prod_security.name
  short_name          = "rolechg"
  tags                = local.tags

  email_receiver {
    name                    = "owner"
    email_address           = var.alert_email
    use_common_alert_schema = true
  }
}

resource "azurerm_monitor_activity_log_alert" "role_assignment" {
  for_each = {
    write  = "Microsoft.Authorization/roleAssignments/write"
    delete = "Microsoft.Authorization/roleAssignments/delete"
  }

  name                = "alert-role-assignment-${each.key}"
  resource_group_name = azurerm_resource_group.prod_security.name
  location            = "global"
  description         = "Role assignment ${each.key} in the subscription."
  scopes              = [data.azurerm_subscription.current.id]
  tags                = local.tags

  criteria {
    category       = "Administrative"
    operation_name = each.value
    # Every role change logs a "Started" and a "Succeeded" event. Without this
    # filter, each change sends two emails.
    status = "Succeeded"
  }

  action {
    action_group_id = azurerm_monitor_action_group.security.id
  }
}
