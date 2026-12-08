resource "terraform_data" "catalog_checks" {
  input = sort(keys(local.projects))

  lifecycle {
    precondition {
      condition = alltrue([
        for project in values(local.projects) :
        contains(keys(local.groups), project.group)
      ])
      error_message = "Each project group must reference a group YAML file."
    }

    precondition {
      condition = alltrue([
        for roster in values(local.approver_rosters) :
        try(roster.path, null) == null && try(roster.name, null) == null && try(roster.parent_group, null) == null
      ])
      error_message = "Files in catalog/gitlab/approvers are rosters of people. They do not create a GitLab group."
    }

    precondition {
      condition = alltrue([
        for key in keys(local.groups) :
        contains(keys(local.approver_rosters), "${key}-approvers") && length(local.approver_usernames["${key}-approvers"]) > 0
      ])
      error_message = "Each group must have catalog/gitlab/approvers/<group>-approvers.yaml with at least one person."
    }

    precondition {
      condition = alltrue(flatten([
        for names in values(local.approver_usernames) : [
          for name in names : contains(keys(local.users), name)
        ]
      ]))
      error_message = "Each approver username must exist in catalog/gitlab/users.yaml."
    }
  }
}
