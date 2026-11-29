variable "break_glass_user_object_ids" {
  type        = list(string)
  description = "Object IDs of the break-glass accounts. Excluded from every Conditional Access policy."

  validation {
    condition     = length(var.break_glass_user_object_ids) >= 1
    error_message = "Provide at least one break-glass account, or one bad policy can lock everyone out."
  }
}

variable "ca_policy_states" {
  type        = map(string)
  default     = {}
  description = <<-EOT
    State per Conditional Access policy, keyed ca01, ca02, ca03. Anything not listed stays in
    report-only. Switch one policy at a time to "enabled" after checking the sign-in logs, for
    example { ca01 = "enabled" }. Keep ca03 in report-only unless admins have compliant devices.
  EOT

  validation {
    condition = alltrue([
      for k, v in var.ca_policy_states :
      contains(["ca01", "ca02", "ca03"], k) && contains(["enabled", "disabled", "enabledForReportingButNotEnforced"], v)
    ])
    error_message = "Keys must be ca01, ca02 or ca03. Values must be enabled, disabled or enabledForReportingButNotEnforced."
  }
}

locals {
  ca_default_state = "enabledForReportingButNotEnforced"
  ca_state = {
    ca01 = lookup(var.ca_policy_states, "ca01", local.ca_default_state)
    ca02 = lookup(var.ca_policy_states, "ca02", local.ca_default_state)
    ca03 = lookup(var.ca_policy_states, "ca03", local.ca_default_state)
  }
}
