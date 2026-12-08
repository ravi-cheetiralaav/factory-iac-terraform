resource "terraform_data" "checks" {
  input = sort(keys(var.groups))

  lifecycle {
    precondition {
      condition = alltrue([
        for key, group in var.groups :
        try(group.parent_group, null) == null || (
          group.parent_group != key &&
          contains(keys(var.groups), group.parent_group) &&
          try(var.groups[group.parent_group].parent_group, null) == null
        )
      ])
      error_message = "parent_group must name a top-level group in the catalog. A subgroup cannot be the parent of another subgroup."
    }

    precondition {
      condition = alltrue(flatten([
        for group in values(var.groups) : [
          for item in try(group.variables, []) :
          contains(nonsensitive(keys(var.variable_values)), try(item.value_ref, ""))
        ]
      ]))
      error_message = "Every group CI/CD variable value_ref must exist in variable_values."
    }

    precondition {
      condition = alltrue([
        for roster in values(var.member_groups) :
        try(roster.path, null) == null && try(roster.name, null) == null
      ])
      error_message = "Files in catalog/gitlab/member-groups are rosters of people. Put GitLab group name and path under catalog/gitlab/groups."
    }

    precondition {
      condition = alltrue(flatten([
        for group in values(var.groups) : [
          for ref in try(group.member_groups, []) :
          contains(keys(var.member_groups), try(ref.group, "")) &&
          length(try(var.member_groups[try(ref.group, "")].members, [])) > 0
        ]
      ]))
      error_message = "member_groups must name a roster in catalog/gitlab/member-groups that lists at least one person."
    }

    precondition {
      condition = alltrue(flatten([
        for group in values(var.groups) : flatten([
          for ref in try(group.member_groups, []) : [
            for entry in try(var.member_groups[try(ref.group, "")].members, []) :
            contains(
              ["guest", "reporter", "developer", "maintainer", "owner"],
              try(ref.access_level, try(entry.access_level, ""))
            )
          ]
          if contains(keys(var.member_groups), try(ref.group, ""))
        ])
      ]))
      error_message = "Each assigned person needs an access level of guest, reporter, developer, maintainer, or owner, either on the member_groups entry or on that person in the roster."
    }
  }
}
