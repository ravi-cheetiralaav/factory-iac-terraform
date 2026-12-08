# Top-level settings cascade to subgroups and projects. Enabling a prevention
# here locks the same setting on those projects.
resource "gitlab_group_level_mr_approvals" "this" {
  for_each = var.manage_mr_approval_settings ? local.root_groups : {}

  group                                              = local.group_ids[each.key]
  allow_author_approval                              = false
  allow_committer_approval                           = true
  allow_overrides_to_approver_list_per_merge_request = false
  retain_approvals_on_push                           = false
  require_reauthentication_to_approve                = false
  keep_settings_on_destroy                           = true
}
