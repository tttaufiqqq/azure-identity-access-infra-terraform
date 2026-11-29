# Architecture

<!-- docs-nav:start -->
**[← Docs index](README.md) | [Next: Deploy, redeploy, and destroy →](deploy.md)**
<!-- docs-nav:end -->

This article explains what this project deploys and why each piece exists. The project is a least-privilege access setup for an Azure subscription, built on Microsoft Entra ID: users get access through groups, admin rights are temporary, and every change is logged. It was built, tested, destroyed and rebuilt on 28 and 29 November 2026. Where the as-built result differs from the design, this article says so, and the README's [Known gaps](../README.md#known-gaps) lists what was not done.

## 1. The problem

A common mistake in a new Azure subscription is to give people `Owner` directly and leave it there. That means:

- A stolen admin account has full control, all the time.
- Nobody can say who still needs access.
- Role changes happen without anyone noticing.

This project replaces that with five rules:

- Sign-ins are checked by Conditional Access.
- Access goes to **groups**, never to individual users.
- Admin roles are **eligible**, not active, and are activated through PIM for a limited time with approval.
- Every role change is logged and alerted.
- Access is reviewed every quarter (designed, **not built**: the access review was never created).

## 2. Access flow

```
                ┌─────────────────────────────┐
                │     CONDITIONAL ACCESS      │
                │ MFA all · block legacy auth │
                │ compliant device for admins │
                └──────────────┬──────────────┘
                               │ every sign-in checked
                               ▼
┌──────────────── ENTRA ID TENANT ────────────────┐
│                                                 │
│  [Cloud-Admins]  ──PIM (JIT 4h + approval)──┐   │
│  [Cloud-Engineers] ──────────────────────┐  │   │
│  [Auditors] ──────────────────────────┐  │  │   │
│  [Managed Identity id-app-prod] ───┐  │  │  │   │
└────────────────────────────────────┼──┼──┼──┼───┘
                                     │  │  │  │
┌─────────── AZURE SUBSCRIPTION (PROD) ──────────────────┐
│                                    │  │  │  │           │
│  RG-Prod-App ◄─────────────────────┼──┼──┼──┘ Owner     │
│   └ App + VMs ◄────────────────────┼──┼──┘  Contributor │
│               ◄────────────────────┼──┘     Reader      │
│                                    │                    │
│  RG-Prod-Security                  │ get secret         │
│   └ Key Vault ◄────────────────────┘ (Secrets User)     │
│     RBAC auth · purge protection on                     │
│                                                         │
│  RG-Dev                                                 │
│   └ Dev Workloads ◄── Cloud-Engineers (Contributor)     │
│     Policy: auto-shutdown 7pm                           │
│                                                         │
│  Activity Log ── role changes logged + alerted          │
│  Access Reviews ── quarterly removal                    │
└─────────────────────────────────────────────────────────┘

   Nobody has standing Owner: group-based, time-bound, reviewed
```

The exported diagram is [`architecture/identity-and-access.png`](architecture/identity-and-access.png), with its editable source in [`architecture/architecture.drawio`](architecture/architecture.drawio). It shows the design. Compared with what was built: the footer "Nobody has standing Owner" is not true of the account that runs Terraform (see section 6), the access review box was never created, the 7pm auto-shutdown has no VM to act on, and Conditional Access ended in report-only after the rebuild.

| Step | What happens |
|---|---|
| 1 | A user signs in. Conditional Access requires MFA, blocks legacy authentication, and requires a compliant device for admins |
| 2 | The user's group membership decides which role they can have |
| 3 | `Cloud-Engineers` and `Auditors` hold their roles all the time (Contributor, Reader) |
| 4 | `Cloud-Admins` hold no active role. A member requests `Owner` in PIM, an approver accepts, and the role expires after 4 hours |
| 5 | The app runs as a user-assigned managed identity and reads secrets from Key Vault. No password is stored in code |
| 6 | Every role assignment change is written to the Activity Log and raises an alert |
| 7 | Every quarter, an access review asks whether each member still needs access, and removes those who do not. **Designed only: the review was never created** |

## 3. Resources

| Resource | Notes |
|---|---|
| Entra group `Cloud-Admins` | PIM-eligible for `Owner`, 4 hour activation, approval required |
| Entra group `Cloud-Engineers` | `Contributor` on `RG-Prod-App` and `RG-Dev`. Cannot assign roles |
| Entra group `Auditors` | `Reader` on the subscription. View only |
| Conditional Access policies | MFA for all users, block legacy authentication, compliant device for admins |
| User-assigned managed identity `id-app-prod` | The app's own identity |
| `RG-Prod-App` | The production app and VMs |
| `RG-Prod-Security` | Holds the Key Vault |
| Key Vault | RBAC authorization (no access policies), purge protection on |
| `RG-Dev` | Dev workloads, auto-shutdown at 7pm |
| Activity Log alerts | Fire on role assignment writes and deletes, one email per change |
| Budget `budget-identity-lab` | Email alerts at 50%, 80% and 100% of actual and 100% of forecast. In `bootstrap`, so it survives a teardown |
| State storage account | Remote state for `entra` and `azure`. Entra-only access, versioning and soft delete. Created by `bootstrap` |
| Access review | Quarterly, removes members who no longer need access. **Not built** |

## 4. Roles

| Who | Role | Scope | When |
|---|---|---|---|
| `Cloud-Admins` | `Owner` | `RG-Prod-App` | Eligible only. Activated through PIM for up to 4 hours with approval |
| `Cloud-Engineers` | `Contributor` | `RG-Prod-App`, `RG-Dev` | Always |
| `Auditors` | `Reader` | Subscription | Always |
| `id-app-prod` | `Key Vault Secrets User` | The Key Vault | Always |

## 5. Design decisions

| Decision | Choice | Reason |
|---|---|---|
| Who gets roles | Groups, not users | Adding or removing a person is one membership change, and reviews are simpler |
| Admin access | PIM eligible, 4 hours, approval | No standing `Owner`. A stolen admin account cannot act without an approval |
| Engineer role | `Contributor` | They can build and change resources but cannot grant access (no role assignment rights) |
| Auditor role | `Reader` | View only. Cannot change anything |
| Key Vault authorization | Azure RBAC, not access policies | One permission model for the whole subscription, and role assignments show up in the Activity Log |
| App secrets | Managed identity reads Key Vault | No passwords in code or pipeline variables |
| Key Vault deletion | Purge protection on | A deleted secret cannot be permanently destroyed by mistake or by an attacker |
| Group owners | Set explicitly to the account running Terraform | The provider would add the creator as owner anyway, so the code now says it. Owners can change membership but get no Azure access from owning. The deploy account can therefore add anyone to `Cloud-Admins`, so the PIM approval is the real control |
| Dev cost control | Auto-shutdown at 7pm, as a per-VM schedule | Dev machines left running cost money for no benefit. A schedule is simpler than an Azure Policy and needs no remediation. Never exercised: no VM was created |
| Detection | Activity Log alert on role changes, filtered on status `Succeeded` | Someone granting themselves access gets noticed. Without the filter each change sent two emails |
| Review | Quarterly access review, manual in the portal | Access that is no longer needed is removed. No Terraform resource exists. **Never created** |
| IaC | Terraform with `azuread` and `azurerm` | `azuread` covers groups and Conditional Access. `azurerm` covers RBAC, PIM, Key Vault and alerts |
| Terraform roots | `bootstrap`, `entra`, `azure` | A Conditional Access mistake affects the whole tenant, so tenant-level resources have their own state and are never destroyed with the subscription resources |
| Remote state | Blob storage, Entra-only access, versioning, soft delete | No storage keys to leak. The storage's own state stays local, which is a known trade-off ([implementation log](implementation-log.md#bootstrap-state)) |
| Conditional Access rollout | Report-only first, one state variable per policy | Avoids a lockout, and lets CA01 be enforced without CA03. CA03 stays report-only because no device is compliant |
| Budget | Subscription budget in `bootstrap`, email only | It outlives the lab it guards. It notifies but cannot stop spend, and it measures the whole subscription |
| Testing | Separate low-privilege users, never the deploy account | The deploy account holds `Owner` and can never be denied |

The earlier open question, whether the 7pm shutdown should be an Azure Policy or a schedule, was decided in favour of the schedule and recorded in the [implementation log](implementation-log.md).

## 6. What stays outside this project

- **Break-glass accounts.** Two emergency admin accounts, excluded from every Conditional Access policy, with long random passwords stored offline and Global Administrator as an **active, permanent** role. They are created by hand (not in Terraform), so a teardown leaves them in place. Both were tested with a sign-in and neither asked for MFA. Microsoft documents that mandatory MFA applies to them too, with gradual enforcement, and recommends a passkey (FIDO2) for emergency accounts, which was not done here.
- **The deploy account.** The account that runs Terraform holds `Owner` on the subscription and is a Global Administrator. That is a standing privilege, so the rule "nobody has standing Owner" applies to the people in the groups, not to it. It is also an external (guest) user, which is why some tenant tasks had to be done as a break-glass account. It owns the three groups, so it can add anyone to `Cloud-Admins`: the PIM approval is the control that matters.
- **User lifecycle.** Creating and removing users is not part of this project. Only group membership is. The test users were created and deleted with `az`.
- **Licences and dates.** Conditional Access needs Entra ID P1, and PIM and access reviews need P2. The Azure free credit expired on 2 Dec 2026 and the P2 trial ends 8 Dec 2026. See [Cost and teardown](cost-and-teardown.md).

## 7. What the portal showed

Each figure says what it shows and what it does not prove. What was captured, and what was not:

| Suggested figure | Captured |
|---|---|
| The three groups | Yes (7.1). Membership is not shown |
| Role assignments on `RG-Prod-App` (access control blade) | **No.** Role assignments were read from the CLI instead |
| The PIM eligible assignment and activation settings | Yes (7.3), plus the activation panel |
| The Conditional Access policy list with states | Yes (7.2) |
| The Key Vault with RBAC and purge protection on | **No.** Checked from the CLI after the build and the rebuild. The resource list shows the vault exists (7.4) |
| An Activity Log alert firing | Yes: the alert emails and the rebuilt alert rule (7.5) |
| The access review configuration | **No.** The review was never created |

![The three groups in the Entra portal](evidence/15-entra-groups-list.png)

*Figure 7.1. The three Terraform-created groups. Shows they exist. Membership is not shown, and the deploy account is the owner of each.*

![Conditional Access policy list with all policies in report-only](evidence/16-conditional-access-policies-report-only.png)

*Figure 7.2. CA01, CA02 and CA03 in **Report-only**. Shows state, not what the policies would have blocked.*

![PIM eligible assignment for Cloud-Admins as seen by a member](evidence/23-pim-eligible-owner-rg-prod-app.png)

*Figure 7.3. The eligible `Owner` assignment on `RG-Prod-App`, membership Group, as seen by a member of `Cloud-Admins`. The 4-hour and approval settings are on the activation panel ([figure](evidence/24-pim-activate-panel-reason-4h.png)).*

![Portal resource list after the rebuild](evidence/64-rebuild-portal-resource-list.png)

*Figure 7.4. After the rebuild: the action group, both alert rules, the managed identity, the new Key Vault, the state storage account and Azure's own Network Watchers. Eight resources.*

![Rebuilt delete alert rule](evidence/65-rebuild-alert-rule-delete.png)

*Figure 7.5. The rebuilt `alert-role-assignment-delete` rule: category Administrative, operation Delete role assignment, status Succeeded, tag `project : identity-access`, one email action.*

---

<!-- docs-nav:start -->
**[← Docs index](README.md) | [Next: Deploy, redeploy, and destroy →](deploy.md)**
<!-- docs-nav:end -->
