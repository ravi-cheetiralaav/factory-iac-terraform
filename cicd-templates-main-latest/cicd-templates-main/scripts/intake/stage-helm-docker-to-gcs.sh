#!/usr/bin/env bash
# =============================================================================
# stage-helm-docker-to-gcs.sh
#
# Internet-connected machine. Stages artifacts for the intake pipeline:
#   helm   - download the chart .tgz from the chart repo URL (no helm repo add),
#            find images via helm template, upload the tgz and each image tar
#   docker - docker pull one image, save as .tar, upload
#
# Defaults match intake prefixes:
#   gs://c-artifact-dependency-transfer/ingestion-pipeline/helm/
#   gs://c-artifact-dependency-transfer/ingestion-pipeline/docker/
#
# Needs: gcloud (authenticated), docker (daemon running).
# Helm mode also needs helm (to fetch the tgz; helm template unless --chart-only).
# --chart-only skips docker.
# =============================================================================

set -euo pipefail

DEFAULT_HELM_URI="gs://artifacts-intake/helm/"
DEFAULT_DOCKER_URI="gs://artifacts-intake/docker/"

die() { echo "[ERROR] $*" >&2; exit 1; }
info() { echo "[INFO]  $*"; }
step() { echo ""; echo "---- $* ----"; }

usage() {
  cat <<EOF
Stage a Helm chart and/or Docker image(s) into the intake GCS prefixes.

USAGE
  $(basename "$0") helm   <repo-url> <chart> <version>  [options]
  $(basename "$0") docker <image:tag>                   [options]

OPTIONS
  --helm-uri URI     GCS prefix for charts   (default: ${DEFAULT_HELM_URI})
  --docker-uri URI   GCS prefix for image tars (default: ${DEFAULT_DOCKER_URI})
  --chart-only       Helm mode: upload the chart .tgz only. Do not parse or push images.
  -h, --help         Show this help

EXAMPLES
  $(basename "$0") helm https://kubernetes.github.io/ingress-nginx ingress-nginx 4.11.3
  $(basename "$0") helm https://charts.bitnami.com/bitnami nginx 18.3.1 --helm-uri gs://my-bucket/helm/
  $(basename "$0") helm https://charts.bitnami.com/bitnami nginx 18.3.1 --chart-only

  $(basename "$0") docker alpine:3.20
  $(basename "$0") docker registry.k8s.io/pause:3.10 --docker-uri gs://my-bucket/docker/

WHAT GETS UPLOADED
  helm           - <chart>-<version>.tgz  to the helm prefix
                 - one <name>_<tag>.tar per image found in helm template (to docker prefix)
  helm --chart-only
                 - <chart>-<version>.tgz only
  docker         - one <name>_<tag>.tar for the image you passed

Tar names match intake validate-docker (example: alpine:3.20 -> alpine_3.20.tar).
EOF
}

need_cmd() {
  local cmd="$1"
  local hint="$2"
  command -v "$cmd" >/dev/null 2>&1 || die "'${cmd}' is not installed or not on PATH. ${hint}"
}

ensure_gs_prefix() {
  local uri="$1"
  local name="$2"
  case "${uri}" in
    gs://*) ;;
    *) die "${name} must start with gs:// (got '${uri}')" ;;
  esac
  [[ "${uri}" == */ ]] || uri="${uri}/"
  printf '%s' "${uri}"
}

tar_name_for_image() {
  python3 -c '
import sys
image = sys.argv[1].split("@", 1)[0]
for prefix in ("docker.io/library/", "docker.io/", "index.docker.io/library/", "index.docker.io/"):
    if image.startswith(prefix):
        image = image[len(prefix):]
        break
if ":" in image.rsplit("/", 1)[-1]:
    name, tag = image.rsplit(":", 1)
else:
    name, tag = image, "latest"
name = name.replace("/", "_")
print(f"{name}_{tag}.tar")
' "$1"
}

extract_images_from_template() {
  python3 -c '
import re, sys
text = sys.stdin.read()
seen = []
# Same line only. \s would also eat the newline and then take the next YAML key
# (image:\n  pullPolicy: -> "pullPolicy:").
for match in re.finditer(r"(?im)^[ \t]*image:[ \t]+(\S+)", text):
    img = match.group(1).strip().strip(chr(34) + chr(39) + ",")
    if not img or "{{" in img or img.startswith("#") or img.endswith(":"):
        continue
    if not re.match(r"^[A-Za-z0-9][A-Za-z0-9._/-]*(?::[A-Za-z0-9._-]+)?(?:@[A-Za-z0-9:._-]+)?$", img):
        continue
    if img not in seen:
        seen.append(img)
        print(img)
'
}

check_gcloud() {
  need_cmd gcloud "Install Google Cloud SDK and run: gcloud auth login"
  if ! gcloud auth list --filter=status:ACTIVE --format="value(account)" 2>/dev/null | grep -q .; then
    die "gcloud is not authenticated. Run: gcloud auth login"
  fi
  info "gcloud: $(gcloud auth list --filter=status:ACTIVE --format='value(account)' | head -n1)"
}

check_docker() {
  need_cmd docker "Install Docker Desktop / Engine and start the daemon."
  if ! docker info >/dev/null 2>&1; then
    die "Docker is installed but the daemon is not running (docker info failed). Start Docker and retry."
  fi
  info "docker: $(docker version --format '{{.Client.Version}}' 2>/dev/null || echo present)"
}

save_and_upload_image() {
  local image="$1"
  local dest_uri="$2"
  local work="$3"
  local tar_name
  tar_name="$(tar_name_for_image "${image}")"
  local tar_path="${work}/${tar_name}"

  info "docker pull ${image}"
  docker pull "${image}"
  info "docker save -> ${tar_name}"
  docker save -o "${tar_path}" "${image}"
  info "upload ${tar_name} -> ${dest_uri}"
  gcloud storage cp "${tar_path}" "${dest_uri}"
  echo "        ${dest_uri}${tar_name}"
}

MODE=""
REPO_URL=""
CHART=""
VERSION=""
IMAGE=""
HELM_URI="${DEFAULT_HELM_URI}"
DOCKER_URI="${DEFAULT_DOCKER_URI}"
CHART_ONLY=false

if [[ $# -eq 0 || "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
  usage
  exit 0
fi

MODE="$1"
shift
case "${MODE}" in
  helm)
    [[ $# -ge 3 ]] || die "helm mode needs: helm <repo-url> <chart> <version>. See --help."
    REPO_URL="$1"
    CHART="$2"
    VERSION="$3"
    shift 3
    case "${REPO_URL}" in
      http://*|https://*) ;;
      *) die "repo-url must be http(s)://... (the chart repo that has index.yaml). Got '${REPO_URL}'." ;;
    esac
    ;;
  docker)
    [[ $# -ge 1 ]] || die "docker mode needs: docker <image:tag>. See --help."
    IMAGE="$1"
    shift
    ;;
  *)
    die "Unknown mode '${MODE}'. Use helm or docker. See --help."
    ;;
esac

while [[ $# -gt 0 ]]; do
  case "$1" in
    --helm-uri)
      [[ $# -ge 2 ]] || die "--helm-uri needs a gs:// value"
      HELM_URI="$2"
      shift 2
      ;;
    --docker-uri)
      [[ $# -ge 2 ]] || die "--docker-uri needs a gs:// value"
      DOCKER_URI="$2"
      shift 2
      ;;
    --chart-only)
      CHART_ONLY=true
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      die "Unknown argument: $1. See --help."
      ;;
  esac
done

if [[ "${CHART_ONLY}" == true && "${MODE}" != "helm" ]]; then
  die "--chart-only applies to helm mode only."
fi

HELM_URI="$(ensure_gs_prefix "${HELM_URI}" "--helm-uri")"
if [[ "${CHART_ONLY}" != true ]]; then
  DOCKER_URI="$(ensure_gs_prefix "${DOCKER_URI}" "--docker-uri")"
fi

echo "=============================================="
echo " Stage Helm / Docker to GCS"
echo " Mode:       ${MODE}"
if [[ "${MODE}" == "helm" ]]; then
  echo " Repo URL:   ${REPO_URL}"
  echo " Chart:      ${CHART}"
  echo " Version:    ${VERSION}"
  echo " Helm URI:   ${HELM_URI}"
  if [[ "${CHART_ONLY}" == true ]]; then
    echo " Images:     skipped (--chart-only)"
  else
    echo " Docker URI: ${DOCKER_URI}"
  fi
else
  echo " Image:      ${IMAGE}"
  echo " Docker URI: ${DOCKER_URI}"
fi
echo "=============================================="

step "1. Check tools"
check_gcloud
if [[ "${CHART_ONLY}" != true ]]; then
  check_docker
fi
if [[ "${MODE}" == "helm" ]]; then
  need_cmd helm "Install Helm 3 (used to download the chart .tgz and list images)."
  info "helm: $(helm version --short 2>/dev/null || helm version 2>/dev/null | head -n1)"
fi

WORK="$(mktemp -d "${TMPDIR:-/tmp}/intake-stage.XXXXXX")"
trap 'rm -rf "${WORK}"' EXIT
info "Work dir: ${WORK} (deleted on exit)"

if [[ "${MODE}" == "docker" ]]; then
  step "2. Pull, save, upload image"
  save_and_upload_image "${IMAGE}" "${DOCKER_URI}" "${WORK}"
  echo ""
  info "Finished. Image tar is in ${DOCKER_URI}"
  exit 0
fi

step "2. Download chart .tgz from ${REPO_URL}"
info "helm pull ${CHART} --repo ${REPO_URL} --version ${VERSION}"
if ! helm pull "${CHART}" --repo "${REPO_URL}" --version "${VERSION}" --destination "${WORK}"; then
  die "Could not download ${CHART} ${VERSION} from ${REPO_URL}.
Check the repo URL (it must serve index.yaml), chart name, and version.
Example: $0 helm https://kubernetes.github.io/ingress-nginx ingress-nginx 4.11.3"
fi

CHART_TGZ="$(find "${WORK}" -maxdepth 1 -type f \( -name '*.tgz' -o -name '*.tar.gz' \) | head -n1)"
[[ -n "${CHART_TGZ}" ]] || die "helm pull did not produce a .tgz in ${WORK}"
info "Chart file: $(basename "${CHART_TGZ}")"

IMAGES=()
if [[ "${CHART_ONLY}" == true ]]; then
  info "Chart only. Skipping helm template and image upload."
else
  step "3. Find images (helm template)"
  mapfile -t IMAGES < <(helm template intake-preview "${CHART_TGZ}" | extract_images_from_template)
  if [[ "${#IMAGES[@]}" -eq 0 ]]; then
    echo "[WARN] No image: lines found in helm template output. Chart will still be uploaded."
  else
    info "Found ${#IMAGES[@]} image(s):"
    for img in "${IMAGES[@]}"; do
      echo "        - ${img}"
    done
  fi
fi

step "4. Upload helm chart"
info "upload $(basename "${CHART_TGZ}") -> ${HELM_URI}"
gcloud storage cp "${CHART_TGZ}" "${HELM_URI}"
echo "        ${HELM_URI}$(basename "${CHART_TGZ}")"

if [[ "${#IMAGES[@]}" -gt 0 ]]; then
  step "5. Pull, save, upload images"
  idx=0
  for img in "${IMAGES[@]}"; do
    idx=$((idx + 1))
    echo ""
    info "[${idx}/${#IMAGES[@]}] ${img}"
    save_and_upload_image "${img}" "${DOCKER_URI}" "${WORK}"
  done
fi

echo ""
info "Finished."
info "Helm:   ${HELM_URI}$(basename "${CHART_TGZ}")"
if [[ "${#IMAGES[@]}" -gt 0 ]]; then
  info "Docker: ${#IMAGES[@]} tar(s) in ${DOCKER_URI}"
fi
