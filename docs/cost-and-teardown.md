# Cost and teardown

<!-- docs-nav:start -->
**[← Previous: Troubleshooting](troubleshooting.md) | [Docs index](README.md)**
<!-- docs-nav:end -->

This article says what the project cost, lists the licences and dates it depends on, and shows how to leave nothing running.

> [!NOTE]
> **The estimate table below is the design estimate. Section 1.1 has the measured cost**, which is partial: under one cent for about a day after the first deploy, and no figure was taken after the rebuild. The teardown in section 3 was run and its results are recorded there.

## 1. Estimated cost

Most of this project is configuration, not compute, so the main costs are licences and anything in the app and dev resource groups. No VM was created, so the VM row never applied.

| Item | Cost | Notes |
|---|---|---|
| Entra ID groups, RBAC, managed identity | Free | |
| Conditional Access | Needs Entra ID P1 | Included in P1 and P2 |
| PIM and access reviews | Needs Entra ID P2 | A free trial is available |
| Key Vault | Very low | Billed per operation |
| Activity Log alert | Very low | |
| VMs in `RG-Prod-App` and `RG-Dev` | The only real cost | Use the smallest size. Dev shuts down at 7pm |

### 1.1 Cost analysis showed (partial, 29/11/2026)

![Cost analysis for 28 to 29 Nov, grouped by resource group](evidence/57-cost-analysis-28-29-nov.png)

*Figure 57. Cost Management, Cost analysis, subscription scope, 28 to 29 Nov 2026, grouped by resource group: actual cost under $0.01. Storage and Key Vault are the only non-zero services; `rg-tfstate` and `rg-prod-security` are the only groups with cost.*

**Measured** (export: [`evidence/cost-analysis-28-nov-2026.csv`](evidence/cost-analysis-28-nov-2026.csv)):

| Date | Resource group | Cost (USD) |
|---|---|---|
| 2026-11-28 | `rg-tfstate` | 0.0000532 |
| 2026-11-28 | `rg-prod-security` | 0.000012 |
| | **Total** | **0.0000652** |

What this does and does not show:

- It covers about one day after the deploy, and 29 Nov was not in the data yet (cost data lags 8 to 24 hours).
- No VM exists in this project, so no compute cost was expected. `RG-Prod-App` and `RG-Dev` show no cost.
- The screenshot's own forecast ($5.20) is Azure's projection from a very small number of data points. It is not a measured cost and I have not verified how it was computed.
- The screenshot shows "Budget: None" for this view. The budget (`budget-identity-lab`) does exist (`az consumption budget list`), so check **Cost Management, Budgets** rather than relying on this panel.
- The portal also showed $132.40 of the $200 free credit remaining, so about $67.60 has been used on the subscription so far. This project's cost is a tiny part of that, so most of it came from something else (likely the earlier lab). A "this month" view grouped by resource group would show where.
- **No final measurement was taken after the rebuild**, so the cost of the whole run (build, tests, teardown, rebuild) is not measured. Given what was running (one storage account, one vault, two alert rules, an identity, a budget), it is expected to stay far below a cent per day, but that is an expectation, not a measurement.

## 2. How to check your own cost

- Portal: **Cost Management**, then **Cost analysis**, filtered by the resource groups.
- Tag every resource (for example `project = identity-access`) so you can filter by tag.
- The budget is in Terraform (`bootstrap/budget.tf`), so it exists before any VM does. See section 2.1.

### 2.1 Budget

| Setting | Value | Why |
|---|---|---|
| Scope | Whole subscription | A single-purpose lab subscription. Filter on the `project` tag instead if it is shared |
| Amount | `budget_amount`, per month | Set it below what you can tolerate losing, because cost data lags |
| Alerts | 50%, 80% and 100% of actual spend, and 100% of forecast | Actual alerts show money already spent. The forecast warns earlier but needs some spend history |
| Root | `bootstrap` | It survives `terraform destroy` of the lab, which is when a forgotten resource could keep costing |

Limits to know:

- A budget only **notifies**. It does not stop or delete anything ([Microsoft](https://learn.microsoft.com/en-us/azure/cost-management-billing/costs/tutorial-acm-create-budgets)). Stopping resources automatically needs an action group with a runbook or Logic App, which this project does not build.
- Cost data is typically available after 8 to 24 hours, and budgets are evaluated about every 24 hours, so an alert can arrive a day late.
- The thresholds are my choice for a small lab. Microsoft's [spending guardrails guidance](https://learn.microsoft.com/en-us/azure/well-architected/cost-optimization/set-spending-guardrails) suggests alerts near 90%, 100% and 110%, plus a forecast alert.

**What happened (29/11/2026).**

![The budget in the portal with its four alerts and the evaluated spend](evidence/58-budget-identity-lab.png)

*Figure 58. `budget-identity-lab` in Cost Management: scope the subscription, 20 USD, resets monthly, four alerts (actual 50%, 80%, 100% and forecast 100%). Subscription ID boxed.*

- **The budget matches the Terraform**: amount, monthly reset, and the four thresholds. The start date shown is 11/1/2026, the first of the month, as the code requires.
- **Evaluated spend is $67.60** against a $20 budget (forecast $77.58), so every threshold is already exceeded. That spend is **not from this project**: the account holder confirms it comes from earlier projects in the same subscription, and the cost analysis shows this project under one cent.
- **Lesson:** a budget scoped to the whole subscription measures everything in it. Resources here carry the tag `project = identity-access`, so a tag filter on the budget would measure only this project. Not done.
- **Not checked:** whether the alert emails arrived (look in the alert mailbox for budget notices).

> [!WARNING]
> **The Azure free-trial credit expires on 2 Dec 2026** (portal banner on 29/11/2026: $132.40 remaining of $200). That is earlier than the P2 trial end below. With the spending limit on, the subscription is disabled when the credit or period ends, and Terraform probably cannot apply or destroy after that. The teardown and rebuild were finished before then, and the rebuilt environment was destroyed again on 29/11/2026, so nothing is left running. What happens to resources left in a disabled subscription was not checked, but nothing is left running, so the credit expiry affects nothing.

### 2.2 What happens when the P2 trial ends

The trial in this tenant shows as `AAD_PREMIUM_P2`, trial, ending **2026-12-08**. It belongs to the tenant, not to the account that started it. What Microsoft documents for the end of a P2 licence or trial ([licensing fundamentals](https://learn.microsoft.com/en-us/entra/id-governance/licensing-fundamentals), [Entra licensing](https://learn.microsoft.com/en-us/entra/fundamentals/licensing)):

| Feature | After the trial ends |
|---|---|
| PIM | Stops working in the directory. Eligible assignments are deleted. Active time-bound assignments become permanent. PIM settings and access reviews are removed |
| Conditional Access | Policies are kept but become read-only: viewable and deletable, not editable (a community answer says exclusions cannot be changed either) |

**Billing check (29/11/2026, by the account holder in the Microsoft 365 admin center):** the P2 trial's **Recurring billing is Off**. Per community answers, a trial with recurring billing off should expire without a charge. That is not official Microsoft policy, so still watch the card statement around 8 to 10 Dec. The Azure subscription is the free-trial type with the spending limit **On** (read from Azure), so it pauses instead of billing unless it is upgraded by hand.

What this means here, **not yet tested**:

- Take any PIM screenshots, and decide whether to enforce CA01 to CA03, **before 8 Dec**.
- After expiry, `terraform plan` in `azure` would probably want to recreate the eligible assignment and role policy, and the apply would probably fail without P2.
- Destroying PIM resources after expiry may error. Tear down before the end date, or expect to clean up by hand.
- A community answer says the tenant reverts to the free tier and the trial is cancelled in the Microsoft 365 admin center. Use a break-glass account for that, because the external deploy account hit error 100014 there earlier.

## 3. Teardown

The order matters: the roots that use the state storage go before the storage itself.

1. Remove any active PIM activation (none was active at teardown).
2. `terraform destroy` in `azure`, then in `entra`. Preview each with `terraform plan -destroy` and check the count against what was added.
3. Purge or wait out soft-deleted Key Vaults (see [troubleshooting 9](troubleshooting.md#9-recreating-a-destroyed-key-vault-fails-on-the-name)). With purge protection on, a destroyed vault stays soft-deleted for its retention period and cannot be purged earlier.
4. Delete anything made by hand. `terraform destroy` does not remove these, because they are not in state:
   - An access review created in the portal (none was created).
   - Users created with `az ad user create`: the test users (deleted after their tests) and the break-glass accounts (`breakglass1`, `breakglass2`, kept on purpose).
   - Any role you gave a break-glass account in the portal.
   ```bash
   az ad user delete --id "<upn>"
   ```
5. `terraform destroy` in `bootstrap`. Remove the three `prevent_destroy` blocks first (no separate apply is needed, as they live in the configuration, not in state). This also deletes the budget, so do it last, and restore the blocks before rebuilding.
6. Cancel the P2 trial if it is no longer needed. The trial in this tenant ends **8 Dec 2026**. `lab.admin` (the earlier lab's admin account, which started the trial) was deleted on 29/11/2026. The trial is tenant-level, shows as Enabled with 0 users licensed, and was not affected. The tenant's Global Administrators are now the deploy account and the two break-glass accounts.

Check nothing is left:

```bash
az resource list -o table
az group list -o table
az keyvault list-deleted -o table
```

**What happened (29/11/2026).**

- **Order run:** `azure` (15 destroyed), `entra` (6 destroyed), `bootstrap` (6 destroyed), all with **no errors**, including the PIM resources and the enforced CA01. Screenshots: [`azure`](evidence/60-teardown-azure-15-destroyed.png), [`entra`](evidence/62-teardown-entra-6-destroyed.png).
- **Checks afterwards:** only `NetworkWatcherRG` and its two Network Watchers remain. No groups, no Conditional Access policies, no budgets, and no role assignments to groups.
- **Soft-deleted vaults:** `kv-idaccess-8nyki` and `kv-idaccess-bceow` (this project's; purge protection on; both purge on 2026-12-06). They cannot be purged early: `az keyvault purge` returns `DeletedVaultPurge is not allowed` while purge protection is on (tried on both). They cost nothing while soft-deleted. An earlier project's vault, `kv-lab-03`, had no purge protection and was purged permanently afterwards.
- **Left on purpose:** the two break-glass accounts and their Global Administrator roles.
- **Rebuilt straight after, then destroyed again** the same evening, once the repository had been published: `azure` 15, `entra` 6, `bootstrap` 6, no errors. Only `NetworkWatcherRG`, the break-glass accounts and three soft-deleted vaults remain (two of this project's, purge date 2026-12-06, and one from an earlier project).

---

<!-- docs-nav:start -->
**[← Previous: Troubleshooting](troubleshooting.md) | [Docs index](README.md)**
<!-- docs-nav:end -->
