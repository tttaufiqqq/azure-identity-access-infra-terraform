# Cloud-Admins hold no active role. Owner on RG-Prod-App is eligible only:
# activated through PIM for at most 4 hours, with approval. Needs Entra ID P2.

data "azurerm_role_definition" "owner" {
  name  = "Owner"
  scope = azurerm_resource_group.prod_app.id
}

resource "azurerm_pim_eligible_role_assignment" "admins_owner" {
  scope              = azurerm_resource_group.prod_app.id
  role_definition_id = data.azurerm_role_definition.owner.id
  principal_id       = data.azuread_group.by_name["Cloud-Admins"].object_id
  justification      = "Eligible Owner for Cloud-Admins, activated through PIM"

  schedule {
    expiration {
      duration_days = var.pim_eligibility_days
    }
  }
}

resource "azurerm_role_management_policy" "owner_prod_app" {
  scope              = azurerm_resource_group.prod_app.id
  role_definition_id = data.azurerm_role_definition.owner.id

  activation_rules {
    maximum_duration                   = "PT4H"
    require_approval                   = true
    require_justification              = true
    require_multifactor_authentication = true

    approval_stage {
      primary_approver {
        object_id = var.pim_approver_object_id
        type      = "User"
      }
    }
  }
}
