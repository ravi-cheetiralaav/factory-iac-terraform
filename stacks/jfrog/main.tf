locals {
  project_files         = fileset("${path.module}/../../catalog/jfrog/projects", "*.yaml")
  publish_namespace_ids = [for spec in local.project_specs : tostring(spec.gitlab_publish.namespace_id) if try(spec.gitlab_publish, null) != null]

  # Real repository names. trusted_repository_suffix is -tf while the test
  # repositories exist, and empty when projects should share the real ones.
  trusted_repository_names = [
    "docker-trusted-local",
    "helm-trusted-local",
    "maven-trusted-local",
    "npm-trusted-local",
    "nuget-trusted-local",
    "pypi-trusted-local",
    "generic-trusted-local",
    "terraform-trusted-local",
    "ansible-trusted-local",
  ]

  trusted_shares = [
    for name in local.trusted_repository_names : {
      key       = "${name}${var.trusted_repository_suffix}"
      read_only = true
    }
  ]
}

module "global" {
  source = "../../modules/artifactory-global"

  spec                    = local.global_spec
  person_password         = var.jfrog_user_password
  manage_general_security = var.manage_general_security
  enable_anonymous_access = var.enable_anonymous_access
  encryption_policy       = var.encryption_policy
}

module "project" {
  source   = "../../modules/artifactory-project"
  for_each = local.project_files

  spec                              = local.project_specs[each.value]
  gitlab_oidc                       = module.global.gitlab_oidc
  extra_shared_repositories         = local.trusted_shares
  manage_project_permission_targets = var.manage_project_permission_targets
  xray_security_policy_name         = "gdc-security-critical-tf"
  xray_malicious_policy_name        = "gdc-malicious-packages-tf"

  depends_on = [module.global]
}

output "local_repository_keys" {
  value = module.global.local_repository_keys
}

output "security_policy_names" {
  value = module.global.security_policy_names
}

output "watch_names" {
  value = module.global.watch_names
}

output "projects" {
  precondition {
    condition     = length(distinct(local.publish_namespace_ids)) == length(local.publish_namespace_ids)
    error_message = "Each GitLab publish namespace ID must be bound to only one JFrog project."
  }
  value = {
    for name, project in module.project : name => {
      project_key             = project.project_key
      local_repository_keys   = project.local_repository_keys
      virtual_repository_keys = project.virtual_repository_keys
      group_names             = project.group_names
    }

  }
}
