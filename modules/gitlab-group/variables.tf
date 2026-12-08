variable "groups" {
  description = "Decoded group catalog object keyed by YAML filename, with optional settings per group"
  type        = any
}

variable "variable_values" {
  description = "Sensitive values referenced by CI/CD variables in the catalog"
  type        = map(string)
  sensitive   = true
  default     = {}
}

variable "member_groups" {
  description = "Rosters from catalog/gitlab/member-groups, keyed by filename. These are not GitLab groups."
  type        = any
  default     = {}
}

variable "user_ids" {
  description = "GitLab user IDs keyed by catalog username"
  type        = map(number)
  default     = {}
}

variable "manage_mr_approval_settings" {
  description = "Manage merge request approval settings on top-level groups. Requires GitLab Premium or Ultimate and a token GitLab allows to call that API."
  type        = bool
  default     = false
}
