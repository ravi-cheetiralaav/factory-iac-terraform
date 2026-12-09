locals {
  gitlab_publish = try(var.spec.gitlab_publish, null)
}

resource "platform_oidc_identity_mapping" "gitlab_publish" {
  count = local.gitlab_publish != null ? 1 : 0

  name          = "gitlab-publish-${local.project_key}"
  provider_name = var.gitlab_oidc.name
  priority      = 1
  claims_json = jsonencode({
    aud             = var.gitlab_oidc.audience
    namespace_id    = tostring(local.gitlab_publish.namespace_id)
    pipeline_source = "push"
    ref_protected   = "true"
  })
  token_spec = {
    username   = artifactory_user.service[local.gitlab_publish.service_account].name
    scope      = "applied-permissions/roles:${project_project.this.key}:${jsonencode(project_role.this[local.gitlab_publish.role].name)}"
    audience   = "jfrt@*"
    expires_in = 600
  }

  lifecycle {
    precondition {
      condition     = var.gitlab_oidc != null && can(regex("^[1-9][0-9]*$", local.gitlab_publish.namespace_id))
      error_message = "A publish mapping requires the global GitLab issuer and a positive numeric subgroup ID."
    }
  }
}
