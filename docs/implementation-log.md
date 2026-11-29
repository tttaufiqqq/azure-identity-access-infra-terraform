# Implementation log

<!-- docs-nav:start -->
**[← Previous: Deploy, redeploy, and destroy](deploy.md) | [Docs index](README.md) | [Next: Troubleshooting →](troubleshooting.md)**
<!-- docs-nav:end -->

This log records how the project was planned, built, and fixed. It lists what happened, what failed, and why each decision was made.

> [!NOTE]
> **Final, 29/11/2026.** This is the record of the build, the tests, the teardown and the rebuild. The timeline is newest first and is kept as it was written, so a line like "not yet done" describes that moment, not the end state. The end state is in the [README](../README.md) and in sections 4 to 7 below.

## 1. Goal

Build a least-privilege access setup for an Azure subscription as a learning and portfolio project. The requirements were:

- No standing `Owner` access for anyone.
- All access granted to Entra ID groups, not to users.
- Admin access that is temporary, approved and logged.
- Everything defined in Terraform, so it can be destroyed and recreated.

## 2. Decisions

| Decision | Choice | Reason |
|---|---|---|
| Role assignment target | Groups | One membership change grants or removes access |
| Admin access | PIM eligible, 4 hours, approval | No standing `Owner` |
| Key Vault authorization | Azure RBAC | Same model as the rest of the subscription |
| IaC tool | Terraform (`azuread`, `azurerm`) | One tool for Entra and Azure |
| Conditional Access rollout | Report-only first | Avoids locking everyone out |
| Terraform roots | `bootstrap`, `entra`, `azure` (was `bootstrap`, `iam`) | Tenant-level Conditional Access has a bigger blast radius and a different lifecycle than subscription resources. `azure` looks up groups by name, so `entra` is applied first |
| Bootstrap state | Local state, backed up privately, `prevent_destroy` on the storage | See "Bootstrap state" below |
| Group owners | `owners` set explicitly to the deploy account in `entra/groups.tf` | The provider adds the creator as owner by default, which was invisible in the code. See [troubleshooting 15](troubleshooting.md#15-terraform-created-groups-show-my-account-in-them). Plan showed no change |
| Role-change alerts | Filter on `status = "Succeeded"` | Started and Succeeded events both matched, so each change sent two emails. See [troubleshooting 16](troubleshooting.md#16-every-role-assignment-sends-two-alert-emails) |
| Budget | Subscription budget in `bootstrap`: actual 50/80/100% and forecast 100%, email only | It survives lab teardown. A budget notifies but does not stop resources. Thresholds are my own choice for a small lab. Details in [Cost and teardown](cost-and-teardown.md#21-budget) |
| Dev shutdown | Per-VM schedule (`azurerm_dev_test_global_vm_shutdown_schedule`) | Simpler than an Azure Policy and needs no remediation. The diagram still says "policy" |
| Access reviews | Manual, in the portal | No resource was found in `azurerm` or `azuread`, and a Graph provider for one resource was not worth adding. **Never created** |
| Conditional Access enforcement | One state variable per policy. CA01 enforced once, CA03 never | CA03 would lock out admins because no device is compliant. After the rebuild all three are in report-only |
| Break-glass accounts | Two cloud-only accounts, Global Administrator active and permanent, outside Terraform | A lockout needs a way back that does not depend on the policies or on PIM. Password only, no MFA registered |
| Testing | Separate low-privilege users, deleted afterwards | The deploy account holds `Owner` and can never be denied |
| Key Vault secrets | None in Terraform | Values would be stored in plaintext in state. The deployer gets no standing `Secrets Officer` role |

### Bootstrap state

The `bootstrap` root creates the storage account that `entra` and `azure` use for remote state, so it cannot use that storage itself without a migration step. The options considered:

| Option | For | Against |
|---|---|---|
| Create the storage with Azure CLI or the portal, outside Terraform | No circularity. This is what [Microsoft's guide](https://learn.microsoft.com/en-us/azure/developer/terraform/store-state-in-azure-storage) does | The storage is not managed as code ([Gruntwork](https://docs.gruntwork.io/discussions/knowledge-base/769)) |
| Terraform root with local state (chosen) | The storage is code and reviewable. The state is small | One local file to protect: if lost, the account has to be imported |
| Create with local state, then `terraform init -migrate-state` into itself | Everything remote | The state of the storage lives in the storage. A [HashiCorp forum post](https://discuss.hashicorp.com/t/chicken-and-egg-the-terraform-remote-state-s3-bucket-cannot-be-idempotent-if-created-by-terraform/21880) argues against it. Teardown needs a migration back to local |

**Evidence status.** I found no official HashiCorp or Microsoft statement naming one of these as best practice. Microsoft's own guide creates the storage outside the state it holds, and the community sources describe all three as in use. I read search summaries, not the full pages, and I did not verify the `use_azuread_auth` details against the backend reference. The choice rests on keeping the project small and declarative, not on a rule.

**Mitigations.** `prevent_destroy` on the resource group, storage account and container. Versioning and 30-day soft delete on blobs and containers. Entra-only auth (`shared_access_key_enabled = false`). Local backup of `bootstrap/terraform.tfstate` in `Azure Cloud Projects/tf-state-backups/`, outside the project folder. It is in `.gitignore`. Re-copy it after any change to `bootstrap`. A cloud copy (OneDrive) was tried and dropped: OneDrive was not installed on this machine, and the state holds no secrets, so the extra setup was not worth it. If the file is lost, the recovery is `terraform import` for the resource group, storage account, container, role assignment and budget.

**Revisit if** the state file is ever lost, or if the project moves to CI.

## 3. Timeline

### 29/11/2026 (after the teardown): vault cleanup
- Asked to delete all vaults. Of the three soft-deleted vaults, only `kv-lab-03` (an earlier project's, no purge protection) could be purged, and it was purged permanently with `az keyvault purge`
- `kv-idaccess-bceow` and `kv-idaccess-8nyki` could not: `az keyvault purge` returned `MethodNotAllowed: Operation 'DeletedVaultPurge' is not allowed` on both, because purge protection is on. They purge themselves on 2026-12-06 and cost nothing meanwhile. Purge protection is the design choice that was documented as the trade-off (see [troubleshooting 9 and 10](troubleshooting.md#9-recreating-a-destroyed-key-vault-fails-on-the-name))
- Final state of the Azure side: only `NetworkWatcherRG` and its Network Watchers, plus the two protected soft-deleted vaults until their purge date

### 29/11/2026 (late night): published, CI run, final teardown
- Created the repository history with one commit and pushed it to a new, empty, public GitHub repository. Commit identity set to the GitHub noreply address for this repo only, because the global git email was the personal Gmail address that the screenshots had been redacted to hide. No co-author or attribution trailer, as requested. Before committing, staged content was scanned: all secret-bearing files (`pw.txt`, every `terraform.tfvars`, the state file, both `backend.hcl`) were ignored, and no password, handle, subscription or tenant ID or personal email appeared in any text file
- Set the repository description and 13 topics with `gh repo edit`
- **CI ran on the push and passed:** `fmt`, `init`, `validate`, `tflint --init` and `tflint` in all three roots (so the guessed `tflint` plugin version, 0.27.0, works), and checkov in soft-fail mode. Checkov's findings were not reviewed. This corrects the earlier statement that CI had never run
- **Final teardown, after publishing:** `azure` 15 destroyed, `entra` 6 destroyed, `bootstrap` 6 destroyed, all with no errors. For `bootstrap` the three `prevent_destroy` blocks were removed for the destroy and restored from git straight afterwards (git status clean). A copy of the final state was saved first
- Verified afterwards: only `NetworkWatcherRG` and its two Network Watchers remain; no groups, no Conditional Access policies, no budgets, no group role assignments. Soft-deleted vaults: `kv-idaccess-bceow` and `kv-idaccess-8nyki` (purge date 2026-12-06, purge protection on) and an earlier project's `kv-lab-03`. The break-glass accounts remain
- Nothing from the project is running now, so the credit expiry on 2 Dec and the P2 trial end on 8 Dec no longer affect anything running

### 29/11/2026 (night): evidence and documentation finalised
- Added seven more screenshots from the teardown and rebuild (figures 59 to 65: the resource groups before teardown, `azure` and `entra` destroyed, the `bootstrap` rebuild, the rebuilt portal resource list, and the rebuilt alert rule), redacted the same way. The evidence index now has 65 numbered images, and every one is referenced from a document. Originals were moved out of the project
- Rewrote the README, `deploy.md`, the architecture article, the cost article and the closing sections of this log so that they describe what was done and what was not, instead of the original plan. Removed "planned" wording, filled the "What happened" blocks, corrected the claim that nobody has standing `Owner` (the deploy account does), and added a Known gaps list
- State when the docs were finalised (superseded by the entry above): the rebuilt environment was still deployed, the break-glass accounts existed with Global Administrator, and the soft-deleted vaults waited for their purge dates. Not done: access review, managed-identity secret read, VM auto-shutdown, PIM timer expiry, denied-access tests after the rebuild, a cost figure after the rebuild

### 29/11/2026 (evening): rebuild from empty
- Rebuilt in order with the Terraform as committed: `bootstrap` 6 added, `entra` 6 added, `azure` 15 added. No errors at all, including the PIM resources and the storage backend (the first build had the key-based-auth 403, which is now fixed in the code). `init -reconfigure` was used for `entra` and `azure` because the backend changed. About 7 minutes between the first and last rebuild apply
- Checked afterwards from the CLI, against the first build: five resource groups; three groups; CA01 to CA03 all `enabledForReportingButNotEnforced` (the enable line was commented out); `Reader` on the subscription and `Contributor` on `RG-Prod-App` and `RG-Dev` for the groups; vault with RBAC and purge protection on, 7-day soft delete, and only `Key Vault Secrets User` for the managed identity; eligible `Owner` for `Cloud-Admins` on `RG-Prod-App` ending 2027-11-29; the Owner policy has approval, MFA and justification on activation and a 4-hour maximum; both Activity Log alerts enabled; the budget exists; the new state storage holds `entra.tfstate` and `azure.tfstate`
- What changed on a rebuild: the state storage name (`sttfstate5ap52w`), the vault name (`kv-idaccess-bceow`) and the group object IDs, all because of random suffixes or new objects. The break-glass accounts were untouched
- Not repeated: the denied-access tests. Not done: the access review (manual), a final cost figure after the rebuild. Two portal screenshots of the rebuilt state were added later (figures 64 and 65)
- Lesson: everything that had been fixed by hand during the first build (storage provider setting, per-policy CA state, alert filter) was already in the code, which is what a clean rebuild is meant to prove

### 29/11/2026 (evening): teardown complete
- `entra` destroyed: 6 destroyed, 0 errors (3 groups, 3 policies, including the enforced CA01). `bootstrap` destroyed last: 6 destroyed, 0 errors (state storage, budget, role assignment, resource group, container, random suffix)
- For `bootstrap`, the three `prevent_destroy` blocks were removed from the config (no extra apply needed: it is not stored in state), the destroy was previewed (6) and applied, then the blocks were restored. A copy of the state was saved first. The earlier docs said to "apply once" first; that was wrong and is corrected
- Verified afterwards: only `NetworkWatcherRG` and its two Network Watchers remain; no groups, no Conditional Access policies, no budgets, no group role assignments. Soft-deleted vaults: `kv-idaccess-8nyki` (purge date 2026-12-06, purge protection on) and an earlier project's `kv-lab-03`
- Left in place on purpose (not in Terraform): the two break-glass accounts and their Global Administrator roles. `entra/terraform.tfvars` has the CA01 enable line commented out, so the rebuild creates all three policies in report-only
- Lesson (again): a `--query` containing `||` or parentheses breaks `az` on Windows. Run such checks from a shell that handles the quoting, or filter in PowerShell

### 29/11/2026 (evening): teardown, step 1 of 3 (`azure`)
- Cost evidence captured first (under $0.01 for the project; the budget's $67.60 evaluated spend is from earlier projects in the subscription). See [cost-and-teardown.md](cost-and-teardown.md)
- `terraform plan -destroy` in `azure`: 15 to destroy, matching the 15 added. Applied: **15 destroyed, 0 errors**. The PIM eligible assignment and role management policy destroyed without problems
- Checks afterwards: only `NetworkWatcherRG` and `RG-TFState` remain; no role assignments to groups left; no alert rules or action groups left. The Key Vault `kv-idaccess-8nyki` is soft-deleted with purge protection on, purge date 2026-12-06 (7-day retention as set). A second soft-deleted vault, `kv-lab-03`, belongs to an earlier project and is not ours
- Next: `entra` (preview shows 6 to destroy: 3 groups, 3 policies), then `bootstrap`

### 29/11/2026 (afternoon): CA01 enforced, credit deadline found
- Added per-policy states (`ca_policy_states`) so CA01 can be enabled alone; plan showed 1 change; applied at about 01:30 local. Azure then showed CA01 `enabled`, CA02 and CA03 still report-only, both break-glass accounts excluded
- Effects seen: a fresh private-window sign-in as the deploy account asked for "Approve sign in request" in Authenticator (number matching) and then reached the portal; the Azure CLI and my own Graph and ARM calls failed with `AADSTS50076` ("you must use multi-factor authentication") until `az login` is repeated interactively. The sign-in log later listed CA01 with Result Success on the Conditional Access tab ([figure 43](evidence/43-signin-log-ca01-enforced-success.png)), which ties the MFA requirement to CA01. Screenshots added to the evidence index (figures 41 to 51), redacted
- Found in the portal: the free-trial **credit ($132.40 left) expires 2 Dec 2026**. This is earlier than the P2 trial end (8 Dec). The rebuild must finish by 1 Dec. What happens to resources after expiry was not checked
- Lesson: after enforcing MFA, every CLI and Terraform session needs an interactive `az login` with MFA

### 29/11/2026: evidence redaction, break-glass password rotated
- Added 40 screenshots to `docs/evidence/`, redacted with a script (OCR to find text, grey boxes over it), then checked every image by eye. The first pass missed several items, which were fixed by hand. Originals moved outside the project. Index: [evidence/README.md](evidence/README.md)
- Found the break-glass accounts had been created with a short, guessable password that was visible in two screenshots. Rotated both to random 36-character passwords (confirmed by `lastPasswordChangeDateTime`, 16:40Z). The new passwords were not printed or pasted
- Gave both break-glass accounts Global Administrator (active, scope `/`) in the portal; verified through Graph. The CLI could not check eligibility (it lacks the Graph scope), but the portal screenshot of the assignment form shows **Active** with **Permanently assigned** ticked ([evidence figure 49](evidence/49-breakglass-global-admin-active-permanent.png)), which confirms permanent and not eligible
- Deleted `lab.admin` (my earlier advice was to keep it). Afterwards: the Entra ID P2 trial is still Enabled (100 units, ends/renews 2026-12-08, 0 users licensed), PIM's eligible assignment is intact, and the Global Administrators are the deploy account plus the two break-glass accounts. The deleted account is restorable for about 30 days. The `azure-az104-lab` notes that name `lab.admin` no longer match the tenant
- Conditional Access report-only results read from the portal (Report only tab): CA01 "user action" for `test.admin` and `test.auditor`, CA03 **Failure** for `test.admin` (non-compliant device), CA02 never applied, break-glass Not applied. Decision: CA03 stays report-only (no compliant devices); CA01 enforcement, if done, comes last and before the P2 trial ends on 8 Dec. Details in [deploy.md 3.5](deploy.md#35-conditional-access). Open: which row the `test.admin` screenshot was taken from is not visible in the capture
- Break-glass sign-in test: signed in as `breakglass1`, then `breakglass2`, in a private window with the saved password, and both reached the Microsoft 365 admin center (admin actions such as Add user and Reset password were visible). The first page offered "Assign a billing account role" for the account holder's billing account; not taken, because the break-glass account should stay plain and recurring billing was already Off
- **Neither sign-in asked for MFA** (corrected: the account holder first said it did, then said it did not). That is the convenient result for an emergency account today, but it may not last: Microsoft documents that mandatory MFA applies even to excluded accounts and break-glass accounts ([mandatory MFA](https://learn.microsoft.com/en-us/entra/identity/authentication/concept-mandatory-multifactor-authentication)), enforcement is gradual and the sources give different dates, and Microsoft recommends a passkey (FIDO2) or certificate-based authentication for emergency accounts ([emergency access](https://learn.microsoft.com/en-us/entra/identity/role-based-access-control/security-emergency-access)). No MFA method is registered for either account. Revisit before relying on them
- The two break-glass admin-center screenshots were not added to the evidence, because they show a real name and email
- `Auditors` read-only test: `test.auditor` could read (resource groups, resources in `RG-Prod-Security`) but was denied a vnet create, a role assignment create and a Key Vault secret list. User deleted afterwards. This was the last access test in the README table
- P2 trial billing: recurring billing is Off (reported by the account holder from the Microsoft 365 admin center). Azure subscription is the free-trial type with the spending limit On
- Lesson: a break-glass account is only as good as its password. Generate it, copy it to the clipboard, store it offline, and never type it in a command

### 28/11/2026: PIM activation test
- Created `test.admin` (member of `Cloud-Admins`, no other role). Signed in to the portal with no MFA registration prompt. Looked first at the wrong PIM tab (Microsoft Entra roles); the assignment is under **Azure resources**
- `test.admin` requested `Owner` on `RG-Prod-App`; the approver approved. Azure then showed an active `Owner` assignment, member type Group, 15:11:27Z to 19:11:23Z UTC (4 hours)
- Answered: group-level eligibility works for Azure resource roles, in this tenant. Still open: whether an approver can approve their own request (the requester was a different user)
- Used the role: `test.admin` created and deleted a `Reader` assignment on `RG-Prod-App`. Deactivated early in PIM (15:24Z). Afterwards `az login` showed "No subscriptions found" and a direct call returned "Subscription not found"
- Activity Log shows the full trail (request, approval, completion, deactivation). The PIM service writes and removes the role assignment itself. Each Succeeded change raised exactly one alert, including the delete rule. PIM activations and deactivations also raise alerts
- Not observed: the role expiring at the 4-hour mark (deactivated early instead). Not tested: an approver approving their own request
- Cleanup: both test users are deleted. Group memberships are all empty again. The only direct user role assignments are the deploy account's `Owner` and `Storage Blob Data Contributor`. The old `lab.reader`, `lab.webdev` and `ruth` accounts are gone from the tenant. `lab.admin` (Global Administrator) was still there at that point. It was the tenant's only native admin, created in the `azure-az104-lab` project because the personal Gmail account is an external user that cannot manage the tenant, and it was used to start the Entra ID P2 trial. (It was deleted on 29/11/2026 without ill effect, see below.) The trial ends **8 Dec 2026**; PIM and access reviews need it
- Lessons: `az` on Windows breaks on parentheses in a `--query` (filter in PowerShell instead); Windows PowerShell 5.1 passes a piped `ConvertFrom-Json` array as one object (wrap it in parentheses); a prompt that prints a generated password leaks it if the terminal is pasted

### 28/11/2026: access tests, PIM settings check
- As `test.engineer` (in `Cloud-Engineers` only): role assignment denied (`AuthorizationFailed`), Key Vault read denied (`ForbiddenByRbac`), virtual network created and deleted in `RG-Dev`. Results in the README and [deploy.md](deploy.md#4-test)
- Login quirks hit: a password set with `az ad user update` is marked expired at first sign-in unless `--force-change-password-next-sign-in false` is passed; a stale `AZURE_CONFIG_DIR` profile folder showed an old error until it was deleted
- Alert fix confirmed once: one write gave one alert. Delete rule untested
- Deleted `test.engineer`. No orphaned role assignments left
- PIM settings read back from Azure: matches the design (4 hours, approval, MFA, justification). Not yet tested by an activation. See [deploy.md 3.6](deploy.md#36-pim)
- Lesson: the deploy account holds standing `Owner` and is a Global Administrator, so it cannot be used to test denials or PIM. Every access test needs a separate plain user

### 28/11/2026: applied `azure`, group owners, alert emails
- `azure` apply: **15 added, 0 changed, 0 destroyed**, matching the plan. The PIM resources (`azurerm_pim_eligible_role_assignment`, `azurerm_role_management_policy`) were accepted by Azure. The Activity Log shows `roleEligibilityScheduleRequests/write` and `roleManagementPolicies/write` succeeding at 13:37 to 13:38 UTC. Not yet checked: that the activation rules (4 hours, approval, MFA) look right in the PIM portal
- The role-change alert emails and the PIM notification arrived, so the alert fires. Confirmed in the Activity Log: each role assignment has a Started and a Succeeded event
- One alert fired about 32 minutes late for the `bootstrap` storage role assignment. Cause not found. Evidence in [troubleshooting 16](troubleshooting.md#16-every-role-assignment-sends-two-alert-emails)
- Found you are the owner, not a member, of all three groups. Set `owners` explicitly in `entra/groups.tf`. `terraform plan` in `entra`: No changes. [Troubleshooting 15](troubleshooting.md#15-terraform-created-groups-show-my-account-in-them)
- Added `status = "Succeeded"` to the alert criteria in `azure/monitoring.tf`. Applied: 0 added, 2 changed, 0 destroyed. Confirmed later that one role change sends one alert (see the PIM test entry)
- Tested as the deploy account: not denied, because that account holds `Owner` on the subscription and is a Global Administrator. Denied tests must use a separate low-privilege account. Created `test.engineer` (member of `Cloud-Engineers` only, no direct roles) for them, and deleted it afterwards

### 28/11/2026: applied `entra`, cleaned up leftovers from an earlier lab
- `entra` apply: 6 added, 0 changed, 0 destroyed. Three groups and CA01 to CA03, all report-only. Verified with `az ad group list` and the Graph policies list
- Found an enforced Conditional Access policy that was not created by this project: `CA-require-mfa-azure-mgmt`, created 08/11/2026. It required MFA for Azure Resource Manager for the group `grp-vm-operators`, excluding `lab.admin` and the deployer account. It was a leftover from an earlier project
- Deleted the policy (confirmed gone: it returned Not Found), the group `grp-vm-operators`, and the test user `lab.vmadmin`. None of them held Azure or Entra roles. Settings recorded in `tf-state-backups/old-policy-CA-require-mfa-azure-mgmt.json` (hand-reconstructed, not an export)
- Left alone at the time: `lab.admin`, which is a Global Administrator (deleted later, see 29/11/2026)
- No resource groups or resources were left over from the earlier lab
- Result: no Conditional Access policy is enforced until CA01 is switched from report-only
- Found while planning `azure`: `Cloud-Admins` was missing from the group lookup in `azure/rbac.tf`, so the PIM resource failed to plan. Fixed

### 28/11/2026: applied `bootstrap`
- First apply failed on the storage account with a 403 (keys disabled). See [troubleshooting 14](troubleshooting.md#14-creating-the-state-storage-fails-with-key-based-authentication-is-not-permitted). The resource group and the budget were already created, and the account was left tainted
- Fix: `storage_use_azuread = true` on the provider, then `terraform untaint` on the account
- Second apply: 2 added, 1 changed, 0 destroyed. The budget (20, monthly) exists, so the `azurerm_consumption_budget_subscription` fields were accepted by Azure
- `terraform init` in `entra` against the remote backend worked with account keys disabled
- At that point `entra` and `azure` were still to plan and apply

### 28/11/2026: wrote the Terraform, nothing applied
- Wrote `bootstrap`, `entra` and `azure`. `terraform fmt` and `validate` pass on all three. Lock files generated for Windows, Linux and macOS
- At that point no `plan` or `apply` had been run. CI (`tflint`, `checkov`) was never run
- Added `bootstrap/budget.tf`. `validate` passes. The provider fields come from search results and a provider mirror, not the Terraform Registry page, so the first `plan` is the real check
- Split `iam` into `entra` and `azure` after review. Removed the demo secret and the deployer's `Secrets Officer` role

## 4. Problems found before deployment

Found by reading, validating or planning, before anything was applied (or at plan time):

- **Shared Conditional Access state.** The first `entra` code had one `ca_policy_state` variable for all three policies, so enabling one would have enabled CA03 (compliant device), which would lock out every admin. Replaced by `ca_policy_states`, one entry per policy, before CA01 was enforced.
- **Missing group lookup.** The first `azure` plan failed on `pim.tf` because the `Cloud-Admins` group was not in the lookup, which only covered groups that appear in the role map. Fixed by listing it explicitly.
- **Standing secrets and privileges in the first design.** The first code created a demo secret and gave the deploy account a standing `Key Vault Secrets Officer` role. Both were removed: secret values end up in state, and the role was the kind of standing privilege the project argues against.
- **One root for everything.** The first layout mixed tenant-level Conditional Access with subscription resources. It was split into `entra` and `azure` for blast radius and lifecycle.
- **`terraform fmt` and `validate` only prove syntax.** They passed on code that would still have failed at plan or apply, so every behavioural claim in the early docs was marked unverified until a real run.

## 5. Problems found while applying

Each links to a troubleshooting entry where there is one:

- **`bootstrap`:** key-based authentication 403 when creating the storage account, then a tainted resource blocked by `prevent_destroy`. [Troubleshooting 14](troubleshooting.md#14-creating-the-state-storage-fails-with-key-based-authentication-is-not-permitted)
- **Groups showed the deploy account as a member.** It was the owner, not a member. [Troubleshooting 15](troubleshooting.md#15-terraform-created-groups-show-my-account-in-them)
- **Two alert emails per role assignment,** and one unexplained late alert. [Troubleshooting 16](troubleshooting.md#16-every-role-assignment-sends-two-alert-emails)
- **Windows tooling:** `az` failing on parentheses and `||` in `--query`, a PowerShell 5.1 `ConvertFrom-Json` quirk, an expired password at first sign-in, a stale profile folder. [Troubleshooting 17](troubleshooting.md#17-az-and-powershell-51-quirks-on-windows)
- **MFA enforcement broke the CLI and Terraform sessions,** and the broker login hung. [Troubleshooting 18](troubleshooting.md#18-after-enforcing-mfa-the-cli-and-terraform-stop-working)
- **A weak break-glass password,** typed in a command and visible in two screenshots, found while preparing the evidence. Rotated; the new passwords were generated into the clipboard and never printed.
- **A leftover enforced Conditional Access policy** from an earlier project, found in the tenant. It was deleted with its test group and user.
- **The deploy account cannot test denials.** My first "denied" test succeeded because that account holds `Owner`; separate low-privilege users were created for every test.
- **A second subscription deadline.** The portal showed the Azure free credit expiring on 2 Dec, six days before the P2 trial, which compressed the plan.

## 6. Open questions

Answered during the build:

- ~~Is the 7pm shutdown a policy or a schedule?~~ Decided: schedule (see Decisions).
- ~~Can access reviews be created from Terraform, or only in the portal?~~ Decided: portal. This was based on no resource being found; it was not re-checked against the latest provider releases.
- ~~Does `azurerm_role_management_policy` accept the PIM settings as written?~~ Yes: 4 hours, approval, MFA and justification were read back from Azure after the build and the rebuild.
- ~~Does the tenant have Intune-compliant devices?~~ No: every non-break-glass sign-in came from a non-compliant, unmanaged device, so CA03 would block admins.
- ~~Do group-level PIM eligibilities work for Azure resource roles?~~ Yes: a member of `Cloud-Admins` could activate.

Still open:

- Can an approver approve their own PIM request? Not tested (the requester was a different user).
- Does the PIM timer remove the role at 4 hours? Not observed; the role was deactivated early.
- Can the managed identity `id-app-prod` read a secret? Not tested.
- Why did one alert fire about 32 minutes late for an event that predates its rule? Not established.
- Does changing `budget_start_date` later force the budget to be recreated? Not checked.
- What happens to resources in a free-trial subscription after the credit expires? Not checked.
- Will Microsoft's mandatory MFA reach the break-glass accounts, and with what prompt? Not seen yet.

## 7. Lessons

- **Test access with a different identity from the one that built it.** The deploy account's standing `Owner` made the first denial test meaningless; plain users in a single group gave real denials.
- **A fix made by hand is a bug in the code until it is committed.** The rebuild ran clean only because the storage provider setting, the group lookup, the alert status filter and the per-policy Conditional Access states were already in the code.
- **Turning a setting off can break the tool that creates the resource.** Disabling storage keys broke the provider's readiness check; a failed apply left a tainted resource that `prevent_destroy` then refused to replace.
- **Enforce MFA last, with a tested way back.** CA01 broke every password-only CLI session, including Terraform's. Test break-glass sign-ins and write the rollback first.
- **Report-only results live on a different tab than enforced ones.** The Conditional Access tab said "Not applicable" and the Report only tab had the answer; the sign-in API returned an empty list for report-only policies.
- **A budget measures everything in its scope.** Scoped to the subscription it measured earlier projects, not this one; a `project` tag filter would fix that.
- **List every trial end date on day one.** The Azure credit ended six days before the P2 trial, and P2 ending turns PIM off and Conditional Access read-only.
- **Never print a secret, and check redaction by eye.** A standalone `$pw` printed a password that was then pasted, and an OCR redaction script missed several items that only a visual check caught.
- **Windows tooling needs its own workarounds.** Use `az login --use-device-code`, filter `--query` results in PowerShell instead of in the argument, and keep checks to one condition per command.
- **Say what was not done.** The access review, the managed-identity read, the VM shutdown and the timer expiry were never exercised, and the documentation now lists them instead of implying they were.

---

<!-- docs-nav:start -->
**[← Previous: Deploy, redeploy, and destroy](deploy.md) | [Docs index](README.md) | [Next: Troubleshooting →](troubleshooting.md)**
<!-- docs-nav:end -->
