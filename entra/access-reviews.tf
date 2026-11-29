# Decision: access reviews are configured MANUALLY in the portal.
#
# Neither azurerm nor azuread has a resource for access reviews, and a Graph
# provider adds a dependency for one resource. Create the review in
# Entra admin center > Identity governance > Access reviews:
#   - Scope: members of Cloud-Admins, Cloud-Engineers, Auditors
#   - Recurrence: quarterly, reviewers = group owners or a named reviewer
#   - If reviewers don't respond: remove access
# Needs Entra ID P2. Screenshot it into docs/evidence/ and delete it by hand
# at teardown (it is not in Terraform state).
#
# Status: this review was NOT created during this project. See docs/deploy.md 3.7.
