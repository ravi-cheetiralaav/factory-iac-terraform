mock_provider "artifactory" {}
mock_provider "platform" {}
mock_provider "project" {}
mock_provider "xray" {}

variables {
  spec        = yamldecode(file("../../catalog/jfrog/projects/api-platform-management.yaml"))
  gitlab_oidc = { name = "gitlab-publish", audience = "jfrog-publish" }
}

run "pilot_publish_boundary" {
  command = plan

  assert {
    condition = jsondecode(platform_oidc_identity_mapping.gitlab_publish[0].claims_json) == {
      aud             = "jfrog-publish"
      namespace_id    = "1001"
      pipeline_source = "push"
      ref_protected   = "true"
    }
    error_message = "Publish credentials must require the exact pilot subgroup, audience and protected push."
  }
  assert {
    condition     = platform_oidc_identity_mapping.gitlab_publish[0].token_spec.scope == "applied-permissions/roles:api-platform-management:\"engineer\"" && platform_oidc_identity_mapping.gitlab_publish[0].token_spec.username == "robot-api-platform-management-write"
    error_message = "The issued credential must bind the pilot robot to the pilot project role."
  }
}

run "no_implicit_trust" {
  command = plan
  variables {
    spec = yamldecode(file("../../catalog/jfrog/projects/service-management.yaml"))
  }
  assert {
    condition     = length(platform_oidc_identity_mapping.gitlab_publish) == 0
    error_message = "Projects without a binding must not create a publish mapping."
  }
}
