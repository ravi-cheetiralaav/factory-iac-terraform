#!/usr/bin/env bash
# Docker intake helpers (daemonless). Source from publish/scan/promote. Needs common.sh.

intake_docker_registry_host() {
  local url="${JFROG_URL:-}"
  url="${url#https://}"
  url="${url#http://}"
  printf '%s' "${url%%/*}"
}

intake_docker_layout() {
  local repo="$1"
  local name="$2"
  local tag="$3"
  printf '%s/%s/%s' "${repo}" "${name}" "${tag}"
}

# HTTP registries have no certificate. HTTPS uses the runner SSL_CERT_FILE.
intake_crane_insecure() {
  case "${JFROG_URL:-}" in
    http://*) return 0 ;;
  esac
  return 1
}

intake_ensure_crane() {
  if command -v crane >/dev/null 2>&1; then
    echo "[INFO] Using crane: $(command -v crane)"
    return 0
  fi
  echo "[ERROR] crane is not on PATH. Use devops-tools:5.0.0 or newer." >&2
  return 1
}

# Prints the tar path crane push reads. Uncompresses .tar.gz to $2.
intake_docker_archive_tar() {
  local file="$1"
  local unpacked="$2"
  case "${file}" in
    *.tar.gz|*.tgz)
      gzip -dc "${file}" > "${unpacked}"
      printf '%s' "${unpacked}"
      ;;
    *)
      printf '%s' "${file}"
      ;;
  esac
}
