# Tenant-level resources only: groups and Conditional Access.
# Kept apart from `azure` because a Conditional Access mistake affects the
# whole tenant and should never share state with resources you destroy often.
provider "azuread" {}
