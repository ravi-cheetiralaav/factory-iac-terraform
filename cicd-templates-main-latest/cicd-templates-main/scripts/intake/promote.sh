#!/usr/bin/env bash
# Move scan-passed artifacts in Artifactory. No local files.
# INTAKE_PROMOTE_ON_SCAN_FAIL=true also moves scan_failed (waiver). Report stays red.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=common.sh
source "${SCRIPT_DIR}/common.sh"
# shellcheck source=docker.sh
source "${SCRIPT_DIR}/docker.sh"

export PATH="${HOME}/.jfrog/bin:${PATH}"

TYPE="${INGEST_PACKAGE_TYPE:?}"
intake_repos_for_type "${TYPE}"

WAIVE_FAIL=false
case "${INTAKE_PROMOTE_ON_SCAN_FAIL:-false}" in
  true|TRUE|yes|YES|1) WAIVE_FAIL=true ;;
esac

if [ "${WAIVE_FAIL}" = "true" ]; then
  echo "[WARN] INTAKE_PROMOTE_ON_SCAN_FAIL=true: scan_failed and Maven blocked_sibling move to trusted"
  mapfile -t NAMES < <(intake_results list-status scan_passed scan_failed blocked_sibling)
else
  mapfile -t NAMES < <(intake_results list-status scan_passed)
fi
if [ "${#NAMES[@]}" -eq 0 ]; then
  echo "[INFO] No files to promote."
  exit 0
fi

is_waiver_item() {
  local status
  status="$(intake_item_field "$1" status)"
  [ "${status}" = "scan_failed" ] || [ "${status}" = "blocked_sibling" ]
}

scan_prop_for() {
  if is_waiver_item "$1"; then
    printf '%s' "failed"
  else
    printf '%s' "passed"
  fi
}

record_promoted() {
  local base="$1"
  local detail="$2"
  local dest_path="${3:-}"
  if is_waiver_item "${base}"; then
    if [ -n "${dest_path}" ]; then
      intake_results add "${base}" promoted "waiver: ${detail}" repo_path="${dest_path}" scan_waived=true
    else
      intake_results add "${base}" promoted "waiver: ${detail}" scan_waived=true
    fi
  else
    if [ -n "${dest_path}" ]; then
      intake_results add "${base}" promoted "${detail}" repo_path="${dest_path}"
    else
      intake_results add "${base}" promoted "${detail}"
    fi
  fi
}

for base in "${NAMES[@]}"; do
  [ -n "${base}" ] || continue
  dest="$(intake_item_field "${base}" repo_path)"
  rel="$(intake_item_field "${base}" repo_relpath)"
  if [ -z "${dest}" ] && [ -n "${rel}" ]; then
    dest="$(intake_target_path "${rel}")"
  fi

  if [ "${TYPE}" = "docker" ] || [ "${TYPE}" = "oci" ]; then
    name="$(intake_item_field "${base}" image_name)"
    tag="$(intake_item_field "${base}" image_tag)"
    if [ -z "${name}" ] || [ -z "${tag}" ]; then
      echo "[WARN] Skip ${TYPE} promote ${base}: missing image_name/image_tag"
      intake_results add "${base}" promote_failed "missing image_name or image_tag"
      continue
    fi
    dest="$(intake_docker_layout "${QUARANTINE_REPO}" "${name}" "${tag}")"
    trusted="$(intake_docker_layout "${TRUSTED_REPO}" "${name}" "${tag}")"
    echo "[INFO] docker-promote ${name}:${tag} ${QUARANTINE_REPO} -> ${TRUSTED_REPO} (type=${TYPE})"
    set +e
    jf rt docker-promote "${name}" "${QUARANTINE_REPO}" "${TRUSTED_REPO}" --source-tag="${tag}" --target-tag="${tag}" --copy=false
    rc=$?
    set -e
    if [ "${rc}" -eq 0 ]; then
      jf rt sp "${trusted}/manifest.json" "scan.status=$(scan_prop_for "${base}")" || true
      record_promoted "${base}" "moved ${name}:${tag} to ${TRUSTED_REPO}" "${trusted}"
    else
      intake_results add "${base}" promote_failed "jf rt docker-promote failed for ${name}:${tag}"
      echo "[WARN] Promote failed for ${base}"
    fi
    continue
  fi

  if [ -z "${dest}" ]; then
    echo "[WARN] Skip promote ${base}: no repo_path"
    intake_results add "${base}" promote_failed "no Artifactory path"
    continue
  fi
  trusted="${dest/${QUARANTINE_REPO}/${TRUSTED_REPO}}"
  if [ "${trusted}" = "${dest}" ]; then
    trusted="$(intake_trusted_path "${rel:-${base}}")"
  fi

  echo "[INFO] Promote ${base} ${dest} -> ${trusted}"
  trusted_hits="$(intake_artifactory_hits "${trusted}")"
  if [ "${trusted_hits}" != "0" ]; then
    echo "[INFO] Already in trusted: ${trusted}"
    record_promoted "${base}" "already in ${trusted}"
    continue
  fi

  q_hits="$(intake_artifactory_hits "${dest}")"
  if [ "${q_hits}" = "0" ]; then
    echo "[WARN] Not found in quarantine: ${dest}"
    intake_results add "${base}" promote_failed "source missing at ${dest}"
    continue
  fi

  echo "[INFO] Moving ${dest} -> ${trusted}"
  set +e
  jf rt move "${dest}" "${trusted}" --flat=true
  rc=$?
  set -e
  if [ "${rc}" -eq 0 ]; then
    jf rt sp "${trusted}" "scan.status=$(scan_prop_for "${base}")" || true
    record_promoted "${base}" "moved to ${trusted}"
  else
    intake_results add "${base}" promote_failed "jf rt move failed to ${trusted}"
    echo "[WARN] Promote failed for ${base}"
  fi
done
