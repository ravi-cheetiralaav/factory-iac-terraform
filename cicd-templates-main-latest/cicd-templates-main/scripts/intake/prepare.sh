#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=common.sh
source "${SCRIPT_DIR}/common.sh"

TYPE="${INGEST_PACKAGE_TYPE:-}"
URI="${INGEST_SOURCE_URI:-}"

if [ -z "${TYPE}" ]; then
  echo "[ERROR] INGEST_PACKAGE_TYPE is required." >&2
  exit 1
fi
if [ -z "${URI}" ]; then
  echo "[ERROR] INGEST_SOURCE_URI is required (s3://bucket/prefix)." >&2
  exit 1
fi
case "${URI}" in
  s3://*) ;;
  *)
    echo "[ERROR] INGEST_SOURCE_URI must start with s3:// (got '${URI}')." >&2
    exit 1
    ;;
esac

if ! intake_repos_for_type "${TYPE}"; then
  exit 1
fi

if ! intake_implemented_type "${TYPE}"; then
  echo "[ERROR] Package type '${TYPE}' is not implemented yet. Implemented: ${INGEST_IMPLEMENTED_TYPES:-nuget}." >&2
  exit 1
fi

mkdir -p "$(intake_work_dir)" "$(intake_download_dir)" "$(intake_validated_dir)"
intake_results init
echo "[INFO] Prepare OK: type=${TYPE} uri=${URI} quarantine=${QUARANTINE_REPO} trusted=${TRUSTED_REPO}"
