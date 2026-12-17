#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=common.sh
source "${SCRIPT_DIR}/common.sh"
# shellcheck source=docker.sh
source "${SCRIPT_DIR}/docker.sh"
# shellcheck source=oci.sh
source "${SCRIPT_DIR}/oci.sh"

export PATH="${HOME}/.jfrog/bin:${PATH}"

TYPE="${INGEST_PACKAGE_TYPE:?}"
intake_repos_for_type "${TYPE}"
SRC="$(intake_validated_dir)"

publish_docker_image() {
  local file="$1"
  local base="$2"
  local name tag dest trusted host src_ref dest_ref copy_flags unpacked
  name="$(intake_item_field "${base}" image_name)"
  tag="$(intake_item_field "${base}" image_tag)"
  if [ -z "${name}" ] || [ -z "${tag}" ]; then
    echo "[WARN] Skip docker publish ${base}: missing image_name/image_tag"
    intake_results add "${base}" publish_failed "missing image_name or image_tag from validation"
    return 0
  fi
  dest="$(intake_docker_layout "${QUARANTINE_REPO}" "${name}" "${tag}")"
  trusted="$(intake_docker_layout "${TRUSTED_REPO}" "${name}" "${tag}")"

  trusted_hits="$(intake_artifactory_hits "${trusted}/manifest.json")"
  if [ "${trusted_hits}" = "0" ]; then
    trusted_hits="$(intake_artifactory_hits "${trusted}/")"
  fi
  if [ "${trusted_hits}" != "0" ]; then
    echo "[INFO] Already in trusted: ${trusted}"
    intake_results add "${base}" already_trusted "already in ${TRUSTED_REPO}" repo_path="${dest}" image_name="${name}" image_tag="${tag}"
    return 0
  fi

  q_hits="$(intake_artifactory_hits "${dest}/manifest.json")"
  if [ "${q_hits}" = "0" ]; then
    q_hits="$(intake_artifactory_hits "${dest}/")"
  fi
  if [ "${q_hits}" != "0" ]; then
    echo "[INFO] Already in quarantine (skip push): ${dest}"
    intake_results add "${base}" publish_skipped_exists "already in ${QUARANTINE_REPO}" repo_path="${dest}" image_name="${name}" image_tag="${tag}"
    return 0
  fi

  intake_ensure_crane
  host="$(intake_docker_registry_host)"
  unpacked="$(intake_work_dir)/docker-unpacked-${base}.tar"
  tar_path="$(intake_docker_archive_tar "${file}" "${unpacked}")"
  dest_ref="${host}/${QUARANTINE_REPO}/${name}:${tag}"
  echo "[INFO] crane push ${base} -> ${dest_ref}"
  set +e
  if intake_crane_insecure; then
    crane push --insecure "${tar_path}" "${dest_ref}"
  else
    crane push "${tar_path}" "${dest_ref}"
  fi
  rc=$?
  set -e
  rm -f "${unpacked}"
  if [ "${rc}" -eq 0 ]; then
    intake_results add "${base}" published "pushed ${name}:${tag} to ${QUARANTINE_REPO}" repo_path="${dest}" image_name="${name}" image_tag="${tag}"
  else
    intake_results add "${base}" publish_failed "crane push failed for ${dest_ref}"
    echo "[WARN] Docker push failed for ${base}"
  fi
}

publish_oci_artifact() {
  local file="$1"
  local base="$2"
  local name tag dest trusted host dest_ref unpacked insecure
  name="$(intake_item_field "${base}" image_name)"
  tag="$(intake_item_field "${base}" image_tag)"
  if [ -z "${name}" ] || [ -z "${tag}" ]; then
    echo "[WARN] Skip oci publish ${base}: missing image_name/image_tag"
    intake_results add "${base}" publish_failed "missing image_name or image_tag from validation"
    return 0
  fi
  dest="$(intake_docker_layout "${QUARANTINE_REPO}" "${name}" "${tag}")"
  trusted="$(intake_docker_layout "${TRUSTED_REPO}" "${name}" "${tag}")"

  trusted_hits="$(intake_artifactory_hits "${trusted}/manifest.json")"
  if [ "${trusted_hits}" = "0" ]; then
    trusted_hits="$(intake_artifactory_hits "${trusted}/")"
  fi
  if [ "${trusted_hits}" != "0" ]; then
    echo "[INFO] Already in trusted: ${trusted}"
    intake_results add "${base}" already_trusted "already in ${TRUSTED_REPO}" repo_path="${dest}" image_name="${name}" image_tag="${tag}"
    return 0
  fi

  q_hits="$(intake_artifactory_hits "${dest}/manifest.json")"
  if [ "${q_hits}" = "0" ]; then
    q_hits="$(intake_artifactory_hits "${dest}/")"
  fi
  if [ "${q_hits}" != "0" ]; then
    echo "[INFO] Already in quarantine (skip push): ${dest}"
    intake_results add "${base}" publish_skipped_exists "already in ${QUARANTINE_REPO}" repo_path="${dest}" image_name="${name}" image_tag="${tag}"
    return 0
  fi

  intake_ensure_flux
  host="$(intake_docker_registry_host)"
  unpacked="$(intake_work_dir)/oci-src-${base}"
  rm -rf "${unpacked}"
  mkdir -p "${unpacked}"
  case "${file}" in
    *.tar.gz|*.tgz) tar -xzf "${file}" -C "${unpacked}" ;;
    *) tar -xf "${file}" -C "${unpacked}" ;;
  esac
  dest_ref="oci://${host}/${QUARANTINE_REPO}/${name}:${tag}"
  insecure="$(intake_flux_insecure_flag)"
  # --source and --revision are labels stored on the artifact.
  # They are not the GCS path. The tar contents are what gets packed.
  echo "[INFO] flux push ${base} -> ${dest_ref} source=local://${name} revision=${tag}"
  set +e
  if [ -n "${insecure}" ]; then
    flux push artifact "${dest_ref}" \
      --path "${unpacked}" \
      --source "local://${name}" \
      --revision "${tag}" \
      --creds "${JFROG_USER}:${JFROG_TOKEN}" \
      --ignore-paths ".git/" \
      "${insecure}"
  else
    flux push artifact "${dest_ref}" \
      --path "${unpacked}" \
      --source "local://${name}" \
      --revision "${tag}" \
      --creds "${JFROG_USER}:${JFROG_TOKEN}" \
      --ignore-paths ".git/"
  fi
  rc=$?
  set -e
  rm -rf "${unpacked}"
  if [ "${rc}" -eq 0 ]; then
    intake_results add "${base}" published "pushed ${name}:${tag} to ${QUARANTINE_REPO}" repo_path="${dest}" image_name="${name}" image_tag="${tag}"
  else
    intake_results add "${base}" publish_failed "flux push failed for ${dest_ref}"
    echo "[WARN] OCI push failed for ${base}"
  fi
}

mapfile -t FILES < <(find "${SRC}" -type f | sort)
if [ "${#FILES[@]}" -eq 0 ]; then
  echo "[INFO] No validated files to publish."
  exit 0
fi

for file in "${FILES[@]}"; do
  base="$(basename "${file}")"
  pub_status="$(intake_item_field "${base}" status)"
  if [ "${pub_status}" = "blocked_sibling" ] || [ "${pub_status}" = "validation_failed" ]; then
    echo "[INFO] Skip publish for ${base} (status=${pub_status})"
    continue
  fi
  if [ "${TYPE}" = "docker" ]; then
    publish_docker_image "${file}" "${base}"
    continue
  fi
  if [ "${TYPE}" = "oci" ]; then
    publish_oci_artifact "${file}" "${base}"
    continue
  fi

  rel="$(intake_rel_from_root "${SRC}" "${file}")"
  dest="$(intake_target_path "${rel}")"
  trusted="$(intake_trusted_path "${rel}")"

  trusted_hits="$(intake_artifactory_hits "${trusted}")"
  if [ "${trusted_hits}" != "0" ]; then
    echo "[INFO] Already in trusted: ${trusted}"
    intake_results add "${base}" already_trusted "already in ${TRUSTED_REPO}" repo_path="${dest}"
    continue
  fi

  q_hits="$(intake_artifactory_hits "${dest}")"
  if [ "${q_hits}" != "0" ]; then
    echo "[INFO] Already in quarantine (skip upload): ${dest}"
    intake_results add "${base}" publish_skipped_exists "already in ${QUARANTINE_REPO}" repo_path="${dest}"
    continue
  fi

  echo "[INFO] Uploading ${base} -> ${dest}"
  set +e
  jf rt upload "${file}" "${dest}" --flat=true
  rc=$?
  set -e
  if [ "${rc}" -eq 0 ]; then
    intake_results add "${base}" published "uploaded to ${dest}" repo_path="${dest}"
  else
    intake_results add "${base}" publish_failed "jf rt upload failed for ${dest}"
    echo "[WARN] Upload failed for ${base}"
  fi
done
