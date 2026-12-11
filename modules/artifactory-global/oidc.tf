locals {
  gitlab_oidc = try(var.spec.gitlab_oidc, null)
}

resource "platform_oidc_configuration" "gitlab" {
  for_each = { for issuer in local.gitlab_oidc[*] : issuer.name => issuer }

  name          = each.key
  provider_type = "generic"
  issuer_url    = each.value.issuer_url
  token_issuer  = each.value.issuer_url
  audience      = each.value.audience
}

resource "platform_oidc_identity_mapping" "gitlab" {
  for_each = { for mapping in flatten(local.gitlab_oidc[*].mappings) : mapping.name => mapping }

  name          = each.key
  provider_name = platform_oidc_configuration.gitlab[local.gitlab_oidc.name].name
  priority      = each.value.priority
  claims_json = jsonencode({
    aud           = tostring(local.gitlab_oidc.audience)
    project_id    = tostring(each.value.project_id)
    ref_type      = "branch"
    ref           = tostring(each.value.branch)
    ref_protected = "true"
  })

  token_spec = {
    username   = artifactory_user.service[each.value.service_account].name
    scope      = "applied-permissions/user"
    audience   = "jfrt@*"
    expires_in = 900
  }

  lifecycle {
    precondition {
      condition = (
        can(regex("^[1-9][0-9]*$", each.value.project_id)) &&
        can(regex("^[^*?[:space:]]+$", each.value.branch)) &&
        can(regex("^[^*?[:space:]]+$", local.gitlab_oidc.audience))
      )
      error_message = "GitLab OIDC mappings require a numeric project ID, an exact branch name and an exact ID token audience."
    }
  }
}
