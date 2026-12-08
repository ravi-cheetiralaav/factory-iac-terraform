variable "spec" {
  description = "Decoded YAML configuration for one GitLab project"
  type        = any
}

variable "namespace_id" {
  description = "Numeric ID of the GitLab group that owns the project"
  type        = number
}

variable "default_approval_rules" {
  description = "Approval rules inherited from the owning group catalog entry; same-named rules in the project spec take precedence"
  type        = any
  default     = []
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
