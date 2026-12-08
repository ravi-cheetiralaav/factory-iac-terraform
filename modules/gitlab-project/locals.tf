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

  catalog_approval_rules = {
    for rule in try(var.spec.approval_rules, []) :
    rule.name => rule
  }

  # One approval from the roster, on every protected branch. The map key is
  # static. User ids are values. A project YAML rule with the same name
  # replaces this default.
  default_approval_rules = var.create_default_approval_rule ? {
    "Required approvers" = {
      approvals_required                = 1
      rule_type                         = "regular"
      user_ids                          = [for name in var.approver_usernames : var.user_ids[name]]
      applies_to_all_protected_branches = true
    }
  } : {}

  approval_rules = merge(local.default_approval_rules, local.catalog_approval_rules)

  variables = {
    for item in try(var.spec.variables, []) :
    "${item.key}:${try(item.environment_scope, "*")}" => item
  }

  runners = {
    for runner in try(var.spec.runners, []) :
    runner.name => runner
  }
}
