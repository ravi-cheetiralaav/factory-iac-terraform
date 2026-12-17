#!/usr/bin/env bash
# Copyright (c) Microsoft Corporation.
# SPDX-License-Identifier: MIT
#
# mirror-upload-providers.sh
# Mirror Terraform providers and upload them to JFrog provider mirror path.

set -euo pipefail

readonly DEFAULT_JFROG_HOST="trialgwo63t.jfrog.io"
readonly DEFAULT_PROVIDER_REPO="tflr"
readonly DEFAULT_PLATFORM="linux_amd64"
readonly DEFAULT_PROVIDER_SPECS="hashicorp/random:>=3.6.0 hashicorp/local:>=2.5.0"

## Required Environment Variables:
# JFROG_TOKEN - JFrog access token with deploy/read access on provider repo
#
## Optional Environment Variables:
# JFROG_HOST            - JFrog host (default: trialgwo63t.jfrog.io)
# TERRAFORM_PROVIDER_REPO - JFrog Terraform repo key (default: tflr)
# TARGET_PLATFORM       - Provider platform (default: linux_amd64)
# PROVIDER_SPECS        - Space-separated source:version_constraint entries
#                         default: hashicorp/random:>=3.6.0 hashicorp/local:>=2.5.0
# WORK_DIR              - Terraform working directory (default: auto temp dir)
# USE_EXISTING_TF_FILES - If true, use existing *.tf in WORK_DIR when present
#                         (default: true)

usage() {
  echo "Usage: ${0##*/}"
  echo ""
  echo "Mirrors Terraform providers and uploads them into JFrog."
  echo ""
  echo "Required env:"
  echo "  JFROG_TOKEN"
  echo ""
  echo "Optional env:"
  echo "  JFROG_HOST=${DEFAULT_JFROG_HOST}"
  echo "  TERRAFORM_PROVIDER_REPO=${DEFAULT_PROVIDER_REPO}"
  echo "  TARGET_PLATFORM=${DEFAULT_PLATFORM}"
  echo "  PROVIDER_SPECS='${DEFAULT_PROVIDER_SPECS}'"
  echo "  WORK_DIR=/path/to/workdir"
  echo "  USE_EXISTING_TF_FILES=true|false"
}

log() {
  local message="$1"
  printf "[INFO] %s\n" "$message"
}

err() {
  local message="$1"
  printf "[ERROR] %s\n" "$message" >&2
  exit 1
}

require_command() {
  local command_name="$1"
  if ! command -v "$command_name" >/dev/null 2>&1; then
    err "Required command not found: ${command_name}"
  fi
}

main() {
  if [[ "${1:-}" == "-h" ]] || [[ "${1:-}" == "--help" ]]; then
    usage
    exit 0
  fi

  require_command terraform
  require_command jf

  if [[ -z "${JFROG_TOKEN:-}" ]]; then
    err "JFROG_TOKEN is required"
  fi

  local jfrog_host="${JFROG_HOST:-$DEFAULT_JFROG_HOST}"
  local provider_repo="${TERRAFORM_PROVIDER_REPO:-$DEFAULT_PROVIDER_REPO}"
  local target_platform="${TARGET_PLATFORM:-$DEFAULT_PLATFORM}"
  local provider_specs="${PROVIDER_SPECS:-$DEFAULT_PROVIDER_SPECS}"
  local use_existing_tf_files="${USE_EXISTING_TF_FILES:-true}"

  local temp_work_dir=""
  local work_dir="${WORK_DIR:-}"
  if [[ -z "$work_dir" ]]; then
    temp_work_dir="$(mktemp -d)"
    work_dir="$temp_work_dir"
  else
    mkdir -p "$work_dir"
  fi

  local versions_file="$work_dir/versions.tf"
  local mirror_dir="$work_dir/provider-mirror"
  local server_id="tf-provider-mirror-$RANDOM-$RANDOM"

  if [[ -n "$temp_work_dir" ]]; then
    trap "rm -rf '$temp_work_dir'" EXIT
  fi

  log "Using work directory: $work_dir"
  local has_tf_files="false"
  if compgen -G "$work_dir/*.tf" >/dev/null; then
    has_tf_files="true"
  fi

  if [[ "$use_existing_tf_files" == "true" ]] && [[ "$has_tf_files" == "true" ]]; then
    log "Using existing Terraform configuration files in $work_dir"
  else
    log "Generating provider requirements in $versions_file"

    {
      echo 'terraform {'
      echo '  required_version = ">= 1.6.0"'
      echo ''
      echo '  required_providers {'

      local spec source constraint provider_name
      for spec in $provider_specs; do
        source="${spec%%:*}"
        constraint="${spec#*:}"

        if [[ "$source" == "$constraint" ]]; then
          err "Invalid PROVIDER_SPECS entry '$spec'. Use source:version_constraint"
        fi

        provider_name="${source#*/}"

        echo "    ${provider_name} = {"
        echo "      source  = \"${source}\""
        echo "      version = \"${constraint}\""
        echo '    }'
      done

      echo '  }'
      echo '}'
    } > "$versions_file"
  fi

  log "Initializing Terraform mirror workspace"
  (
    cd "$work_dir"
    terraform init -backend=false -input=false -no-color >/dev/null
    terraform providers lock -platform="$target_platform" >/dev/null
    terraform providers mirror -platform="$target_platform" "$mirror_dir" >/dev/null
  )

  log "Configuring JFrog CLI server id: $server_id"
  jf c add "$server_id" \
    --url "https://${jfrog_host}" \
    --access-token "$JFROG_TOKEN" \
    --interactive=false >/dev/null

  log "Uploading mirrored providers to ${provider_repo}/providers/"
  (
    cd "$mirror_dir"
    jf rt u "(*)" "${provider_repo}/providers/{1}" \
      --flat=false \
      --recursive=true \
      --server-id "$server_id"
  )

  log "Provider upload complete"
  log "Mirror URL: https://${jfrog_host}/artifactory/${provider_repo}/providers/"
}

main "$@"
