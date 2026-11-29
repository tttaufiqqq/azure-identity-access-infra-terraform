# Evidence

65 screenshots taken on 28 and 29/11/2026 while building, testing, destroying and rebuilding the project, plus one cost export (`cost-analysis-28-nov-2026.csv`). Figures are numbered by file name, so the sections below are grouped by topic and are not in strict numeric order. Each caption says what the image shows and, where it matters, what it does not prove.

> [!NOTE]
> **Redaction.** Passwords, the personal email address and handle, the account holder's name, profile photos, and the subscription, tenant and deploy-account object IDs are covered with grey boxes. Resource names, test-user names and the other object IDs are left in. Originals are kept outside the project, not in this repository.
> Some screenshots show *mistakes* (a printed password, a command that failed). They are kept on purpose, because the log and troubleshooting notes refer to them.

Where these images are used: [README](../../README.md) (results table), [Deploy](../deploy.md) (sections 1, 3 and 4), [Troubleshooting](../troubleshooting.md) (entries 14 to 17), [Architecture](../architecture.md) (section 7) and the [Implementation log](../implementation-log.md).

## 1. Setup

![Three terraform.tfvars files created by copying the examples](01-tfvars-files-created.png)

*Figure 1. The three `terraform.tfvars` files created from their `.example` files.*

![bootstrap terraform.tfvars open in the editor](02-bootstrap-tfvars-in-editor.png)

*Figure 2. `bootstrap/terraform.tfvars`: subscription ID, monthly budget (20) and alert email. Values are boxed.*

![azure terraform.tfvars open in the editor](03-azure-tfvars-in-editor.png)

*Figure 3. `azure/terraform.tfvars`: subscription ID, PIM approver object ID and alert email. Values are boxed.*

![Break-glass account 1 created with az ad user create](04-breakglass1-created.png)

*Figure 4. Creating `breakglass1`. A password error scrolled above (a first attempt was rejected for complexity). The password used is boxed.*

![Break-glass account 2 created with az ad user create](05-breakglass2-created.png)

*Figure 5. Creating `breakglass2`.*

![Object IDs of the two break-glass accounts](06-breakglass-object-ids.png)

*Figure 6. Reading the two break-glass object IDs, which go into `entra/terraform.tfvars`.*

## 2. Apply results

![bootstrap apply failing with a 403 on key-based authentication](07-bootstrap-apply-403-error.png)

*Figure 7. First `bootstrap` apply failing: `KeyBasedAuthenticationNotPermitted`. The budget and resource group were created before the error. See [troubleshooting 14](../troubleshooting.md#14-creating-the-state-storage-fails-with-key-based-authentication-is-not-permitted).*

![bootstrap apply complete with backend outputs](08-bootstrap-apply-complete.png)

*Figure 8. Second apply: 2 added, 1 changed, 0 destroyed, plus the `backend_hcl_azure` and `backend_hcl_entra` outputs.*

![Alert emails in the inbox after the azure apply](09-alert-emails-after-azure-apply.png)

*Figure 9. Alert emails after the `azure` apply: two per role assignment (before the `status = "Succeeded"` fix), the PIM notice and the action group notice. See [troubleshooting 16](../troubleshooting.md#16-every-role-assignment-sends-two-alert-emails).*

## 3. Groups and Conditional Access

![Adding a member to Cloud-Engineers in the Entra portal](10-entra-add-member-cloud-engineers.png)

*Figure 10. Adding the deploy account to `Cloud-Engineers` in the portal. It succeeded because that account owns the group and is a Global Administrator. It is not a test of Azure RBAC. See [troubleshooting 15](../troubleshooting.md#15-terraform-created-groups-show-my-account-in-them).*

![The three groups in the Entra portal](15-entra-groups-list.png)

*Figure 15. The three groups created by Terraform: `Auditors`, `Cloud-Admins`, `Cloud-Engineers`, all Security and Assigned. Shows they exist; membership is not shown.*

![Conditional Access policies in report-only mode](16-conditional-access-policies-report-only.png)

*Figure 16. CA01, CA02 and CA03, all **Report-only**. Shows state; it does not show what the policies would have blocked.*

## 4. Access tests

![Test engineer user creation and password rotation](12-test-engineer-create-and-password-rotate.png)

*Figure 12. Creating `test.engineer`, adding it to `Cloud-Engineers` and rotating its password (values boxed).*

![Password printed by a standalone variable line](11-password-printed-in-terminal.png)

*Figure 11. A mistake kept as evidence: typing `$pw` on its own line prints the generated password (boxed here). See the lessons in the [implementation log](../implementation-log.md).*

![Engineer denied when creating a role assignment](13-engineer-denied-role-assignment.png)

*Figure 13. As `test.engineer` (member of `Cloud-Engineers` only): the vnet in `RG-Dev` is created and deleted, then the role assignment on `RG-Prod-App` fails with `AuthorizationFailed` on `Microsoft.Authorization/roleAssignments/write`. Shows `Contributor` builds but cannot grant.*

![Engineer denied reading the Key Vault](14-engineer-denied-key-vault.png)

*Figure 14. `az keyvault secret list` as `test.engineer`: `Forbidden`, inner error `ForbiddenByRbac`, `Assignment: (not found)`. Shows another identity is refused. It does not show that `id-app-prod` can read.*

![Cleanup of the isolated test profile](17-test-engineer-profile-cleanup.png)

*Figure 17. Removing `AZURE_CONFIG_DIR`, confirming the session is back on the deploy account, and deleting the profile folder.*

![Reader role assignment created on RG-Dev](18-reader-assignment-created-rg-dev.png)

*Figure 18. Creating a `Reader` assignment for the test user on `RG-Dev` from the deploy account, to trigger the role-change alert.*

![Reader role assignment deleted on RG-Dev](19-reader-assignment-deleted-rg-dev.png)

*Figure 19. Deleting that assignment.*

![Test engineer deleted](20-test-engineer-deleted.png)

*Figure 20. Deleting `test.engineer` at the end of the tests.*

## 5. PIM activation test

![test.admin created and added to Cloud-Admins](21-test-admin-created.png)

*Figure 21. Creating `test.admin` and adding it to `Cloud-Admins`. The password was copied to the clipboard instead of printed.*

![Microsoft Authenticator registered for test.admin](22-test-admin-authenticator-registered.png)

*Figure 22. First sign-in as `test.admin`: Authenticator registered. PIM requires MFA at activation.*

![Eligible assignment visible to test.admin in PIM](23-pim-eligible-owner-rg-prod-app.png)

*Figure 23. PIM, Azure resources, Eligible assignments: `Owner` on `RG-Prod-App`, membership **Group**, ending 11/28/2027. Shows group-level eligibility works for a member of `Cloud-Admins`.*

![PIM activation panel with a reason and 4 hours](24-pim-activate-panel-reason-4h.png)

*Figure 24. Activation panel: reason "PIM Lab test", duration 4 hours (the policy maximum).*

![PIM request pending for approval](25-pim-request-pending-notification.png)

*Figure 25. Notification: "Your request is pending for approval", member `Cloud-Admins`, role `Owner`.*

![PIM approval request email](26-pim-approval-request-email.png)

*Figure 26. Email to the approver: review Test Admin's request to activate `Owner` on `RG-Prod-App`, with the reason and start time.*

![Approve requests page](27-pim-approve-requests-page.png)

*Figure 27. The approver's PIM page: one pending activation request from Test Admin.*

![Request approved toast](28-pim-request-approved-toast.png)

*Figure 28. "Request(s) approved successfully."*

![PIM approved email](29-pim-approved-email.png)

*Figure 29. Email: the request was approved. The reviewer's address is boxed. The requester and approver were different accounts, so self-approval is not tested.*

![CLI login as test.admin](30-test-admin-cli-login.png)

*Figure 30. `az login` as `test.admin` in an isolated profile while the role was active: the subscription is visible. IDs are boxed.*

![Active assignment in PIM](31-pim-active-assignment-owner.png)

*Figure 31. Active assignments: `Owner` on `RG-Prod-App`, State **Activated**, ending 11/29/2026 3:11:23 AM (4 hours after activation).*

![Deactivate panel](32-pim-deactivate-panel.png)

*Figure 32. Deactivate panel: start 11:11:27 PM, end 3:11:23 AM.*

![Deactivation in progress](33-pim-deactivating-status.png)

*Figure 33. Deactivation stages. The role was ended early, so the natural 4-hour expiry was not observed.*

![No subscriptions after deactivation](34-test-admin-no-subscriptions-after-deactivation.png)

*Figure 34. After deactivation, `az login` as `test.admin` reports "No subscriptions found". Membership of `Cloud-Admins` gives no access without an active role.*

![Tenant-level login and a malformed request](35-test-admin-login-no-subscriptions-bad-request.png)

*Figure 35. `--allow-no-subscriptions` login as a tenant-level account. The `az rest` error is only an empty `$sub` (malformed URL), not a permission result.*

![Subscription not found](36-test-admin-subscription-not-found.png)

*Figure 36. With the correct subscription ID, Azure answers "Subscription ... not found": a caller with no role cannot see the subscription. Back on the deploy account at the end.*

![test.admin deleted](37-test-admin-deleted.png)

*Figure 37. Deleting `test.admin`.*

![Activity log events for the PIM test](40-portal-activity-log-pim-events.png)

*Figure 40. Portal Activity log: PIM approval and "Activity Log Alert activated" events, plus the test users' operations.*

## 6. Break-glass accounts get Global Administrator

![Selecting the two break-glass accounts for Global Administrator](48-breakglass-global-admin-select-members.png)

*Figure 48. Entra admin center, Global Administrator, Add assignments: the two break-glass accounts selected. Email addresses are boxed.*

![Assignment type Active and permanently assigned](49-breakglass-global-admin-active-permanent.png)

*Figure 49. Assignment type **Active** with **Permanently assigned** ticked, justification "PIM Lab". This confirms the role is permanent and not PIM-eligible. The greyed dates are not used when permanent is ticked.*

![Assigning role in progress](50-breakglass-global-admin-assigning.png)

*Figure 50. Notification: Break Glass 1 is being assigned Global Administrator in the Directory.*

![Both assignments succeeded](51-breakglass-global-admin-assigned.png)

*Figure 51. Notifications: both break-glass accounts successfully assigned Global Administrator.*

## 7. Authenticator registration for the PIM test user

![Authenticator Scan QR code screen](45-authenticator-qr-scan-test-admin-1.png)

*Figure 45. Phone photo of the Microsoft Authenticator app scanning the registration QR code for `test.admin`. The QR code and email are boxed. The account has since been deleted.*

![Authenticator waiting for a QR code, blurred](46-authenticator-qr-scan-test-admin-2.png)

*Figure 46. The same step a moment earlier, out of focus.*

![Authenticator account page showing sign-in notifications](47-authenticator-account-page-test-admin.png)

*Figure 47. After registration: the account page lists sign-in notifications and a one-time password code (boxed). Shows MFA was set up through the app on the phone.*

## 8. Conditional Access enforcement (CA01)

![Approve sign in request in Authenticator, number 31](41-deploy-account-authenticator-prompt.png)

*Figure 41. After CA01 was enabled, a fresh private-window sign-in as the deploy account asked for "Approve sign in request" with number matching. Email and tenant ID are boxed.*

![Azure portal home after MFA, with the credit banner](42-portal-after-mfa-credit-banner.png)

*Figure 42. The portal after the MFA step. The banner shows **$132.40 credit remaining, expires December 2, 2026**: the free-trial deadline. The account holder's name is boxed.*

![Sign-in log, Conditional Access tab, CA01 Success](43-signin-log-ca01-enforced-success.png)

*Figure 43. Sign-in logs, a non-interactive sign-in, **Conditional Access** tab: **CA01 – Require MFA for all users**, grant control "Require multifactor authentication", Result **Success**. This ties the MFA requirement to CA01. It is a non-interactive sign-in (Security Copilot API), not the interactive portal sign-in.*

![Sign-in log, Report-only tab, CA02 and CA03](44-signin-log-report-only-ca02-ca03.png)

*Figure 44. The same sign-in's **Report-only** tab: only CA02 and CA03 are listed, both "Not applied". CA01 has moved out of report-only because it is now enforced.*

![CLI token requests interrupted by CA01](52-signin-log-cli-interrupted-ca01-failure.png)

*Figure 52. Sign-in logs, non-interactive: the Azure CLI's own token requests for the deploy account, status **Interrupted** and Conditional Access **Failure**, for Azure Storage (1), Azure Resource Manager (3) and Microsoft Graph (2). These are the failed `az` and Terraform calls that returned `AADSTS50076` after CA01 was enforced. The counts match the commands run against that session, but the screenshot does not itself name CA01. Email is boxed.*

### Getting the CLI working again under CA01

![az login with --use-device-code printing a code](53-cli-login-device-code-prompt.png)

*Figure 53. The plain `az login` hung on the Windows account broker, so `az login --tenant ... --use-device-code` was used. It prints a short code to enter at `login.microsoft.com/device`. Tenant ID boxed. The code is single-use and has expired.*

![Authenticator number matching during the CLI login](54-cli-login-approve-number-matching.png)

*Figure 54. The browser step: "Approve sign in request", number 83, to be entered in the Authenticator app. This is the MFA step CA01 now requires for CLI sign-ins. Email and profile photo boxed.*

![CLI sign-in confirmation page](55-cli-login-signed-in-confirmation.png)

*Figure 55. "You have signed in to the Microsoft Azure Cross-platform Command Line Interface application on your device."*

![Terminal after login with subscription selection](56-cli-login-subscription-selection.png)

*Figure 56. The terminal after the login: tenant and subscription selection, with IDs boxed. After this, `az` and Terraform calls worked again.*

## 9. Cost

![Cost analysis for 28 to 29 Nov](57-cost-analysis-28-29-nov.png)

*Figure 57. Cost analysis, subscription scope, 28 to 29 Nov 2026, grouped by resource group: actual cost under $0.01 (`rg-tfstate`, `rg-prod-security`). The exact figures are in [`cost-analysis-28-nov-2026.csv`](cost-analysis-28-nov-2026.csv). The forecast shown ($5.20) is Azure's projection, not a measurement.*

![Budget budget-identity-lab in Cost Management](58-budget-identity-lab.png)

*Figure 58. The budget created by Terraform: 20 USD, resets monthly, alerts at 50%, 80% and 100% of actual cost and 100% forecast. Evaluated spend is 67.60 USD, which comes from earlier projects in the same subscription, not from this one. Subscription ID boxed.*

## 10. Teardown and rebuild from empty

![Resource groups before the teardown](59-resource-groups-before-teardown.png)

*Figure 59. `az group list` after the CLI login: the five resource groups the project had built, plus `NetworkWatcherRG`. The starting point for the teardown.*

![azure root destroyed, 15 resources](60-teardown-azure-15-destroyed.png)

*Figure 60. `terraform apply destroy-plan` in `azure`: **0 added, 0 changed, 15 destroyed**, matching the 15 added. The three resource groups took about 20 seconds each. Subscription IDs boxed.*

![A failed az query then an empty Conditional Access list](61-entra-verification-query-error.png)

*Figure 61. Checking the `entra` teardown. The first command fails because `az` on Windows cannot parse `||` and parentheses in `--query` (see [troubleshooting 17](../troubleshooting.md#17-az-and-powershell-51-quirks-on-windows)). The second command, listing Conditional Access policies, returns nothing, which is the expected empty result.*

![entra root destroyed, 6 resources](62-teardown-entra-6-destroyed.png)

*Figure 62. `terraform apply destroy-plan` in `entra`: **0 added, 0 changed, 6 destroyed** (three groups and three policies, including the previously enforced CA01).*

![bootstrap rebuild: 6 added with backend outputs](63-rebuild-bootstrap-6-added.png)

*Figure 63. The rebuild, first step: `bootstrap` **6 added, 0 changed, 0 destroyed**. The new state storage account is `sttfstate5ap52w` (the original had a different random suffix). The two `backend_hcl_*` outputs are then written into `entra/backend.hcl` and `azure/backend.hcl`. Subscription IDs boxed.*

![Portal resource list after the rebuild](64-rebuild-portal-resource-list.png)

*Figure 64. Azure portal, Resource Manager, all resources after the rebuild: the action group, both alert rules, the managed identity `id-app-prod`, the new Key Vault `kv-idaccess-bceow`, the state storage account, and Azure's own Network Watchers. Eight resources, as the design predicts. Account name boxed.*

![Alert rule overview after the rebuild](65-rebuild-alert-rule-delete.png)

*Figure 65. The rebuilt `alert-role-assignment-delete` rule: condition **Category = Administrative, Operation = Delete role assignment, Status = Succeeded** (the filter added during the build is in the code), tag `project : identity-access`, one email action through `ag-role-changes`. Shows the fix survived the rebuild. Subscription ID and account name boxed.*

## 11. Windows tooling problems

![az query with parentheses failing on Windows](38-az-query-parentheses-error.png)

*Figure 38. `az` on Windows fails with `was unexpected at this time` when a `--query` contains parentheses. See [troubleshooting 17](../troubleshooting.md#17-az-and-powershell-51-quirks-on-windows).*

![ConvertFrom-Json collapsing an array in Windows PowerShell 5.1](39-powershell-convertfrom-json-quirk.png)

*Figure 39. In Windows PowerShell 5.1 a piped `ConvertFrom-Json` array reaches `Where-Object` as one object, so the filter sees one blob. See troubleshooting 17.*
