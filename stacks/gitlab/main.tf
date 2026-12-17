locals {
  group_files        = fileset("${path.module}/../../catalog/gitlab/groups", "*.yaml")
  approver_files     = fileset("${path.module}/../../catalog/gitlab/approvers", "*.yaml")
  member_group_files = fileset("${path.module}/../../catalog/gitlab/member-groups", "*.yaml")
  project_files      = fileset("${path.module}/../../catalog/gitlab/projects", "*.yaml")

  org_groups = {
    for file in local.group_files :
    trimsuffix(file, ".yaml") => yamldecode(file("${path.module}/../../catalog/gitlab/groups/${file}"))
  }

  approver_rosters = {
    for file in local.approver_files :
    trimsuffix(file, ".yaml") => yamldecode(file("${path.module}/../../catalog/gitlab/approvers/${file}"))
  }

  groups = local.org_groups

  member_groups = {
    for file in local.member_group_files :
    trimsuffix(file, ".yaml") => yamldecode(file("${path.module}/../../catalog/gitlab/member-groups/${file}"))
  }

  project_specs = {
    for file in local.project_files :
    trimsuffix(file, ".yaml") => yamldecode(file("${path.module}/../../catalog/gitlab/projects/${file}"))
  }

  projects = {
    for key, spec in local.project_specs : key => merge({
      visibility_level = try(local.groups[spec.group].default_project_visibility, "private")
    }, spec)
  }

  users = {
    for username, user in yamldecode(file("${path.module}/../../catalog/gitlab/users.yaml")) :
    username => user
  }

  admin_roles = {
    for name, role in yamldecode(file("${path.module}/../../catalog/gitlab/admin-roles.yaml")) :
    name => role
  }

  approver_usernames = {
    for key, roster in local.approver_rosters : key => distinct(concat(
      [for entry in try(roster.members, []) : try(entry.username, entry)],
      flatten([
        for ref in try(roster.rosters, []) : [
          for entry in try(local.member_groups[ref].members, []) : try(entry.username, entry)
        ]
      ])
    ))
  }
}

module "user" {
  source = "../../modules/gitlab-user"

  users       = local.users
  passwords   = var.gitlab_user_passwords
  admin_roles = local.admin_roles
}

moved {
  from = module.admin_role.gitlab_admin_role.main
  to   = module.user.gitlab_admin_role.main
}

module "group" {
  source = "../../modules/gitlab-group"

  groups                      = local.groups
  member_groups               = local.member_groups
  user_ids                    = module.user.user_ids
  variable_values             = var.gitlab_variable_values
  manage_mr_approval_settings = false
}


module "project" {
  source   = "../../modules/gitlab-project"
  for_each = local.projects

  spec                         = each.value
  namespace_id                 = tonumber(module.group.group_ids[each.value.group])
  approver_usernames           = local.approver_usernames["${each.value.group}-approvers"]
  create_default_approval_rule = false
  user_ids                     = module.user.user_ids
  variable_values              = var.gitlab_variable_values

  depends_on = [terraform_data.catalog_checks]
}

output "group_ids" {
  description = "GitLab group IDs keyed by catalog filename"
  value       = module.group.group_ids
}

output "project_ids" {
  description = "GitLab project IDs keyed by catalog filename"
  value       = { for key, project in module.project : key => project.project_id }
}

output "project_service_account_ids" {
  description = "GitLab service account user IDs keyed by project and service account catalog identifiers"
  value = {
    for key, project in module.project : key => project.service_account_ids
    if length(project.service_account_ids) > 0
  }
}

output "user_ids" {
  description = "GitLab user IDs keyed by username"
  value       = module.user.user_ids
}

output "admin_role_ids" {
  description = "GitLab global admin role IDs keyed by catalog identifier"
  value       = module.user.admin_role_ids
}

output "runner_tokens" {
  description = "Sensitive runner authentication tokens for externally provisioned GitLab Runner processes"
  value = {
    groups   = module.group.runner_tokens
    projects = { for key, project in module.project : key => project.runner_tokens }
  }
  sensitive = true
}

