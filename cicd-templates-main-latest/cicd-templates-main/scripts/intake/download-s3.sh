#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=common.sh
source "${SCRIPT_DIR}/common.sh"

URI="${INGEST_SOURCE_URI:?INGEST_SOURCE_URI is required}"
DEST="$(intake_download_dir)"
mkdir -p "${DEST}"

case "${URI}" in
  s3://*) ;;
  *)
    echo "[ERROR] INGEST_SOURCE_URI must start with s3:// (got '${URI}')." >&2
    exit 1
    ;;
esac

if ! command -v aws >/dev/null 2>&1; then
  echo "[ERROR] aws is not on PATH. Use the rebuilt devops-tools:5.0.0 image." >&2
  exit 1
fi
if [ -z "${S3_ACCESS_KEY_ID:-}" ] || [ -z "${S3_SECRET_ACCESS_KEY:-}" ]; then
  echo "[ERROR] S3_ACCESS_KEY_ID and S3_SECRET_ACCESS_KEY are required." >&2
  exit 1
fi
if [ -z "${S3_CA_FILE:-}" ] || [ ! -f "${S3_CA_FILE}" ]; then
  echo "[ERROR] S3_CA_FILE must be the GDC org CA bundle (gdc-solutions-org-ca-bundle.crt)." >&2
  exit 1
fi

export AWS_ACCESS_KEY_ID="${S3_ACCESS_KEY_ID}"
export AWS_SECRET_ACCESS_KEY="${S3_SECRET_ACCESS_KEY}"
export AWS_DEFAULT_REGION="${S3_REGION:-us-east-1}"
export AWS_CA_BUNDLE="${S3_CA_FILE}"
mkdir -p "${HOME}/.aws"
cat > "${HOME}/.aws/config" <<EOF
[default]
region = ${AWS_DEFAULT_REGION}
s3 =
    addressing_style = path
EOF

ENDPOINT="${S3_ENDPOINT:-https://objectstorage.gdc-solutions-org.us-west10-a.google.gdch.test}"
echo "[INFO] Downloading ${URI} -> ${DEST}"
if [ "${URI%/}" != "${URI}" ]; then
  aws s3 cp --recursive --only-show-errors --endpoint-url "${ENDPOINT}" "${URI}" "${DEST}/"
else
  aws s3 cp --only-show-errors --endpoint-url "${ENDPOINT}" "${URI}" "${DEST}/"
fi

mapfile -t FILES < <(find "${DEST}" -type f | sort)
if [ "${#FILES[@]}" -eq 0 ]; then
  echo "[ERROR] No files downloaded from ${URI}" >&2
  exit 1
fi

count=0
for file in "${FILES[@]}"; do
  base="$(basename "${file}")"
  if intake_skip_file "${base}"; then
    echo "[INFO] Skipping ${base}"
    continue
  fi
  intake_results add "${base}" downloaded
  count=$((count + 1))
done

if [ "${count}" -eq 0 ]; then
  echo "[ERROR] No ingestible files after skipping INFO.txt/checksums." >&2
  exit 1
fi

echo "[INFO] Downloaded ${count} ingestible file(s)."
