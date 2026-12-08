resource "gitlab_group_level_mr_approvals" "this" {
  for_each = local.mr_approvals

  group                                              = tostring(gitlab_group.this[each.key].id)
  allow_author_approval                              = try(each.value.allow_author_approval, null)
  allow_committer_approval                           = try(each.value.allow_committer_approval, null)
  allow_overrides_to_approver_list_per_merge_request = try(each.value.allow_overrides_to_approver_list_per_merge_request, null)
  require_reauthentication_to_approve                = try(each.value.require_reauthentication_to_approve, null)
  retain_approvals_on_push                           = try(each.value.retain_approvals_on_push, null)
  keep_settings_on_destroy                           = try(each.value.keep_settings_on_destroy, null)
}
