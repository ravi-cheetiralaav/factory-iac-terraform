# Artifact intake pipeline

How to use the platform intake pipeline: what it does, how to run it, and how to consume what it promotes.

Workflow file: `workflows/platform/artifact-intake.yml`

---

## What this is

Intake is the **air-gap / USB / bucket drop** path into JFrog. Someone places already-built packages in GCS. This pipeline:

1. Downloads them
2. Checks they look like the declared type (inspect only - not a build)
3. Uploads valid files to a **quarantine** Artifactory repo
4. Scans with Xray (**Critical** only)
5. **Moves** files that pass into a **trusted** Artifactory repo

```
GCS prefix
  → validate
  → *-quarantine-local
  → Xray (Critical)
  → *-trusted-local
```

A file that fails stays where it is (never uploaded, or left in quarantine). Other files in the same run still continue. The last job prints a report and turns the pipeline **red** if anything failed.

**Builds and application pipelines must read trusted only.** Do not resolve dependencies from quarantine.

---

## What this is not

- Not a build pipeline. It does not compile Java, pack NuGet, or `docker build`.
- Not a Dockerfile / Packer template / Terraform module intake. Those types are not accepted (see [What each type accepts](#what-each-type-accepts)).
- Not a checksum-vs-sidecar integrity check. `INFO.txt` and `*.sha256` / `*.md5` / `*.sha1` are skipped.
- Not “fail the whole run on the first bad file.” Every file is processed; the report is the fail-closed gate.

---

## Who runs it, and where

| GitLab project | Role |
| --- | --- |
| `gcp-official/devsecops-platform/cicd-templates` | Templates and this guide. **Do not run intake here.** |
| `gcp-official/devsecops-platform/artifact-intake` | Consumer project. **Run the pipeline here.** |

The consumer `.gitlab-ci.yml` is variables, then include (same pattern as other platform workflows):

```yaml
variables:
  CICD_TEMPLATES_REF: "main"
  # INGEST_PACKAGE_TYPE and INGEST_SOURCE_URI are usually set on Run pipeline

include:
  - project: 'gcp-official/devsecops-platform/cicd-templates'
    ref: $CICD_TEMPLATES_REF
    file: 'workflows/platform/artifact-intake.yml'
```

While changing templates, set `CICD_TEMPLATES_REF` to your feature branch. Use `main` when stable.

---

## How to run a pipeline

1. Put packages of **one type** in an object-storage prefix.
2. Open **artifact-intake** → **Build** → **Pipelines** → **Run pipeline**.
3. Set:

| Variable | Example | Notes |
| --- | --- | --- |
| `INGEST_PACKAGE_TYPE` | `maven` | One of: `nuget`, `maven`, `terraform`, `ansible`, `packer`, `docker`, `helm`, `oci`, `rpm`, `debian`, `alpine`, `exe`, `generic-others` |
| `INGEST_SOURCE_URI` | `s3://ami2ytv-bkt-c-fac-artifact-intake/maven/` | Prefix or a single object. Same type only. |
| `CICD_TEMPLATES_REF` | `main` | Optional. Template branch. |

4. Wait for `intake:report`. Open the job log or the artifact `intake-work/intake-report.md`.

Test prefixes already in use:

| Type | `INGEST_SOURCE_URI` |
| --- | --- |
| nuget | `s3://ami2ytv-bkt-c-fac-artifact-intake/nuget/` |
| maven | `s3://ami2ytv-bkt-c-fac-artifact-intake/maven/` |
| terraform | `s3://ami2ytv-bkt-c-fac-artifact-intake/terraform/` |
| ansible | `s3://ami2ytv-bkt-c-fac-artifact-intake/ansible/` |
| packer | `s3://ami2ytv-bkt-c-fac-artifact-intake/packer/` |
| docker | `s3://ami2ytv-bkt-c-fac-artifact-intake/docker/` |
| helm | `s3://ami2ytv-bkt-c-fac-artifact-intake/helm/` |
| oci | `s3://ami2ytv-bkt-c-fac-artifact-intake/oci/` |

---

## What happens in each stage

| Stage / job | What it does |
| --- | --- |
| `intake:prepare` | Creates `intake-work/` and an empty results file. Fail fast if type/URI is wrong. |
| `intake:ingest` | One runner: download from GCS, validate, publish to quarantine. GitLab artifacts are `results.json` only. |
| `intake:scan` | Xray summary by Artifactory SHA-256 (Critical). Watch is on the quarantine repo; the job does not pass a watch name. No GCS download. |
| `intake:promote` | Move scan-passed files to `*-trusted-local` (Docker: `jf rt docker-promote`). Artifactory only. With `INTAKE_PROMOTE_ON_SCAN_FAIL=true`, also moves `scan_failed` and Maven `blocked_sibling` so a GAV stays a pair (trusted property stays `scan.status=failed`; report stays red). |
| `intake:report` | Always runs. Prints counts and per-file status. Exits 1 if any file failed. |

`ingest` / `scan` / `promote` stay **green** when some files fail. That is intentional: they keep going file-by-file. **The pipeline colour is decided by `intake:report`.**

Re-running the same prefix is safe. Files already in trusted become `already_trusted` and are not uploaded again.

---

## What each type accepts

Skipped for every type: `INFO.txt`, checksum sidecars, Maven metadata noise (`maven-metadata.xml`, `*.sha1`, …).

| Type | Valid input | Artifactory path | Xray watch |
| --- | --- | --- | --- |
| **nuget** | `.nupkg` zip with `.nuspec` **id** and **version** | `nuget-quarantine-local` → `nuget-trusted-local` | `watch-nuget-quarantine` |
| **maven** | `.jar` plus a `.pom` in the same folder. The pom file name matches the jar (`junit-4.13.2.jar` + `junit-4.13.2.pom`), or it is the main pom for a classifier jar (`sisu-guice-3.2.3-no_aop.jar` + `sisu-guice-3.2.3.pom`). When both exist, the pom's GAV is the Artifactory path. A `.pom` alone is also valid. | `maven-*-local/<group>/<artifact>/<version>/<file>` | `watch-maven-quarantine` |
| **terraform** | Provider zip: `terraform-provider-<name>_<ver>_<os>_<arch>.zip` (or a zip that contains that binary). **Not** modules. | `terraform-*-local/<file>` | `watch-terraform-quarantine` |
| **ansible** | `.tar.gz` / `.tgz` collection (`galaxy.yml` or `MANIFEST.json`) or role (`meta/main.yml`) | `ansible-*-local/<file>` | `watch-ansible-quarantine` |
| **packer** | Plugin zip: `packer-plugin-<name>_<ver>_<os>_<arch>.zip`. **Not** `.pkr.hcl` and **not** built images. | `generic-*-local/packer/<file>` | `watch-generic-quarantine` |
| **docker** | `docker save` archive: `.tar` / `.tar.gz` with `manifest.json` (or OCI `oci-layout` + `index.json`). Name:tag from RepoTags, else `<name>_<tag>.tar`. **Not** a Dockerfile. | `docker-*-local/<name>/<tag>` | `watch-docker-quarantine` |
| **oci** | **One tar per tool. The file name must be `<name>_<version>.tar` or `<name>_<version>.tar.gz`.** The version is the part after the last underscore. `gitlab-config_1.2.0.tar` becomes `gitlab-config:1.2.0`. Do not put a colon in the file name. The tar is the config files (GitLab, Xray, Vault, and so on), not a container image. | `oci-*-local/<name>/<version>` | `watch-oci-quarantine` |
| **helm** | Packaged chart `.tgz` / `.tar.gz` with `Chart.yaml` **name** and **version**. **Not** an unpacked chart folder and **not** raw k8s YAML. | `helm-*-local/<name>/<file>` | `watch-helm-quarantine` |
| **rpm** | `.rpm` with RPM lead magic | `rpm-*-local/<file>` | `watch-rpm-quarantine` |
| **debian** | `.deb` with ar `!<arch>` magic | `debian-*-local/<file>` | `watch-debian-quarantine` |
| **alpine** | Alpine `.apk`: gzip control tar containing `.PKGINFO`. **Not** an Android zip `.apk`. | `alpine-*-local/<file>` | `watch-alpine-quarantine` |

Not implemented yet: `npm`, `pypi`, `kubernetes`. Implemented catch-all: `generic-others` → `generic-*-local` under prefix `others/`.

### Maven: jar and pom stay together

A Maven coordinate is **jar + pom**, stored as `<group>/<artifact>/<version>/<artifact>-<version>.jar` and `.pom`. Maven does not read `pom.properties` inside the jar to resolve a dependency. Xray scans the jar only; the `.pom` is metadata and is not indexed. If the jar fails validation or Xray, the matching `.pom` is not published or promoted (`blocked_sibling`). Same if the pom fails and the jar would otherwise pass.

A **POM-only** parent or BOM (no jar in the same prefix) can still promote.

### Docker

- Runners have **no Docker Engine**. Publish uses **crane** from `devops-tools:5.0.0`. There is no binary download fallback.
- After a push you may see `<image>/_uploads/` in quarantine. That is Artifactory’s Docker upload staging. The real image is `<name>/<tag>/`. Artifactory’s Docker `_uploads` cleanup job removes the staging folder (typically daily). Intake does not delete it.
- Promote uses `jf rt docker-promote` (move, not copy).

### OCI config archives

**File name rule.** One tar per tool. Name it `<name>_<version>.tar` (`.tar.gz` is also accepted). The version is only the part after the last underscore. A colon in the name is rejected.

| File you upload | Artifact after promote |
| --- | --- |
| `gitlab-config_1.2.0.tar` | `oci-trusted-local/gitlab-config:1.2.0` |
| `xray-config_0.1.0.tar` | `oci-trusted-local/xray-config:0.1.0` |
| `vault-config_2.0.tar` | `oci-trusted-local/vault-config:2.0` |

`gitlab-config.tar` is rejected: there is no version. `gitlab-config:1.2.0.tar` is rejected: the colon belongs to the artifact tag, not the file name.

Put the config files inside the tar. Several tars under one GCS prefix are published in one run. Intake unpacks each tar and runs `flux push artifact` into `oci-quarantine-local`. `--source` is the label `local://<name>` and `--revision` is the version from the file name. Neither value is the GCS path. Scan uses the quarantine manifest, then `jf rt docker-promote` moves the artifact to `oci-trusted-local`.

Runners have no Docker engine. `flux` is on `devops-tools:5.0.0`. The job fails if it is missing.

---

## Report statuses

| Status | Meaning |
| --- | --- |
| `downloaded` | In the GCS drop; not yet validated. |
| `validated` | Type check passed. |
| `validation_failed` | Not a valid package of this type. Never uploaded. |
| `published` | In quarantine, waiting for scan/promote. |
| `publish_failed` | Upload, crane push, or flux push failed. |
| `publish_skipped_exists` | Already in quarantine. |
| `already_trusted` | Already in trusted. Skipped. |
| `scan_passed` | No Critical finding. Eligible to promote. |
| `scan_failed` | Critical in Xray, or Xray did not index in time. Stays in quarantine unless `INTAKE_PROMOTE_ON_SCAN_FAIL=true`. |
| `promoted` | Moved to trusted. Waiver moves keep `scan_waived=true` and the report stays red. |
| `promote_failed` | Move / docker-promote failed. |
| `blocked_sibling` | Maven: same GAV as a failed jar or pom. Not promoted. |

The pipeline is red when any file is `validation_failed`, `publish_failed`, `scan_failed`, `promote_failed`, or `blocked_sibling`, or was promoted with a scan waiver.

A run that includes a known-bad fixture (for example `not-a-docker-image.tar` or `log4j-core`) will stay red even when the good files promote. That is expected.

---

## Consume from trusted

| Type | How application CI should read it |
| --- | --- |
| nuget | NuGet API of `nuget-trusted-local` |
| maven | Maven repo `maven-trusted-local` (GAV layout) |
| terraform | Provider zips in `terraform-trusted-local` |
| ansible | Files in `ansible-trusted-local` |
| packer | `generic-trusted-local/packer/` |
| docker | `docker pull <jfrog-host>/docker-trusted-local/<name>:<tag>` |
| oci | `flux pull artifact oci://<jfrog-host>/oci-trusted-local/<name>:<version>` |
| helm | Helm repo API of `helm-trusted-local` (`helm repo add` / `helm pull`) |
| rpm | Yum/DNF repo `rpm-trusted-local` |
| debian | Apt repo `debian-trusted-local` |
| alpine | `apk` repo URL of `alpine-trusted-local` (branch/repository/architecture is chosen in the image build, not by intake) |

---

## Drop packages in object storage

One type per prefix. Do not mix maven jars with nuget packages. Run this on the jump host, where `gdcloud storage` is configured.

```bash
gdcloud storage cp my-package.nupkg s3://ami2ytv-bkt-c-fac-artifact-intake/nuget/
```

Then run the pipeline with that type and URI.

Local fixtures used for pipeline tests live in this workspace under `type-samples/` (not in the cicd-templates Git repo).

---

## Project setup (once)

On **artifact-intake** (Settings → CI/CD → Variables):

- `JFROG_URL`, `JFROG_USER`, `JFROG_TOKEN` (mask the token)

Jobs use tags `k8s-runner` + `linux` and image `artifactory.local.environment-gdc.com.au/btp-docker-local/devops-tools:5.0.0`. That image includes `jf`, `crane`, `flux`, and the AWS CLI. Object storage uses `S3_ACCESS_KEY_ID`, `S3_SECRET_ACCESS_KEY`, and the file variable `S3_CA_FILE`.

On **cicd-templates** (not a CI variable): Settings → CI/CD → Job token permissions → allow **artifact-intake** to clone (scripts are cloned into the consumer job).

JFrog repos and Xray watches are created from the bootstrap catalogue (`JFrog_required_repositories/`). Policy: `gdc-security-critical` (Critical only). Quarantine repos must be Xray-indexed.

Optional variables (defaults are usually enough):

| Variable | Default | Purpose |
| --- | --- | --- |
| `INTAKE_XRAY_FAIL_SEVERITY` | `Critical` | Severity that marks `scan_failed` (blocks promote unless waived) |
| `INTAKE_PROMOTE_ON_SCAN_FAIL` | `false` | `true` = move `scan_failed` to trusted anyway, and the Maven `blocked_sibling` with it so jar+pom stay a pair. Off by default. Report stays red. Trusted gets `scan.status=failed`. |
| `INTAKE_XRAY_WAIT_SECONDS` | `600` | How long to wait for Xray to index a new upload |
| `INTAKE_XRAY_POLL_SECONDS` | `15` | Sleep between summary polls |
| `INTAKE_XRAY_URL` | (empty = `<JFROG_URL>/xray`) | Xray base URL if it is not on the default host |
| `S3_ENDPOINT` | `https://objectstorage.gdc-solutions-org.us-west10-a.google.gdch.test` | Object-storage endpoint |
| `S3_REGION` | `us-east-1` | Signature region. Matches the Artifactory S3 client |
| `S3_CA_FILE` | (unset) | File variable with the GDC org CA bundle |

---

## If something looks wrong

| Symptom | Likely cause |
| --- | --- |
| Publish green, report red | Normal. Report is the gate. Read the per-file table. |
| Object storage certificate error | `S3_CA_FILE` is missing. Set it to `gdc-solutions-org-ca-bundle.crt`. The Artifactory CA does not sign this endpoint. |
| Maven pom in trusted, jar failed | Old templates (per-file promote). Current templates block the sibling. Delete the orphan pom from trusted and re-run. |
| File already in trusted, skipped | Expected on re-run (`already_trusted`). |
| Docker `_uploads` still in quarantine after promote | Expected staging. Artifactory cleanup job removes it; the tag itself was moved. |
| Terraform / generic not scanned | Repo must be **generic** with Xray indexing on. `packageType: terraform` has no index toggle. |
