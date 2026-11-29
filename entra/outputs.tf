output "group_ids" {
  value = {
    cloud_admins    = azuread_group.cloud_admins.object_id
    cloud_engineers = azuread_group.cloud_engineers.object_id
    auditors        = azuread_group.auditors.object_id
  }
}
