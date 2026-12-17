#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=common.sh
source "${SCRIPT_DIR}/common.sh"

TYPE="${INGEST_PACKAGE_TYPE:?}"
SRC="$(intake_download_dir)"
DST="$(intake_validated_dir)"
mkdir -p "${DST}"

if ! intake_implemented_type "${TYPE}"; then
  echo "[ERROR] No validator for type '${TYPE}'." >&2
  exit 1
fi

validator=""
case "${TYPE}" in
  nuget) validator="${SCRIPT_DIR}/validate-nuget.py" ;;
  maven) validator="${SCRIPT_DIR}/validate-maven.py" ;;
  terraform) validator="${SCRIPT_DIR}/validate-terraform.py" ;;
  ansible) validator="${SCRIPT_DIR}/validate-ansible.py" ;;
  packer) validator="${SCRIPT_DIR}/validate-packer.py" ;;
  docker) validator="${SCRIPT_DIR}/validate-docker.py" ;;
  oci) validator="${SCRIPT_DIR}/validate-oci.py" ;;
  helm) validator="${SCRIPT_DIR}/validate-helm.py" ;;
  rpm) validator="${SCRIPT_DIR}/validate-rpm.py" ;;
  debian) validator="${SCRIPT_DIR}/validate-debian.py" ;;
  alpine) validator="${SCRIPT_DIR}/validate-alpine.py" ;;
  exe) validator="${SCRIPT_DIR}/validate-exe.py" ;;
  generic-others) validator="${SCRIPT_DIR}/validate-generic-others.py" ;;
  *)
    echo "[ERROR] No validator script for type '${TYPE}'." >&2
    exit 1
    ;;
esac

json_field() {
  python3 -c 'import json,sys; print(json.loads(sys.argv[1]).get(sys.argv[2],""))' "$1" "$2"
}

mapfile -t FILES < <(find "${SRC}" -type f | sort)
if [ "${#FILES[@]}" -eq 0 ]; then
  echo "[ERROR] Nothing to validate under ${SRC}" >&2
  exit 1
fi

for file in "${FILES[@]}"; do
  base="$(basename "${file}")"
  if intake_skip_file "${base}"; then
    continue
  fi

  set +e
  output="$(python3 "${validator}" "${file}" 2>&1)"
  rc=$?
  set -e

  if [ "${rc}" -eq 0 ]; then
    pkg_id="$(json_field "${output}" package_id)"
    version="$(json_field "${output}" version)"
    reason="$(json_field "${output}" reason)"
    repo_relpath="$(json_field "${output}" repo_relpath)"
    # Flatten GCS prefix folders (ingestion-pipeline/terraform/*.zip). Maven
    # uses repo_relpath (GAV). Helm uses repo_relpath (chart/file.tgz).
    # Packer prefix is added at publish time.
    copy_to="${repo_relpath:-${base}}"
    mkdir -p "$(dirname "${DST}/${copy_to}")"
    cp -f "${file}" "${DST}/${copy_to}"
    image_name="$(json_field "${output}" image_name)"
    image_tag="$(json_field "${output}" image_tag)"
    extra=()
    if [ -n "${image_name}" ]; then extra+=("image_name=${image_name}"); fi
    if [ -n "${image_tag}" ]; then extra+=("image_tag=${image_tag}"); fi
    intake_results add "${base}" validated "${reason}" package_id="${pkg_id}" version="${version}" repo_relpath="${copy_to}" "${extra[@]}"
    echo "[INFO] OK ${base} (${reason})"
  else
    reason="$(python3 -c 'import json,sys
try:
    print(json.loads(sys.argv[1]).get("reason","validation failed"))
except Exception:
    print(sys.argv[1][:200] or "validation failed")
' "${output}" 2>/dev/null || printf '%s' "${output}")"
    intake_results add "${base}" validation_failed "${reason}"
    echo "[WARN] FAIL ${base}: ${reason}"
  fi
done

if [ "${TYPE}" = "maven" ]; then
  while IFS= read -r blocked; do
    [ -z "${blocked}" ] && continue
    echo "[WARN] Blocked sibling ${blocked} (partial Maven GAV)"
    find "${DST}" -type f -name "${blocked}" -delete
  done < <(intake_results block-maven-siblings)
fi

# Free disk on this pod; publish still uses validated/.
rm -rf "${SRC}"
echo "[INFO] Removed ${SRC} after validation."
