---
title: Terraform Provider Mirror Upload to JFrog
description: How to mirror Terraform providers and upload them to a JFrog repository for network_mirror usage in CI pipelines
author: Platform Engineering
ms.date: 2026-08-10
ms.topic: how-to
keywords:
  - terraform
  - jfrog
  - provider mirror
  - artifactory
  - gitlab ci
estimated_reading_time: 8
---

## Overview

This guide shows you how to upload Terraform providers into JFrog so `network_mirror` can resolve providers like `hashicorp/random` and `hashicorp/local`.

Your pipeline currently points Terraform to this mirror URL:

<https://trialgwo63t.jfrog.io/artifactory/api/terraform/tflr/providers/>

If providers are missing in that path, Terraform returns:

* `provider registry.terraform.io/hashicorp/random was not found in any of the search locations`
* `provider registry.terraform.io/hashicorp/local was not found in any of the search locations`

## Prerequisites

* JFrog repository key: `tflr`
* JFrog host: `trialgwo63t.jfrog.io`
* JFrog token with deploy permission to `tflr`
* Terraform CLI installed
* JFrog CLI installed

## Step 1: Create a Minimal Mirror Workspace

Create a temporary folder with provider requirements.

```bash
mkdir -p /tmp/tf-provider-mirror
cd /tmp/tf-provider-mirror
cat > versions.tf <<EOF
terraform {
  required_version = ">= 1.6.0"

  required_providers {
    random = {
      source  = "hashicorp/random"
      version = ">= 3.6.0"
    }
    local = {
      source  = "hashicorp/local"
      version = ">= 2.5.0"
    }
  }
}
EOF
```

## Step 2: Generate Provider Mirror Artifacts

Initialize and generate a lock file, then mirror for your target platform.

```bash
terraform init
terraform providers lock -platform=linux_amd64
terraform providers mirror -platform=linux_amd64 ./provider-mirror
```

This creates the required Terraform mirror structure including metadata files and ZIP artifacts.

## Step 3: Upload Mirror Content to JFrog

Upload the generated tree to `tflr/providers/` and preserve paths.

```bash
export JFROG_HOST="trialgwo63t.jfrog.io"
export JFROG_TOKEN="<your-token>"

jf c add artifactory --url "https://${JFROG_HOST}" --access-token "${JFROG_TOKEN}" --interactive=false
jf rt u "provider-mirror/(*)" "tflr/providers/{1}" --flat=false --server-id artifactory
```

## Step 4: Verify Uploaded Paths

Check that provider metadata exists at the mirror location.

```bash
curl -sSfL "https://trialgwo63t.jfrog.io/artifactory/api/terraform/tflr/providers/registry.terraform.io/hashicorp/random/index.json"
curl -sSfL "https://trialgwo63t.jfrog.io/artifactory/api/terraform/tflr/providers/registry.terraform.io/hashicorp/local/index.json"
```

If auth is required, include an authorization header:

```bash
curl -sSfL -H "Authorization: Bearer <your-token>" "https://trialgwo63t.jfrog.io/artifactory/api/terraform/tflr/providers/registry.terraform.io/hashicorp/random/index.json"
```

## Step 5: Confirm Terraform Setup File

Your generated `terraform.rc` should contain:

```hcl
provider_installation {
  network_mirror {
    url = "https://trialgwo63t.jfrog.io/artifactory/api/terraform/tflr/providers/"
  }

  direct {
    exclude = ["registry.terraform.io/*/*"]
  }
}

credentials "trialgwo63t.jfrog.io" {
  token = "<JFROG_TOKEN>"
}
```

## Common Issues

* Wrong upload target path:
  Mirror files must be under `tflr/providers/...`, not directly under `tflr/...`.
* Missing metadata files:
  Use `terraform providers mirror` instead of manually uploading only ZIP files.
* Wrong platform:
  Mirror the platform your runner uses, for example `linux_amd64`.
* Token permissions:
  Ensure token can read from `api/terraform/tflr/providers/` and deploy into `tflr`.

## Optional: Add More Providers

Add more providers to `versions.tf`, then rerun:

```bash
terraform init
terraform providers lock -platform=linux_amd64
terraform providers mirror -platform=linux_amd64 ./provider-mirror
jf rt u "provider-mirror/(*)" "tflr/providers/{1}" --flat=false --server-id artifactory
```

This process is idempotent and can be repeated when upgrading provider versions.
