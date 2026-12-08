resource "gitlab_group_variable" "this" {
  for_each = local.variables

  group             = tostring(local.group_ids[each.value.group_key])
  key               = each.value.key
  value             = each.value.value
  description       = try(each.value.description, null)
  environment_scope = try(each.value.environment_scope, "*")
  variable_type     = try(each.value.variable_type, "env_var")
  protected         = try(each.value.protected, false)
  masked            = try(each.value.masked, false)
  hidden            = try(each.value.hidden, null)
  raw               = try(each.value.raw, true)
}
