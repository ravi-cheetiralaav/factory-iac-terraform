resource "platform_oidc_identity_mapping" "gitlab_publish" {
  for_each = try(var.spec.gitlab_publish_subgroups, {})

  name          = "${local.project_key}-${each.key}"
  provider_name = var.spec.gitlab_oidc_issuer.name
  priority      = each.value.priority
  project_key   = project_project.this.key
  claims_json = jsonencode({
    aud          = var.spec.gitlab_oidc_issuer.audience
    project_path = "${each.value.path}/*"
  })

  token_spec = {
    username   = artifactory_user.service["robot-${local.project_key}-write"].name
    scope      = "applied-permissions/roles:${project_project.this.key}:${jsonencode(project_role.this["engineer"].name)}"
    audience   = "jfrt@*"
    expires_in = 900
  }

  lifecycle {
    precondition {
      condition = (
        can(regex("^[A-Za-z0-9_.-]+(/[A-Za-z0-9_.-]+)+$", each.value.path)) &&
        can(regex("^[^*?[:space:]]+$", var.spec.gitlab_oidc_issuer.audience))
      )
      error_message = "Set an exact GitLab subgroup path (parent/subgroup, without wildcards) and a literal OIDC audience."
    }
  }
}
