# Roles go to groups, never users. To grant a role, add one line to the map.
# Cloud-Admins get no active role here: their Owner is eligible-only, see pim.tf.

locals {
  role_assignments = {
    engineers-prod-app = {
      group = "Cloud-Engineers"
      role  = "Contributor"
      scope = azurerm_resource_group.prod_app.id
    }
    engineers-dev = {
      group = "Cloud-Engineers"
      role  = "Contributor"
      scope = azurerm_resource_group.dev.id
    }
    auditors-subscription = {
      group = "Auditors"
      role  = "Reader"
      scope = data.azurerm_subscription.current.id
    }
  }

  # Cloud-Admins has no active role above (eligible-only, see pim.tf) but must
  # still be looked up.
  group_names = toset(concat(["Cloud-Admins"], [for a in local.role_assignments : a.group]))
}

# Created by the `entra` root.
data "azuread_group" "by_name" {
  for_each         = local.group_names
  display_name     = each.value
  security_enabled = true
}

resource "azurerm_role_assignment" "groups" {
  for_each = local.role_assignments

  scope                = each.value.scope
  role_definition_name = each.value.role
  principal_id         = data.azuread_group.by_name[each.value.group].object_id
  principal_type       = "Group"
}
