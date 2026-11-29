# Deploy, redeploy, and destroy

<!-- docs-nav:start -->
**[← Previous: Architecture](architecture.md) | [Docs index](README.md) | [Next: Implementation log →](implementation-log.md)**
<!-- docs-nav:end -->

This article shows the steps to deploy the project, test it, destroy it and rebuild it, with what happened when each was run on 28 and 29 November 2026.

> [!NOTE]
> **Every step below was run.** Where a result was **not** observed, the text says so. Results are labelled *observed* (seen happening) or *measured* (a number from Azure). The things that were never done are collected in the README's [Known gaps](../README.md#known-gaps).

## 1. Before you begin

- Sign in with `az login --tenant "<tenant id>"` and select the subscription. Once Conditional Access requires MFA, the plain `az login` can hang on the Windows account broker; use `az login --tenant "<tenant id>" --use-device-code` instead, and approve the Authenticator prompt ([Figures 53 to 56](evidence/README.md#getting-the-cli-working-again-under-ca01)).
- Check your tenant has **Entra ID P2** (a free trial works, and has an end date). Conditional Access, PIM and access reviews do not work without it.
- Check the identity running Terraform can:
  - Create groups and Conditional Access policies (Entra roles such as `Groups Administrator` and `Conditional Access Administrator`).
  - Create role assignments (`Owner` or `User Access Administrator` on the subscription).
- Create two **break-glass** accounts and exclude them from every Conditional Access policy. Use long random passwords generated into the clipboard and stored offline, not a short memorable one, and never print or paste them. The accounts in this run were created as in [Figure 4](evidence/04-breakglass1-created.png) and [Figure 5](evidence/05-breakglass2-created.png), and the first passwords were weak and visible, so they were rotated (see the [implementation log](implementation-log.md)). Give them Global Administrator as **Active, permanent** in the portal ([Figure 49](evidence/49-breakglass-global-admin-active-permanent.png)), because Terraform cannot, and test one sign-in each.
- On PowerShell, quote any Terraform argument that contains a dot, for example `terraform init "-backend-config=backend.hcl"`.
- Copy each root's `terraform.tfvars.example` to `terraform.tfvars` and fill it in ([Figures 1 to 3](evidence/README.md#1-setup)). The files are ignored by git.

## 2. Layout

```
azure-identity-infra/
├── docs/
├── bootstrap/          # state storage account, budget (local state)
├── entra/              # tenant level: groups, Conditional Access (remote state)
│   ├── groups.tf
│   ├── conditional-access.tf   # one state variable per policy, report-only by default
│   └── access-reviews.tf       # comments only: access reviews are manual, see section 3.7
├── azure/              # subscription level (remote state)
│   ├── rbac.tf                 # data-driven map of group, role, scope
│   ├── pim.tf                  # eligible assignment + role settings
│   ├── keyvault.tf             # vault, managed identity, Secrets User
│   ├── monitoring.tf           # Activity Log alerts, action group
│   └── dev-shutdown.tf         # 7pm auto-shutdown schedule (no targets by default)
└── .github/workflows/  # fmt, validate, tflint, checkov (passed on the first push)
```

Three roots, not one. `bootstrap` creates the state storage, so its state stays local. `entra` and `azure` have different permissions, risks and lifecycles: a Conditional Access mistake affects the whole tenant, so it never shares state with resources you destroy often. `azure` looks the groups up by name, so **apply `entra` first**. Each root has its own `terraform.tfvars.example` and committed `.terraform.lock.hcl`.

## 3. Deploy

Run these in order. Each step says what to check before moving on.

### 3.1 bootstrap (state storage and budget)

```bash
cd bootstrap
terraform init
terraform plan -out=tfplan
terraform apply tfplan
terraform output -raw backend_hcl_entra > ../entra/backend.hcl
terraform output -raw backend_hcl_azure > ../azure/backend.hcl
```

On PowerShell, write the files with `| Out-File -Encoding ascii ../entra/backend.hcl`. Then copy `terraform.tfstate` to a backup folder outside the project: it is the one local state file.

The state storage has `prevent_destroy`. To tear it down at the end, remove those three `lifecycle` blocks from `bootstrap/main.tf` and run `terraform destroy`. No separate apply is needed, because `prevent_destroy` is read from the configuration and is not stored in state. Put the blocks back before rebuilding.

**What happened.**

- **First apply, 28/11/2026: failed.** The plan said 6 to add. Apply created the resource group, the budget and the storage account, then stopped with `KeyBasedAuthenticationNotPermitted` ([Figure 7](evidence/07-bootstrap-apply-403-error.png)). The storage account has account keys switched off, and the `azurerm` provider by default checks that the blob service is ready using the keys. The fix is `storage_use_azuread = true` on the provider, plus `terraform untaint` on the account, which the failed apply had left tainted (and `prevent_destroy` then blocked its replacement). Full write-up in [troubleshooting 14](troubleshooting.md#14-creating-the-state-storage-fails-with-key-based-authentication-is-not-permitted).
- **Second apply:** 2 added, 1 changed, 0 destroyed ([Figure 8](evidence/08-bootstrap-apply-complete.png)). `terraform init` in `entra` then worked against the remote backend with account keys disabled.
- **Rebuild, 29/11/2026:** 6 added, 0 changed, 0 destroyed, no errors ([Figure 63](evidence/63-rebuild-bootstrap-6-added.png)). The state storage has a new random name.

### 3.2 Groups (`entra`), then RBAC and the rest (`azure`)

Create the groups and policies first. Leave `ca_policy_states` unset so every policy stays in report-only. Each policy (ca01, ca02, ca03) has its own state.

```bash
cd ../entra
terraform init "-backend-config=backend.hcl"
terraform plan -out=tfplan
terraform apply tfplan
```

Then the `azure` root, which finds the groups by name. This applies the resource groups, RBAC, Key Vault, alerts and PIM.

```bash
cd ../azure
terraform init "-backend-config=backend.hcl"
terraform plan -out=tfplan
terraform apply tfplan
```

After a rebuild the backend has moved, so use `terraform init -reconfigure "-backend-config=backend.hcl"`.

Check before moving on:

- `Cloud-Engineers` have `Contributor` on `RG-Prod-App` and `RG-Dev`, and cannot create role assignments.
- `Auditors` have `Reader` on the subscription and cannot change anything.

**What happened.**

- **`entra`: 6 added** (three groups, three report-only policies). Confirmed with `az ad group list` and the Graph policy list ([Figure 15](evidence/15-entra-groups-list.png), [Figure 16](evidence/16-conditional-access-policies-report-only.png)).
- **You are the owner of the groups, not a member.** The `azuread` provider adds the creator as owner when `owners` is not set. The code now sets it explicitly, and `terraform plan` reported no change ([troubleshooting 15](troubleshooting.md#15-terraform-created-groups-show-my-account-in-them)).
- **`azure`: caught at plan time.** The first plan failed on `pim.tf` because `Cloud-Admins` was not in the group lookup, which only included groups that appear in the role map. The lookup now lists it explicitly.
- **`azure`: 15 added, 0 changed, 0 destroyed**, including both PIM resources. Role assignments for the groups, the vault, the identity and the alerts all applied.
- **Rebuild:** `entra` 6 added, `azure` 15 added, no errors. The rebuilt resources are in [Figure 64](evidence/64-rebuild-portal-resource-list.png).

### 3.3 Key Vault and managed identity

`keyvault.tf` is part of the `azure` apply. The vault uses RBAC authorization, has purge protection on, a 7-day soft-delete period and a random name suffix. Only `id-app-prod` gets `Key Vault Secrets User`. No secret is stored in Terraform, because its value would be stored in the state file, and the deploy account gets no standing `Secrets Officer` role.

**What happened.** Checked from the CLI after both the build and the rebuild: RBAC authorization on, purge protection on, soft-delete 7 days, public network access enabled (a lab shortcut), and a single role assignment on the vault, `Key Vault Secrets User` for the managed identity. A different identity is denied (see section 4). **The managed identity itself was never used to read a secret**, so the positive case is untested.

### 3.4 Monitoring and dev shutdown

`monitoring.tf` and `dev-shutdown.tf` are part of the `azure` apply. The alerts fire on role assignment writes and deletes, filtered on `status = "Succeeded"`.

**What happened.**

- **Alerts: observed.** After the first apply, every role assignment sent **two** emails, because each change logs a Started and a Succeeded event and the first rule matched both ([Figure 9](evidence/09-alert-emails-after-azure-apply.png), [troubleshooting 16](troubleshooting.md#16-every-role-assignment-sends-two-alert-emails)). Adding the status filter fixed it. It was confirmed twice afterwards, including the delete rule: one alert per Succeeded event, arriving about 4 to 7 minutes later. PIM activations and deactivations also raise alerts, because PIM writes and removes a real role assignment. The rebuilt delete rule shows the filter in the portal ([Figure 65](evidence/65-rebuild-alert-rule-delete.png)).
- **One unexplained alert.** An alert fired about 32 minutes late for a role assignment created before the rule existed. Cause not found ([troubleshooting 16](troubleshooting.md#16-every-role-assignment-sends-two-alert-emails)).
- **Dev shutdown: not exercised.** The schedule resource is created only for VM IDs passed in `dev_vm_ids`. No VM was created, so nothing was scheduled or tested. The design choice (a per-VM schedule, not an Azure Policy) is in the [implementation log](implementation-log.md).

### 3.5 Conditional Access

Create every policy in **report-only** mode first. Check the sign-in logs to see who would have been blocked, then switch each policy to enabled one at a time.

```bash
# entra/terraform.tfvars: policies not listed stay in report-only. Enable one at a time:
#   ca_policy_states = { ca01 = "enabled" }
# Keep ca03 in report-only unless admins have compliant devices.
```

**What happened (29/11/2026).** All three policies were created in report-only and left there. The Report only tab of the sign-in logs shows what each would have done:

| Sign-in | CA01 (MFA for all) | CA02 (block legacy auth) | CA03 (compliant device, `Cloud-Admins`) |
|---|---|---|---|
| `test.admin`, Azure portal | "User action…" (cut off; read as user action required, i.e. an MFA challenge) | Not applied | **Failure** |
| `test.auditor`, Azure CLI | "User action…" | Not applied | Not applied |
| `breakglass1`, Azure portal | Not applied | Not applied | Not applied |

- **CA03 would have blocked the admin.** The sign-in records show every non-break-glass sign-in came from a non-compliant, unmanaged device (`isCompliant: false`). Enforcing CA03 would lock out every `Cloud-Admins` member, so it stays report-only.
- **CA01 would have asked for MFA.** A password-only CLI login cannot answer that, so enforcing it would break such logins. It would also prompt the external deploy account.
- **CA02 never applied**: no legacy authentication was used.
- **The break-glass exclusion works** (Not applied everywhere).
- The **Conditional access** tab of a sign-in says "Not applicable" for report-only policies, because it lists only *enforced* ones. The Graph sign-in API returned an empty policy list for report-only results, so these readings come from the portal's **Report only** tab.

**CA01 was then enforced on 29/11/2026** (`ca_policy_states = { ca01 = "enabled" }`; the plan showed one change, CA01's state). Results:

- The deploy account's fresh sign-in asked for an Authenticator approval with number matching ([Figure 41](evidence/41-deploy-account-authenticator-prompt.png)) and then reached the portal ([Figure 42](evidence/42-portal-after-mfa-credit-banner.png)).
- The sign-in log's **Conditional Access** tab lists CA01 with Result **Success** ([Figure 43](evidence/43-signin-log-ca01-enforced-success.png)), and the **Report-only** tab now lists only CA02 and CA03 ([Figure 44](evidence/44-signin-log-report-only-ca02-ca03.png)). The row shown is a non-interactive sign-in, not the interactive portal one.
- The Azure CLI and Graph calls from the already-signed-in session failed with `AADSTS50076` ("you must use multi-factor authentication") until `az login` was repeated interactively. The sign-in log shows those CLI token requests as **Interrupted** with Conditional Access **Failure** ([Figure 52](evidence/52-signin-log-cli-interrupted-ca01-failure.png)). The error text itself was not saved as a screenshot.
- After the teardown and rebuild all three policies are back in report-only: no policy is enforced in the final state.

**Not done:** CA02 and CA03 were never enforced. A password-only login by a user with no MFA being blocked outright was not tested. Policies become read-only after the P2 trial ends (8 Dec 2026).

**To roll back an enforced policy:** remove the `ca_policy_states` line and apply again; if you cannot sign in at all, sign in as a break-glass account and set the policy to **Report-only** under Conditional Access, then reconcile with Terraform.

### 3.6 PIM

Make `Cloud-Admins` eligible for `Owner` on `RG-Prod-App`. Then set the role's activation rules: maximum 4 hours, approval required, an approver named, MFA and a justification.

**What happened.** The `azure` apply accepted both PIM resources. Read back from Azure with the CLI (before and after the rebuild):

| Setting | Value found |
|---|---|
| Eligible assignment | `Owner` on `RG-Prod-App`, principal type **Group** (`Cloud-Admins`), one year |
| Maximum activation | 4 hours (`PT4H`) |
| Approval | Required. One approver: the deploy account's object ID |
| On activation | MFA and justification required |

**Activation test (28/11/2026), as `test.admin`, a plain user in `Cloud-Admins` with no other role:**

| Step | Result |
|---|---|
| Request `Owner` on `RG-Prod-App` in PIM (Azure resources tab) | Request made. Group eligibility works: a member of the eligible group could activate |
| Approval | Approved by the deploy account. PIM emailed "The request from Test Admin to activate the Owner role in the RG-Prod-App resourcegroup has been approved" |
| Role in Azure | Active assignment read back with the CLI: `Owner`, member type **Group**, start 15:11:27Z, end 19:11:23Z. That is 4 hours, the policy maximum |
| Use the role | **Worked.** With the activation live, `test.admin` created a `Reader` role assignment on `RG-Prod-App` (created 15:14:14Z, `updatedBy` is the test user), then deleted it. The same action was denied for `Cloud-Engineers` |
| Role gone after deactivation | **Observed.** After clicking Deactivate in PIM and signing in again, `az login` as `test.admin` reported **"No subscriptions found"**. A direct call to read `RG-Prod-App` then returned **"Subscription ... not found"**, not a 403: Azure hides a subscription from a caller with no role in it |
| Role gone at the natural 4-hour end | **Not observed.** The timer end (19:11Z) was bypassed by deactivating early |

**Audit trail in the Activity Log (UTC):** request 15:09:49, approval requested 15:09:57, approved 15:11:23, completed 15:11:33, deactivation requested 15:24:33, completed 15:24:43. The role assignment itself is written and removed by the PIM service (15:11:27 and 15:24:37), not by the user ([Figure 40](evidence/40-portal-activity-log-pim-events.png)).

![Eligible assignment as seen by a Cloud-Admins member](evidence/23-pim-eligible-owner-rg-prod-app.png)

*Figure 3.6a. PIM, Azure resources, Eligible: `Owner` on `RG-Prod-App`, membership Group. Shows group eligibility works for a member. It does not show the approval or MFA settings.*

![PIM activation panel with a reason and 4 hours](evidence/24-pim-activate-panel-reason-4h.png)

*Figure 3.6b. Activation panel: a reason is required and the duration slider tops out at 4 hours.*

![Active assignment in PIM](evidence/31-pim-active-assignment-owner.png)

*Figure 3.6c. After approval: `Owner` on `RG-Prod-App`, State Activated, ending at 3:11:23 AM, four hours after the start. The other steps (pending, approval email, approve page, deactivation) are in the [evidence index](evidence/README.md#5-pim-activation-test).*

Open points:

- The requester was a different user from the approver, so **whether PIM lets an approver approve their own request was never tested**.
- The user chose the full 4 hours, so the expiry check was replaced by an early deactivation. That tests that access is removed, but not the timer.
- The deploy account holds `Owner` on the subscription, so activating `Owner` as that account proves nothing. The test used a plain user.
- The test user registered Microsoft Authenticator on a phone because PIM requires MFA at activation ([Figures 45 to 47](evidence/README.md#7-authenticator-registration-for-the-pim-test-user)).

### 3.7 Access reviews

Neither `azurerm` nor `azuread` has a resource for access reviews, so the decision was a manual setup in the portal (Entra admin center, Identity governance, Access reviews; scope the three groups, quarterly, remove access if reviewers do not respond; P2 needed). The notes are in `entra/access-reviews.tf`.

**What happened.** **The review was never created.** This is the one planned part of the design that was not built, so "reviewed every quarter" is a design intent here, not a tested control. It would also have to be deleted by hand at teardown, because it is not in Terraform state.

## 4. Test

The point of this project is that access is **denied** where it should be. Test each of these as a separate low-privilege account:

| Test | Expected result |
|---|---|
| Engineer tries to create a role assignment | Denied |
| Auditor tries to change a resource | Denied |
| Admin tries to use `Owner` without activating PIM | Denied |
| Admin activates `Owner` through PIM, then waits 4 hours | Role is gone |
| User signs in without MFA | Blocked |
| Sign-in with a legacy protocol | Blocked |
| Any other identity reads a Key Vault secret | Denied |
| A role assignment is created | Activity Log alert fires |

**Use a separate low-privilege account.** The account that runs Terraform holds `Owner` on the subscription and is a Global Administrator, so it is never denied. Test as a plain user whose only access is the group. Do not use the break-glass accounts: they must stay unused, they are excluded from every Conditional Access policy, and they hold admin roles.

The test users were created with `az ad user create` and added to one group each. To keep your own `az` login, sign in to an isolated profile with `$env:AZURE_CONFIG_DIR`, and remove the variable when done. Setting a password with `az ad user update` marks it as expired at first sign-in unless you pass `--force-change-password-next-sign-in false`. Delete the test users afterwards: `terraform destroy` does not remove them.

**What happened.**

| Test | Result |
|---|---|
| Engineer tries to create a role assignment | **Denied** (28/11/2026). `AuthorizationFailed`: the client has no authorization to perform `Microsoft.Authorization/roleAssignments/write` over `RG-Prod-App`. See Figure 13 below |
| Engineer creates and deletes a virtual network in `RG-Dev` | **Allowed**, as `Contributor` should |
| Any other identity reads a Key Vault secret | **Denied** (28/11/2026). `az keyvault secret list` as `test.engineer` returned `Forbidden`, inner error `ForbiddenByRbac`, `Assignment: (not found)`. See Figure 14 below. This only shows another identity is refused. It does not show that `id-app-prod` can read: that needs a real call as the managed identity, which was not run |
| Auditor tries to change a resource | **Denied** (29/11/2026, as `test.auditor` in `Auditors` only, isolated profile). Read worked: `az group list` returned all five resource groups and `az resource list -g RG-Prod-Security` listed the vault, action group and alert rules. Writes failed: `AuthorizationFailed` on `Microsoft.Network/virtualNetworks/write` and on `Microsoft.Authorization/roleAssignments/write`. `az keyvault secret list` returned `Forbidden` / `ForbiddenByRbac`. A subscription-wide `Reader` also sees `RG-TFState`, so the state storage account is visible to auditors (but not its data). No screenshots were taken |
| Admin uses `Owner` without PIM activation | **Denied** (28/11/2026). With no active role a `Cloud-Admins` member sees no subscription ("No subscriptions found", then "Subscription ... not found"). Section 3.6 and Figure 36 below |
| PIM activation expires after 4 hours | **Not observed.** Deactivated early instead (section 3.6) |
| Sign-in without MFA | **Observed with CA01 enforced** (29/11/2026): an Authenticator approval was required and the log shows CA01 Success; password-only CLI sessions failed with `AADSTS50076`. Not tested: a user with no MFA being blocked outright (section 3.5) |
| Sign-in with a legacy protocol | **Not tested.** CA02 never applied and was never enforced |
| A role assignment is created | **Alert fires** (observed), one email per change after the status filter was added (section 3.4) |

![Engineer denied when creating a role assignment](evidence/13-engineer-denied-role-assignment.png)

*Figure 13. As `test.engineer`, a member of `Cloud-Engineers` only: creating a virtual network in `RG-Dev` works, creating a role assignment on `RG-Prod-App` fails with `AuthorizationFailed`. Shows `Contributor` can build but not grant.*

![Engineer denied reading the Key Vault](evidence/14-engineer-denied-key-vault.png)

*Figure 14. `az keyvault secret list` as `test.engineer` returns `Forbidden`, inner error `ForbiddenByRbac`. Shows another identity is refused by the vault.*

![Test admin with no active role: subscription not found](evidence/36-test-admin-subscription-not-found.png)

*Figure 36. After deactivating the PIM role, a call as `test.admin` returns "Subscription ... not found". The earlier `az rest` error in the same screenshot is only an empty `$sub`, not a permission result.*

All 65 screenshots, with captions, are in the [evidence index](evidence/README.md).

## 5. Destroy, and rebuild from empty

Destroy `azure` first, then `entra`, then `bootstrap`: the roots that use the state storage go before the storage itself. Remove anything Terraform did not create (see [Cost and teardown](cost-and-teardown.md)).

```bash
cd azure && terraform plan -destroy -out=destroy-plan && terraform apply destroy-plan
cd ../entra && terraform plan -destroy -out=destroy-plan && terraform apply destroy-plan
# remove the three prevent_destroy blocks in bootstrap/main.tf (no apply needed), then:
cd ../bootstrap && terraform plan -destroy -out=destroy-plan && terraform apply destroy-plan
# put the blocks back before rebuilding
```

Preview each destroy and check the count against what was added.

**What happened (29/11/2026).**

| Step | Result |
|---|---|
| Before | Five resource groups plus `NetworkWatcherRG` ([Figure 59](evidence/59-resource-groups-before-teardown.png)). Cost evidence captured first ([cost doc](cost-and-teardown.md)) |
| `azure` | 15 to destroy, **15 destroyed, 0 errors** ([Figure 60](evidence/60-teardown-azure-15-destroyed.png)). The PIM resources destroyed without problems |
| `entra` | 6 to destroy, **6 destroyed, 0 errors** ([Figure 62](evidence/62-teardown-entra-6-destroyed.png)), including the enforced CA01. Policy list empty afterwards ([Figure 61](evidence/61-entra-verification-query-error.png)) |
| `bootstrap` | 6 to destroy (budget, resource group, storage account, container, role assignment, random suffix), **6 destroyed, 0 errors**. A copy of the state was saved first |
| After | Only `NetworkWatcherRG` and its two Network Watchers; no groups, policies, budgets or group role assignments. Two soft-deleted vaults remain: this project's (purge date 2026-12-06, purge protection on) and an earlier project's |
| Left on purpose | The break-glass accounts and their roles, which are not in Terraform |

**Rebuild:** `bootstrap` 6 added, `entra` 6 added, `azure` 15 added, with no errors, about 7 minutes between the first and last rebuild apply. Checked from the CLI against the first build: same resource groups, groups, report-only policies, role assignments, an eligible `Owner` with approval, MFA, justification and a 4-hour limit, a vault with RBAC and purge protection, two alerts and the budget. What changes on a rebuild: the state storage name, the vault name and the group object IDs. Because everything that had been fixed by hand during the first build was already in the code, the rebuild ran clean.

**Final teardown (29/11/2026, after the repository was published):** the rebuilt environment was destroyed in the same order. `azure` 15 destroyed, `entra` 6 destroyed, `bootstrap` 6 destroyed, no errors. Afterwards only `NetworkWatcherRG` and its two Network Watchers remain, with no groups, policies, budgets or group role assignments, and three soft-deleted vaults (two of this project's, purge date 2026-12-06, and one from an earlier project). The break-glass accounts were left in place.

**Not repeated after the rebuild:** the denied-access tests, and most portal screenshots. Two portal views were taken ([Figure 64](evidence/64-rebuild-portal-resource-list.png), [Figure 65](evidence/65-rebuild-alert-rule-delete.png)).

---

<!-- docs-nav:start -->
**[← Previous: Architecture](architecture.md) | [Docs index](README.md) | [Next: Implementation log →](implementation-log.md)**
<!-- docs-nav:end -->
