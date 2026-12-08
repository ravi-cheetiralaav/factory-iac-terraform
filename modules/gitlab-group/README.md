---
title: GitLab Group Module
description: Inputs and outputs for the reusable GitLab group Terraform module
---

## GitLab group module

Creates GitLab groups and subgroups from the catalog, along with configured
group-level branch protections, merge request approval settings, direct memberships, CI/CD variables, and
group-scoped runner registrations. The stack passes the decoded group catalog
to this module so parent-child IDs can be resolved within the module.

Group-level branch protections apply to all projects in the group and require
GitLab Premium or Ultimate.

### Inputs

| Name | Description |
| --- | --- |
| `groups` | Decoded group catalog keyed by YAML filename |
| `variable_values` | Sensitive map of values referenced by group CI/CD variables |

### Outputs

| Name | Description |
| --- | --- |
| `group_ids` | GitLab group IDs keyed by catalog filename |
| `runner_tokens` | Sensitive runner authentication tokens; state contains them |

### Group branch protection

Declare `branch_protections` in a group YAML file. Each entry uses a branch
name or wildcard and supports the provider's `allowed_to_push`,
`allowed_to_merge`, `allowed_to_unprotect`, `allow_force_push`, and
`code_owner_approval_required` settings.

```yaml
branch_protections:
  - branch: main
    allow_force_push: false
    allowed_to_push:
      - access_level: maintainer
    allowed_to_merge:
      - access_level: developer
    allowed_to_unprotect:
      - access_level: maintainer
```

### Group merge request approval settings

Declare an optional `mr_approvals` map in a group YAML file to manage
`gitlab_group_level_mr_approvals`. Omitted settings are left unset. The
resource is experimental in the provider, requires GitLab Premium or Ultimate,
and reverts to the original settings on destroy unless
`keep_settings_on_destroy` is `true`.

```yaml
mr_approvals:
  allow_author_approval: false
  allow_committer_approval: false
  allow_overrides_to_approver_list_per_merge_request: false
  require_reauthentication_to_approve: true
  retain_approvals_on_push: false
  keep_settings_on_destroy: false
```

### Sharing groups and default approvers

Use `shared_with_groups` to give another catalog group access to a group and
all of its projects. `group_access` accepts the provider's access levels
(default `developer`) and `expires_at` is optional. Members keep the lower of
their own role in the shared group and `group_access`, so a Reporter in the
shared group stays a Reporter.

Use `default_approval_rules` to give every project directly in that group an
approval rule. `approver_groups` lists group catalog filename stems. A project
can override a rule by declaring an `approval_rules` entry with the same
`name`. Only users with at least Developer access in the project can approve,
so share the approver group with `developer` or higher. Project approval rules
require GitLab Premium or Ultimate; rules apply to projects directly in the
group, not those in nested subgroups.

```yaml
shared_with_groups:
  - group: platform-devsecops
    group_access: maintainer
default_approval_rules:
  - name: DevSecOps review
    approvals_required: 1
    approver_groups: [platform-devsecops]
    applies_to_all_protected_branches: true
```

Runner registration does not install or configure the GitLab Runner process on a
host. See the repository README for token handling and GitLab plan requirements.
