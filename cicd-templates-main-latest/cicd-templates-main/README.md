---
title: GitLab Platform Templates Self-Service Guide
description: Single-file self-service guide for consuming GitLab platform templates with workflows, jobs, variables, images, and execution customization.
author: Platform Engineering

keywords:
  - gitlab
  - ci/cd
  - templates
  - self-service
  - workflows
  - variables
estimated_reading_time: 20
---

## Overview

This is the single source of truth for self-service CI/CD template consumption.

## Table of Contents

1. [Quick Start](#quick-start)
2. [Folder Structure](#folder-structure)
3. [Workflow Map](#workflow-map)
4. [Jobs Catalog](#jobs-catalog)
5. [Variables Reference](#variables-reference)
6. [Mandatory Variables Matrix](#mandatory-variables-matrix)
7. [images.yml Reference](#imagesyml-reference)
8. [Execution Customization](#execution-customization)
9. [Consumer Overrides](#consumer-overrides)

## Quick Start

1. Choose a workflow from [Workflow Map](#workflow-map).
2. Set variables from [Variables Reference](#variables-reference).
3. Validate mandatory settings in [Mandatory Variables Matrix](#mandatory-variables-matrix).
4. Run the pipeline.

Example include:

```yaml
include:
  - project: 'gcp-official/devsecops-platform/cicd-templates'
    ref: 'v1.0.0'
    file: 'gitlab-platform-templates/workflows/applications/java-maven-service.yml'
```

Pin `ref` to a release tag (`v1.0.0`, `v2.0.0`, and so on) so template behavior is stable and upgrades are intentional.

[Back to Table of Contents](#table-of-contents)

## Folder Structure

```text
cicd-templates/
  docs/
  jobs/
    ansible/
    docker/
    dotnet/
    intake/
    java/
    jfrog/
    kubernetes/
    npm/
    packer/
    python/
    quality/
    security/
    terraform/
    utilities/
  workflows/
    applications/
    infrastructure/
    platform/
  scripts/
    common/
    intake/
    jfrog/
    maven/
    npm/
    terraform/
```



Use `workflows/` for end-to-end usage and `jobs/` for custom composition.

[Back to Table of Contents](#table-of-contents)

## Workflow Map

| Workflow | What this workflow is for | Stage flow | Related job templates | Variables needed to run |
|---|---|---|---|---|
| `workflows/applications/docker-service.yml` | Container-only services: build on host Docker (tags `docker`+`linux`, no DinD), Xray scan, push to `docker-trusted-local`, startup verify | `docker-build -> container-security -> docker-push -> verification` | `jobs/docker/docker-runner.yml`, `jobs/docker/docker-build.yml`, `jobs/jfrog/jfrog-setup-offline.yml`, `jobs/jfrog/jfrog-docker-setup.yml`, `jobs/jfrog/xray-scan.yml`, `jobs/jfrog/publish-image.yml`, `jobs/docker/docker-startup-verification.yml` | `JFROG_URL` (e.g. `https://artifactory.local`), `JFROG_USER`, `JFROG_TOKEN`, `JFROG_DOCKER_REPO` (`docker-trusted-local`), optional `JFROG_DOCKER_REGISTRY` |
| `workflows/applications/dotnet-webapi-service.yml` | .NET API or backend services that need restore, build, test, publish, security scan, and provenance | `restore -> build -> test -> sast-secret-scan -> publish -> provenance` | `jobs/utilities/images.yml`, `jobs/jfrog/variables.yml`, `jobs/security/security-sast-secret.yml`, `jobs/dotnet/nuget-setup.yml`, `jobs/dotnet/dotnet-restore.yml`, `jobs/dotnet/dotnet-build.yml`, `jobs/dotnet/dotnet-test.yml`, `jobs/dotnet/dotnet-publish.yml`, `jobs/security/provenance.yml`, `jobs/jfrog/jfrog-setup.yml`, `jobs/jfrog/publish-artifact.yml` | `JFROG_URL`, `JFROG_USER`, `JFROG_TOKEN`, and one of `JFROG_REPO` or `JFROG_TARGET_PATH` |
| `workflows/applications/java-maven-service.yml` | Full Java service release flow including package, publish, containerization, verification, and release bundle evidence | `build -> test -> sast-secret-scan -> package -> publish -> docker-build -> container-security -> docker-push -> provenance -> release-bundle -> verification` | `jobs/utilities/images.yml`, `jobs/jfrog/variables.yml`, `jobs/java/variables.yml`, `jobs/security/security-sast-secret.yml`, `jobs/java/maven-setup.yml`, `jobs/java/maven-build.yml`, `jobs/java/maven-test.yml`, `jobs/java/maven-package.yml`, `jobs/security/provenance.yml`, `jobs/jfrog/jfrog-setup.yml`, `jobs/jfrog/publish-artifact.yml`, `jobs/jfrog/release-bundle.yml` | `JFROG_URL`, `JFROG_USER`, `JFROG_TOKEN`, and one of `JFROG_REPO` or `JFROG_TARGET_PATH` |
| `workflows/applications/npm-service.yml` | Node.js services or packages that require install, build, test, publish, and provenance generation | `install -> build -> test -> sast-secret-scan -> publish -> provenance` | `jobs/utilities/images.yml`, `jobs/jfrog/variables.yml`, `jobs/npm/variables.yml`, `jobs/security/security-sast-secret.yml`, `jobs/npm/setup.yml`, `jobs/npm/install.yml`, `jobs/npm/build.yml`, `jobs/npm/test.yml`, `jobs/npm/package.yml`, `jobs/security/provenance.yml`, `jobs/jfrog/jfrog-setup.yml`, `jobs/jfrog/publish-artifact.yml` | `JFROG_URL`, `JFROG_USER`, `JFROG_TOKEN`, and one of `JFROG_REPO` or `JFROG_TARGET_PATH` |
| `workflows/applications/python-service.yml` | Python services or packages with venv-based install, lint, test, publish, and provenance workflow | `install -> lint -> test -> sast-secret-scan -> publish -> provenance` | `jobs/utilities/images.yml`, `jobs/jfrog/variables.yml`, `jobs/python/variables.yml`, `jobs/security/security-sast-secret.yml`, `jobs/python/install.yml`, `jobs/python/lint.yml`, `jobs/python/test.yml`, `jobs/python/package.yml`, `jobs/security/provenance.yml`, `jobs/jfrog/jfrog-setup.yml`, `jobs/jfrog/publish-artifact.yml` | `JFROG_URL`, `JFROG_USER`, `JFROG_TOKEN`, and one of `JFROG_REPO` or `JFROG_TARGET_PATH` |
| `workflows/applications/quality-checks-advanced.yml` | Quality-only checks for repos that need linter preset selection without full build/deploy pipeline | `quality` | `jobs/utilities/images.yml`, `jobs/quality/megalinter.yml` | None mandatory, optional `QUALITY_PRESET` |
| `workflows/infrastructure/terraform-service.yml` | Terraform infrastructure lifecycle with provider mirror setup, policy scan, plan promotion, apply, and optional destroy | `prepare -> quality -> validate -> security -> plan -> publish -> download -> deploy -> cleanup` | `jobs/utilities/images.yml`, `jobs/terraform/variables.yml`, `jobs/terraform/setup.yml`, `jobs/terraform/fmt.yml`, `jobs/terraform/validate.yml`, `jobs/security/checkov.yml`, `jobs/terraform/plan.yml`, `jobs/jfrog/publish-artifact.yml`, `jobs/jfrog/download-artifact.yml`, `jobs/terraform/apply.yml`, `jobs/terraform/destroy.yml` | `ENVIRONMENT`, and for publish/download stages: `JFROG_URL`, `JFROG_USER`, `JFROG_TOKEN`, `JFROG_REPO` |
| `workflows/infrastructure/terraform-module.yml` | Lightweight Terraform module CI for format, validate, and security checks (no plan/apply/publish/download) | `prepare -> quality -> validate -> security` | `jobs/utilities/images.yml`, `jobs/terraform/variables.yml`, `jobs/terraform/setup.yml`, `jobs/terraform/fmt.yml`, `jobs/terraform/validate.yml`, `jobs/security/checkov.yml` | `JFROG_URL`, `JFROG_USER`, `JFROG_TOKEN`, `JFROG_REPO` (for provider download in setup) |
| `workflows/infrastructure/ansible-service.yml` | Ansible playbook deploy: lint, syntax check, deploy to inventory hosts, and a manual rollback | `version -> quality -> validate -> deploy -> rollback` | `jobs/utilities/images.yml`, `jobs/utilities/semantic-version.yml`, `jobs/ansible/variables.yml`, `jobs/ansible/setup.yml`, `jobs/ansible/lint.yml`, `jobs/ansible/syntax.yml`, `jobs/ansible/deploy.yml`, `jobs/ansible/rollback.yml` | `ANSIBLE_PRIVATE_KEY` for deploy. Optional `ENVIRONMENT`, `JFROG_URL`, `JFROG_USER`, `JFROG_TOKEN` when `requirements.yml` is installed from JFrog |
| `workflows/infrastructure/packer-ansible-image.yml` | Packer builds a GCE image and Ansible hardens it inside the build. Lint and syntax only; no Ansible deploy. Export to GCS stays in the consumer pipeline | `prepare -> quality -> validate -> security -> build -> publish` | `jobs/utilities/images.yml`, `jobs/packer/variables.yml`, `jobs/packer/setup.yml`, `jobs/packer/init.yml`, `jobs/packer/fmt.yml`, `jobs/packer/validate.yml`, `jobs/packer/build.yml`, `jobs/ansible/variables.yml`, `jobs/ansible/setup.yml`, `jobs/ansible/lint.yml`, `jobs/ansible/syntax.yml`, `jobs/security/checkov.yml`, `jobs/jfrog/jfrog-setup.yml`, `jobs/jfrog/jfrog-setup-offline.yml`, `jobs/jfrog/publish-artifact.yml` | `OS_TYPE`, `ENVIRONMENT`, `OS_VERSION`, `JFROG_URL`. Add `JFROG_USER`, `JFROG_TOKEN`, and `JFROG_REPO` to publish the Packer manifest |
| `workflows/infrastructure/packer-service.yml` | Runs the consumer Packer code as written (any builder). Does not add GCE image settings or Ansible checks | `prepare -> quality -> validate -> security -> build -> publish` | `jobs/utilities/images.yml`, `jobs/packer/variables.yml`, `jobs/packer/setup.yml`, `jobs/packer/init.yml`, `jobs/packer/fmt.yml`, `jobs/packer/validate.yml`, `jobs/packer/build.yml`, `jobs/security/checkov.yml`, `jobs/jfrog/jfrog-setup.yml`, `jobs/jfrog/jfrog-setup-offline.yml`, `jobs/jfrog/publish-artifact.yml` | `JFROG_URL`. Add `JFROG_USER`, `JFROG_TOKEN`, and `JFROG_REPO` to publish a manifest. Optional `PACKER_TEMPLATE_DIR`, `PACKER_VAR_FILE`, `PACKER_BUILD_ARGS` |
| `workflows/platform/artifact-intake.yml` | Imports packages from GDC object storage, validates and publishes them to quarantine, scans with JFrog Xray, promotes eligible artifacts, and reports results | `prepare -> ingest -> scan -> promote -> report` | `jobs/intake/variables.yml`, `jobs/jfrog/jfrog-setup-offline.yml`, `jobs/intake/crane-setup.yml`, `jobs/intake/common.yml`, `jobs/intake/prepare.yml`, `jobs/intake/ingest.yml`, `jobs/intake/scan.yml`, `jobs/intake/promote.yml`, `jobs/intake/report.yml` | `INGEST_PACKAGE_TYPE`, `INGEST_SOURCE_URI`, `JFROG_URL`, `JFROG_USER`, `JFROG_TOKEN`, `S3_ACCESS_KEY_ID`, `S3_SECRET_ACCESS_KEY` |

[Back to Table of Contents](#table-of-contents)

## Jobs Catalog

### utilities

| Job file | Purpose | Typical dependencies | Key variables |
|---|---|---|---|
| `jobs/utilities/images.yml` | Provides centralized container image defaults for all jobs so teams can pin or override versions in one place | Included before stack-specific jobs and workflows | `*_IMAGE`, `*_DIND_SERVICE` |
| `jobs/utilities/approvals.yml` | Adds manual approval gates for staging and production with optional group membership validation | Pipelines with deploy/promote stages, optional protected environments, optional API token for group checks | `APPROVAL_ENFORCE_GROUP`, `APPROVAL_GROUP_STAGING`, `APPROVAL_GROUP_PRODUCTION` |
| `jobs/utilities/semantic-version.yml` | Computes semantic `BUILD_VERSION` and exports dotenv for downstream artifact and image tagging | Git history/tags available, downstream jobs using dotenv output | `SEMVER_MODE`, `SEMVER_TAG_PATTERN`, `SEMVER_VERSION_FILE` |

### quality

| Job file | Purpose | Typical dependencies | Key variables |
|---|---|---|---|
| `jobs/quality/megalinter.yml` | Runs MegaLinter to execute selected quality and security linters and publish reports | `jobs/utilities/images.yml`, repository files matching enabled linters | `ENABLE_LINTERS`, `DISABLE_LINTERS`, `MEGALINTER_IMAGE` |

### security

| Job file | Purpose | Typical dependencies | Key variables |
|---|---|---|---|
| `jobs/security/security-sast-secret.yml` | Imports GitLab SAST and secret-detection jobs and binds them to a shared scan stage | Stage named `sast-secret-scan` in parent workflow, language-specific source files for analyzers | Stage binding only (`sast-secret-scan`) |
| `jobs/security/provenance.yml` | Builds SLSA-style provenance JSON that records build inputs, artifacts, and pipeline metadata | Upstream package/image jobs, usually `docker-push` and packaging outputs | `PROVENANCE_ENTRYPOINT`, `PROVENANCE_JAR_ARTIFACT` |
| `jobs/security/checkov.yml` | Runs Checkov against Terraform and stores JSON scan artifacts | Terraform files in target directory, optional security stage in workflow | `CHECKOV_TARGET_DIR`, `CHECKOV_SOFT_FAIL`, `CHECKOV_OPTS` |

### intake

| Job file | Purpose | Typical dependencies | Key variables |
|---|---|---|---|
| `jobs/intake/variables.yml` | Defines intake package types, GCS source, tool locations, scan behavior, and quarantine/trusted repositories | Included by `workflows/platform/artifact-intake.yml` | `INGEST_PACKAGE_TYPE`, `INGEST_SOURCE_URI`, `INTAKE_*` |
| `jobs/intake/common.yml` | Resolves intake scripts locally or clones the configured templates ref; sets common job defaults and report artifacts | Intake stage jobs and shared runner/image configuration | `CICD_TEMPLATES_PROJECT`, `CICD_TEMPLATES_REF`, `INTAKE_IMAGE` |
| `jobs/intake/crane-setup.yml` | Logs crane in to Artifactory for Docker intake. The binary is on the runner image | `intake:ingest` and Docker package type | `JFROG_URL`, `JFROG_USER`, `JFROG_TOKEN` |
| `jobs/intake/prepare.yml` | Validates required intake parameters and rejects unsupported package types before ingest | Intake parameters | `INGEST_PACKAGE_TYPE`, `INGEST_SOURCE_URI` |
| `jobs/intake/ingest.yml` | Downloads source objects from GCS, validates packages, and publishes them to quarantine | Prepare job, GCS access, offline JFrog CLI setup | `INGEST_SOURCE_URI`, `JFROG_URL`, `JFROG_USER`, `JFROG_TOKEN` |
| `jobs/intake/scan.yml` | Scans quarantined artifacts with JFrog Xray | Successful ingest and JFrog credentials | `INTAKE_XRAY_*`, `INTAKE_XRAY_FAIL_SEVERITY` |
| `jobs/intake/promote.yml` | Promotes scan-passed artifacts from quarantine to trusted repositories | Scan results and JFrog credentials | `INTAKE_PROMOTE_ON_SCAN_FAIL`, `INTAKE_*_QUARANTINE_REPO`, `INTAKE_*_TRUSTED_REPO` |
| `jobs/intake/report.yml` | Produces intake counts and Markdown/JSON reports; fails the pipeline when files failed | Results from prior intake stages | `INTAKE_RESULTS_JSON`, `INTAKE_REPORT_MD` |

The intake workflow uses scripts under `scripts/intake/` for package-specific validation, GCS download, quarantine publishing, Xray scanning, promotion, and reporting. The currently implemented package types are `nuget`, `maven`, `terraform`, `ansible`, `packer`, `docker`, `helm`, `oci`, `rpm`, `debian`, `alpine`, `exe`, and `generic-others`.

| `INGEST_PACKAGE_TYPE` | Quarantine repo | Trusted repo | Notes |
|---|---|---|---|
| `rpm` | `rpm-quarantine-local` | `rpm-trusted-local` | `.rpm` with RPM magic |
| `debian` | `debian-quarantine-local` | `debian-trusted-local` | `.deb` with ar `!<arch>` magic |
| `alpine` | `alpine-quarantine-local` | `alpine-trusted-local` | `.apk` gzip control tar with `.PKGINFO`. Flat upload, same as rpm/debian. The image Dockerfile chooses the Alpine repo URL |
| `exe` | `generic-quarantine-local` | `generic-trusted-local` | Path prefix `exe/` (same pattern as packer). `.exe` with MZ header. **Xray summary is skipped** for raw `.exe` (Xray indexes `.zip` under the same path, not PE binaries). Artifacts are marked `scan_passed` with reason `Xray skipped` and can promote |
| `oci` | `oci-quarantine-local` | `oci-trusted-local` | One config tar per tool. **File name must be `<name>_<version>.tar`** (or `.tar.gz`). The version is the part after the last underscore. Example: `gitlab-config_1.2.0.tar` becomes `gitlab-config:1.2.0`. A colon in the file name is rejected. Flux packs the tar and pushes it to quarantine; scan and promote follow the other types |
| `generic-others` | `generic-quarantine-local` | `generic-trusted-local` | Path prefix `others/` (`INTAKE_GENERIC_OTHERS_PREFIX`). Any non-empty file. **Xray summary is skipped** (same as `exe`) so mixed file types do not hang the scan job |

### jfrog

| Job file | Purpose | Typical dependencies | Key variables |
|---|---|---|---|
| `jobs/jfrog/variables.yml` | Defines shared JFrog defaults used by publish, scan, and release jobs | Included before JFrog jobs and workflows | `JFROG_URL`, `JFROG_REPO`, `JFROG_DOCKER_REPO` |
| `jobs/jfrog/jfrog-setup.yml` | Installs JFrog CLI, configures server profile, and optionally validates connectivity | Valid JFrog credentials (`JFROG_URL`, `JFROG_USER`, `JFROG_TOKEN`) | `JFROG_ENFORCE_CONNECTIVITY` |
| `jobs/jfrog/jfrog-setup-offline.yml` | Configures the JFrog CLI already on the runner image. Does not download the CLI from the internet | Air-gapped Packer and intake jobs, `JFROG_URL`, `JFROG_USER`, `JFROG_TOKEN` | `JFROG_URL`, `JFROG_USER`, `JFROG_TOKEN` |
| `jobs/jfrog/jfrog-docker-setup.yml` | Resolves JFrog Docker registry host and performs Docker login/logout helpers | Docker-enabled runner, valid JFrog Docker credentials | `JFROG_URL`, `JFROG_USER`, `JFROG_TOKEN` |
| `jobs/jfrog/download-artifact.yml` | Downloads artifacts from JFrog Artifactory for downstream stages (verify, deploy, scan) | JFrog CLI setup and source repository/path pattern | `JFROG_DOWNLOAD_REPO`, `JFROG_DOWNLOAD_PATH`, `JFROG_PROJECT_KEY` |
| `jobs/jfrog/publish-artifact.yml` | Uploads build outputs to JFrog Artifactory and optionally publishes build-info metadata | Upstream build/package artifacts, JFrog CLI setup, target repo/path variables | `JFROG_ARTIFACT_GLOB`, `JFROG_TARGET_PATH`, `JFROG_PUBLISH_BUILD_INFO` |
| `jobs/jfrog/publish-image.yml` | Loads local Docker image tar artifact, retags it, and pushes to JFrog Docker repository | Upstream `docker-build` artifact, Docker login setup, Docker repo config | `DOCKER_PUSH_TAG`, `DOCKER_PUSH_ARTIFACT`, `DOCKER_PUSH_DOTENV` |
| `jobs/jfrog/xray-scan.yml` | Loads local image and runs on-demand `jf docker scan` (default watch `watch-docker-quarantine`) | Upstream `docker-build` artifact, host Docker, offline JFrog CLI | `JFROG_URL`, `JFROG_USER`, `JFROG_TOKEN`; optional `XRAY_SCAN_WATCHES` / `XRAY_SCAN_REPO_PATH` / `XRAY_SCAN_PROJECT` (one only), `XRAY_SCAN_GENERATE_SBOM` |
| `jobs/jfrog/release-bundle.yml` | Collects evidence, uploads files, and creates a signed release bundle in JFrog. `jfrog-release-bundle-signed` runs first and requires `JFROG_SIGNING_KEY`; `jfrog-evidence-create` runs after it completes (both jobs are skipped when `JFROG_SIGNING_KEY` is absent) | Published artifacts, optional security/provenance outputs, signing key | `JFROG_RB_NAME`, `JFROG_SIGNING_KEY`, `JFROG_EVIDENCE_LIST` |
| `jobs/jfrog/release-bundle-promote.yml` | Promotes an existing JFrog release bundle to a target environment through the standalone `jfrog-release-bundle-promote` manual job | Existing release bundle, JFrog CLI setup, target environment variable | `JFROG_RB_NAME`, `JFROG_RB_PROMOTE_ENV`, `JFROG_RB_VERSION` |

### docker

| Job file | Purpose | Typical dependencies | Key variables |
|---|---|---|---|
| `jobs/docker/docker-build.yml` | Builds Docker image from Dockerfile and exports image tar artifact for later jobs | Docker-in-Docker service, repository Dockerfile | `DOCKER_BUILD_CONTEXT`, `DOCKER_BUILD_DOCKERFILE`, `DOCKER_BUILD_TAG` |
| `jobs/docker/docker-sign.yml` | Signs pushed image digest with cosign for supply-chain trust | Upstream image push output (`JFROG_IMAGE_TAG`), OIDC token, Docker login | `DOCKER_SIGN_TLS_CERTDIR` |
| `jobs/docker/docker-signature-verification.yml` | Verifies cosign signature against pushed image digest | Upstream `docker-push` and signing jobs, Docker login | `VERIFY_IMAGE_TAG`, `VERIFY_DOCKER_TLS_CERTDIR` |
| `jobs/docker/docker-startup-verification.yml` | Pulls image, starts container, and verifies running state | Upstream `docker-push` output, Docker login, available port mapping | `VERIFY_CONTAINER_PORT_MAP`, `VERIFY_MAX_STARTUP_ATTEMPTS` |

### java

| Job file | Purpose | Typical dependencies | Key variables |
|---|---|---|---|
| `jobs/java/variables.yml` | Central Java/Maven defaults for build, test, package, and mirror behavior | Included before Maven job templates | `MAVEN_CLI_OPTS`, `MAVEN_MIRROR_URL`, `PACKAGE_ARTIFACT_PATH` |
| `jobs/java/maven-setup.yml` | Generates Maven settings and configures JFrog mirror/auth when enabled | JFrog credentials for mirror mode, Maven runtime image | `MAVEN_ENFORCE_JFROG_ONLY`, `MAVEN_MIRROR_URL` |
| `jobs/java/maven-build.yml` | Compiles Java source using Maven and publishes build artifacts | Maven setup include, source and pom files | `BUILD_CACHE_KEY`, `BUILD_CHECKSTYLE_OPTS` |
| `jobs/java/maven-test.yml` | Runs unit and integration tests and publishes JUnit reports | Compilable project and test sources, Maven setup | `TEST_CACHE_KEY`, `TEST_MAVEN_CLI_OPTS` |
| `jobs/java/maven-package.yml` | Packages JAR/WAR artifacts and stores outputs for downstream publish jobs | Successful compile/test path, Maven setup, package stage | `PACKAGE_SKIP_TESTS_OPTS`, `PACKAGE_ARTIFACT_PATH` |

### dotnet

| Job file | Purpose | Typical dependencies | Key variables |
|---|---|---|---|
| `jobs/dotnet/nuget-setup.yml` | Prepares NuGet source config, credentials, and optional JFrog-only enforcement | JFrog credentials when private feed is used | `NUGET_SOURCE_URL`, `NUGET_REPO`, `NUGET_ENFORCE_JFROG_ONLY` |
| `jobs/dotnet/dotnet-restore.yml` | Restores NuGet dependencies using configured source and caches package data | NuGet setup include and valid project/solution path | `DOTNET_RESTORE_TARGET`, `DOTNET_RESTORE_OPTS` |
| `jobs/dotnet/dotnet-build.yml` | Compiles .NET project/solution using no-restore mode | Successful restore stage artifacts/cache | `DOTNET_BUILD_TARGET`, `DOTNET_BUILD_CONFIGURATION` |
| `jobs/dotnet/dotnet-test.yml` | Runs tests and publishes test result artifacts | Restored dependencies and test projects | `DOTNET_TEST_TARGET`, `DOTNET_TEST_RESULTS_DIR` |
| `jobs/dotnet/dotnet-publish.yml` | Publishes deployable output to configured directory | Restore/build completion and publish-capable project | `DOTNET_PUBLISH_TARGET`, `DOTNET_PUBLISH_OUTPUT_DIR` |
| `jobs/dotnet/msbuild-restore.yml` | Restores dependencies through MSBuild restore target | NuGet setup include and MSBuild-compatible solution/project | `MSBUILD_RESTORE_TARGET`, `MSBUILD_RESTORE_OPTS` |
| `jobs/dotnet/msbuild-build.yml` | Builds project/solution through MSBuild build target | Successful MSBuild restore stage | `MSBUILD_BUILD_TARGET`, `MSBUILD_BUILD_CONFIGURATION` |
| `jobs/dotnet/msbuild-test.yml` | Executes tests through MSBuild VSTest target | Built test assemblies and test-capable solution | `MSBUILD_TEST_TARGET`, `MSBUILD_TEST_RESULTS_DIR` |
| `jobs/dotnet/msbuild-publish.yml` | Publishes outputs through MSBuild publish target | Built project/solution and publish profile/output config | `MSBUILD_PUBLISH_TARGET`, `MSBUILD_PUBLISH_OUTPUT_DIR` |

### npm

| Job file | Purpose | Typical dependencies | Key variables |
|---|---|---|---|
| `jobs/npm/variables.yml` | Defines default npm commands, cache, and registry settings | Included before npm jobs | `NPM_INSTALL_COMMAND`, `NPM_BUILD_COMMAND`, `NPM_REGISTRY_REPO` |
| `jobs/npm/setup.yml` | Shared npm bootstrap that validates node/npm and writes registry auth to a project-scoped `.npmrc` | `JFROG_TOKEN` when private registry is enforced; no global npm config is mutated | `NPM_ENFORCE_JFROG_ONLY`, `NPM_REGISTRY_REPO`, `NPM_REGISTRY_URL` |
| `jobs/npm/install.yml` | Installs Node dependencies and caches `node_modules` for downstream jobs | `package.json` present, npm setup include | `NPM_INSTALL_COMMAND`, `NPM_NODE_MODULES_CACHE_PATH` |
| `jobs/npm/build.yml` | Runs project build command and stores output artifacts | Installed dependencies and build scripts | `NPM_BUILD_COMMAND` |
| `jobs/npm/test.yml` | Runs project tests and stores test artifacts | Installed dependencies and test scripts | `NPM_TEST_COMMAND` |
| `jobs/npm/package.yml` | Packages build output into a versioned tarball for downstream JFrog artifact upload | Build artifacts in `dist/`, `package.json` present | `NPM_BUILD_IMAGE`, `APP_NAME` |

### python

| Job file | Purpose | Typical dependencies | Key variables |
|---|---|---|---|
| `jobs/python/variables.yml` | Defines shared Python defaults for venv, requirements, lint, test, and package paths | Included before Python jobs | `PYTHON_VENV_DIR`, `PYTHON_REQUIREMENTS_FILE`, `PYTHON_PACKAGE_DIST_DIR` |
| `jobs/python/setup.yml` | Shared Python bootstrap that writes a project-scoped `pip.conf` (registry URL) and `~/.netrc` (auth), keeping credentials out of the index URL | `JFROG_TOKEN` when private pip index is used | `PYTHON_ENFORCE_JFROG_ONLY`, `PYTHON_PIP_INDEX_URL` |
| `jobs/python/install.yml` | Creates virtual environment and installs runtime/dev dependencies | Requirements file present, Python setup include | `PYTHON_REQUIREMENTS_FILE`, `PYTHON_REQUIREMENTS_DEV_FILE` |
| `jobs/python/lint.yml` | Runs linter from prepared virtual environment with fallback syntax checks | Upstream `install:python` artifacts (venv), lint tool availability | `PYTHON_LINT_PATH`, `PYTHON_LINT_STRICT` |
| `jobs/python/test.yml` | Runs tests (pytest or unittest) and publishes JUnit-compatible results | Upstream `install:python` artifacts (venv), test directory/module | `PYTHON_TEST_PATH`, `PYTHON_TEST_RESULTS_DIR` |
| `jobs/python/package.yml` | Builds Python distributions and packages them into a versioned tarball for downstream JFrog upload | Upstream install artifacts, packaging files (`pyproject.toml` or `setup.py`) | `PYTHON_PACKAGE_DIST_DIR`, `APP_NAME` |

### terraform

| Job file | Purpose | Typical dependencies | Key variables |
|---|---|---|---|
| `jobs/terraform/variables.yml` | Central Terraform defaults for root path, init/plan/apply behavior, workspace, and destroy gate | Included before Terraform lifecycle jobs | `TF_ROOT`, `TERRAFORM_WORKSPACE`, `TERRAFORM_ALLOW_DESTROY` |
| `jobs/terraform/setup.yml` | Pulls Terraform providers from the JFrog mirror into a filesystem mirror for air-gapped init | `TF_PROVIDERS`, `JFROG_URL`, provider zip in `TERRAFORM_PROVIDER_REPO` | `TF_PROVIDERS`, `TERRAFORM_PROVIDER_REPO`, `JFROG_URL` |
| `jobs/terraform/fmt.yml` | Verifies Terraform formatting consistency (`terraform fmt`) | Terraform files present under `TF_ROOT` | `TERRAFORM_FMT_OPTS`, `TERRAFORM_FMT_RECURSIVE` |
| `jobs/terraform/validate.yml` | Initializes providers/modules and validates Terraform configuration | Formatting completed (typical), Terraform files under `TF_ROOT` | `TERRAFORM_INIT_BACKEND`, `TERRAFORM_VALIDATE_OPTS` |
| `jobs/terraform/plan.yml` | Produces executable plan and JSON report artifact for review/apply | Successful validate stage, backend/init settings | `TERRAFORM_PLAN_FILE`, `TERRAFORM_PLAN_JSON`, `TERRAFORM_USE_DETAILED_EXITCODE` |
| `jobs/terraform/apply.yml` | Applies reviewed plan artifact (manual on default branch by default) | Upstream `plan:terraform` artifact, deploy stage/manual trigger | `TERRAFORM_APPLY_OPTS`, `TERRAFORM_USE_WORKSPACE` |
| `jobs/terraform/destroy.yml` | Performs infrastructure teardown with explicit safety gate | `TERRAFORM_ALLOW_DESTROY=true`, default branch/manual trigger | `TERRAFORM_DESTROY_OPTS`, `TERRAFORM_ALLOW_DESTROY` |

### ansible

| Job file | Purpose | Typical dependencies | Key variables |
|---|---|---|---|
| `jobs/ansible/variables.yml` | Central Ansible defaults for playbook, inventory, roles, and vault behavior | Included before Ansible jobs | `ANSIBLE_PLAYBOOK`, `ANSIBLE_INVENTORY`, `ANSIBLE_ROLES_PATH` |
| `jobs/ansible/setup.yml` | Loads the SSH key and optional vault password. Installs collections from JFrog when `requirements.yml` exists | `ANSIBLE_PRIVATE_KEY` for a live deploy. Lint and syntax do not need the key | `ANSIBLE_PRIVATE_KEY`, `ANSIBLE_VAULT_ENABLED`, `JFROG_URL` |
| `jobs/ansible/lint.yml` | Runs ansible-lint on the playbook path | Ansible files under `ANSIBLE_LINT_PATH` | `ANSIBLE_LINT_PATH`, `ANSIBLE_LINT_OPTS` |
| `jobs/ansible/syntax.yml` | Runs `ansible-playbook --syntax-check` without SSH | Playbook and inventory paths | `ANSIBLE_PLAYBOOK`, `ANSIBLE_INVENTORY` |
| `jobs/ansible/deploy.yml` | Runs the playbook against the inventory | Syntax check, SSH key, reachable hosts | `ANSIBLE_PRIVATE_KEY`, `ANSIBLE_PLAYBOOK`, `ENVIRONMENT` |
| `jobs/ansible/rollback.yml` | Manual job that runs the rollback playbook | Previous deploy context, SSH key | `ANSIBLE_ROLLBACK_PLAYBOOK`, `ANSIBLE_PRIVATE_KEY` |

### packer

| Job file | Purpose | Typical dependencies | Key variables |
|---|---|---|---|
| `jobs/packer/variables.yml` | Central Packer defaults for template directory, image settings, plugins, and manifest name | Included before Packer jobs | `PACKER_ROOT`, `PACKER_TEMPLATE_DIR`, `PACKER_USE_IMAGE_SETTINGS` |
| `jobs/packer/setup.yml` | Runner image and tags. Downloads Packer plugins from JFrog. Resolves the settings file, image prefix, and manifest name from `OS_TYPE`, `ENVIRONMENT`, and `OS_VERSION` when `PACKER_USE_IMAGE_SETTINGS` is true | `JFROG_URL`, plugin zip in `PACKER_PLUGIN_REPO`, HCL under `PACKER_TEMPLATE_DIR` | `OS_TYPE`, `ENVIRONMENT`, `OS_VERSION`, `PACKER_USE_IMAGE_SETTINGS`, `PACKER_VAR_FILE`, `PACKER_BUILD_ARGS` |
| `jobs/packer/init.yml` | Confirms plugins are available. Does not run `packer init` against GitHub | `JFROG_URL` and `*.pkr.hcl` | `PACKER_PLUGIN_REPO`, `PACKER_PLUGIN_ZIP` |
| `jobs/packer/fmt.yml` | Checks Packer formatting (`packer fmt`) | HCL under `PACKER_TEMPLATE_DIR` | `PACKER_FMT_OPTS`, `PACKER_FMT_RECURSIVE` |
| `jobs/packer/validate.yml` | Runs `packer validate` on the consumer template | Plugin setup and format check | `PACKER_VALIDATE_OPTS`, `PACKER_BUILD_ARGS` |
| `jobs/packer/build.yml` | Runs `packer build`. Manual on a non-default branch | Successful validate. Checkov is optional | `PACKER_ON_ERROR`, `PACKER_MANIFEST_FILE` |

[Back to Table of Contents](#table-of-contents)

## Variables Reference

### Required First

| Variable | What it means | Mandatory or optional |
|---|---|---|
| `JFROG_URL` | Base URL of your JFrog instance used by publish, scan, and registry login jobs | Mandatory for JFrog-based flows |
| `JFROG_USER` | Service account username used to authenticate to JFrog | Mandatory for JFrog-based flows |
| `JFROG_TOKEN` | Access token or identity token used as JFrog credential | Mandatory for JFrog-based flows |

### Docker publish requirement

| Variable | What it means | Mandatory or optional |
|---|---|---|
| `JFROG_DOCKER_REPO` | Docker repository path in JFrog where images are pushed | Mandatory for Docker push/sign/verify flows |

### Artifact publish requirement

| Variable | What it means | Mandatory or optional |
|---|---|---|
| `JFROG_REPO` | Base JFrog repository key used to build upload target path | Mandatory if `JFROG_TARGET_PATH` is not set |
| `JFROG_TARGET_PATH` | Full explicit upload destination path in JFrog | Optional, but mandatory if `JFROG_REPO` is not set |

### Stack variables

| Stack | Common variables |
|---|---|
| Java | `MAVEN_MIRROR_URL`, `MAVEN_ENFORCE_JFROG_ONLY`, `PACKAGE_ARTIFACT_PATH` |
| .NET | `NUGET_SOURCE_URL`, `NUGET_REPO`, `NUGET_ENFORCE_JFROG_ONLY` |
| NPM | `NPM_REGISTRY_URL`, `NPM_REGISTRY_REPO`, `NPM_ENFORCE_JFROG_ONLY`, `NPM_INSTALL_COMMAND`, `NPM_BUILD_COMMAND`, `NPM_TEST_COMMAND`, `NPM_PUBLISH_COMMAND` |
| Python | `PYTHON_REQUIREMENTS_FILE`, `PYTHON_REQUIREMENTS_DEV_FILE`, `PYTHON_PIP_INDEX_URL`, `PYTHON_ENFORCE_JFROG_ONLY` |
| Terraform | `ENVIRONMENT`, `TF_ROOT`, `TERRAFORM_INIT_BACKEND`, `TERRAFORM_BACKEND_CONFIG_FILE`, `TERRAFORM_PLAN_FILE`, `TERRAFORM_ALLOW_DESTROY`, `JFROG_HOST`, `TERRAFORM_PROVIDER_REPO` |
| Ansible | `ANSIBLE_PLAYBOOK`, `ANSIBLE_INVENTORY`, `ANSIBLE_ROLLBACK_PLAYBOOK`, `ANSIBLE_PRIVATE_KEY`, `ENVIRONMENT`, `ANSIBLE_VAULT_ENABLED` |
| Packer | `OS_TYPE`, `ENVIRONMENT`, `OS_VERSION`, `PACKER_TEMPLATE_DIR`, `PACKER_USE_IMAGE_SETTINGS`, `PACKER_VAR_FILE`, `PACKER_BUILD_ARGS`, `JFROG_URL`, `JFROG_REPO`, `PACKER_MANIFEST_FILE` |
| Intake | `INGEST_PACKAGE_TYPE`, `INGEST_SOURCE_URI`, `JFROG_URL`, `JFROG_USER`, `JFROG_TOKEN`, `INTAKE_XRAY_FAIL_SEVERITY`, `INTAKE_PROMOTE_ON_SCAN_FAIL` |

### Terraform CI/CD variables

Set these as GitLab CI/CD variables for Terraform workflows.

| Variable | Used by | Required when |
|---|---|---|
| `ENVIRONMENT` | `plan:terraform`, `apply:terraform`, `jfrog-publish-artifact`, `jfrog-download-artifact` | Mandatory for `workflows/infrastructure/terraform-service.yml` (`dev`, `test`, `uat`, or `prod`) |
| `TF_ROOT` | All Terraform jobs (`setup`, `fmt`, `validate`, `plan`, `apply`, `destroy`) | Mandatory if Terraform root is not `.` |
| `TERRAFORM_BACKEND_CONFIG_FILE` | `validate:terraform`, `plan:terraform`, `apply:terraform`, `destroy:terraform` | Optional override for backend config path |
| `TERRAFORM_INIT_BACKEND` | `validate:terraform`, `plan:terraform`, `apply:terraform`, `destroy:terraform` | Optional, set to `true` for remote backend init |
| `JFROG_URL` | `jfrog-setup`, `jfrog-publish-artifact`, `jfrog-download-artifact`, `terraform:setup` | Required for publish/download stages and provider download setup in module workflow |
| `JFROG_USER` | `jfrog-setup`, `jfrog-publish-artifact`, `jfrog-download-artifact`, `terraform:setup` | Required for publish/download stages and provider download setup in module workflow |
| `JFROG_TOKEN` | `jfrog-setup`, `jfrog-publish-artifact`, `jfrog-download-artifact`, `terraform:setup` | Required for publish/download stages and provider download setup in module workflow |
| `JFROG_REPO` | `workflows/infrastructure/terraform-service.yml` publish/download mapping, `terraform:setup` | Required for publish/download stages and provider download setup in module workflow |
| `JFROG_PROJECT_KEY` | JFrog build-info and download project scoping | Optional |
| `JFROG_HOST` | `terraform:setup` provider mirror generation | Required when using template-generated `terraform.rc` mirror |
| `TERRAFORM_PROVIDER_REPO` | `terraform:setup` provider mirror generation | Required when using template-generated `terraform.rc` mirror |
| `TERRAFORM_PROVIDER_MIRROR_AUTH_ENABLED` | `terraform:setup` | Optional; if `true`, also set `JFROG_USER` and `JFROG_TOKEN` |

### Ansible CI/CD variables

| Variable | Used by | Required when |
|---|---|---|
| `ANSIBLE_PRIVATE_KEY` | `deploy:ansible`, `rollback:ansible` | Mandatory for a live deploy. Lint and syntax do not need it |
| `ANSIBLE_PLAYBOOK` | syntax and deploy | Optional. Default `playbooks/site.yml` |
| `ANSIBLE_ROLLBACK_PLAYBOOK` | `rollback:ansible` | Optional. Default `playbooks/rollback.yml` |
| `ANSIBLE_INVENTORY` | syntax and deploy | Optional. Default `inventory` |
| `ENVIRONMENT` | deploy and rollback | Optional label passed to the playbook |
| `JFROG_URL`, `JFROG_USER`, `JFROG_TOKEN` | `ansible:setup` | Required only when `requirements.yml` is installed from JFrog |

### Packer CI/CD variables

| Variable | Used by | Required when |
|---|---|---|
| `JFROG_URL` | `init:packer` and plugin download | Mandatory. Plugins are not downloaded from GitHub |
| `JFROG_USER`, `JFROG_TOKEN` | plugin download and manifest publish | Required when the plugin repo or manifest repo is not anonymous |
| `JFROG_REPO` | `publish:packer-manifest` | Required to upload the manifest. Publish runs on a protected branch |
| `PACKER_TEMPLATE_DIR` | fmt, validate, build | Optional. Default `packer/templates` |
| `PACKER_VAR_FILE` | validate and build | Optional extra `-var-file` |
| `OS_TYPE` | image settings | `linux` or `windows`. Chooses `settings_<OS_TYPE>.yaml` and the `-only` builder |
| `ENVIRONMENT` | image settings | Folder under `packer/environments/`. Default `sandbox` |
| `OS_VERSION` | image prefix | Linux prefix `dev-rhel-<version>-hardened` (default `8`). Windows prefix `dev-windows-<version>-hardened` (default `2022`) |
| `PACKER_BUILD_ARGS` | validate and build | Optional extra Packer arguments. When set, the derived settings arguments are not added |
| `PACKER_USE_IMAGE_SETTINGS` | `packer` setup | `packer-ansible-image.yml` leaves this `true`. `packer-service.yml` sets `false` so the consumer HCL runs as written |
| `PACKER_SETTINGS_DIR`, `PACKER_SETTINGS_LINUX`, `PACKER_SETTINGS_WINDOWS` | image settings | Optional path and filename overrides |
| `PACKER_IMAGE_PREFIX_LINUX`, `PACKER_IMAGE_PREFIX_WINDOWS` | image prefix | Optional. When set, `OS_VERSION` is not used for that OS |
| `PACKER_MANIFEST_FILE` | build and publish | Optional. Default derives `manifest-<image-prefix>.json`. Any other explicit name is kept |

#### How the golden image path is resolved

`workflows/infrastructure/packer-ansible-image.yml` reads three consumer variables. `.packer-os-setup` derives the settings file, image prefix, Packer arguments, and manifest name. Validate, build, and manifest publish already run that setup.

| Input | Example | Derived value |
|---|---|---|
| `OS_TYPE` | `linux` or `windows` | Settings filename `settings_<OS_TYPE>.yaml` and the `-only` builder |
| `ENVIRONMENT` | `sandbox` | Folder `packer/environments/<ENVIRONMENT>/` |
| `OS_VERSION` | `8` or `2022` | The version segment of the image prefix |

`OS_VERSION` is only the version number. The Linux prefix pattern is `dev-rhel-<OS_VERSION>-hardened`. The word `rhel` is fixed in the Linux branch of `.packer-os-setup`. The Windows pattern is `dev-windows-<OS_VERSION>-hardened`. An empty `OS_VERSION` uses `8` for Linux and `2022` for Windows.

With `OS_TYPE=linux`, `ENVIRONMENT=sandbox`, and `OS_VERSION=8` the job resolves:

* Settings file: `packer/environments/sandbox/settings_linux.yaml`
* Image prefix: `dev-rhel-8-hardened`
* Manifest: `manifest-dev-rhel-8-hardened.json`
* Builder: `image-build.googlecompute.linux`

The GCE image Packer creates still comes from `image_name` and `source_image` inside that settings file. Packer writes `manifest-<image_name>.json`. The prefix and the file's `image_name` need to be the same string, or publish looks for a manifest Packer did not write.

Another Linux family (Ubuntu, Debian, or a different RHEL name) keeps `OS_TYPE=linux` and sets two overrides. `OS_TYPE` stays `linux` so the builder stays `image-build.googlecompute.linux` and the playbook stays `packer/ansible/linux`.

```yaml
variables:
  OS_TYPE: linux
  ENVIRONMENT: sandbox
  OS_VERSION: "24.04"
  PACKER_SETTINGS_LINUX: "settings_ubuntu.yaml"
  PACKER_IMAGE_PREFIX_LINUX: "ubuntu-2404-hardened"
```

That selects `packer/environments/sandbox/settings_ubuntu.yaml` and the manifest `manifest-ubuntu-2404-hardened.json`. `PACKER_IMAGE_PREFIX_LINUX` must match `image_name` in that file.

Optional overrides, used only when the three inputs are not enough:

| Variable | Effect |
|---|---|
| `PACKER_SETTINGS_DIR` | Full settings directory, instead of `packer/environments/<ENVIRONMENT>` |
| `PACKER_SETTINGS_LINUX`, `PACKER_SETTINGS_WINDOWS` | Settings filename for that OS |
| `PACKER_IMAGE_PREFIX_LINUX`, `PACKER_IMAGE_PREFIX_WINDOWS` | Full image prefix. `OS_VERSION` is not inserted for that OS |
| `PACKER_BUILD_ARGS` | Full `packer build` arguments. Derived `settings_file` and `-only` are not added |
| `PACKER_MANIFEST_FILE` | Manifest filename. `packer-manifest.json` and an empty value are replaced by `manifest-<prefix>.json`. Any other value is kept |

A consumer export job that needs `SETTINGS_FILE` and `IMAGE_NAME_PREFIX` calls the same setup:

```yaml
packer_export_image:
  stage: export
  before_script:
    - !reference [.packer-os-setup, before_script]
```

The workflow stages are `prepare`, `quality`, `validate`, `security`, `build`, and `publish`. A consumer job in stage `export` must repeat the full `stages` list and insert `export`. GitLab replaces the stages list.

### Intake CI/CD variables

Set these for `workflows/platform/artifact-intake.yml`. Defaults live in `jobs/intake/variables.yml`. One package type per pipeline run.

Flow: download from GCS → validate → publish to quarantine → Xray scan → promote to trusted → report.

| Variable | Used by | What it means / when required |
|---|---|---|
| `INGEST_PACKAGE_TYPE` | prepare, ingest, scan, promote | Mandatory. One of the implemented types: `nuget`, `maven`, `terraform`, `ansible`, `packer`, `docker`, `helm`, `oci`, `rpm`, `debian`, `alpine`, `exe`, `generic-others` |
| `INGEST_SOURCE_URI` | prepare, ingest | Mandatory. `s3://` path to one object or a prefix of the same type (example: `s3://ami2ytv-bkt-c-fac-artifact-intake/rpm/`) |
| `JFROG_URL` | JFrog setup, publish, scan, promote | Mandatory. Artifactory / Platform URL |
| `JFROG_USER` | JFrog setup, publish, scan, promote | Mandatory. Admin or deploy user for quarantine/trusted |
| `JFROG_TOKEN` | JFrog setup, publish, scan, promote | Mandatory. Password or identity token |
| `INTAKE_XRAY_FAIL_SEVERITY` | `intake:scan` | Optional. Default `Critical`. Findings at this severity mark the artifact `scan_failed`. Not used when type is `exe` or `generic-others` (Xray is skipped) |
| `INTAKE_PROMOTE_ON_SCAN_FAIL` | `intake:promote` | Optional. Default `false`. When `true`, artifacts with status `scan_failed` still move from quarantine to trusted (waiver). The intake report stays red |
| *(exe / generic-others Xray)* | `intake:scan` | For `exe` and `generic-others`: Xray summary is **skipped**. Published files are marked `scan_passed` with `scan.status=skipped`, then promote runs. Reason: Xray does not reliably index raw `.exe` or arbitrary files in Generic repos ([Supported Technologies](https://docs.jfrog.com/security/docs/supported-technologies-xray) lists Generic **archives**). Packer `.zip` plugins (`INGEST_PACKAGE_TYPE=packer`) still get a full Xray scan |
| `INTAKE_XRAY_WAIT_SECONDS` | `intake:scan` | Optional. Default `600`. How long to wait for the Xray summary |
| `INTAKE_XRAY_POLL_SECONDS` | `intake:scan` | Optional. Default `15`. Poll interval while waiting for Xray |
| `INTAKE_XRAY_URL` | `intake:scan` | Optional. Empty means `<JFROG_URL origin>/xray`. Set only if Xray is on another base URL |
| `INTAKE_IMAGE` | all intake jobs | Optional. Runner image. Default is `devops-tools` in Artifact Registry |
| `S3_ENDPOINT` | ingest | Object-storage endpoint. Default `https://objectstorage.gdc-solutions-org.us-west10-a.google.gdch.test` |
| `S3_ACCESS_KEY_ID` | ingest | Object-storage access key. Set in GitLab CI variables |
| `S3_SECRET_ACCESS_KEY` | ingest | Object-storage secret key. Set in GitLab CI variables |
| `S3_CA_FILE` | ingest | File variable containing `gdc-solutions-org-ca-bundle.crt` |
| `CICD_TEMPLATES_PROJECT` | intake common | Optional. Project that holds these templates when scripts are cloned |
| `CICD_TEMPLATES_REF` | intake common | Optional. Git ref of the templates project. Default `main` |

#### Package type → repositories

Override only when your JFrog keys differ from the defaults in `jobs/intake/variables.yml`.

| `INGEST_PACKAGE_TYPE` | Quarantine repo variable (default) | Trusted repo variable (default) | Path prefix |
|---|---|---|---|
| `nuget` | `INTAKE_NUGET_QUARANTINE_REPO` (`nuget-quarantine-local`) | `INTAKE_NUGET_TRUSTED_REPO` (`nuget-trusted-local`) | none |
| `maven` | `INTAKE_MAVEN_QUARANTINE_REPO` (`maven-quarantine-local`) | `INTAKE_MAVEN_TRUSTED_REPO` (`maven-trusted-local`) | GAV from validation |
| `terraform` | `INTAKE_TERRAFORM_QUARANTINE_REPO` (`terraform-quarantine-local`) | `INTAKE_TERRAFORM_TRUSTED_REPO` (`terraform-trusted-local`) | none |
| `ansible` | `INTAKE_ANSIBLE_QUARANTINE_REPO` (`ansible-quarantine-local`) | `INTAKE_ANSIBLE_TRUSTED_REPO` (`ansible-trusted-local`) | none |
| `docker` | `INTAKE_DOCKER_QUARANTINE_REPO` (`docker-quarantine-local`) | `INTAKE_DOCKER_TRUSTED_REPO` (`docker-trusted-local`) | image name:tag via crane |
| `oci` | `INTAKE_OCI_QUARANTINE_REPO` (`oci-quarantine-local`) | `INTAKE_OCI_TRUSTED_REPO` (`oci-trusted-local`) | **`<name>_<version>.tar`**. Version is after the last underscore. Example: `gitlab-config_1.2.0.tar` → `gitlab-config:1.2.0`. One tar per tool |
| `helm` | `INTAKE_HELM_QUARANTINE_REPO` (`helm-quarantine-local`) | `INTAKE_HELM_TRUSTED_REPO` (`helm-trusted-local`) | chart path from validation |
| `rpm` | `INTAKE_RPM_QUARANTINE_REPO` (`rpm-quarantine-local`) | `INTAKE_RPM_TRUSTED_REPO` (`rpm-trusted-local`) | none (flat `.rpm`) |
| `debian` | `INTAKE_DEBIAN_QUARANTINE_REPO` (`debian-quarantine-local`) | `INTAKE_DEBIAN_TRUSTED_REPO` (`debian-trusted-local`) | none (flat `.deb`) |
| `alpine` | `INTAKE_ALPINE_QUARANTINE_REPO` (`alpine-quarantine-local`) | `INTAKE_ALPINE_TRUSTED_REPO` (`alpine-trusted-local`) | none (flat `.apk`) |
| `packer` | `INTAKE_GENERIC_QUARANTINE_REPO` (`generic-quarantine-local`) | `INTAKE_GENERIC_TRUSTED_REPO` (`generic-trusted-local`) | `INTAKE_PACKER_PREFIX` (default `packer`) |
| `exe` | `INTAKE_GENERIC_QUARANTINE_REPO` (`generic-quarantine-local`) | `INTAKE_GENERIC_TRUSTED_REPO` (`generic-trusted-local`) | `INTAKE_EXE_PREFIX` (default `exe`). Xray skipped for raw `.exe` (see Intake variables above) |
| `generic-others` | `INTAKE_GENERIC_QUARANTINE_REPO` (`generic-quarantine-local`) | `INTAKE_GENERIC_TRUSTED_REPO` (`generic-trusted-local`) | `INTAKE_GENERIC_OTHERS_PREFIX` (default `others`). Xray skipped (see above) |

Object-storage layout for rpm/debian/alpine/exe/others is flat under the type prefix (for example `s3://ami2ytv-bkt-c-fac-artifact-intake/rpm/` or `s3://ami2ytv-bkt-c-fac-artifact-intake/alpine/`). Maven needs GAV paths; rpm, debian, and alpine do not. An Alpine image Dockerfile points `apk` at `alpine-trusted-local`; intake does not add a branch, repository, or architecture folder.

**exe and Xray:** do not expect Scans List entries for `.exe` under `generic-quarantine-local/exe/`. That is a platform limitation, not a failed upload. Zip archives in that folder are scanned; intake skips the wait for `.exe` so promote is not blocked.

#### Example consumer run

```yaml
include:
  - project: 'gcp-official/devsecops-platform/cicd-templates'
    ref: 'main'
    file: 'workflows/platform/artifact-intake.yml'

variables:
  INGEST_PACKAGE_TYPE: "rpm"
  INGEST_SOURCE_URI: "s3://ami2ytv-bkt-c-fac-artifact-intake/rpm/"
  # JFROG_URL / JFROG_USER / JFROG_TOKEN from CI/CD settings
  # INTAKE_PROMOTE_ON_SCAN_FAIL: "true"   # optional waiver: promote even on Critical
```

[Back to Table of Contents](#table-of-contents)

## Mandatory Variables Matrix

| Workflow | Mandatory variables |
|---|---|
| `workflows/applications/docker-service.yml` | `JFROG_URL`, `JFROG_USER`, `JFROG_TOKEN`, `JFROG_DOCKER_REPO` |
| `workflows/applications/dotnet-webapi-service.yml` | `JFROG_URL`, `JFROG_USER`, `JFROG_TOKEN`, and one of `JFROG_REPO` or `JFROG_TARGET_PATH` |
| `workflows/applications/java-maven-service.yml` | `JFROG_URL`, `JFROG_USER`, `JFROG_TOKEN`, and one of `JFROG_REPO` or `JFROG_TARGET_PATH` |
| `workflows/applications/npm-service.yml` | `JFROG_URL`, `JFROG_USER`, `JFROG_TOKEN`, and one of `JFROG_REPO` or `JFROG_TARGET_PATH` |
| `workflows/applications/python-service.yml` | `JFROG_URL`, `JFROG_USER`, `JFROG_TOKEN`, and one of `JFROG_REPO` or `JFROG_TARGET_PATH` |
| `workflows/applications/quality-checks-advanced.yml` | None |
| `workflows/infrastructure/terraform-service.yml` | `ENVIRONMENT`; add `JFROG_URL`, `JFROG_USER`, `JFROG_TOKEN`, and `JFROG_REPO` to enable publish/download stages |
| `workflows/infrastructure/terraform-module.yml` | `JFROG_URL`, `JFROG_USER`, `JFROG_TOKEN`, `JFROG_REPO` for provider download in `terraform:setup` |
| `workflows/infrastructure/ansible-service.yml` | `ANSIBLE_PRIVATE_KEY` for deploy and rollback |
| `workflows/infrastructure/packer-ansible-image.yml` | `OS_TYPE`, `ENVIRONMENT`, `OS_VERSION`, `JFROG_URL`. Add `JFROG_USER`, `JFROG_TOKEN`, and `JFROG_REPO` to publish the manifest |
| `workflows/infrastructure/packer-service.yml` | `JFROG_URL`. Add `JFROG_USER`, `JFROG_TOKEN`, and `JFROG_REPO` to publish the manifest |
| `workflows/platform/artifact-intake.yml` | `INGEST_PACKAGE_TYPE`, `INGEST_SOURCE_URI`, `JFROG_URL`, `JFROG_USER`, `JFROG_TOKEN` |

Conditional mandatory variables:

* Docker sign/verify: `JFROG_URL`, `JFROG_USER`, `JFROG_TOKEN`, `JFROG_DOCKER_REPO`
* Release bundle jobs: `JFROG_RB_NAME`, `JFROG_SIGNING_KEY` (required for both `jfrog-release-bundle-signed` and `jfrog-evidence-create`; both jobs are skipped when absent), plus JFrog auth variables
* Release bundle promote job: `JFROG_RB_NAME`, and one of `JFROG_RB_PROMOTE_ENV` or `ENV`, plus JFrog auth variables
* JFrog-only Maven: `MAVEN_MIRROR_URL`, `JFROG_USER`, `JFROG_TOKEN`
* JFrog-only NuGet: `NUGET_SOURCE_URL` or `JFROG_URL` + `NUGET_REPO`, and `JFROG_USER`, `JFROG_TOKEN`
* JFrog-only npm: `NPM_REGISTRY_URL` or derivable `JFROG_URL` + `NPM_REGISTRY_REPO`, plus `JFROG_TOKEN` (registry and token written to project-scoped `.npmrc`; `JFROG_USER` is not required for npm registry auth)
* JFrog-only pip: `PYTHON_PIP_INDEX_URL` or derivable `JFROG_URL`, plus `JFROG_TOKEN` (registry written to `pip.conf`; credentials written to `~/.netrc`; `JFROG_USER` is not required)
* Terraform plan/apply in service workflow: `ENVIRONMENT` is mandatory
* Terraform plan publish/download: `JFROG_URL`, `JFROG_USER`, `JFROG_TOKEN`, `JFROG_REPO` (optional `JFROG_PROJECT_KEY`)
* Terraform provider mirror setup: `JFROG_HOST`, `TERRAFORM_PROVIDER_REPO` (and if auth is enabled, `JFROG_USER`, `JFROG_TOKEN`)
* Terraform destroy: `TERRAFORM_ALLOW_DESTROY=true`
* Ansible deploy and rollback: `ANSIBLE_PRIVATE_KEY`
* Ansible Galaxy install from JFrog: `requirements.yml` plus `JFROG_URL`, `JFROG_USER`, `JFROG_TOKEN`
* Packer plugin download: `JFROG_URL` (and `JFROG_USER`, `JFROG_TOKEN` when the plugin repo requires auth)
* Packer golden image: `OS_TYPE`, `ENVIRONMENT`, `OS_VERSION`. Settings file resolves to `packer/environments/<ENVIRONMENT>/settings_<OS_TYPE>.yaml`. Linux prefix is `dev-rhel-<OS_VERSION>-hardened` unless `PACKER_IMAGE_PREFIX_LINUX` is set. See [How the golden image path is resolved](#how-the-golden-image-path-is-resolved)
* Packer manifest publish: `JFROG_REPO`, `JFROG_USER`, `JFROG_TOKEN`, protected branch. The manifest name is `manifest-<image-prefix>.json` unless `PACKER_MANIFEST_FILE` is set to another name
* Intake promote despite Xray Critical (or other fail severity): `INTAKE_PROMOTE_ON_SCAN_FAIL=true` (report stays red)
* Intake docker type: runner image `devops-tools:5.0.0`, which includes crane and the AWS CLI

[Back to Table of Contents](#table-of-contents)

## images.yml Reference

`jobs/utilities/images.yml` is the central image catalog for all job templates.

Use it to keep runtime versions consistent and override images in one place.

| Image variable | Default image | Purpose | Used in job templates |
|---|---|---|---|
| `JAVA_BUILD_IMAGE` | `maven:3.9-eclipse-temurin-21` | Java Maven compile runtime | `jobs/java/maven-build.yml` |
| `JAVA_PACKAGE_IMAGE` | `maven:3.9-eclipse-temurin-21` | Java Maven package runtime | `jobs/java/maven-package.yml` |
| `JAVA_TEST_IMAGE` | `maven:3.9-eclipse-temurin-21` | Java Maven test runtime | `jobs/java/maven-test.yml` |
| `DOTNET_RESTORE_IMAGE` | `mcr.microsoft.com/dotnet/sdk:8.0` | .NET restore runtime | `jobs/dotnet/dotnet-restore.yml` |
| `DOTNET_BUILD_IMAGE` | `mcr.microsoft.com/dotnet/sdk:8.0` | .NET build runtime | `jobs/dotnet/dotnet-build.yml` |
| `DOTNET_TEST_IMAGE` | `mcr.microsoft.com/dotnet/sdk:8.0` | .NET test runtime | `jobs/dotnet/dotnet-test.yml` |
| `DOTNET_PUBLISH_IMAGE` | `mcr.microsoft.com/dotnet/sdk:8.0` | .NET publish runtime | `jobs/dotnet/dotnet-publish.yml` |
| `MSBUILD_RESTORE_IMAGE` | `mcr.microsoft.com/dotnet/sdk:8.0` | MSBuild restore runtime | `jobs/dotnet/msbuild-restore.yml` |
| `MSBUILD_BUILD_IMAGE` | `mcr.microsoft.com/dotnet/sdk:8.0` | MSBuild build runtime | `jobs/dotnet/msbuild-build.yml` |
| `MSBUILD_TEST_IMAGE` | `mcr.microsoft.com/dotnet/sdk:8.0` | MSBuild test runtime | `jobs/dotnet/msbuild-test.yml` |
| `MSBUILD_PUBLISH_IMAGE` | `mcr.microsoft.com/dotnet/sdk:8.0` | MSBuild publish runtime | `jobs/dotnet/msbuild-publish.yml` |
| `DOCKER_BUILD_IMAGE` | `docker:27` | Docker CLI runtime for image build | `jobs/docker/docker-build.yml` |
| `DOCKER_BUILD_DIND_SERVICE` | `docker:27-dind` | DinD service for Docker build job | `jobs/docker/docker-build.yml` |
| `DOCKER_PUSH_IMAGE` | `docker:27` | Docker CLI runtime for image push | `jobs/jfrog/publish-image.yml` |
| `DOCKER_PUSH_DIND_SERVICE` | `docker:27-dind` | DinD service for image push job | `jobs/jfrog/publish-image.yml` |
| `DOCKER_SIGN_IMAGE` | `docker:27` | Docker/cosign runtime for signing | `jobs/docker/docker-sign.yml` |
| `DOCKER_SIGN_DIND_SERVICE` | `docker:27-dind` | DinD service for image signing | `jobs/docker/docker-sign.yml` |
| `VERIFY_IMAGE` | `docker:27` | Docker runtime for signature/startup verification | `jobs/docker/docker-signature-verification.yml`, `jobs/docker/docker-startup-verification.yml` |
| `VERIFY_DIND_SERVICE` | `docker:27-dind` | DinD service for verification jobs | `jobs/docker/docker-signature-verification.yml`, `jobs/docker/docker-startup-verification.yml` |
| `JFROG_SCAN_IMAGE` | `alpine:latest` | Runtime for JFrog CLI-based artifact publish/download helpers | `jobs/jfrog/publish-artifact.yml`, `jobs/jfrog/download-artifact.yml` |
| `JFROG_RELEASE_BUNDLE_IMAGE` | `ubuntu:22.04` | Runtime for release bundle creation, evidence creation, and promotion | `jobs/jfrog/release-bundle.yml`, `jobs/jfrog/release-bundle-promote.yml` |
| `PROVENANCE_IMAGE` | `alpine:3.20` | Runtime for provenance JSON generation | `jobs/security/provenance.yml` |
| `MEGALINTER_IMAGE` | `ghcr.io/oxsecurity/megalinter:v9` | MegaLinter execution runtime | `jobs/quality/megalinter.yml` |
| `CHECKOV_IMAGE` | `bridgecrew/checkov:3.2.376` | Checkov security scan runtime | `jobs/security/checkov.yml` |
| `TERRAFORM_IMAGE` | `hashicorp/terraform:1.9.8` | Terraform CLI runtime for fmt/validate/plan/apply/destroy | `jobs/terraform/fmt.yml`, `jobs/terraform/validate.yml`, `jobs/terraform/plan.yml`, `jobs/terraform/apply.yml`, `jobs/terraform/destroy.yml` |
| `PACKER_IMAGE` | `australia-southeast1-docker.pkg.dev/dgip-gcpbl-devsecops-0/gitlab-runner/devops-tools:2.0.0` | Packer fmt, validate, build, and plugin setup | `jobs/packer/fmt.yml`, `jobs/packer/validate.yml`, `jobs/packer/build.yml`, `jobs/packer/init.yml` |
| `ANSIBLE_IMAGE` | `australia-southeast1-docker.pkg.dev/dgip-gcpbl-devsecops-0/gitlab-runner/devops-tools:2.0.0` | Ansible lint, syntax, deploy, and rollback | `jobs/ansible/lint.yml`, `jobs/ansible/syntax.yml`, `jobs/ansible/deploy.yml`, `jobs/ansible/rollback.yml` |
| `PYTHON_INSTALL_IMAGE` | `python:3.12` | Python install runtime | `jobs/python/install.yml` |
| `PYTHON_LINT_IMAGE` | `python:3.12` | Python lint runtime | `jobs/python/lint.yml` |
| `PYTHON_TEST_IMAGE` | `python:3.12` | Python test runtime | `jobs/python/test.yml` |
| `PYTHON_PACKAGE_IMAGE` | `python:3.12` | Python package/runtime build image | `jobs/python/package.yml` |
| `NPM_INSTALL_IMAGE` | `node:20` | Node install runtime | `jobs/npm/install.yml` |
| `NPM_BUILD_IMAGE` | `node:20` | Node build runtime | `jobs/npm/build.yml` |
| `NPM_TEST_IMAGE` | `node:20` | Node test runtime | `jobs/npm/test.yml` |
| `NPM_PUBLISH_IMAGE` | `node:20` | Node publish runtime | `jobs/npm/package.yml` |

Override example:

```yaml
variables:
  DOCKER_BUILD_IMAGE: "docker:28"
  TERRAFORM_IMAGE: "hashicorp/terraform:1.10.0"
```


[Back to Table of Contents](#table-of-contents)

## Execution Customization

Execution order is controlled by:

* `stages`
* `needs`
* `rules`
* `when: manual`

### Reorder stages

```yaml
stages:
  - restore
  - build
  - test
  - security
  - publish
```

### Add or override dependencies

```yaml
docker-push:
  needs:
    - job: docker-build
      artifacts: true
    - job: jfrog-xray-container-scan   # required: policy fail blocks push
```

### Gate with manual runs

```yaml
apply:terraform:
  rules:
    - if: $CI_COMMIT_BRANCH == $CI_DEFAULT_BRANCH
      when: manual
```

### Conditional job execution

```yaml
security:checkov:
  rules:
    - if: $CI_COMMIT_BRANCH
      exists:
        - "**/*.tf"
```

Tips:

* Prefer variable and `needs` overrides in consumer `.gitlab-ci.yml`
* Keep stage names stable unless there is a clear need
* Extend hidden base jobs for stack-level customization

[Back to Table of Contents](#table-of-contents)

## Consumer Overrides

Consumers can override image versions and runner routing directly in their caller pipeline (`.gitlab-ci.yml`) without editing shared templates.

### Override images from images.yml variables

Use variable overrides when you want to keep template behavior but change runtime versions.

```yaml
include:
  - project: 'gcp-official/devsecops-platform/cicd-templates'
    ref: 'v1.0.0'
    file: 'gitlab-platform-templates/workflows/applications/java-maven-service.yml'

variables:
  JAVA_BUILD_IMAGE: "maven:3.9.9-eclipse-temurin-21"
  JAVA_TEST_IMAGE: "maven:3.9.9-eclipse-temurin-21"
  DOCKER_BUILD_IMAGE: "docker:28"
  DOCKER_BUILD_DIND_SERVICE: "docker:28-dind"
```

### Route jobs to a specific runner pool with tags

GitLab selects runners by tags. Set defaults once, then override per job when needed.

```yaml
include:
  - project: 'gcp-official/devsecops-platform/cicd-templates'
    ref: 'v1.0.0'
    file: 'gitlab-platform-templates/workflows/applications/python-service.yml'

default:
  tags:
    - linux
    - shared-medium

# Override tags for one heavy job from the included workflow
unit-test:
  tags:
    - linux
    - shared-large
```

### Override runner behavior for a specific included job

Re-declare the same job name from the template in your caller pipeline to merge additional settings.

```yaml
include:
  - project: 'gcp-official/devsecops-platform/cicd-templates'
    ref: 'v1.0.0'
    file: 'gitlab-platform-templates/workflows/applications/docker-service.yml'

docker-build:
  tags:
    - docker
    - privileged
  image: docker:28
  services:
    - docker:28-dind
```

### Add release bundle promotion to an existing workflow

Include the standalone promote template alongside your main workflow when you want a separate manual promotion step.

```yaml
include:
  - project: 'gcp-official/devsecops-platform/cicd-templates'
    ref: 'v1.0.0'
    file: 'gitlab-platform-templates/workflows/applications/java-maven-service.yml'
  - project: 'gcp-official/devsecops-platform/cicd-templates'
    ref: 'v1.0.0'
    file: 'jobs/jfrog/release-bundle-promote.yml'

variables:
  JFROG_RB_NAME: orderservice
  JFROG_RB_VERSION: $CI_COMMIT_TAG
  JFROG_RB_PROMOTE_ENV: $ENV

jfrog-release-bundle-promote:
  needs:
    - job: jfrog-release-bundle-signed
  rules:
    - if: '$CI_COMMIT_TAG'
      when: manual
```

This pattern keeps release bundle creation and promotion in separate templates while still letting you link them with `needs` in the consumer pipeline.

### Terraform workflow consumer example (parallel execution)

Use this pattern when you want a separate runner pool for Terraform plan and apply, plus controlled manual execution for apply and destroy.

```yaml
include:
  - project: 'gcp-official/devsecops-platform/cicd-templates'
    ref: 'v1.0.0'
    file: 'workflows/infrastructure/terraform-service.yml'

variables:
  TF_ROOT: infra/terraform
  TERRAFORM_IMAGE: hashicorp/terraform:1.10.2
  TERRAFORM_ALLOW_DESTROY: "false"

default:
  tags:
    - linux
    - iac-shared

.plan_matrix: &plan_matrix
  parallel:
    matrix:
      - ENVIRONMENT: ["dev", "test"]

plan:terraform:dev:
  extends: plan:terraform
  <<: *plan_matrix
  variables:
    TF_VAR_env: dev

plan:terraform:test:
  extends: plan:terraform
  <<: *plan_matrix
  variables:
    TF_VAR_env: test

apply:terraform:dev:
  extends: apply:terraform
  <<: *plan_matrix
  variables:
    TF_VAR_env: dev
  needs:
    - job: plan:terraform:dev
      artifacts: true

apply:terraform:test:
  extends: apply:terraform
  <<: *plan_matrix
  variables:
    TF_VAR_env: test
  needs:
    - job: apply:terraform:dev
      artifacts: false
    - job: plan:terraform:test
      artifacts: true

destroy:terraform:
  tags:
    - linux
    - iac-privileged
  rules:
    - if: '$CI_COMMIT_BRANCH == $CI_DEFAULT_BRANCH && $TERRAFORM_ALLOW_DESTROY == "true"'
      when: manual
    - when: never
```

If you want the pipeline graph to show only the environment jobs, define explicit jobs like the example above rather than re-matrixing the included visible jobs. The included workflow still provides the reusable job behavior, but the caller controls the runtime job names and dependencies.

### Terraform workflow consumer example (sequential execution)

Use this pattern when you want to keep environment-specific plan and publish/download jobs, but enforce sequential apply where `test` waits for `dev`.

```yaml
variables:
  TF_IN_AUTOMATION: "true"
  TF_INPUT: "false"
  TF_CLI_ARGS: "-no-color"
  TF_ROOT: "tests/tf-mock"
  TERRAFORM_BACKEND_CONFIG_FILE: "${CI_PROJECT_DIR}/${TF_ROOT}/environments/${ENVIRONMENT}/local-state.hcl"
  TERRAFORM_INIT_BACKEND: "true"

include:
  - project: "gcp-official/devsecops-platform/cicd-templates"
    ref: "main"
    file: "workflows/infrastructure/terraform-service.yml"

# 1) Disable base visible jobs from included workflow
plan:terraform:
  rules:
    - when: never

jfrog-publish-artifact:
  rules:
    - when: never

jfrog-download-artifact:
  rules:
    - when: never

apply:terraform:
  rules:
    - when: never

# 2) Env-specific plan jobs
plan:terraform:dev:
  extends:
    - "plan:terraform"
  variables:
    ENVIRONMENT: "dev"
    TF_VAR_env: "dev"
  rules:
    - if: $CI_COMMIT_BRANCH
      exists:
        - "**/*.tf"

plan:terraform:test:
  extends:
    - "plan:terraform"
  variables:
    ENVIRONMENT: "test"
    TF_VAR_env: "test"
  rules:
    - if: $CI_COMMIT_BRANCH
      exists:
        - "**/*.tf"

# 3) Env-specific publish/download jobs
jfrog-publish-artifact:dev:
  extends:
    - "jfrog-publish-artifact"
  variables:
    ENVIRONMENT: "dev"
  needs:
    - job: plan:terraform:dev
      artifacts: true
  rules:
    - if: '$CI_COMMIT_REF_PROTECTED == "true" && $JFROG_URL && $JFROG_USER && $JFROG_TOKEN && ($JFROG_REPO || $JFROG_TARGET_PATH)'
      when: on_success
    - when: never

jfrog-publish-artifact:test:
  extends:
    - "jfrog-publish-artifact"
  variables:
    ENVIRONMENT: "test"
  needs:
    - job: plan:terraform:test
      artifacts: true
  rules:
    - if: '$CI_COMMIT_REF_PROTECTED == "true" && $JFROG_URL && $JFROG_USER && $JFROG_TOKEN && ($JFROG_REPO || $JFROG_TARGET_PATH)'
      when: on_success
    - when: never

jfrog-download-artifact:dev:
  extends:
    - "jfrog-download-artifact"
  variables:
    ENVIRONMENT: "dev"
  needs:
    - job: jfrog-publish-artifact:dev
  rules:
    - if: '$CI_COMMIT_REF_PROTECTED == "true" && $JFROG_URL && $JFROG_USER && $JFROG_TOKEN && $JFROG_DOWNLOAD_REPO'
      when: on_success
    - when: never

jfrog-download-artifact:test:
  extends:
    - "jfrog-download-artifact"
  variables:
    ENVIRONMENT: "test"
  needs:
    - job: jfrog-publish-artifact:test
  rules:
    - if: '$CI_COMMIT_REF_PROTECTED == "true" && $JFROG_URL && $JFROG_USER && $JFROG_TOKEN && $JFROG_DOWNLOAD_REPO'
      when: on_success
    - when: never

# 4) Sequential apply: test waits for dev
apply:terraform:dev:
  extends:
    - "apply:terraform"
  variables:
    ENVIRONMENT: "dev"
    TF_VAR_env: "dev"
  needs:
    - job: jfrog-download-artifact:dev
      artifacts: true
    - job: plan:terraform:dev
      artifacts: true
  rules:
    - if: $CI_COMMIT_BRANCH == $CI_DEFAULT_BRANCH && $CI_COMMIT_REF_PROTECTED == "true"
      when: manual
    - when: never

apply:terraform:test:
  extends:
    - "apply:terraform"
  variables:
    ENVIRONMENT: "test"
    TF_VAR_env: "test"
  needs:
    - job: apply:terraform:dev
      artifacts: false
    - job: jfrog-download-artifact:test
      artifacts: true
    - job: plan:terraform:test
      artifacts: true
  rules:
    - if: $CI_COMMIT_BRANCH == $CI_DEFAULT_BRANCH && $CI_COMMIT_REF_PROTECTED == "true"
      when: manual
    - when: never
```

### Recommended override order

* Start with variables for image/version changes
* Use `default.tags` for consistent runner routing
* Apply job-level overrides only for exceptions

[Back to Table of Contents](#table-of-contents)

## Navigation

Use the in-page links in the [Table of Contents](#table-of-contents) to jump directly to any section.
