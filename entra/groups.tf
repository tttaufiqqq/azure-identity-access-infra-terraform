# Owners are set explicitly: the account running Terraform. Without this line the
# azuread provider adds the creator as owner by default, which nobody can see in
# the code. Owners can add and remove members but get no Azure access from owning.
data "azuread_client_config" "current" {}

resource "azuread_group" "cloud_admins" {
  display_name     = "Cloud-Admins"
  description      = "PIM-eligible for Owner on RG-Prod-App. No standing access."
  security_enabled = true
  owners           = [data.azuread_client_config.current.object_id]
}

resource "azuread_group" "cloud_engineers" {
  display_name     = "Cloud-Engineers"
  description      = "Contributor on RG-Prod-App and RG-Dev."
  security_enabled = true
  owners           = [data.azuread_client_config.current.object_id]
}

resource "azuread_group" "auditors" {
  display_name     = "Auditors"
  description      = "Reader on the subscription. View only."
  security_enabled = true
  owners           = [data.azuread_client_config.current.object_id]
}
