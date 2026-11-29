variable "subscription_id" {
  type        = string
  description = "Subscription that holds the state storage account."
}

variable "location" {
  type    = string
  default = "southeastasia"
}

variable "budget_amount" {
  type        = number
  description = "Monthly budget for the subscription, in the billing currency."

  validation {
    condition     = var.budget_amount > 0
    error_message = "Budget must be greater than 0."
  }
}

variable "budget_alert_email" {
  type        = string
  description = "Receiver for budget alerts."
}

variable "budget_start_date" {
  type        = string
  default     = "2026-11-01T00:00:00Z"
  description = "Budget start. Azure requires the first day of a month."

  validation {
    condition     = can(regex("^\\d{4}-\\d{2}-01T00:00:00Z$", var.budget_start_date))
    error_message = "Must be the first day of a month, like 2026-11-01T00:00:00Z."
  }
}

variable "tags" {
  type    = map(string)
  default = { project = "identity-access" }
}
