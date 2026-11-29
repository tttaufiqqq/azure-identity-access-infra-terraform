resource "random_string" "kv_suffix" {
  length  = 5
  upper   = false
  special = false
}

resource "azurerm_user_assigned_identity" "app" {
  name                = "id-app-prod"
  resource_group_name = azurerm_resource_group.prod_app.name
  location            = azurerm_resource_group.prod_app.location
  tags                = local.tags
}

resource "azurerm_key_vault" "main" {
  # Random suffix: a soft-deleted vault keeps its name (troubleshooting 9).
  name                          = "kv-idaccess-${random_string.kv_suffix.result}"
  resource_group_name           = azurerm_resource_group.prod_security.name
  location                      = azurerm_resource_group.prod_security.location
  tenant_id                     = data.azurerm_client_config.current.tenant_id
  sku_name                      = "standard"
  rbac_authorization_enabled    = true
  purge_protection_enabled      = true
  soft_delete_retention_days    = var.key_vault_soft_delete_days
  public_network_access_enabled = true # lab: reachable from your machine
  tags                          = local.tags
}

# The only identity that can read secrets.
resource "azurerm_role_assignment" "app_secrets_user" {
  scope                = azurerm_key_vault.main.id
  role_definition_name = "Key Vault Secrets User"
  principal_id         = azurerm_user_assigned_identity.app.principal_id
  principal_type       = "ServicePrincipal"
}

# Deliberately no secrets in Terraform: values would be stored in plaintext in
# state, and no standing "Secrets Officer" role is given to the deployer.
# To test the "other identity reads a secret: denied" check, create a dummy
# secret by hand, using a temporary role assignment you remove afterwards:
#   az keyvault secret set --vault-name <name> --name demo --value test
