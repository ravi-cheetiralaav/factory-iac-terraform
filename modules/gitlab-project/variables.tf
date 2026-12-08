variable "spec" {
  description = "Decoded YAML configuration for one GitLab project"
  type        = any
}

variable "namespace_id" {
  description = "Numeric ID of the GitLab group that owns the project"
  type        = number
}

variable "approver_usernames" {
  description = "Usernames from the approver roster. Used only as approval-rule values when create_default_approval_rule is true."
  type        = list(string)
  default     = []
}

variable "create_default_approval_rule" {
  description = "Create the Required approvers rule from approver_usernames. Must be known at plan time."
  type        = bool
  default     = false
}

variable "user_ids" {
  description = "GitLab user IDs keyed by catalog username"
  type        = map(number)
  default     = {}
}

variable "variable_values" {
  description = "Sensitive values referenced by CI/CD variables in the catalog"
  type        = map(string)
  sensitive   = true
  default     = {}
}
