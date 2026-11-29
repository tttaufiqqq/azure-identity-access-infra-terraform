# Troubleshooting

<!-- docs-nav:start -->
**[← Previous: Implementation log](implementation-log.md) | [Docs index](README.md) | [Next: Cost and teardown →](cost-and-teardown.md)**
<!-- docs-nav:end -->

This article lists problems that were hit while building and testing this project, and problems expected from the design, with how to resolve them.

> [!NOTE]
> **Entries 14 to 18 were hit** during the build (28 and 29 November 2026) and carry real error text and screenshots from [`evidence/`](evidence/README.md). **Entries 1 to 13 were written before the first apply**, from how these services are documented to behave, and none of them was hit as written (entry 12 describes a limitation that shaped a design decision, not an error). Treat them as expected problems, not confirmed ones. The rebuild on 29 November ran with no errors, because the fixes from entries 14 to 16 were already in the code. Entry 17 and 18 are about tooling and sign-in, not Terraform.

## 1. Read the error

```bash
terraform state list
terraform state show <address>
az monitor activity-log list --resource-group RG-Prod-App --offset 1h -o table
```

`terraform state show` prints a resource's last-known attributes. The Activity Log shows what Azure rejected and why.

## 2. The apply says the feature needs a licence

**Symptom:** a Conditional Access, PIM or access review call fails with a message about licensing or `Forbidden`.

**Fix:** Conditional Access needs Entra ID P1. PIM and access reviews need P2. Start a P2 trial on the tenant, wait a few minutes, and apply again.

## 3. Role assignment is forbidden

**Symptom:** apply fails with `AuthorizationFailed` on `Microsoft.Authorization/roleAssignments/write`.

**Fix:** `Contributor` cannot create role assignments. Give the identity running Terraform `Owner` or `User Access Administrator` on the subscription.

## 4. Entra groups or Conditional Access cannot be created

**Symptom:** the plan or apply fails in the `azuread` provider with `Insufficient privileges`.

**Fix:** the identity needs directory rights, such as `Groups Administrator` and `Conditional Access Administrator`. A university or work tenant may block this. Use a personal or trial tenant.

## 5. Conditional Access locks you out

**Symptom:** after enabling a policy, nobody can sign in, including you.

**Fix:** sign in with a break-glass account that is excluded from every policy, and set the policy back to report-only. To prevent it, create every policy in `enabledForReportingButNotEnforced` first, check the sign-in logs, and only then enable it.

## 6. A role assignment does not work straight after it is created

**Symptom:** a user or the managed identity gets `403` right after the assignment is created.

**Fix:** role assignments take a few minutes to take effect. Wait and retry. Sign out and in again if a user token is involved.

## 7. The app cannot read a Key Vault secret

**Symptom:** `403 Forbidden` from the vault, even though the managed identity exists.

**Fix:** with RBAC authorization on, access policies are ignored. Check that `id-app-prod` has `Key Vault Secrets User` on the vault and that the app is actually using this identity. Also check the network rules if public access is off.

## 8. Writing a secret from Terraform returns 403

**Symptom:** the vault is created, but writing a secret fails with `Forbidden`.

**Fix:** the identity running Terraform needs its own data-plane role, such as `Key Vault Secrets Officer`. Owner on the resource group does not grant it when RBAC authorization is on.

## 9. Recreating a destroyed Key Vault fails on the name

**Symptom:** `VaultAlreadyExists` or a soft-delete error after a destroy and a new apply.

**Fix:** a destroyed vault stays soft-deleted, and with purge protection on it cannot be purged until the retention period ends. Add a random suffix to the vault name, or use a different name for each lab.

## 10. `terraform destroy` fails on the vault

**Symptom:** destroy fails or hangs on the Key Vault.

**Fix:** purge protection blocks permanent deletion by design. For a lab, set a short soft-delete retention. For a real vault, leave it.

## 11. PIM activation does not stay active, or the eligible assignment is missing

**Symptom:** the member does not see the role in PIM, or the role disappears at once.

**Fix:** check the eligible assignment exists for the **group**, at the right scope. Check the role setting: the maximum activation duration must be 4 hours or more, and an approver must be set, or approval requests have nowhere to go.

## 12. Access reviews cannot be created from Terraform

**Symptom:** no resource in the `azurerm` or `azuread` provider creates the review you want.

**Fix:** use a Microsoft Graph provider if it supports the review type, or create the review in the portal and document the settings and a screenshot. Record which one you chose in the [implementation log](implementation-log.md).

## 13. The Activity Log alert never fires

**Symptom:** a role assignment is made, but no alert arrives.

**Fix:** check the alert's condition, the operation name (`Microsoft.Authorization/roleAssignments/write`), the scope, and that the action group has a verified receiver. Alerts can take a few minutes.

## 14. Creating the state storage fails with "Key based authentication is not permitted"

**Status: Hit** (28/11/2026, `bootstrap` apply).

**Symptom:** the storage account is created, then apply fails:

```
Error: waiting for the Data Plane for Storage Account ... to become available:
waiting for the Blob Service to become available: polling failed: executing request:
unexpected status 403 (403 Key based authentication is not permitted on this storage account.)
with KeyBasedAuthenticationNotPermitted
```

**Cause:** the storage account has `shared_access_key_enabled = false`, but by default the `azurerm` provider checks that the blob service is ready using the account keys.

**Fix:**

1. Add `storage_use_azuread = true` to the `provider "azurerm"` block in `bootstrap/main.tf`. This follows [HashiCorp's support article](https://support.hashicorp.com/hc/en-us/articles/45003387871507-Error-unexpected-status-403-403-Key-based-authentication-is-not-permitted-on-this-storage-account).
2. The failed apply leaves the account in state as **tainted**, and `terraform plan` then wants to replace it. With `prevent_destroy` set, that plan errors with `Instance cannot be destroyed`. The account was created correctly, so tell Terraform to trust it: `terraform untaint azurerm_storage_account.tfstate`.
3. Run `terraform plan` again. It showed only the blob settings (versioning, 30-day retention) being applied in place, plus the container and role assignment that the failed run never reached.

**Result:** the next apply completed, and `terraform init` in `entra` worked against the remote backend with keys off.

![bootstrap apply failing with a 403 on key-based authentication](evidence/07-bootstrap-apply-403-error.png)

*The first apply failing. The budget and resource group were created before the error.*

![bootstrap apply complete](evidence/08-bootstrap-apply-complete.png)

*The second apply: 2 added, 1 changed, 0 destroyed.*

## 15. Terraform-created groups show my account in them

**Status: Hit** (28/11/2026, after the `entra` apply).

**Symptom:** the portal shows your name against `Cloud-Admins`, `Cloud-Engineers` and `Auditors`, which looks as if you are a member of every group.

**Cause:** you are the **owner**, not a member. The `az` listing showed members empty and the deploy account (its display name) as owner of all three. The `azuread` provider adds the account that creates a group as its owner when `owners` is not set. That is the likely cause, inferred from the listing and not read from the provider docs.

```bash
az ad group member list --group Cloud-Admins --query "[].displayName" -o tsv   # empty
az ad group owner list  --group Cloud-Admins --query "[].displayName" -o tsv   # your name
```

**What it means:** an owner can add and remove members but gets no Azure access from owning a group. Roles come only from membership, so nobody has `Contributor`, `Reader` or PIM eligibility until they are added as a member.

**Fix:** none needed. The owner is now set explicitly in `entra/groups.tf` (`owners = [data.azuread_client_config.current.object_id]`), so the code shows who owns each group. `terraform plan` reported **No changes**, which confirms the explicit value matches what Azure already had. See the decision in the [implementation log](implementation-log.md).

![Adding a member to Cloud-Engineers in the portal](evidence/10-entra-add-member-cloud-engineers.png)

*Adding the deploy account as a member in the portal worked because it owns the group and is a Global Administrator. That is a directory permission, not Azure RBAC.*

![The three groups in Entra](evidence/15-entra-groups-list.png)

*The three groups created by Terraform.*

## 16. Every role assignment sends two alert emails

**Status: Hit** (28/11/2026, after the `azure` apply).

**Symptom:** a flood of `Fired:Sev4 Azure Monitor Alert alert-role-assignment-write` emails after the apply, two per role assignment.

**Cause:** the alert is working. Each role assignment write logs a **Started** and a **Succeeded** event, and the alert matched both because its criteria had no status filter. The Activity Log showed both events for each assignment ID (for example `929c19a8-...` at 13:37:45 and 13:37:49 UTC).

**Fix:** `status = "Succeeded"` in the `criteria` block in `azure/monitoring.tf`. Applied (0 added, 2 changed). Azure shows `status = Succeeded` in both rules' conditions.

**Result:** after the fix, one role assignment write (Started 14:16:08, Succeeded 14:16:11 UTC) produced **one** fired alert (14:23:56 UTC), about 7 minutes later. Before the fix the same pair produced two. This is one observation.

**Second check, after the PIM test (UTC, 28/11/2026):** every Succeeded role-assignment event produced exactly one alert, about 4 minutes later.

| Event | Time | Alert |
|---|---|---|
| `roleAssignments/write`, by the PIM service (the activation) | 15:11:27 | write, fired 15:18:56 |
| `roleAssignments/write`, `test.admin` creates a Reader | 15:14:17 | write, fired 15:18:56 |
| `roleAssignments/delete`, `test.admin` deletes it | 15:14:31 | delete, fired 15:18:56 |
| `roleAssignments/delete`, by the PIM service (the deactivation) | 15:24:37 | delete, not yet seen when checked at 15:29 |

So the delete rule works, and the status filter gives one alert per change. Expect noise from PIM: every activation raises a write alert and every deactivation a delete alert, because PIM creates and removes a real role assignment. For this project that is useful, since an admin activating `Owner` is exactly what you want to hear about.

**Also seen:**
- The emails arrived several minutes after the events (about 6 minutes for the three group assignments). Activity Log alerts are not instant (see [troubleshooting 13](#13-the-activity-log-alert-never-fires)).
- **An alert also fired for the storage role assignment made by `bootstrap`. Cause not found.** Evidence gathered (all UTC, 28/11/2026):

  | Time | Event |
  |---|---|
  | 13:06:11 and 13:06:15 | `bootstrap` creates the role assignment `f6cf87c4-...` (Started, Succeeded) |
  | 13:37:46 to 13:37:50 | The two alert rules are created (Succeeded) |
  | 13:38:56 and 13:38:57 | Two alerts fire, both targeting `f6cf87c4-...` |
  | 13:43:57 to 13:44:03 | Alerts fire for the three group assignments made at 13:37:44 to 13:37:49 |

  The Activity Log has no new event on `f6cf87c4-...` after 13:06, so the alert fired on the old events, about 32 minutes late and about a minute after the rule existed. Two alerts match the Started and Succeeded pair. The alerts carry no event detail, so I could not read which event triggered them.

  What I could not establish: whether this is delayed delivery of the 13:06 events, or a new rule picking up recent history. A search found only historical Azure Monitor latency incidents, and Microsoft's documentation says activity logs are available in 3 to 20 minutes, so 32 minutes is longer than normal. My general understanding, not verified, is that activity log alerts do not replay history. It is harmless here, so it is left open. If it matters, compare the event's timestamp with its ingestion time, or open a support case.
- `You're now in the rolechg action group` is Azure telling the email receiver it was added to the action group. `PIM: Cloud-Admins has the Owner role` is PIM's notice about the new eligible assignment. Neither is an error.

**Evidence:** these emails also count as the test "a role assignment raises an Activity Log alert", which is now **observed**.

![Alert emails after the azure apply](evidence/09-alert-emails-after-azure-apply.png)

*Two alert emails per role assignment, before the status filter was added.*

![Portal Activity log with PIM and alert events](evidence/40-portal-activity-log-pim-events.png)

*The portal Activity log during the PIM test: approval, alert activations and the test users' operations.*

## 17. az and PowerShell 5.1 quirks on Windows

**Status: Hit** (28/11/2026, during the access tests).

Five small problems that cost time. None is a Terraform or Azure bug.

| Symptom | Cause | Fix |
|---|---|---|
| `The syntax of the command is incorrect` from `az ad user create` | The placeholder `<long-random-password>` has `<` and `>`, which the Windows command line treats as redirection (my best guess; the message is vague) | Use a real value with no special characters, from a variable |
| `... was unexpected at this time` from `az ... --query "[?starts_with(...)]..."` | `az` on Windows is a `.cmd` wrapper; PowerShell strips the quotes and the parentheses confuse it | Fetch with `-o json`, then filter in PowerShell |
| Piped `ConvertFrom-Json` gives one blob and empty columns | In Windows PowerShell 5.1 an array piped from `ConvertFrom-Json` arrives as a single object | Wrap it: `(az ... \| ConvertFrom-Json) \| Where-Object ...` (or use PowerShell 7) |
| `AADSTS50055: The password is expired` at first sign-in | `az ad user update --password` marks the password "change at next sign-in" | Add `--force-change-password-next-sign-in false` |
| The same old error repeats, with the same trace ID | A leftover `AZURE_CONFIG_DIR` profile folder held a stale error | Delete the profile folder and sign in again |

![az query failing with parentheses](evidence/38-az-query-parentheses-error.png)

*The `--query` with parentheses failing.*

![ConvertFrom-Json quirk](evidence/39-powershell-convertfrom-json-quirk.png)

*The piped `ConvertFrom-Json` result in PowerShell 5.1: empty timestamp, `op` holding a whole array.*

A third instance of the `--query` problem: a check with `||` and parentheses on `az ad group list` failed the same way during the teardown ([Figure 61](evidence/61-entra-verification-query-error.png)).

Related mistake: typing `$pw` on its own line prints the generated password, and pasting the terminal shares it. Use `$pw | Set-Clipboard` and never print it ([figure](evidence/11-password-printed-in-terminal.png), password boxed).

## 18. After enforcing MFA, the CLI and Terraform stop working

**Status: Hit** (29/11/2026, after CA01 was enabled).

**Symptom:** `az` and `terraform` calls fail with:

```
AADSTS50076: Due to a configuration change made by your administrator, or because you moved to a new location, you must use multi-factor authentication to access '...'
```

It appeared for Microsoft Graph, Azure Resource Manager and Azure Storage. The storage one matters: Terraform reads its remote state with a storage token, so even `terraform state list` fails. A plain `az login` then showed "Select the account you want to log in with" and hung after the account was chosen.

**Cause:** CA01 requires MFA, and a session signed in with a password only cannot refresh its tokens without it. The sign-in log shows these CLI requests as **Interrupted** with Conditional Access **Failure** ([Figure 52](evidence/52-signin-log-cli-interrupted-ca01-failure.png)). Why the Windows account-broker login hung was not established.

**Fix:**

```powershell
az logout
az login --tenant "<tenant id>" --use-device-code
```

Open the printed `login.microsoft.com/device` page in a browser, enter the code, and approve the Authenticator prompt (number matching). After that `az` and Terraform work again ([Figures 53 to 56](evidence/README.md#getting-the-cli-working-again-under-ca01)). Turning the broker off with `az config set core.enable_broker_on_windows=false` was suggested as an alternative but not tried.

**Prevention:** before enforcing MFA, keep a second signed-in session, test the break-glass sign-ins, and have the rollback ready. Expect every later Terraform session to need an interactive MFA login.

---

<!-- docs-nav:start -->
**[← Previous: Implementation log](implementation-log.md) | [Docs index](README.md) | [Next: Cost and teardown →](cost-and-teardown.md)**
<!-- docs-nav:end -->
