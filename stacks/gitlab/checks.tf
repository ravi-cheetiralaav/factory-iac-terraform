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
      condition = alltrue(flatten([
        for group in values(local.groups) : [
          for rule in try(group.default_approval_rules, []) : [
            for approver in try(rule.approver_groups, []) :
            contains(keys(local.groups), approver)
          ]
        ]
      ]))
      error_message = "Each default_approval_rules approver_groups entry must reference a group YAML file."
    }
  }
}
