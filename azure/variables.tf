variable "subscription_id" {
  type        = string
  description = "Subscription to deploy into."
}

variable "location" {
  type    = string
  default = "southeastasia"
}

variable "tags" {
  type    = map(string)
  default = {}
}

variable "pim_approver_object_id" {
  type        = string
  description = "Object ID of the user who approves Owner activations."
}

variable "pim_eligibility_days" {
  type        = number
  default     = 365
  description = "How long the eligible assignment lasts before it must be renewed."
}

variable "alert_email" {
  type        = string
  description = "Receiver for the role-assignment Activity Log alerts."
}

variable "key_vault_soft_delete_days" {
  type        = number
  default     = 7
  description = "Soft-delete retention (7 to 90). Keep at 7 for a lab."
}

variable "dev_vm_ids" {
  type        = list(string)
  default     = []
  description = "Resource IDs of VMs in RG-Dev that get the 7pm auto-shutdown. Empty creates nothing."
}

variable "dev_shutdown_time" {
  type    = string
  default = "1900"
}

variable "dev_shutdown_timezone" {
  type    = string
  default = "Singapore Standard Time"
}
