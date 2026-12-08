resource "gitlab_group_share_group" "this" {
  for_each = local.shared_groups

  group_id       = tostring(gitlab_group.this[each.value.group_key].id)
  share_group_id = tonumber(gitlab_group.this[each.value.group].id)
  group_access   = try(each.value.group_access, "developer")
  expires_at     = try(each.value.expires_at, null)
}
