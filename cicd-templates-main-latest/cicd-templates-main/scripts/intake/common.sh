#!/usr/bin/env bash
# Shared helpers for artifact intake scripts. Source this file; do not execute.

set -euo pipefail

intake_work_dir() {
  printf '%s' "${INTAKE_WORK_DIR:-${CI_PROJECT_DIR:-.}/intake-work}"
}

intake_download_dir() {
  printf '%s' "$(intake_work_dir)/download"
}

intake_validated_dir() {
  printf '%s' "$(intake_work_dir)/validated"
}

intake_results_py() {
  local scripts_dir
  scripts_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
  printf '%s' "${scripts_dir}/results.py"
}

intake_results() {
  python3 "$(intake_results_py)" "$@"
}

intake_item_field() {
  python3 -c 'import json,os,sys
p=os.environ["INTAKE_RESULTS_JSON"]
name, field=sys.argv[1], sys.argv[2]
data=json.load(open(p,encoding="utf-8"))
for i in data.get("items",[]):
    if i.get("name")==name:
        print(i.get(field) or "")
        break
' "$1" "$2"
}

intake_artifactory_hits() {
  local pattern="$1"
  set +e
  local json
  json="$(jf rt search --format=json "${pattern}" 2>/dev/null)"
  local rc=$?
  set -e
  if [ "${rc}" -ne 0 ] || [ -z "${json}" ]; then
    printf '0'
    return 0
  fi
  python3 -c 'import json,sys
raw=sys.argv[1]
try:
    data=json.loads(raw)
except Exception:
    print(0)
    raise SystemExit
if isinstance(data, list):
    print(len(data))
elif isinstance(data, dict):
    print(len(data.get("results") or []))
else:
    print(0)
' "${json}"
}

# Platform URL with /artifactory stripped (Xray lives at <host>/xray).
# Host used for Artifactory (no /artifactory suffix). INTAKE_XRAY_URL overrides Xray.
intake_jfrog_origin() {
  local url="${JFROG_URL:?}"
  url="${url%/}"
  url="${url%/artifactory}"
  printf '%s' "${url}"
}

intake_xray_base_url() {
  if [ -n "${INTAKE_XRAY_URL:-}" ]; then
    printf '%s' "${INTAKE_XRAY_URL%/}"
    return 0
  fi
  printf '%s/xray' "$(intake_jfrog_origin)"
}

intake_skip_file() {
  local base="$1"
  case "${base}" in
    INFO.txt|INFO.TXT) return 0 ;;
    SHA256SUMS|SHA256SUMS.sig|SHA256SUMS.txt) return 0 ;;
    maven-metadata.xml|maven-metadata.xml.*) return 0 ;;
    _remote.repositories|resolver-status.properties) return 0 ;;
    *.sha256|*.md5|*.sha1|*.sha512|*.asc|*.sig|*.lastUpdated) return 0 ;;
  esac
  return 1
}

intake_implemented_type() {
  local wanted="$1"
  local implemented="${INGEST_IMPLEMENTED_TYPES:-nuget}"
  local item
  IFS=',' read -r -a items <<< "${implemented}"
  for item in "${items[@]}"; do
    item="$(echo "${item}" | tr -d '[:space:]')"
    if [ "${item}" = "${wanted}" ]; then
      return 0
    fi
  done
  return 1
}

intake_repos_for_type() {
  # Sets QUARANTINE_REPO, TRUSTED_REPO, TARGET_PREFIX (may be empty).
  local ptype="$1"
  TARGET_PREFIX=""
  case "${ptype}" in
    nuget)
      QUARANTINE_REPO="${INTAKE_NUGET_QUARANTINE_REPO:-nuget-quarantine-local}"
      TRUSTED_REPO="${INTAKE_NUGET_TRUSTED_REPO:-nuget-trusted-local}"
      ;;
    npm)
      QUARANTINE_REPO="${INTAKE_NPM_QUARANTINE_REPO:-npm-quarantine-local}"
      TRUSTED_REPO="${INTAKE_NPM_TRUSTED_REPO:-npm-trusted-local}"
      ;;
    maven)
      QUARANTINE_REPO="${INTAKE_MAVEN_QUARANTINE_REPO:-maven-quarantine-local}"
      TRUSTED_REPO="${INTAKE_MAVEN_TRUSTED_REPO:-maven-trusted-local}"
      ;;
    pypi)
      QUARANTINE_REPO="${INTAKE_PYPI_QUARANTINE_REPO:-pypi-quarantine-local}"
      TRUSTED_REPO="${INTAKE_PYPI_TRUSTED_REPO:-pypi-trusted-local}"
      ;;
    docker)
      QUARANTINE_REPO="${INTAKE_DOCKER_QUARANTINE_REPO:-docker-quarantine-local}"
      TRUSTED_REPO="${INTAKE_DOCKER_TRUSTED_REPO:-docker-trusted-local}"
      ;;
    oci)
      QUARANTINE_REPO="${INTAKE_OCI_QUARANTINE_REPO:-oci-quarantine-local}"
      TRUSTED_REPO="${INTAKE_OCI_TRUSTED_REPO:-oci-trusted-local}"
      ;;
    helm)
      QUARANTINE_REPO="${INTAKE_HELM_QUARANTINE_REPO:-helm-quarantine-local}"
      TRUSTED_REPO="${INTAKE_HELM_TRUSTED_REPO:-helm-trusted-local}"
      ;;
    terraform)
      QUARANTINE_REPO="${INTAKE_TERRAFORM_QUARANTINE_REPO:-terraform-quarantine-local}"
      TRUSTED_REPO="${INTAKE_TERRAFORM_TRUSTED_REPO:-terraform-trusted-local}"
      ;;
    ansible)
      QUARANTINE_REPO="${INTAKE_ANSIBLE_QUARANTINE_REPO:-ansible-quarantine-local}"
      TRUSTED_REPO="${INTAKE_ANSIBLE_TRUSTED_REPO:-ansible-trusted-local}"
      ;;
    rpm)
      QUARANTINE_REPO="${INTAKE_RPM_QUARANTINE_REPO:-rpm-quarantine-local}"
      TRUSTED_REPO="${INTAKE_RPM_TRUSTED_REPO:-rpm-trusted-local}"
      ;;
    debian)
      QUARANTINE_REPO="${INTAKE_DEBIAN_QUARANTINE_REPO:-debian-quarantine-local}"
      TRUSTED_REPO="${INTAKE_DEBIAN_TRUSTED_REPO:-debian-trusted-local}"
      ;;
    alpine)
      QUARANTINE_REPO="${INTAKE_ALPINE_QUARANTINE_REPO:-alpine-quarantine-local}"
      TRUSTED_REPO="${INTAKE_ALPINE_TRUSTED_REPO:-alpine-trusted-local}"
      ;;
    exe)
      QUARANTINE_REPO="${INTAKE_GENERIC_QUARANTINE_REPO:-generic-quarantine-local}"
      TRUSTED_REPO="${INTAKE_GENERIC_TRUSTED_REPO:-generic-trusted-local}"
      TARGET_PREFIX="${INTAKE_EXE_PREFIX:-exe}"
      ;;
    generic-others)
      QUARANTINE_REPO="${INTAKE_GENERIC_QUARANTINE_REPO:-generic-quarantine-local}"
      TRUSTED_REPO="${INTAKE_GENERIC_TRUSTED_REPO:-generic-trusted-local}"
      TARGET_PREFIX="${INTAKE_GENERIC_OTHERS_PREFIX:-others}"
      ;;
    kubernetes)
      QUARANTINE_REPO="${INTAKE_GENERIC_QUARANTINE_REPO:-generic-quarantine-local}"
      TRUSTED_REPO="${INTAKE_GENERIC_TRUSTED_REPO:-generic-trusted-local}"
      TARGET_PREFIX="${INTAKE_KUBERNETES_PREFIX:-kubernetes}"
      ;;
    packer)
      QUARANTINE_REPO="${INTAKE_GENERIC_QUARANTINE_REPO:-generic-quarantine-local}"
      TRUSTED_REPO="${INTAKE_GENERIC_TRUSTED_REPO:-generic-trusted-local}"
      TARGET_PREFIX="${INTAKE_PACKER_PREFIX:-packer}"
      ;;
    *)
      echo "[ERROR] Unknown package type: ${ptype}" >&2
      return 1
      ;;
  esac
}

intake_rel_from_root() {
  local root="$1"
  local file="$2"
  local rel="${file#"${root}"/}"
  printf '%s' "${rel}"
}

intake_target_path() {
  local filename="$1"
  if [ -n "${TARGET_PREFIX:-}" ]; then
    printf '%s/%s/%s' "${QUARANTINE_REPO}" "${TARGET_PREFIX}" "${filename}"
  else
    printf '%s/%s' "${QUARANTINE_REPO}" "${filename}"
  fi
}

intake_trusted_path() {
  local filename="$1"
  if [ -n "${TARGET_PREFIX:-}" ]; then
    printf '%s/%s/%s' "${TRUSTED_REPO}" "${TARGET_PREFIX}" "${filename}"
  else
    printf '%s/%s' "${TRUSTED_REPO}" "${filename}"
  fi
}
