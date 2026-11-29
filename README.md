# Azure Identity & Access: least-privilege RBAC with Entra ID, PIM and Terraform

This is a learning project. It designs and builds a least-privilege access setup for an Azure subscription using Microsoft Entra ID groups, Azure RBAC, Privileged Identity Management (PIM), Conditional Access and Key Vault, all defined in Terraform.

> [!NOTE]
> This is a personal learning project. It is not official Microsoft guidance. **Final status, 29/11/2026:** everything was built, tested, destroyed and rebuilt from empty, and the rebuilt environment was destroyed again once the repository was published, so **nothing from the project is running now**. Every result below is labelled *observed* or *measured*, with a screenshot where one exists, and the things that were **not** done are listed under [Known gaps](#known-gaps). Screenshots are in [`docs/evidence/`](docs/evidence/README.md), with sensitive values covered by grey boxes.

<img src="docs/architecture/identity-and-access.png" alt="Identity and access architecture: Entra ID groups mapped to RBAC scopes, with PIM for admin access" style="border: 1px solid #d0d7de; border-radius: 6px;">

*The design diagram. Editable source: [`docs/architecture/architecture.drawio`](docs/architecture/architecture.drawio). It shows the intended design, not the as-built state. Two things in it do not hold for what was built: "Nobody has standing Owner" is not true of the deploy account (see [Limitations](#limitations)), and the access review and the 7pm auto-shutdown were never exercised (see [Known gaps](#known-gaps)).*

## Summary

- **Goal:** replace standing `Owner` access with group-based, time-bound access, and learn identity governance on the way.
- **Approach:** three Entra groups mapped to RBAC roles on three resource groups, `Owner` made eligible through PIM (4 hours, approval, MFA), Conditional Access on sign-ins, a managed identity with the only read access to a Key Vault, an alert on role changes, and a budget. Everything is defined in Terraform in three roots and applied by hand.
- **The rule:** nobody who works in the environment holds standing `Owner`. Access comes from group membership, and admin access is temporary and approved. The one exception is the account that runs Terraform, which must be privileged to build it.

## Status

| Part | State |
|---|---|
| Architecture diagram and documentation | **Done.** Diagram, five articles, and 65 redacted screenshots with an index |
| Terraform `bootstrap` (state storage, budget) | **Done.** Applied twice (the build and the rebuild). The build needed one fix |
| Entra groups and RBAC | **Done.** Applied twice. Denial tests passed for engineers and auditors |
| Key Vault and managed identity | **Done.** A non-authorised identity is denied. The managed identity actually reading a secret was not tested |
| Activity Log alert | **Done.** One alert per role change, write and delete |
| Dev 7pm auto-shutdown | Code only. Never exercised, because no VM was created |
| Conditional Access | CA01 was enforced once and observed. After the rebuild all three policies are back in report-only. CA02 and CA03 were never enforced |
| PIM eligible `Owner`, 4 hours, approval | **Done.** Request, approval, use and early deactivation observed. The natural 4-hour expiry was not |
| Access reviews | **Not done.** Manual in the portal, no Terraform resource exists |
| Access tests (denied where it should be) | **Done.** See [Results](#6-results) |
| Teardown and re-creation | **Done.** Destroyed, rebuilt, and destroyed again at the end, with no errors |
| Measured cost | Partial. Under one cent for this project. No final figure after the rebuild |

What was found along the way is in the [implementation log](docs/implementation-log.md).

## 1. Learning goals

- Map Entra ID groups to least-privilege Azure RBAC roles at the right scope.
- Remove standing admin access with PIM: eligible, time-bound, approved.
- Protect sign-ins with Conditional Access without locking anyone out.
- Let an app read secrets with a managed identity and Key Vault RBAC, with no passwords in code.
- Detect role changes with the Activity Log, and remove stale access with access reviews.
- Define all of it in Terraform and destroy and recreate it cleanly.

## 2. What this deploys

| Resource | Purpose | Note |
|---|---|---|
| Entra groups `Cloud-Admins`, `Cloud-Engineers`, `Auditors` | Who gets access | The deploy account is the explicit owner of each |
| Conditional Access policies CA01 to CA03 | MFA for all, block legacy authentication, compliant device for admins | Needs Entra ID P1. Each has its own state variable. Break-glass accounts are excluded |
| RBAC assignments | `Contributor` for engineers, `Reader` for auditors | On `RG-Prod-App`, `RG-Dev` and the subscription. Driven by one map in `azure/rbac.tf` |
| PIM eligible assignment | `Owner` on `RG-Prod-App` for `Cloud-Admins`: 4 hours, approval, MFA, justification | Needs Entra ID P2 |
| User-assigned managed identity `id-app-prod` | The app's own identity | |
| Key Vault in `RG-Prod-Security` | RBAC authorization, purge protection, 7-day soft delete | Only `id-app-prod` gets `Secrets User`. No secrets in Terraform |
| `RG-Dev` with 7pm auto-shutdown | Cheap dev workloads | A per-VM schedule, created only for VM IDs you list. No VM exists, so never exercised |
| Activity Log alerts | Fire on role assignment writes and deletes | Filtered on status `Succeeded`, so one email per change |
| Budget `budget-identity-lab` | Email alerts at 50%, 80% and 100% of actual and 100% of forecast | In `bootstrap`, so it survives a lab teardown. Covers the whole subscription |
| Remote state | Blob storage with Entra-only access, versioning and soft delete | Created by `bootstrap`, which keeps local state |
| Access review | Quarterly removal of stale access | **Not built.** Manual in the portal |

For a full explanation, see [Architecture](docs/architecture.md).

### Limitations

- **Time-limited trials.** The Azure free-trial credit expired on **2 Dec 2026** (portal banner on 29/11/2026) and the Entra ID P2 trial ends **8 Dec 2026**. After those dates, applying or destroying may not work, PIM stops working and eligible assignments are deleted, and Conditional Access policies become read-only. See [Cost and teardown](docs/cost-and-teardown.md).
- **The deploy account has standing power.** It holds `Owner` on the subscription and is a Global Administrator, because Terraform has to create role assignments, groups and policies. It is also an external (guest) user, which is why some tenant tasks needed the break-glass accounts. This is the exception to "no standing Owner", and it means that account can never be used to test a denial.
- **Break-glass accounts sign in with a password only.** Neither asked for MFA when tested, and no MFA method is registered. Microsoft documents that mandatory MFA applies to them too, with gradual enforcement, and recommends a passkey (FIDO2) for emergency accounts. Not done here. Re-test after enforcement reaches the tenant.
- **Conditional Access.** CA03 (compliant device for admins) would have blocked the admin test user, because no device in the tenant is compliant, so it stays report-only. CA02 never applied. Enforcing MFA broke password-only CLI sessions until an interactive `az login`.
- **Licences.** Conditional Access, PIM and access reviews need Entra ID P1 or P2. A free tenant cannot do them.
- **Access reviews.** No Terraform resource exists in `azurerm` or `azuread`. The review was meant to be set up by hand in the portal and was not.
- **One environment.** A single subscription, with no separate staging.
- **No user lifecycle.** Creating and removing users is out of scope. The break-glass accounts and the test users were created with `az` and are not in Terraform, so `terraform destroy` does not remove them.
- **The budget measures the whole subscription,** including earlier projects. It was already over its limit on day one for that reason.
- **Local bootstrap state.** The state of the state storage is a local file, backed up by hand outside the project. See the decision in the [implementation log](docs/implementation-log.md#bootstrap-state).
- **CI ran once.** On the first push, `.github/workflows/terraform.yml` passed: `fmt`, `validate` and `tflint` in all three roots, and checkov in soft-fail mode. Checkov's findings were not reviewed, and nothing else has been run through CI.

### Cost

- **Measured:** under $0.01 for this project (about $0.0000652 for 28 Nov), from the cost analysis export and screenshot. There is no VM, so no compute cost. See [Cost and teardown](docs/cost-and-teardown.md).
- **Not this project's:** the subscription had used about $67.60 of its $200 free credit, from earlier projects.

## 3. Prerequisites

- An Azure subscription and an Entra ID tenant with **P2** (a free trial works, and has an end date)
- [Terraform](https://developer.hashicorp.com/terraform/install) and the Azure CLI
- Rights to create groups, Conditional Access policies and role assignments in your tenant
- Two break-glass accounts, excluded from Conditional Access, with long random passwords stored offline
- A way to complete MFA from the command line: after CA01 is enforced, use `az login --use-device-code`

## 4. Build order

1. Bootstrap: Terraform state storage and the budget
2. Entra: groups and Conditional Access (report-only)
3. Azure: resource groups, RBAC, Key Vault, managed identity, alerts, PIM
4. Tests, with separate low-privilege test users
5. Optionally enforce CA01
6. Access reviews (manual)

The commands for each step, and what happened when they were run, are in [Deploy, redeploy, and destroy](docs/deploy.md).

> [!WARNING]
> A bad Conditional Access policy can lock everyone out of the tenant. Start in report-only mode, keep break-glass accounts that you have tested, and know how to roll back before enforcing.

## 5. Design decisions at a glance

| Choice | Reason |
|---|---|
| Roles go to groups, not users | One membership change grants or removes access |
| `Owner` is PIM-eligible, 4 hours, approval | No standing admin access for people in the groups |
| `Contributor` for engineers | They can build but cannot grant access |
| Key Vault uses RBAC, not access policies | One permission model, and changes show in the Activity Log |
| Managed identity reads the vault | No secrets in code |
| Conditional Access starts in report-only, one state variable per policy | Avoids a lockout, and lets CA01 be enforced without CA03 |
| Three Terraform roots: `bootstrap`, `entra`, `azure` | Tenant-level changes have a different risk and lifecycle from subscription resources |
| Remote state with Entra-only access | No storage keys to leak |
| Budget in `bootstrap`, not `azure` | It must outlive the lab it guards |
| Access reviews in the portal | No Terraform resource exists |
| Test as separate low-privilege users, never as the deploy account | The deploy account holds `Owner` and can never be denied |

The reasoning behind each is in [Architecture](docs/architecture.md#5-design-decisions).

## 6. Results

Each row is labelled **observed** (seen happening) or **measured** (a number from Azure). Screenshots are linked where they exist; the [evidence index](docs/evidence/README.md) lists all of them.

| Check | Result |
|---|---|
| `bootstrap` apply | **Observed:** failed first on a key-based-auth 403, fixed in code, then applied (see [troubleshooting 14](docs/troubleshooting.md#14-creating-the-state-storage-fails-with-key-based-authentication-is-not-permitted)) |
| `entra` apply | **Observed:** 6 added (3 groups, 3 report-only policies) |
| `azure` apply | **Observed:** 15 added, 0 changed, 0 destroyed. A missing group lookup for `Cloud-Admins` was caught at plan time and fixed |
| Engineer tries to create a role assignment | **Observed:** denied. `test.engineer` (member of `Cloud-Engineers` only) got `AuthorizationFailed` on `Microsoft.Authorization/roleAssignments/write` over `RG-Prod-App`. The same user created and deleted a virtual network in `RG-Dev`. [Screenshot](docs/evidence/13-engineer-denied-role-assignment.png). Trying it as the deploy account would not be denied, because that account holds `Owner` |
| Auditor tries to change a resource | **Observed:** denied. `test.auditor` (member of `Auditors` only) could list all five resource groups and the resources in `RG-Prod-Security`, but creating a virtual network in `RG-Dev` failed with `AuthorizationFailed` on `Microsoft.Network/virtualNetworks/write`, creating a role assignment failed on `Microsoft.Authorization/roleAssignments/write`, and listing Key Vault secrets returned `ForbiddenByRbac`. No screenshots were taken: the terminal output was recorded in the notes only |
| Admin uses `Owner` without PIM activation | **Observed:** a member of `Cloud-Admins` with no active PIM role could not see any subscription ("No subscriptions found"). With the role activated, the same user created a role assignment on `RG-Prod-App`. Screenshots: [no subscriptions](docs/evidence/34-test-admin-no-subscriptions-after-deactivation.png), [subscription not found](docs/evidence/36-test-admin-subscription-not-found.png), [login while active](docs/evidence/30-test-admin-cli-login.png) |
| PIM activation: request, approve | **Observed:** a plain user in `Cloud-Admins` requested `Owner` on `RG-Prod-App`, the approver approved it, and Azure showed an active `Owner` assignment (member type Group) for exactly 4 hours. Screenshots: [eligible](docs/evidence/23-pim-eligible-owner-rg-prod-app.png), [activate panel](docs/evidence/24-pim-activate-panel-reason-4h.png), [pending](docs/evidence/25-pim-request-pending-notification.png), [approve page](docs/evidence/27-pim-approve-requests-page.png), [approved email](docs/evidence/29-pim-approved-email.png), [active assignment](docs/evidence/31-pim-active-assignment-owner.png). The requester and approver were different people, so self-approval is untested |
| PIM activation expires after 4 hours | **Not observed.** The end time (4 hours after activation) was recorded, but the role was deactivated early, which shows access is removed but not that the timer fires |
| Sign-in without MFA | **Observed with CA01 enforced** (29/11/2026): the deploy account was asked to approve a sign-in in Authenticator ([prompt](docs/evidence/41-deploy-account-authenticator-prompt.png)) and the sign-in log lists **CA01, Success** on the Conditional Access tab ([log](docs/evidence/43-signin-log-ca01-enforced-success.png)). The Azure CLI stopped working for password-only sessions with `AADSTS50076` until an interactive `az login`: those CLI token requests show as **Interrupted / Failure** ([log](docs/evidence/52-signin-log-cli-interrupted-ca01-failure.png)). Not tested: a user with no MFA being blocked outright. CA01 was destroyed in the teardown and recreated in report-only |
| Sign-in with legacy authentication, and compliant device for admins | **Report-only only.** CA02 never applied. CA03 reported **Failure** for a `Cloud-Admins` member on a non-compliant device, so it was not enforced. Nothing was blocked by these two |
| Break-glass accounts work | **Observed:** both signed in with their rotated passwords and reached the Microsoft 365 admin center, and were not subject to CA01. Neither asked for MFA. They hold Global Administrator as **Active, permanent** ([form](docs/evidence/49-breakglass-global-admin-active-permanent.png)) |
| Another identity reads a Key Vault secret | **Observed:** denied. `test.engineer` got `Forbidden` with inner error `ForbiddenByRbac` and `Assignment: (not found)`. [Screenshot](docs/evidence/14-engineer-denied-key-vault.png). The positive case (`id-app-prod` reading a secret) was **not tested** |
| Role assignment raises an Activity Log alert | **Observed:** alert emails arrived after the `azure` apply. Each change sent two emails until `status = "Succeeded"` was added ([troubleshooting 16](docs/troubleshooting.md#16-every-role-assignment-sends-two-alert-emails)). After the fix, each role assignment write and delete produced one alert (checked twice, including the delete rule). PIM activations and deactivations also raise them. [Screenshot of the emails](docs/evidence/09-alert-emails-after-azure-apply.png) |
| Teardown, then re-creation from empty | **Observed (29/11/2026):** destroyed in the order `azure` (15), `entra` (6), `bootstrap` (6) with no errors, then rebuilt in the order `bootstrap` (6 added), `entra` (6 added), `azure` (15 added) with no errors, about 7 minutes from the first rebuild apply to the last. Checked against the first build from the CLI: same five resource groups, three groups, three report-only policies, the same role assignments, an eligible `Owner` for `Cloud-Admins` with approval, MFA, justification and a 4-hour limit, a vault with RBAC and purge protection, two alerts and the budget. Names that change: the state storage account and the vault (random suffixes) and the group object IDs. Screenshots: [before teardown](docs/evidence/59-resource-groups-before-teardown.png), [`azure` destroyed](docs/evidence/60-teardown-azure-15-destroyed.png), [`entra` destroyed](docs/evidence/62-teardown-entra-6-destroyed.png), [`bootstrap` rebuilt](docs/evidence/63-rebuild-bootstrap-6-added.png), [rebuilt resource list](docs/evidence/64-rebuild-portal-resource-list.png), [rebuilt alert rule](docs/evidence/65-rebuild-alert-rule-delete.png). **Not repeated after the rebuild:** the denied-access tests. Only those two portal views of the rebuilt state were taken. **Final teardown after publishing the repository:** `azure` 15, `entra` 6, `bootstrap` 6 destroyed, no errors. Leftovers: three soft-deleted vaults (two of this project's, purge date 2026-12-06, and one from an earlier project), `NetworkWatcherRG`, and the break-glass accounts |
| Cost of the run | **Measured (partial):** about $0.0000652 for 28 Nov (`rg-tfstate` $0.0000532, `rg-prod-security` $0.000012), under $0.01 for 28 to 29 Nov in the portal ([screenshot](docs/evidence/57-cost-analysis-28-29-nov.png), [CSV](docs/evidence/cost-analysis-28-nov-2026.csv)). No VM, so no compute cost. The budget screenshot ([figure 58](docs/evidence/58-budget-identity-lab.png)) shows $67.60 evaluated spend, which is from earlier projects. No figure was taken after the rebuild |

## Known gaps

Things this project set out to do, or could be expected to have done, and did not:

- **No access review.** It was designed and documented as a manual step, but never created. The README's "reviewed every quarter" is therefore a design intent, not a tested control.
- **The managed identity was never used to read a secret.** Only the denial for other identities was observed.
- **The 7pm auto-shutdown was never exercised.** There is no VM, so the schedule resource was created with no targets.
- **The PIM 4-hour timer was not seen firing,** and whether an approver can approve their own request is untested.
- **CA02 and CA03 were never enforced,** and no user without MFA was shown being blocked outright. After the rebuild no policy is enforced.
- **The denied-access tests were not repeated after the rebuild,** and the rebuilt environment has only two portal screenshots (the resource list and one alert rule).
- **Final cost was not measured after the rebuild.**
- **The break-glass accounts have no MFA method,** and the auditor test and the break-glass sign-ins have no screenshots in the evidence.
- **Checkov's findings were not reviewed.** The CI run passed, but checkov is set to soft-fail, so a pass says nothing about its findings.

## 7. What I learned

- **Test access with a different identity from the one that built it.** The deploy account holds `Owner` and is a Global Administrator, so my first "denied" test succeeded; only plain test users in a single group gave a meaningful denial.
- **Anything fixed by hand must end up in code, and a rebuild proves it.** The first build needed a provider setting, a missing group lookup, a status filter and per-policy Conditional Access states; the rebuild ran clean because all of them were already committed.
- **A disabled setting can break the tool that creates the resource.** Turning storage account keys off made the `azurerm` provider fail its own readiness check until `storage_use_azuread` was set, and the failed apply left a tainted resource that `prevent_destroy` then refused to replace.
- **Enforce MFA last, and prepare the way back.** Switching CA01 on immediately broke every password-only CLI session, including Terraform's, so I would test break-glass sign-ins, keep a second session open, and write the rollback before enabling it.
- **Report-only shows what would happen, but you have to know where to look.** The Conditional Access tab of a sign-in says "Not applicable" for report-only policies, the Report only tab has the answer, and the sign-in API returned an empty list for them.
- **A budget measures everything in its scope.** Mine covered the whole subscription, so earlier projects had already exceeded it; a tag filter on `project = identity-access` would measure only this project.
- **Free trials have calendars that do not match.** The Azure credit expired on 2 Dec, six days before the P2 trial, and PIM and Conditional Access stop working or become read-only when P2 ends, so I would list every end date on day one.
- **Never print a secret, and check redaction by eye.** A standalone `$pw` line printed a password that I then pasted, and an OCR-based redaction script missed several items that only a visual check caught.
- **Windows tooling has its own bugs.** `az` through PowerShell fails on parentheses and `||` in `--query` and the broker login can hang, so I filter in PowerShell and use `az login --use-device-code`.

## 8. Related resources

- [Azure RBAC documentation](https://learn.microsoft.com/en-us/azure/role-based-access-control/)
- [Privileged Identity Management documentation](https://learn.microsoft.com/en-us/entra/id-governance/privileged-identity-management/)
- [Conditional Access documentation](https://learn.microsoft.com/en-us/entra/identity/conditional-access/)
- [Plan for mandatory Microsoft Entra MFA](https://learn.microsoft.com/en-us/entra/identity/authentication/concept-mandatory-multifactor-authentication)
- [Manage emergency access accounts](https://learn.microsoft.com/en-us/entra/identity/role-based-access-control/security-emergency-access)
- [Azure Key Vault RBAC guide](https://learn.microsoft.com/en-us/azure/key-vault/general/rbac-guide)
- [Store Terraform state in Azure Storage](https://learn.microsoft.com/en-us/azure/developer/terraform/store-state-in-azure-storage)
- [Docs index](docs/README.md): Architecture, Deploy, Implementation log, Troubleshooting and Cost, in the order to read them
