mock_provider "platform" {}
mock_provider "artifactory" {}
mock_provider "xray" {}
mock_provider "project" {}

run "subgroup_publishes_to_its_jfrog_project" {
  command = plan
  module {
    source = "../../modules/artifactory-project"
  }
  variables {
    spec = merge(yamldecode(file("../../catalog/jfrog/projects/devsecops.yaml")), {
      gitlab_oidc_issuer = yamldecode(file("../../catalog/jfrog/global.yaml")).gitlab_oidc
      service_accounts = [
        { name = "robot-devsecops-write", email = "writer@example.com" },
        { name = "robot-devsecops-read", email = "reader@example.com" },
        { name = "robot-optout-write", email = "optout@example.com", groups = [] },
      ]
    })
  }
  assert {
    condition     = platform_group_members.this["devsecops-writers"].members == toset(["robot-devsecops-write"])
    error_message = "Only write robots without explicit groups should default to the engineer group."
  }
  assert {
    condition = (
      platform_oidc_identity_mapping.gitlab_publish["devsecops-ci"].claims_json == jsonencode({
        aud = "jfrog-publish", project_path = "platform-engineering/devsecops/*"
      }) &&
      platform_oidc_identity_mapping.gitlab_publish["devsecops-ci"].token_spec.scope == "applied-permissions/roles:devsecops:\"engineer\"" &&
      platform_oidc_identity_mapping.gitlab_publish["devsecops-ci"].token_spec.username == "robot-devsecops-write"
    )
    error_message = "Subgroup grants must match the delimited GitLab subtree and issue a project-scoped publishing token."
  }
}

run "issuer_without_mappings" {
  command = plan
  module {
    source = "../../modules/artifactory-global"
  }
  variables {
    spec = merge(yamldecode(file("../../catalog/jfrog/global.yaml")), {
      gitlab_oidc = merge(yamldecode(file("../../catalog/jfrog/global.yaml")).gitlab_oidc, { mappings = [] })
    })
    person_password = "Mock-plan-only-42!"
  }
  assert {
    condition     = length(platform_oidc_configuration.gitlab) == 1 && length(platform_oidc_identity_mapping.gitlab) == 0
    error_message = "The sample issuer should exist without granting access to any project."
  }
}

run "protected_branch_publish" {
  command = plan
  module {
    source = "../../modules/artifactory-global"
  }
  variables {
    person_password = "Mock-plan-only-42!"
    spec = merge(yamldecode(file("../../catalog/jfrog/global.yaml")), {
      gitlab_oidc = {
        name       = "test-gitlab"
        issuer_url = "https://gitlab.example.org"
        audience   = "jfrog-publish"
        mappings = [{
          name            = "publish"
          project_id      = 42
          branch          = "main"
          service_account = "jfrog-intake-sa-tf"
          priority        = 1
        }]
      }
    })
  }
  assert {
    condition = (
      platform_oidc_identity_mapping.gitlab["publish"].provider_name == "test-gitlab" &&
      platform_oidc_identity_mapping.gitlab["publish"].claims_json == jsonencode({
        aud = "jfrog-publish", project_id = "42", ref_type = "branch", ref = "main", ref_protected = "true"
      }) &&
      platform_oidc_identity_mapping.gitlab["publish"].token_spec.username == "jfrog-intake-sa-tf"
    )
    error_message = "Publish tokens must match the intended audience, project and protected branch and use the intake account."
  }
}
