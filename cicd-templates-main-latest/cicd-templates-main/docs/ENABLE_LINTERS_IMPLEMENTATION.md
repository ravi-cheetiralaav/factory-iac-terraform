# ENABLE_LINTERS Implementation Summary

## Overview

Your MegaLinter pipeline now supports **flexible linter selection** via the `ENABLE_LINTERS` variable. Callers can choose exactly which linters run instead of executing all 70+ tools.

---

## Quick Reference

### Basic Usage (Run All Linters)
```bash
# Include default workflow - runs all available linters
include:
  - local: 'workflows/applications/quality-checks.yml'
```

### Run Only YAML Linters
```yaml
include:
  - local: 'workflows/applications/quality-checks.yml'

variables:
  ENABLE_LINTERS: "YAML_YAMLLINT,YAML_V8R"
```

### Run Only Specific Linter
```yaml
quality:megalinter:
  extends: .mega-linter-base
  variables:
    ENABLE_LINTERS: "YAML_YAMLLINT"
```

### Use Preset Profiles
```yaml
include:
  - local: 'workflows/applications/quality-checks-advanced.yml'

# Then set CI/CD variable QUALITY_PRESET to one of:
# - yaml              (YAML linting only)
# - infrastructure    (Docker + Kubernetes)
# - javascript        (JS/TS + JSON)
# - python            (Python linters)
# - terraform         (Terraform + IaC)
# - security          (Security scanners)
# - comprehensive     (All linters, default)
```

---

## Files Created/Modified

### ✅ `jobs/quality/megalinter.yml` - UPDATED
**What changed:**
- Added `ENABLE_LINTERS` variable support
- Added `DISABLE_LINTERS` variable support
- Added debug output to show active linter configuration
- Comprehensive documentation with examples

**Key snippet:**
```yaml
variables:
  DEFAULT_WORKSPACE: $CI_PROJECT_DIR
  # Linter selection (override to run specific linters only)
  # ENABLE_LINTERS: "" (empty = all linters enabled by default)
  # DISABLE_LINTERS: "" (empty = no linters disabled)
```

---

### ✅ `workflows/applications/quality-checks-advanced.yml` - CREATED
**What it provides:**
- 7 preset quality profiles for different scenarios
- Easy to use with `QUALITY_PRESET` CI/CD variable
- Examples: yaml, infrastructure, javascript, python, terraform, security, comprehensive

**Jobs included:**
- `quality:megalinter:yaml-only` - For infrastructure/config repos
- `quality:megalinter:infrastructure` - For containerized apps
- `quality:megalinter:javascript` - For frontend/Node apps
- `quality:megalinter:python` - For Python projects
- `quality:megalinter:terraform` - For IaC repos
- `quality:megalinter:security` - For security-focused scanning
- `quality:megalinter:comprehensive` - Run everything

---

### ✅ `jobs/quality/MEGALINTER.md` - CREATED
**Complete user guide including:**
- 50+ linter reference with descriptions
- Usage patterns (project-specific, separate jobs, config file)
- CI/CD variable override instructions
- Troubleshooting guide
- Performance tips
- Links to official MegaLinter documentation

---

### ✅ `workflows/applications/quality-checks.yml` - UPDATED
**What changed:**
- Added comprehensive header documentation
- Shows how to override `ENABLE_LINTERS`
- References advanced guide and preset examples

---

## Available Linters Reference

**By Category (50+ total):**

| Category | Linters |
|----------|---------|
| **YAML** | YAML_YAMLLINT, YAML_V8R, YAML_PRETTIER |
| **JSON** | JSON_JSONLINT, JSON_PRETTIER, JSON_NPM_PACKAGE_JSON_LINT |
| **Docker & Kubernetes** | DOCKERFILE_HADOLINT, DOCKERFILE_DOCKERFILELINT, KUBERNETES_HELM, KUBERNETES_KUBECONFORM, KUBERNETES_KUBESCAPE |
| **Python** | PYTHON_PYLINT, PYTHON_BLACK, PYTHON_RUFF, PYTHON_ISORT, PYTHON_MYPY, PYTHON_FLAKE8, PYTHON_BANDIT |
| **JavaScript/TypeScript** | JAVASCRIPT_ES, JAVASCRIPT_PRETTIER, TYPESCRIPT_ES, TYPESCRIPT_PRETTIER |
| **Terraform & IaC** | TERRAFORM_TFLINT, TERRAFORM_TERRAFORM_FMT, TERRAFORM_TERRASCAN, TERRAFORM_CHECKOV |
| **Security** | REPOSITORY_TRIVY, REPOSITORY_CHECKOV, REPOSITORY_GITLEAKS, REPOSITORY_SEMGREP, REPOSITORY_GRYPE |
| **Markdown & Other** | MARKDOWN_MARKDOWNLINT, MARKDOWN_REMARK_LINT, BASH_SHELLCHECK, BASH_SHFMT, SPELL_CSPELL, EDITORCONFIG_EDITORCONFIG_CHECKER |

---

## Usage Examples

### Example 1: YAML-Only Pipeline
```yaml
# .gitlab-ci.yml
include:
  - local: 'workflows/applications/quality-checks.yml'

quality:megalinter:
  variables:
    ENABLE_LINTERS: "YAML_YAMLLINT"
```

### Example 2: Infrastructure Pipeline (Docker + K8s)
```yaml
quality:megalinter:
  extends: .mega-linter-base
  variables:
    ENABLE_LINTERS: "DOCKERFILE_HADOLINT,KUBERNETES_HELM,KUBERNETES_KUBECONFORM"
```

### Example 3: Security Scanning Only
```yaml
quality:scan:security:
  extends: .mega-linter-base
  variables:
    ENABLE_LINTERS: "REPOSITORY_TRIVY,REPOSITORY_CHECKOV,REPOSITORY_GITLEAKS"
  allow_failure: true
```

### Example 4: Using Preset Profiles
```yaml
# .gitlab-ci.yml
include:
  - local: 'workflows/applications/quality-checks-advanced.yml'

# Set in GitLab project CI/CD settings:
# QUALITY_PRESET = "infrastructure"
```

---

## Configuration Methods (in order of priority)

1. **Job Variables (Highest)** - Override in specific job definition
   ```yaml
   variables:
     ENABLE_LINTERS: "YAML_YAMLLINT"
   ```

2. **CI/CD Variables** - Set in GitLab project settings
   ```
   ENABLE_LINTERS = "YAML_YAMLLINT,JSON_JSONLINT"
   ```

3. **Config File (.mega-linter.yml)** - Repository root configuration
   ```yaml
   ENABLE_LINTERS:
     - YAML_YAMLLINT
     - JSON_JSONLINT
   ```

4. **Default Behavior (Lowest)** - All linters enabled

---

## Performance Tips

### Speed Up Pipeline
Run only needed linters instead of all 70+:
```yaml
ENABLE_LINTERS: "YAML_YAMLLINT,JSON_JSONLINT"  # ~10-15 seconds
# vs
# (no ENABLE_LINTERS set)                        # ~45-60 seconds
```

### Use Fast Linters for Pre-Commit
```yaml
ENABLE_LINTERS: "YAML_PRETTIER,JSON_PRETTIER"
```

### Run Security Scans Separately
```yaml
allow_failure: true
variables:
  ENABLE_LINTERS: "REPOSITORY_TRIVY,REPOSITORY_CHECKOV"
```

---

## Troubleshooting

### Check Which Linters Ran
```bash
# After pipeline, check report
cat megalinter-reports/megalinter.log
```

### Enable Debug Output
```yaml
variables:
  LOG_LEVEL: "DEBUG"
  ENABLE_LINTERS: "YAML_YAMLLINT"
```

### See MegaLinter Report
```bash
# HTML report (open in browser)
megalinter-reports/index.html

# Log file
megalinter-reports/megalinter.log

# JUnit XML (for CI/CD integration)
megalinter-reports/junit.xml
```

---

## Next Steps

### For Your Repository

1. **Choose a starting point:**
   - Use `quality-checks.yml` (default: all linters)
   - Use `quality-checks-advanced.yml` (preset profiles)
   - Create your own custom job with specific `ENABLE_LINTERS`

2. **Test locally (if using Docker):**
   ```bash
   docker run -v $(pwd):/workspace ghcr.io/oxsecurity/megalinter:v9
   ```

3. **Set CI/CD variables in GitLab:**
   - Go to Project > CI/CD > Variables
   - Add `ENABLE_LINTERS` or `QUALITY_PRESET`

4. **Monitor first pipeline run:**
   - Review `megalinter-reports/index.html`
   - Adjust linter selection based on results

---

## Documentation Links

- **This file**: Quick reference and usage examples
- **`jobs/quality/MEGALINTER.md`**: Comprehensive guide (50+ linters, troubleshooting)
- **`workflows/applications/quality-checks-advanced.yml`**: Preset examples
- **[MegaLinter Official Docs](https://megalinter.io/)**: Complete reference
- **[ENABLE_LINTERS Schema](https://megalinter.io/latest/json-schemas/configuration.html#ENABLE_LINTERS)**: Official specification

---

## Architecture Summary

```
.gitlab-ci.yml (root)
├── workflows/applications/quality-checks.yml
│   ├── jobs/utilities/images.yml (MEGALINTER_IMAGE)
│   └── jobs/quality/megalinter.yml (.mega-linter-base template)
│
└── workflows/applications/quality-checks-advanced.yml
    ├── jobs/utilities/images.yml
    └── jobs/quality/megalinter.yml
        ├── quality:megalinter:yaml-only
        ├── quality:megalinter:infrastructure
        ├── quality:megalinter:javascript
        ├── quality:megalinter:python
        ├── quality:megalinter:terraform
        ├── quality:megalinter:security
        └── quality:megalinter:comprehensive
```

**Key Design Points:**
- ✅ Centralized image registry (`images.yml`)
- ✅ Reusable base template (`.mega-linter-base`)
- ✅ Modular job definitions
- ✅ Flexible linter selection via variables
- ✅ Preset profiles for common scenarios
- ✅ Clear documentation and examples

---

**Ready to use! Start with one of the workflow files and customize `ENABLE_LINTERS` for your needs.**
