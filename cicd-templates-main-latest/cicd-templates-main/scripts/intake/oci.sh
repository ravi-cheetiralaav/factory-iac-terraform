#!/usr/bin/env bash
# OCI config intake helpers. Source after common.sh and docker.sh.
# flux push artifact talks to the registry itself. No Docker engine.

intake_ensure_flux() {
  export PATH="${HOME}/.intake/bin:${HOME}/.jfrog/bin:${PATH}"
  if command -v flux >/dev/null 2>&1; then
    echo "[INFO] Using flux: $(command -v flux)"
    return 0
  fi
  echo "[ERROR] flux is not on PATH. Use devops-tools:5.0.0 or newer." >&2
  return 1
}

# Plain HTTP and IP registries have no usable public certificate.
intake_flux_insecure_flag() {
  case "${JFROG_URL:-}" in
    http://*)
      printf '%s' "--insecure-registry"
      return 0
      ;;
  esac
  local host
  host="$(intake_docker_registry_host)"
  if [[ "${host}" =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+(:[0-9]+)?$ ]]; then
    printf '%s' "--insecure-registry"
  fi
}
