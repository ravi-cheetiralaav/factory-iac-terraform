locals {
  root_groups = {
    for key, group in var.groups : key => group
    if try(group.parent_group, null) == null
  }

  child_groups = {
    for key, group in var.groups : key => group
    if try(group.parent_group, null) != null
  }

  group_ids = merge(
    { for key, group in gitlab_group.root : key => group.id },
    { for key, group in gitlab_group.child : key => group.id },
  )

  inline_members = {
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

  roster_members = {
    for member in flatten([
      for group_key, group in var.groups : [
        for ref in try(group.member_groups, []) : [
          for entry in try(var.member_groups[try(ref.group, "")].members, []) : {
            group_key    = group_key
            username     = try(entry.username, entry)
            access_level = try(ref.access_level, try(entry.access_level, null))
            member_key   = "user:${try(entry.username, entry)}"
          }
        ]
      ]
    ]) : "${member.group_key}:${member.member_key}" => member
  }

  members = merge(local.inline_members, local.roster_members)

  variables = {
    for item in flatten([
      for group_key, group in var.groups : [
        for item in try(group.variables, []) :
        merge(item, { group_key = group_key })
      ]
    ]) : "${item.group_key}:${item.key}:${try(item.environment_scope, "*")}" => item
  }

  # GitLab only accepts group branch protection on a top-level group.
  # Those rules apply to projects in that group and its subgroups.
  branch_protections = {
    for protection in flatten([
      for group_key, group in local.root_groups : [
        for protection in try(group.branch_protections, []) :
        merge(protection, { group_key = group_key })
      ]
    ]) : "${protection.group_key}:${protection.branch}" => protection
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
