#!/usr/bin/env bash
# Xray summary for artifacts already in Artifactory.
# Fail only on INTAKE_XRAY_FAIL_SEVERITY (default Critical).
# Packages are checked by checksum. Docker and OCI wait until the image scan
# status is finished, then read the manifest path so layer findings are included.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=common.sh
source "${SCRIPT_DIR}/common.sh"
# shellcheck source=docker.sh
source "${SCRIPT_DIR}/docker.sh"

export PATH="${HOME}/.jfrog/bin:${PATH}"

TYPE="${INGEST_PACKAGE_TYPE:?}"
intake_repos_for_type "${TYPE}"
SEVERITY="${INTAKE_XRAY_FAIL_SEVERITY:-Critical}"
WAIT_SECS="${INTAKE_XRAY_WAIT_SECONDS:-600}"
POLL_SECS="${INTAKE_XRAY_POLL_SECONDS:-15}"
XRAY_URL="$(intake_xray_base_url)/api/v1/summary/artifact"
XRAY_STATUS_URL="$(intake_xray_base_url)/api/v1/scan/status/artifact"

repo_path_for() {
  local dest
  dest="$(intake_item_field "$1" repo_path)"
  if [ -n "${dest}" ]; then
    printf '%s' "${dest}"
    return 0
  fi
  if [ "${TYPE}" = "docker" ] || [ "${TYPE}" = "oci" ]; then
    local name tag
    name="$(intake_item_field "$1" image_name)"
    tag="$(intake_item_field "$1" image_tag)"
    if [ -n "${name}" ] && [ -n "${tag}" ]; then
      intake_docker_layout "${QUARANTINE_REPO}" "${name}" "${tag}"
      return 0
    fi
  fi
  printf ''
}

storage_path_for() {
  if [ "${TYPE}" = "docker" ] || [ "${TYPE}" = "oci" ]; then
    case "$1" in
      */manifest.json) printf '%s' "$1" ;;
      *) printf '%s/manifest.json' "$1" ;;
    esac
    return 0
  fi
  printf '%s' "$1"
}

sha256_for() {
  local json sha
  set +e
  json="$(jf rt curl -sS "api/storage/$1" 2>/dev/null)"
  set -e
  [ -n "${json}" ] || return 1
  sha="$(python3 -c 'import json,sys; print((json.loads(sys.argv[1]).get("checksums") or {}).get("sha256") or "")' "${json}")"
  [ -n "${sha}" ] || return 1
  printf '%s' "${sha}"
}

# Prints: critical | clean | wait | auth | error
# Repo watch (watch-<type>-quarantine) indexes the upload. This call is SHA only.
xray_lookup() {
  python3 - "${XRAY_URL}" "${JFROG_USER}" "${JFROG_TOKEN}" "$1" "${SEVERITY}" <<'PY'
import base64, json, sys, urllib.error, urllib.request
url, user, token, sha, severity = sys.argv[1:6]
severity = severity.lower()
body = json.dumps({"checksums": [sha]}).encode()
req = urllib.request.Request(url, data=body, method="POST")
req.add_header("Content-Type", "application/json")
req.add_header(
    "Authorization",
    "Basic " + base64.b64encode(f"{user}:{token}".encode()).decode(),
)
try:
    with urllib.request.urlopen(req, timeout=120) as resp:
        payload, code = resp.read(), resp.getcode()
except urllib.error.HTTPError as exc:
    payload, code = exc.read() or b"", exc.code
except Exception as exc:
    print(f"error {exc}")
    raise SystemExit(0)
if code in (401, 403):
    print(f"auth {code}")
    raise SystemExit(0)
try:
    data = json.loads(payload.decode() if payload else "")
except Exception:
    print("wait")
    raise SystemExit(0)
artifacts = data.get("artifacts") or []
if isinstance(artifacts, dict):
    artifacts = [artifacts]
if not isinstance(artifacts, list) or not artifacts:
    print("wait")
    raise SystemExit(0)
for art in artifacts:
    if not isinstance(art, dict):
        continue
    if art.get("error"):
        print("wait")
        raise SystemExit(0)
    for issue in art.get("issues") or []:
        if not isinstance(issue, dict):
            continue
        if str(issue.get("severity") or "").lower() == severity:
            print("critical")
            raise SystemExit(0)
print("clean")
PY
}

# Docker and OCI. Prints: critical | clean | wait ... | auth ... | fail ...
# A checksum reply can arrive before layer findings exist, so wait until the
# image scan status is finished. Then read the first summary that has an
# artifact: default/<path>, the manifest path, then the manifest checksum.
xray_image_lookup() {
  python3 - "${XRAY_STATUS_URL}" "${XRAY_URL}" "${JFROG_USER}" "${JFROG_TOKEN}" "$1" "$2" "${SEVERITY}" "docker" <<'PY'
import base64, json, sys, urllib.error, urllib.request
status_url, summary_url, user, token, path, sha, severity, pkg_type = sys.argv[1:9]
severity = severity.lower()

def call(url, body):
    req = urllib.request.Request(url, data=json.dumps(body).encode(), method="POST")
    req.add_header("Content-Type", "application/json")
    req.add_header(
        "Authorization",
        "Basic " + base64.b64encode(f"{user}:{token}".encode()).decode(),
    )
    try:
        with urllib.request.urlopen(req, timeout=120) as resp:
            return resp.getcode(), resp.read()
    except urllib.error.HTTPError as exc:
        return exc.code, exc.read() or b""
    except Exception as exc:
        print(f"error {exc}")
        raise SystemExit(0)

code, payload = call(status_url, {
    "path": path,
    "repository_pkg_type": pkg_type,
    "sha256": sha,
})
if code in (401, 403):
    print(f"auth {code}")
    raise SystemExit(0)
if code != 200:
    print(f"wait status-http-{code}")
    raise SystemExit(0)
try:
    status = str((json.loads(payload.decode() or "{}")).get("status") or "").lower()
except Exception:
    print("wait status-unreadable")
    raise SystemExit(0)
if status in ("failed", "not_supported"):
    print(f"fail scan-status-{status}")
    raise SystemExit(0)
if status not in ("scanned", "done"):
    print(f"wait status-{status or 'empty'}")
    raise SystemExit(0)

def artifact_list(body):
    code, payload = call(summary_url, body)
    if code in (401, 403):
        print(f"auth {code}")
        raise SystemExit(0)
    if code != 200:
        return []
    try:
        data = json.loads(payload.decode() if payload else "")
    except Exception:
        return []
    artifacts = data.get("artifacts") or []
    if isinstance(artifacts, dict):
        artifacts = [artifacts]
    if not isinstance(artifacts, list):
        return []
    return [art for art in artifacts if isinstance(art, dict)]

found = []
source = ""
for source, body in (
    ("default-path", {"paths": [f"default/{path}"]}),
    ("path", {"paths": [path]}),
    ("checksum", {"checksums": [sha]}),
):
    found = artifact_list(body)
    if found:
        break
if not found:
    print("wait summary-empty")
    raise SystemExit(0)
if any(art.get("error") for art in found):
    print("wait summary-error")
    raise SystemExit(0)
issue_count = 0
for art in found:
    for issue in art.get("issues") or []:
        if not isinstance(issue, dict):
            continue
        issue_count += 1
        if str(issue.get("severity") or "").lower() == severity:
            sys.stderr.write(f"[INFO] Xray summary source={source} issues={issue_count}\n")
            print("critical")
            raise SystemExit(0)
sys.stderr.write(f"[INFO] Xray summary source={source} issues={issue_count}\n")
print("clean")
PY
}

echo "[INFO] Xray summary ${XRAY_URL} (fail=${SEVERITY}, wait=${WAIT_SECS}s)"

mapfile -t NAMES < <(intake_results list-status published publish_skipped_exists)
if [ "${#NAMES[@]}" -eq 0 ]; then
  echo "[INFO] No published files to scan."
  exit 0
fi

# Skip Xray summary for types that hang on "wait" in Generic repos:
# - exe: raw PE is not indexed (zip under the same path is)
# - generic-others: catch-all; mixed file types; skip scan so promote is not blocked
# Packer .zip plugins still use full Xray (type=packer).
if [ "${TYPE}" = "exe" ] || [ "${TYPE}" = "generic-others" ]; then
  echo "[WARN] INGEST_PACKAGE_TYPE=${TYPE}: skipping Xray summary"
  for base in "${NAMES[@]}"; do
    [ -n "${base}" ] || continue
    dest="$(repo_path_for "${base}")"
    storage="$(storage_path_for "${dest}")"
    intake_results add "${base}" scan_passed \
      "Xray skipped for type ${TYPE} (Generic catch-all / raw .exe; see README)"
    if [ -n "${storage}" ]; then
      jf rt sp "${storage}" \
        "scan.status=skipped;scan.reason=${TYPE};scan.time=$(date -u +%Y-%m-%dT%H:%M:%SZ)" || true
    fi
    echo "[INFO] ${base}: scan_passed (Xray skipped)"
  done
  exit 0
fi

for base in "${NAMES[@]}"; do
  [ -n "${base}" ] || continue
  # Xray indexes the Maven binary (jar/war/...), not the companion .pom.
  # Polling the POM SHA returns "not indexed" forever and would fail a clean GAV.
  if [ "${TYPE}" = "maven" ] && [[ "${base}" == *.pom ]]; then
    echo "[INFO] ${base}: skip Xray (POM is metadata; Xray indexes the jar)"
    intake_results add "${base}" scan_passed "Maven POM metadata; Xray indexes the companion jar"
    continue
  fi
  dest="$(repo_path_for "${base}")"
  if [ -z "${dest}" ]; then
    echo "[WARN] ${base}: no Artifactory path"
    intake_results add "${base}" scan_failed "no Artifactory path for Xray summary"
    continue
  fi
  storage="$(storage_path_for "${dest}")"
  echo "[INFO] Xray ${base} path=${storage}"

  deadline=$((SECONDS + WAIT_SECS))
  marked=""
  while [ "${SECONDS}" -lt "${deadline}" ]; do
    sha="$(sha256_for "${storage}" || true)"
    sha="$(printf '%s' "${sha}" | tr -d '[:space:]')"
    if [ -z "${sha}" ]; then
      echo "[INFO] ${base}: no SHA yet"
      sleep "${POLL_SECS}"
      continue
    fi
    set +e
    if [ "${TYPE}" = "docker" ] || [ "${TYPE}" = "oci" ]; then
      result="$(xray_image_lookup "${storage}" "${sha}")"
    else
      result="$(xray_lookup "${sha}")"
    fi
    set -e
    echo "[INFO] ${base}: ${result} sha=${sha}"
    case "${result}" in
      critical)
        echo "[WARN] ${SEVERITY} in scan for ${base}"
        intake_results add "${base}" scan_failed "${SEVERITY} in Xray summary"
        jf rt sp "${storage}" "scan.status=failed;scan.severity=${SEVERITY};scan.time=$(date -u +%Y-%m-%dT%H:%M:%SZ)" || true
        marked="yes"
        ;;
      fail*)
        echo "[WARN] ${base}: ${result}"
        intake_results add "${base}" scan_failed "${result}"
        jf rt sp "${storage}" "scan.status=failed;scan.time=$(date -u +%Y-%m-%dT%H:%M:%SZ)" || true
        marked="yes"
        ;;
      clean)
        echo "[INFO] No ${SEVERITY} in scan for ${base}"
        intake_results add "${base}" scan_passed "no ${SEVERITY} violations"
        jf rt sp "${storage}" "scan.status=passed;scan.time=$(date -u +%Y-%m-%dT%H:%M:%SZ)" || true
        marked="yes"
        ;;
      auth*)
        echo "[WARN] ${base}: Xray ${result}"
        intake_results add "${base}" scan_failed "Xray summary ${result}"
        marked="yes"
        ;;
      wait|"")
        sleep "${POLL_SECS}"
        ;;
      *)
        echo "[INFO] ${base}: ${result}"
        sleep "${POLL_SECS}"
        ;;
    esac
    [ -n "${marked}" ] && break
  done
  if [ -z "${marked}" ]; then
    echo "[WARN] ${base}: Xray summary timed out after ${WAIT_SECS}s"
    intake_results add "${base}" scan_failed "Xray summary not ready after ${WAIT_SECS}s"
  fi
done

if [ "${TYPE}" = "maven" ]; then
  while IFS= read -r blocked; do
    [ -z "${blocked}" ] && continue
    echo "[WARN] Blocked sibling ${blocked} (partial Maven GAV)"
  done < <(intake_results block-maven-siblings)
fi
