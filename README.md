---
title: Artifactory and GitLab Terraform samples
description: YAML-driven Terraform examples for managing JFrog Artifactory and GitLab
---

## Artifactory Terraform sample

This is a sample of how to keep a self-hosted JFrog platform in Terraform. It is a pattern, not a full copy of every repository.

You describe what you want in YAML. Terraform creates it. You do not add a new Terraform file for each project or repository.

## How it works

The Artifactory configuration uses three folders.

| Folder | What you do with it |
| --- | --- |
| `catalog/` | Edit this. Plain YAML lists of repositories, people, groups, permissions, and Xray. |
| `modules/` | Leave this alone unless the platform needs a new kind of resource. It turns one YAML file into Artifactory objects. |
| `stacks/jfrog/` | Run Terraform here. This is the Artifactory state. |

`stacks/jfrog` reads `catalog/jfrog/global.yaml` once, then reads every file in `catalog/jfrog/projects/`. Each of those files becomes one JFrog project. `.gitlab-ci.yml` includes the shared Terraform workflow.

```text
catalog/jfrog/global.yaml                 -> quarantine and trusted repositories, platform groups, Xray
catalog/jfrog/projects/<project-key>.yaml -> one JFrog project
```

One file is one JFrog project. Each project starts with `docker-local`, `generic-local`, and `rpm-local`, a reader group, a writer group, and two robots (`robot-<key>-read` and `robot-<key>-write`). Add a local or a virtual in that file when a project needs one. The module code stays the same.

A global repository key is the name in the YAML, such as `maven-trusted-local-tf`. A project repository key is the project key plus the short name. In `devsecops.yaml`, `key: devsecops` and a local named `docker-local` become `devsecops-docker-local`.

## What a project file contains

`catalog/jfrog/projects/devsecops.yaml` is the example to copy.

- Project name, storage quota, and admin privileges.
- Two access levels: `reader` and `engineer`. They apply to every repository in that project.
- Two groups and two robots. `robot-<key>-read` is in `<key>-readers`. `robot-<key>-write` is in `<key>-writers`, and that group has write access, so the write robot is how CI publishes to the project locals.
- Every project receives the same read-only share of the trusted repositories. The list lives once in `stacks/jfrog/main.tf`. `trusted_repository_suffix` (default `-tf`, also set in `.gitlab-ci.yml`) is appended to each name, so the share is `docker-trusted-local-tf` and the rest of the trusted set. Set the suffix to an empty string when the projects should share the real repositories (`docker-trusted-local`, with no `-tf`). The global catalog still uses the `-tf` names until that file is changed.
- The project's own local repositories. A virtual repository is optional and is added in the project file when one is needed.
- `xray.enabled` is one switch for the whole project. `true` puts the critical and malicious-package watches on every repository in that project. Indexing is separate: each local repository has its own `xray_index`.

Promotion from quarantine to trusted stays in the global file. It is a platform action, not a fifth project role.

For a project service account named `robot-*-write`, you can omit `groups` to use the project's group with the `engineer` role. If there is no such group or more than one, specify `groups` explicitly. An explicit list (including `[]`) overrides the default. Read robots and other accounts do not inherit this role.

## What the global file contains

`catalog/jfrog/global.yaml` is the intake path. Each package type has a quarantine local and a trusted local. There are no remote repositories.

| Group | Access |
| --- | --- |
| `jfrog-intake-publishers-tf` | read, write, annotate on quarantine repositories |
| `jfrog-artifact-readers-tf` | read on trusted repositories |
| `jfrog-platform-admins-tf` | read, write, annotate, delete, manage on both |

People (`users`) and CI accounts (`service_accounts`) are both Artifactory users. The sample creates `gdc.admin-tf`, `gdc.reader-tf`, `jfrog-intake-sa-tf`, `jfrog-promote-sa-tf`, and `jfrog-ci-reader-tf`.

A person user is created with the initial password from `GITLAB_USER_PASSWORD`. That value is not in git. Terraform stores it in state and sets it when the user is created. Later applies ignore the password, so a change made in JFrog is not put back. JFrog does not force a change on first login. The provider only lets an administrator change a user's password. For a CI account, UI login and password login are both disabled. After apply, an admin creates an access token for that user in the UI or with the Access API. Terraform does not create the token.

Which group an account belongs to is the `groups` list on that account. The module turns those lists into group membership. `jfrog-intake-sa-tf` can upload to quarantine. `jfrog-promote-sa-tf` is a platform admin, so it can copy a package from quarantine to trusted. `jfrog-ci-reader-tf` can read trusted.

Xray has two policies. `gdc-security-critical-tf` blocks download of Critical findings. `gdc-malicious-packages-tf` blocks known malicious packages. Watches are per repository. The sample attaches them to the quarantine repositories for nuget, maven, terraform, ansible, generic, docker, and helm. npm and pypi repositories are created and indexed, and they have no watch yet. Add or remove a repository from a watch in `catalog/jfrog/global.yaml` under `xray.watches`.

Anonymous read is on for the `-tf` trusted repositories only. Two settings do that. `anonymous_read: true` on each `*-trusted-local-tf` creates one permission, `global-anonymous-read-tf`, that gives the built-in `anonymous` user read on those repositories. `manage_general_security` and `enable_anonymous_access` in `terraform.tfvars` turn anonymous access on for the platform. Quarantine repositories do not set `anonymous_read`. Project repositories cannot use it. Anyone who can reach the trusted repository URL can download. Upload still needs a user.

### GitLab CI authentication with OIDC

The `gitlab_oidc` section in [the global catalog](./catalog/jfrog/global.yaml) configures GitLab as a generic OpenID Connect issuer in JFrog. JFrog must be able to reach GitLab's discovery document and signing keys over HTTPS. Check that `issuer_url` exactly matches the discovery document's `issuer`, including any trailing slash.

Configure subgroup publishing in the destination [JFrog project catalog](./catalog/jfrog/projects/devsecops.yaml) under `gitlab_publish_subgroups`. Each entry names a full GitLab subgroup path and a mapping priority. The stack uses the shared issuer and maps `project_path: platform-engineering/devsecops/*` to the `devsecops` project's `engineer` role as `robot-devsecops-write`. The slash before `*` excludes sibling groups such as `devsecops-tools`.

Every branch and tag in a direct or nested project under that path can publish, including unprotected refs. Treat the ability to create projects or run modified CI jobs anywhere in that subtree as write access to the destination project. No per-repository registration is required. Add entries for more subgroups or copy the section to another project's YAML. Avoid overlapping trusted paths and use distinct priorities for mappings on the same provider. Projects without entries receive no subgroup grant.

Use Artifactory 7.94 or later for [project-scoped mappings](https://docs.jfrog.com/administration/reference/manage-project-scoped-identity-mappings). After applying the JFrog stack, use a runner with Bash, `jq`, and a JFrog CLI version supporting `jf eot --project`. Set `JFROG_URL` to the platform base URL and provide the file to upload. No stored JFrog password or access token is required:

```yaml
publish:
  id_tokens:
    JFROG_CLI_OIDC_EXCHANGE_TOKEN_ID:
      aud: jfrog-publish
  script:
    - |
      set -euo pipefail
      token=$(jf eot gitlab-ci-tf --oidc-provider-type=GenericOidc \
        --url="$JFROG_URL" --project=devsecops | jq -er '.access_token | select(length > 0)')
      jf rt upload --url="${JFROG_URL%/}/artifactory" --access-token="$token" \
        --fail-no-op dist/package.zip "devsecops-generic-local/${CI_PROJECT_PATH}/${CI_COMMIT_SHA}/"
```

For a standalone manual job that creates and uploads a sample file, copy [the GitLab CI example](./examples/gitlab.yaml) to `.gitlab-ci.yml` in a repository under `platform-engineering/api-platform-management`. For another trusted subgroup, change `JFROG_PROJECT` to its mapped JFrog project key.

GitLab issues the ID token for the job. JFrog exchanges it for a 15-minute Artifactory token. Do not enable shell tracing or log either token. To verify the boundary after deployment, run the upload from a nested DevSecOps project, then confirm the same exchange fails from an unrelated sibling subgroup. The optional global `mappings` list is separate: it grants protected branches access as global service accounts and is not required for subgroup publishing.

## Artifactory state

`stacks/jfrog` is one Terraform state. One plan sees the global repositories and every project, so a trusted repository and a project that shares it stay in step.

Terraform loads every catalog file before it plans. A mistake in one project file stops the whole plan, and nothing is changed. A normal plan also refreshes every resource already in that state.

That is fine while one team applies the platform. If a team later needs to apply only its own project, give that project its own stack and state. The module does not change. Only the entry point changes, and the global stack has to be applied first so the trusted repositories exist.

## Providers

| Provider | Version | Creates |
| --- | --- | --- |
| `jfrog/artifactory` | 12.11.14 | local and virtual repositories, users, CI accounts |
| `jfrog/platform` | 2.2.11 | groups, group membership, permission targets |
| `jfrog/project` | 1.9.9 | projects, the four roles, read-only shares of trusted repositories |
| `jfrog/xray` | 3.1.13 | the two security policies and the quarantine watches |

DEV and PROD are two Artifactory servers that already exist. This repo does not create them. You apply this same stack twice: once with the DEV nginx URL and DEV token, once with the PROD URL and PROD token. Use a separate state file for each server. The `environment: DEV` line inside a project file is a label JFrog stores on that repository. It is not the server you are applying to.

## Apply

A push does not run a pipeline. In GitLab, open Build, Pipelines, Run pipeline, and choose `artifactory` or `gitlab` under Inputs. Apply stays manual inside that pipeline. The two stacks use the same bucket and different state keys: `factory-iac-artifactory/factory/terraform.tfstate` and `factory-iac-gitlab/factory/terraform.tfstate`. Bucket credentials are the `S3_ACCESS_KEY_ID`, `S3_SECRET_ACCESS_KEY`, and `S3_CA_FILE` CI variables. Set `JFROG_USER` to the admin username and `JFROG_TOKEN` to that user's token. The Artifactory pipeline copies `JFROG_TOKEN` into `JFROG_ACCESS_TOKEN` for the providers.

Local apply, against that same backend:

```bash
export JFROG_ACCESS_TOKEN="<token>"
export AWS_ACCESS_KEY_ID="<s3 access key>"
export AWS_SECRET_ACCESS_KEY="<s3 secret>"
export AWS_CA_BUNDLE="<path to gdc-solutions-org-ca-bundle.crt>"
cd stacks/jfrog
cp terraform.tfvars.example terraform.tfvars
terraform init -backend-config=../../environments/factory/backend.hcl
terraform apply
```

Set `jfrog_url` in `terraform.tfvars` to the nginx address of the server you are applying to. The example turns anonymous access on. Project repositories cannot grant anonymous read.

## Changing the sample

- New project: add `catalog/jfrog/projects/<name>.yaml`. The next apply picks it up.
- New repository: add an item under `local_repositories` or `virtual_repositories` in the YAML file that owns it.
- New person or CI account: add them under `users` or `service_accounts` and list their groups.

## GitLab stack

The GitLab configuration uses the same catalog-driven pattern in a separate
Terraform root and state. Each group or subgroup has its own file under
`catalog/gitlab/groups/`. Set `parent_group` to the filename stem of the parent
group, or `null` for a top-level group. `catalog/gitlab/users.yaml` lists the
lab users. No custom admin roles are defined.

The `gitlab-group` module creates groups and nested subgroups from the group
YAML files. Top-level groups protect `main` and `release/*`: nobody can push
directly, Maintainers can merge and unprotect, and force-push is off. GitLab
applies that protection to projects in the group and its subgroups, and rejects
the same API call on a subgroup. Group-level protections require GitLab Premium
or Ultimate. Runner registration exists in the module and is unused. The project
catalog creates the four GitLab projects in the picture.

People who already inherit Owner from `platform-engineering` are also direct
Owners of `cicd-templates`, `devsecops`, `engineering-standards`, and
`software-intake`. GitLab rejects a direct membership below the inherited role.
`catalog/gitlab/users.yaml` creates the accounts. Group files do not list
people. `catalog/gitlab/member-groups` holds the membership rosters, and each
group names the roster with `member_groups`. `catalog/gitlab/approvers` holds
who may approve. Those files are rosters too. They do not create a GitLab group.
`platform-owners` is the six group Owners. `platform-admins` is the five
instance-admin accounts. Both rosters are shared by the platform groups, and
the four platform approver rosters point at them.

The catalog matches the picture:

* `platform-engineering` (top-level, no JFrog project)
  * `devsecops`: GitLab projects `factory-iac` and `ansible-playbooks`
  * `api-platform-management`
  * `cloud-foundations`: GitLab project `gdc-server-soe-build`
  * `cicd-templates`
  * `engineering-standards`: GitLab projects `engineering-sops` and `code-examples`
  * `service-management`
  * `euc-management`
  * `icam-management`
  * `nsoc-management`
  * `software-intake`
  * `data-fabric-management`
  * `data-migration-management`
* `business-applications` (top-level, with a JFrog project)
* `restricted-business-applications` (top-level, with a JFrog project)

Each subgroup and the two business parents have a JFrog project. `code-examples` does not. The read and write robots stay as two accounts per project.

### GitLab setup

Run the GitLab stack from Build, Pipelines, Run pipeline, and choose `gitlab`
under Inputs. State is `factory-iac-gitlab/factory/terraform.tfstate` in
`ami2ytv-bkt-c-fac-tfstate`.

Set these project CI/CD variables in addition to the JFrog and S3 variables:

* `GITLAB_TOKEN`, an `api` token. The user must be Owner of `platform-engineering` to create subgroups, and an instance admin to create the two top-level business groups.
* `GITLAB_BASE_URL`, the API root including `/api/v4/` and the trailing slash, for example `https://gitlab.example.com/api/v4/`.
* `GITLAB_USER_PASSWORD`, the initial password for every catalog user. Mask it. Leave Protected unchecked unless the pipeline runs on a protected branch. The pipeline passes it as `gitlab_user_passwords.initial`.

The provider reads `GITLAB_TOKEN`. Before the first GitLab pipeline, put
`terraform-provider-gitlab_19.5.0_linux_amd64.zip` in `terraform-trusted-local`
through intake. The Artifactory pipeline does not use that zip.

For CI/CD variables, keep values out of the group and project YAML files.
Reference each value using `value_ref`, then provide the referenced values in
the sensitive `gitlab_variable_values` map in an ignored `terraform.tfvars`
file or through `TF_VAR_gitlab_variable_values`. Terraform state still stores
the variable values, so protect and encrypt the state backend.

Runner registration returns authentication tokens as sensitive outputs. The
tokens are also stored in Terraform state; restrict state access and rotate
tokens if they are exposed. These resources register runners with GitLab only. They do not provision or
configure runner machines.

On GitLab.com the provider cannot create a top-level group. This catalog expects a self-managed instance where the token can create `platform-engineering`, `business-applications`, and `restricted-business-applications`. If one of those paths already exists, import it before apply.

The GitLab provider is pinned to version `19.5.0`. See the separate module
documentation in [modules/gitlab-group/README.md](./modules/gitlab-group/README.md),
[modules/gitlab-project/README.md](./modules/gitlab-project/README.md), and
[modules/gitlab-user/README.md](./modules/gitlab-user/README.md).

### GitLab users and project memberships

On a GitLab instance where you have admin-level API access, add accounts to
[`catalog/gitlab/users.yaml`](./catalog/gitlab/users.yaml), keyed by username:

```yaml
example:
  name: Example User
  email: example@example.com
  is_external: true
  reset_password: true
```

GitLab sends a password reset link by default. To set an initial password
instead, use `password_ref` in the user entry and supply its value in the
sensitive `gitlab_user_passwords` map via `TF_VAR_gitlab_user_passwords` or an
ignored `terraform.tfvars` file. Explicit passwords are stored in Terraform
state, so restrict and encrypt state access.

For group access, add `members` to the group YAML using `username` for a
catalog-managed account or `user_id` for an existing account, plus
`access_level`. GitLab subgroups inherit membership from their parent group.
Grant Maintainer on `platform-engineering` to cover the full catalog hierarchy.

Add direct memberships under `members` in the YAML file for the target project.
Use `username` for a catalog-managed user or `user_id` for an existing user.
To grant temporary access, set `expires_at` to a future date in `YYYY-MM-DD` format.

```yaml
members:
  - username: example
    access_level: guest
    expires_at: "2027-12-31"
  - user_id: 1337
    access_level: guest
```

### GitLab custom admin roles

Custom admin roles require GitLab Self-Managed Ultimate and an instance
administrator token. By default, the stack creates no custom admin roles.
To define a read-only Auditor role, replace the empty map in
[`catalog/gitlab/admin-roles.yaml`](./catalog/gitlab/admin-roles.yaml) with:

```yaml
auditor:
  name: Auditor
  description: Read-only access to the Admin Area for auditing purposes
  enabled_permissions:
    - READ_ADMIN_CICD
    - READ_ADMIN_GROUPS
    - READ_ADMIN_MONITORING
    - READ_ADMIN_PROJECTS
    - READ_ADMIN_SUBSCRIPTION
    - READ_ADMIN_USERS
```

This defines the role without granting access to any user. Assign the role
separately in GitLab. Keep the `auditor` catalog key stable to preserve its
Terraform resource address.
