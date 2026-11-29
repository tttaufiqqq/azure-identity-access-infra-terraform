# Subscription budget with email alerts. A budget only NOTIFIES: it does not
# stop or delete anything. Cost data lags by 8-24 hours, so set the amount
# below what you can tolerate losing.
#
# Lives in `bootstrap`, not `azure`: it must survive `terraform destroy` of the
# lab, because that is exactly when a forgotten resource could keep costing.

data "azurerm_subscription" "current" {}

locals {
  budget_notifications = {
    actual-50  = { threshold = 50, type = "Actual" }
    actual-80  = { threshold = 80, type = "Actual" }
    actual-100 = { threshold = 100, type = "Actual" }
    forecast   = { threshold = 100, type = "Forecasted" }
  }
}

resource "azurerm_consumption_budget_subscription" "lab" {
  name            = "budget-identity-lab"
  subscription_id = data.azurerm_subscription.current.id
  amount          = var.budget_amount
  time_grain      = "Monthly"

  time_period {
    start_date = var.budget_start_date
  }

  dynamic "notification" {
    for_each = local.budget_notifications
    content {
      enabled        = true
      threshold      = notification.value.threshold
      threshold_type = notification.value.type
      operator       = "GreaterThan"
      contact_emails = [var.budget_alert_email]
    }
  }
}
