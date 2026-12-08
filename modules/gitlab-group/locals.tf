locals {
  members = {
    for member in flatten([
      for group_key, group in var.groups : [
        for member in try(group.members, []) :
        merge(member, {
          group_key  = group_key
          member_key = try(member.user_id, null) != null ? tostring(member.user_id) : try("user:${member.username}", "user:")
        })
      ]
    ]) : "${member.group_key}:${member.member_key}" => member
  }

  variables = {
    for item in flatten([
      for group_key, group in var.groups : [
        for item in try(group.variables, []) :
        merge(item, { group_key = group_key })
      ]
    ]) : "${item.group_key}:${item.key}:${try(item.environment_scope, "*")}" => item
  }

  branch_protections = {
    for protection in flatten([
      for group_key, group in var.groups : [
        for protection in try(group.branch_protections, []) :
        merge(protection, { group_key = group_key })
      ]
    ]) : "${protection.group_key}:${protection.branch}" => protection
  }

  mr_approvals = {
    for group_key, group in var.groups : group_key => group.mr_approvals
    if try(group.mr_approvals, null) != null
  }

  shared_groups = {
    for share in flatten([
      for group_key, group in var.groups : [
        for share in try(group.shared_with_groups, []) :
        merge(share, { group_key = group_key })
      ]
    ]) : "${share.group_key}:${share.group}" => share
  }

  runners = {
    for runner in flatten([
      for group_key, group in var.groups : [
        for runner in try(group.runners, []) :
        merge(runner, { group_key = group_key })
      ]
    ]) : "${runner.group_key}:${runner.name}" => runner
  }
}
