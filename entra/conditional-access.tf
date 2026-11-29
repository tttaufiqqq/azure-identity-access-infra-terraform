# Every policy starts in report-only. Each has its own state in var.ca_policy_states
# (ca01, ca02, ca03). Check the sign-in logs, then enable one at a time, for example
# ca_policy_states = { ca01 = "enabled" }. Break-glass accounts are always excluded.

resource "azuread_conditional_access_policy" "require_mfa" {
  display_name = "CA01 - Require MFA for all users"
  state        = local.ca_state.ca01

  conditions {
    client_app_types = ["all"]

    applications {
      included_applications = ["All"]
    }

    users {
      included_users = ["All"]
      excluded_users = var.break_glass_user_object_ids
    }
  }

  grant_controls {
    operator          = "OR"
    built_in_controls = ["mfa"]
  }
}

resource "azuread_conditional_access_policy" "block_legacy_auth" {
  display_name = "CA02 - Block legacy authentication"
  state        = local.ca_state.ca02

  conditions {
    client_app_types = ["exchangeActiveSync", "other"]

    applications {
      included_applications = ["All"]
    }

    users {
      included_users = ["All"]
      excluded_users = var.break_glass_user_object_ids
    }
  }

  grant_controls {
    operator          = "OR"
    built_in_controls = ["block"]
  }
}

# Assumes admins have Intune-compliant devices. Check report-only logs first.
resource "azuread_conditional_access_policy" "admins_compliant_device" {
  display_name = "CA03 - Compliant device for Cloud-Admins"
  state        = local.ca_state.ca03

  conditions {
    client_app_types = ["all"]

    applications {
      included_applications = ["All"]
    }

    users {
      included_groups = [azuread_group.cloud_admins.object_id]
      excluded_users  = var.break_glass_user_object_ids
    }
  }

  grant_controls {
    operator          = "AND"
    built_in_controls = ["compliantDevice", "mfa"]
  }
}
