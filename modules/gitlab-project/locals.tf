locals {
  branch_protection_mode = try(var.spec.branch_protection_mode, "legacy")

  members = {
    for member in try(var.spec.members, []) :
    (try(member.user_id, null) != null ? tostring(member.user_id) : try("user:${member.username}", "user:")) => member
  }

  branch_protections = {
    for branch in try(var.spec.branch_protections, []) :
    branch.name => branch
  }

  approval_rules = merge(
    { for rule in var.default_approval_rules : rule.name => rule },
    { for rule in try(var.spec.approval_rules, []) : rule.name => rule }
  )

  variables = {
    for item in try(var.spec.variables, []) :
    "${item.key}:${try(item.environment_scope, "*")}" => item
  }

  runners = {
    for runner in try(var.spec.runners, []) :
    runner.name => runner
  }
}
