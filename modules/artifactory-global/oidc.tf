resource "platform_oidc_configuration" "gitlab" {
  count = try(var.spec.gitlab_oidc, null) != null ? 1 : 0

  name          = "gitlab-publish"
  provider_type = "generic"
  issuer_url    = var.spec.gitlab_oidc.issuer_url
  token_issuer  = var.spec.gitlab_oidc.issuer_url
  audience      = var.spec.gitlab_oidc.audience

  lifecycle {
    precondition {
      condition     = startswith(var.spec.gitlab_oidc.issuer_url, "https://") && can(regex("^[A-Za-z0-9._:-]+$", var.spec.gitlab_oidc.audience))
      error_message = "GitLab publishing requires an HTTPS issuer and a literal audience identifier."
    }
  }
}
