#!/usr/bin/env bash
# Copyright (c) Microsoft Corporation.
# SPDX-License-Identifier: MIT
#
# Create a GitLab runner and save its token directly in Vault KV v2.
# Required: GITLAB_TOKEN, VAULT_TOKEN, curl, jq
# Optional: GITLAB_URL, VAULT_ADDR, VAULT_MOUNT (default: secret), VAULT_NAMESPACE

set -euo pipefail

usage() {
  echo "Usage: bash ${0##*/} group|project TARGET_ID NAME VAULT_PATH"
  echo "Example: bash ${0##*/} group 123 build gitlab/runners/build"
}

main() {
  if [[ "${1:-}" == "--help" || "${1:-}" == "-h" ]]; then
    usage
    return 0
  fi
  if [[ $# -ne 4 ]]; then
    usage >&2
    return 1
  fi

  local scope="$1" target_id="$2" name="$3" vault_path="$4"
  local gitlab_url="${GITLAB_URL:-http://gitlab.external.environment-gdc.com.au}"
  local vault_addr="${VAULT_ADDR:-http://vault.external.environment-gdc.com.au}"
  local vault_mount="${VAULT_MOUNT:-secret}"
  local runner runner_id result version
  local -a vault_headers

  if [[ "${scope}" != "group" && "${scope}" != "project" ]] ||
    [[ ! "${target_id}" =~ ^[1-9][0-9]*$ ]] ||
    [[ -z "${name}" || -z "${vault_path}" ]]; then
    echo "ERROR: Supply group/project, a positive ID, name, and Vault path." >&2
    return 1
  fi
  : "${GITLAB_TOKEN:?Set GITLAB_TOKEN in your environment}"
  : "${VAULT_TOKEN:?Set VAULT_TOKEN in your environment}"
  local command_name url
  for command_name in curl jq; do
    if ! command -v "${command_name}" >/dev/null; then
      echo "ERROR: ${command_name} is required." >&2
      return 1
    fi
  done
  for url in "${gitlab_url}" "${vault_addr}"; do
    case "${url}" in
      http://*) echo "WARNING: HTTP sends credentials unencrypted. Prefer HTTPS." >&2 ;;
      https://*) ;;
      *) echo "ERROR: Server URLs must use HTTP or HTTPS." >&2; return 1 ;;
    esac
  done

  if ! runner=$(
    jq -n --arg scope "${scope}" --argjson id "${target_id}" \
      --arg name "${name}" \
      '{runner_type: ($scope + "_type"), description: $name,
        untagged: true} + {($scope + "_id"): $id}' |
      curl --silent --show-error --fail --max-time 30 \
        --request POST "${gitlab_url%/}/api/v4/user/runners" \
        --header "PRIVATE-TOKEN: ${GITLAB_TOKEN}" \
        --header "Content-Type: application/json" --data-binary @-
  ); then
    echo "ERROR: GitLab creation failed; check GitLab before retrying." >&2
    return 1
  fi
  if ! runner_id=$(printf '%s' "${runner}" |
    jq -er '.id | numbers | select(. > 0)'); then
    echo "ERROR: GitLab did not return a runner ID; check GitLab before retrying." >&2
    return 1
  fi
  if ! printf '%s' "${runner}" |
    jq -e '.token | strings | select(length > 0)' >/dev/null; then
    echo "ERROR: Runner ${runner_id} has no returned token; reset it in GitLab." >&2
    return 1
  fi

  vault_headers=(--header "X-Vault-Token: ${VAULT_TOKEN}")
  if [[ -n "${VAULT_NAMESPACE:-}" ]]; then
    vault_headers+=(--header "X-Vault-Namespace: ${VAULT_NAMESPACE}")
  fi
  if ! result=$(
    printf '%s' "${runner}" |
      jq '{options: {cas: 0}, data: {runner_id: .id, token: .token}}' |
      curl --silent --show-error --fail --max-time 30 \
        --request POST \
        "${vault_addr%/}/v1/${vault_mount}/data/${vault_path}" \
        "${vault_headers[@]}" \
        --header "Content-Type: application/json" --data-binary @-
  ) || ! version=$(printf '%s' "${result}" |
    jq -er '.data.version | numbers | select(. > 0)'); then
    echo "ERROR: Vault write failed. Runner ${runner_id} exists in GitLab." >&2
    echo "Check Vault before retrying; delete the unused runner or reset its token." >&2
    return 1
  fi
  printf 'Created runner %s; saved token to %s/%s (version %s).\n' \
    "${runner_id}" "${vault_mount}" "${vault_path}" "${version}"
}

main "$@"
