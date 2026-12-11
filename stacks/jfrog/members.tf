locals {
  gitlab_users = yamldecode(file("${path.module}/../../catalog/gitlab/users.yaml"))

  gitlab_group_files = fileset("${path.module}/../../catalog/gitlab/groups", "*.yaml")
  gitlab_groups = {
    for file in local.gitlab_group_files :
    trimsuffix(file, ".yaml") => yamldecode(file("${path.module}/../../catalog/gitlab/groups/${file}"))
  }

  member_group_files = fileset("${path.module}/../../catalog/gitlab/member-groups", "*.yaml")
  member_groups = {
    for file in local.member_group_files :
    trimsuffix(file, ".yaml") => yamldecode(file("${path.module}/../../catalog/gitlab/member-groups/${file}"))
  }

  # JFrog project key is shorter than the GitLab path for this one group.
  jfrog_key_for_gitlab = {
    "restricted-business-applications" = "restricted-biz-apps"
  }

  platform_owner_names = [
    for entry in local.member_groups["platform-owners"].members :
    try(entry.username, entry)
  ]

  gitlab_memberships = flatten([
    for group_key, group in local.gitlab_groups : [
      for ref in try(group.member_groups, []) : [
        for entry in local.member_groups[ref.group].members : {
          jfrog_key = try(local.jfrog_key_for_gitlab[group_key], group_key)
          username  = try(entry.username, entry)
          # A level on the group reference applies to the whole roster.
          # Otherwise each person has their own level.
          access_level = try(ref.access_level, try(entry.access_level, ""))
        }
      ]
    ]
  ])

  # Developer and Maintainer are both read-only for now. A person who is
  # Owner of one team is also read-only on that project's repositories.
  # The six platform owners are added to every project below.
  read_levels = toset(["developer", "maintainer", "owner"])

  project_readers = {
    for file in local.project_files :
    trimsuffix(file, ".yaml") => distinct(concat(
      [
        for membership in local.gitlab_memberships : membership.username
        if membership.jfrog_key == trimsuffix(file, ".yaml")
        && contains(local.read_levels, membership.access_level)
        && !try(local.gitlab_users[membership.username].is_admin, false)
      ],
      local.platform_owner_names,
    ))
  }

  jfrog_people = [
    for username, user in local.gitlab_users : {
      name  = username
      email = user.email
      admin = try(user.is_admin, false)
      # Platform owners see quarantine and trusted. Instance admins do not
      # need this group: admin = true already covers every repository.
      groups = contains(local.platform_owner_names, username) ? ["jfrog-platform-owners"] : []
    }
  ]

  global_catalog = yamldecode(file("${path.module}/../../catalog/jfrog/global.yaml"))
  global_spec = merge(local.global_catalog, {
    users = concat(local.global_catalog.users, local.jfrog_people)
  })

  project_specs = {
    for file in local.project_files :
    file => merge(
      yamldecode(file("${path.module}/../../catalog/jfrog/projects/${file}")),
      {
        gitlab_oidc_issuer = try(local.global_catalog.gitlab_oidc, null)
        groups = [
          for group in yamldecode(file("${path.module}/../../catalog/jfrog/projects/${file}")).groups :
          merge(group, group.role == "reader" ? {
            members = distinct(concat(
              try(group.members, []),
              local.project_readers[trimsuffix(file, ".yaml")],
            ))
          } : {})
        ]
      }
    )
  }
}
