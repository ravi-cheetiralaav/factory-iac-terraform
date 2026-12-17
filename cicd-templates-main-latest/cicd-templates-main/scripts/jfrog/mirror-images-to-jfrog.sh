#!/usr/bin/env bash
# Copyright (c) Microsoft Corporation.
# SPDX-License-Identifier: MIT
#
# mirror-images-to-jfrog.sh
# Mirror all image references from images.yml into a JFrog Docker repository.

set -euo pipefail

readonly DEFAULT_IMAGES_FILE="jobs/utilities/images.yml"
readonly DEFAULT_JFROG_URL="https://trialiraviav.jfrog.io/artifactory/docker-trial/"
readonly DEFAULT_TOKEN_USERNAME="token"

usage() {
  cat <<EOF
Usage: ${0##*/} [OPTIONS]

Mirror all images from an images catalog YAML file into JFrog Docker registry.

Options:
  --images-file PATH     Path to images.yml file
                         Default: ${DEFAULT_IMAGES_FILE}
  --jfrog-url URL        JFrog Docker repo URL or host/repo path
                         Example: https://trialiraviav.jfrog.io/artifactory/docker-trial/
                         Default: ${DEFAULT_JFROG_URL}
  --username USER        JFrog username
  --password PASS        JFrog password
  --token TOKEN          JFrog access token (used as docker login password)
  --token-username USER  Username used with token auth
                         Default: ${DEFAULT_TOKEN_USERNAME}
  --dry-run              Print actions without executing pull/push
  --help, -h             Show this help message

Authentication:
  1) Username + password
  2) Token (+ optional --token-username)

Examples:
  ${0##*/} --username myuser --password mypass
  ${0##*/} --token <token>
  ${0##*/} --images-file jobs/utilities/images.yml \
    --jfrog-url https://trialiraviav.jfrog.io/artifactory/docker-trial/ \
    --username myuser --password mypass
EOF
}

log() {
  printf '[INFO] %s\n' "$*"
}

warn() {
  printf '[WARN] %s\n' "$*" >&2
}

err() {
  printf '[ERROR] %s\n' "$*" >&2
  exit 1
}

require_command() {
  local cmd="$1"
  if ! command -v "${cmd}" >/dev/null 2>&1; then
    err "'${cmd}' command is required but not installed"
  fi
}

strip_trailing_slash() {
  local value="$1"
  while [[ "${value}" == */ ]]; do
    value="${value%/}"
  done
  printf '%s' "${value}"
}

parse_jfrog_url() {
  local jfrog_url="$1"
  local normalized
  local remainder

  normalized="$(strip_trailing_slash "${jfrog_url}")"
  normalized="${normalized#http://}"
  normalized="${normalized#https://}"

  if [[ "${normalized}" == */artifactory/* ]]; then
    JFROG_REGISTRY_HOST="${normalized%%/artifactory/*}"
    remainder="${normalized#*/artifactory/}"
    JFROG_DOCKER_REPO="${remainder%%/*}"
  elif [[ "${normalized}" == */* ]]; then
    JFROG_REGISTRY_HOST="${normalized%%/*}"
    remainder="${normalized#*/}"
    JFROG_DOCKER_REPO="${remainder%%/*}"
  else
    err "Unable to parse JFrog URL '${jfrog_url}'. Expected host/repo format."
  fi

  if [[ -z "${JFROG_REGISTRY_HOST}" || -z "${JFROG_DOCKER_REPO}" ]]; then
    err "Invalid JFrog URL '${jfrog_url}'. Could not determine registry host/repo."
  fi
}

extract_images() {
  local images_file="$1"

  if [[ ! -f "${images_file}" ]]; then
    err "Images file not found: ${images_file}"
  fi

  awk '
    /^variables:[[:space:]]*$/ { in_variables=1; next }
    in_variables && /^[[:space:]]*[A-Z0-9_]+:[[:space:]]*"[^"]+"[[:space:]]*$/ {
      line=$0
      sub(/^[[:space:]]*[A-Z0-9_]+:[[:space:]]*"/, "", line)
      sub(/"[[:space:]]*$/, "", line)
      print line
    }
  ' "${images_file}" | sort -u
}

is_explicit_registry() {
  local first_path_component="$1"
  if [[ "${first_path_component}" == "localhost" ]]; then
    return 0
  fi

  if [[ "${first_path_component}" == *.* || "${first_path_component}" == *:* ]]; then
    return 0
  fi

  return 1
}

canonicalize_source_image() {
  local image_ref="$1"
  local image_no_ref="${image_ref%%@*}"
  local digest_part=""
  local with_registry=""
  local first_component=""

  if [[ "${image_ref}" == *"@"* ]]; then
    digest_part="@${image_ref#*@}"
  fi

  first_component="${image_no_ref%%/*}"

  if [[ "${image_no_ref}" == */* ]]; then
    if is_explicit_registry "${first_component}"; then
      with_registry="${image_no_ref}"
    else
      with_registry="docker.io/${image_no_ref}"
    fi
  else
    with_registry="docker.io/library/${image_no_ref}"
  fi

  # If no tag and no digest are present, default to :latest.
  if [[ "${with_registry}" != *@* ]]; then
    local last_segment="${with_registry##*/}"
    if [[ "${last_segment}" != *:* && -z "${digest_part}" ]]; then
      with_registry="${with_registry}:latest"
    fi
  fi

  if [[ -n "${digest_part}" ]]; then
    printf '%s%s' "${with_registry}" "${digest_part}"
  else
    printf '%s' "${with_registry}"
  fi
}

login_jfrog() {
  local registry_host="$1"
  local username="$2"
  local password="$3"
  local dry_run="$4"

  if [[ "${dry_run}" == "true" ]]; then
    log "[dry-run] docker login ${registry_host} --username ${username}"
    return
  fi

  printf '%s' "${password}" | docker login "${registry_host}" \
    --username "${username}" \
    --password-stdin
}

mirror_image() {
  local source_image="$1"
  local registry_host="$2"
  local docker_repo="$3"
  local dry_run="$4"

  local canonical_source
  local target_image

  canonical_source="$(canonicalize_source_image "${source_image}")"
  target_image="${registry_host}/${docker_repo}/${canonical_source}"

  log "Mirroring '${source_image}' -> '${target_image}'"

  if [[ "${dry_run}" == "true" ]]; then
    log "[dry-run] docker pull ${source_image}"
    log "[dry-run] docker tag ${source_image} ${target_image}"
    log "[dry-run] docker push ${target_image}"
    return
  fi

  docker pull "${source_image}"
  docker tag "${source_image}" "${target_image}"
  docker push "${target_image}"
}

main() {
  local images_file="${DEFAULT_IMAGES_FILE}"
  local jfrog_url="${DEFAULT_JFROG_URL}"
  local username=""
  local password=""
  local token=""
  local token_username="${DEFAULT_TOKEN_USERNAME}"
  local dry_run="false"

  while [[ $# -gt 0 ]]; do
    case "$1" in
      --images-file)
        images_file="$2"
        shift 2
        ;;
      --jfrog-url)
        jfrog_url="$2"
        shift 2
        ;;
      --username)
        username="$2"
        shift 2
        ;;
      --password)
        password="$2"
        shift 2
        ;;
      --token)
        token="$2"
        shift 2
        ;;
      --token-username)
        token_username="$2"
        shift 2
        ;;
      --dry-run)
        dry_run="true"
        shift
        ;;
      --help|-h)
        usage
        exit 0
        ;;
      *)
        err "Unknown argument: $1"
        ;;
    esac
  done

  require_command "docker"
  require_command "awk"
  require_command "sort"

  parse_jfrog_url "${jfrog_url}"

  if [[ -n "${token}" ]]; then
    username="${token_username}"
    password="${token}"
  fi

  if [[ -z "${username}" || -z "${password}" ]]; then
    err "Authentication required. Provide either --username/--password or --token."
  fi

  log "Using images file: ${images_file}"
  log "JFrog registry host: ${JFROG_REGISTRY_HOST}"
  log "JFrog docker repo: ${JFROG_DOCKER_REPO}"

  login_jfrog "${JFROG_REGISTRY_HOST}" "${username}" "${password}" "${dry_run}"

  local image_count=0
  while IFS= read -r image; do
    if [[ -z "${image}" ]]; then
      continue
    fi
    mirror_image "${image}" "${JFROG_REGISTRY_HOST}" \
      "${JFROG_DOCKER_REPO}" "${dry_run}"
    image_count=$((image_count + 1))
  done < <(extract_images "${images_file}")

  log "Completed mirroring ${image_count} image(s)."
}

main "$@"
