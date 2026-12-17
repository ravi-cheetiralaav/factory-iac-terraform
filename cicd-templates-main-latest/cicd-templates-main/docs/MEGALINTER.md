# MegaLinter Configuration Guide

## Overview

MegaLinter runs 70+ linters on all file types. You can control which linters run by setting the `ENABLE_LINTERS` or `DISABLE_LINTERS` variables.

## Quick Start

### Run All Linters (Default)

```yaml
include:
  - local: 'workflows/applications/quality-checks.yml'
```

### Run Only Specific Linters

Set `ENABLE_LINTERS` in your job or CI/CD variables:

```yaml
quality:megalinter:
  extends: .mega-linter-base
  variables:
    ENABLE_LINTERS: "YAML_YAMLLINT,YAML_V8R"
```

### Disable Specific Linters

```yaml
quality:megalinter:
  extends: .mega-linter-base
  variables:
    DISABLE_LINTERS: "MARKDOWN_MARKDOWNLINT,SPELL_CSPELL"
```

## Available Linters

### YAML
- `YAML_YAMLLINT` - YAML syntax and style checking
- `YAML_V8R` - YAML validation
- `YAML_PRETTIER` - YAML formatting

### JSON
- `JSON_JSONLINT` - JSON validation
- `JSON_PRETTIER` - JSON formatting
- `JSON_NPM_PACKAGE_JSON_LINT` - package.json validation

### Docker & Kubernetes
- `DOCKERFILE_HADOLINT` - Dockerfile best practices
- `DOCKERFILE_DOCKERFILELINT` - Docker linting
- `KUBERNETES_HELM` - Helm chart validation
- `KUBERNETES_KUBECONFORM` - Kubernetes manifest validation
- `KUBERNETES_KUBESCAPE` - Kubernetes security scanning

### Python
- `PYTHON_PYLINT` - Code analysis
- `PYTHON_BLACK` - Code formatting
- `PYTHON_RUFF` - Fast linting
- `PYTHON_ISORT` - Import sorting
- `PYTHON_MYPY` - Type checking
- `PYTHON_FLAKE8` - Style guide enforcement
- `PYTHON_BANDIT` - Security checking

### JavaScript/TypeScript
- `JAVASCRIPT_ES` - ESLint
- `JAVASCRIPT_PRETTIER` - Code formatting
- `TYPESCRIPT_ES` - TypeScript linting
- `TYPESCRIPT_PRETTIER` - TypeScript formatting

### Terraform & IaC
- `TERRAFORM_TFLINT` - Terraform linting
- `TERRAFORM_TERRAFORM_FMT` - Terraform formatting
- `TERRAFORM_TERRASCAN` - Terraform security scanning (deprecated)
- `TERRAFORM_CHECKOV` - Infrastructure security scanning

### Security Scanning
- `REPOSITORY_TRIVY` - Container/dependency scanning
- `REPOSITORY_CHECKOV` - Infrastructure scanning
- `REPOSITORY_GITLEAKS` - Secret detection
- `REPOSITORY_SEMGREP` - SAST analysis
- `REPOSITORY_GRYPE` - Vulnerability scanning

### Markdown & Documentation
- `MARKDOWN_MARKDOWNLINT` - Markdown style
- `MARKDOWN_REMARK_LINT` - Markdown linting
- `MARKDOWN_MARKDOWN_LINK_CHECK` - Link validation (deprecated)

### Bash & Shell
- `BASH_SHELLCHECK` - Shell script analysis
- `BASH_SHFMT` - Shell formatting

### Other
- `EDITORCONFIG_EDITORCONFIG_CHECKER` - EditorConfig validation
- `SPELL_CSPELL` - Spell checking
- `SPELL_VALE` - Prose linting

For the complete list, see the [MegaLinter schema](https://megalinter.io/latest/json-schemas/configuration.html#ENABLE_LINTERS).

## Usage Patterns

### Pattern 1: Project-Specific Linting

For a YAML/Infrastructure repo:
```yaml
variables:
  ENABLE_LINTERS: "YAML_YAMLLINT,DOCKERFILE_HADOLINT,KUBERNETES_HELM"
```

For a Python project:
```yaml
variables:
  ENABLE_LINTERS: "PYTHON_PYLINT,PYTHON_BLACK,PYTHON_MYPY"
```

For a JavaScript project:
```yaml
variables:
  ENABLE_LINTERS: "JAVASCRIPT_ES,TYPESCRIPT_ES,JSON_JSONLINT"
```

### Pattern 2: Different Jobs for Different Checks

Create separate jobs for different linting concerns:

```yaml
# Fast linting job
quality:lint:quick:
  extends: .mega-linter-base
  variables:
    ENABLE_LINTERS: "YAML_YAMLLINT,JSON_JSONLINT"
  when: manual

# Security scanning job
quality:scan:security:
  extends: .mega-linter-base
  variables:
    ENABLE_LINTERS: "REPOSITORY_TRIVY,REPOSITORY_CHECKOV,REPOSITORY_GITLEAKS"
  allow_failure: true
```

### Pattern 3: Using .mega-linter.yml Config File

For more advanced configuration, create `.mega-linter.yml` in your repo:

```yaml
# .mega-linter.yml
ENABLE_LINTERS:
  - YAML_YAMLLINT
  - YAML_V8R
  - JSON_JSONLINT
  - DOCKERFILE_HADOLINT

YAML_YAMLLINT_ARGUMENTS: "--strict"
DISABLE_ERRORS: false
```

## CI/CD Variable Override

Set `QUALITY_PRESET` in GitLab project CI/CD settings to choose a quality profile:

| Preset | Linters |
|--------|---------|
| `yaml` | YAML linters only |
| `infrastructure` | Docker + Kubernetes |
| `javascript` | JavaScript/TypeScript + JSON |
| `python` | Python linters |
| `terraform` | Terraform + IaC |
| `security` | Security scanners |
| `comprehensive` or blank | All linters |

Example using `quality-checks-advanced.yml`:
```bash
# Run only YAML linting
gitlab-runner run -e QUALITY_PRESET=yaml

# Run JavaScript linting
gitlab-runner run -e QUALITY_PRESET=javascript

# Run all linters (default)
gitlab-runner run -e QUALITY_PRESET=comprehensive
```

## Troubleshooting

### Check which linters ran
Look at the MegaLinter report:
```bash
cat megalinter-reports/megalinter.log
```

### Run in debug mode
```yaml
variables:
  LOG_LEVEL: "DEBUG"
  ENABLE_LINTERS: "YAML_YAMLLINT"
```

### Exclude specific files
```yaml
variables:
  FILTER_REGEX_EXCLUDE: "(node_modules|vendor|\.git)"
```

## Performance Tips

1. **Enable only needed linters** to speed up pipeline:
   ```yaml
   ENABLE_LINTERS: "YAML_YAMLLINT,JSON_JSONLINT"
   ```

2. **Use fast linters** for pre-commit checks:
   ```yaml
   ENABLE_LINTERS: "YAML_PRETTIER,JSON_PRETTIER"
   ```

3. **Run security scans separately** with `allow_failure: true`:
   ```yaml
   allow_failure: true
   variables:
     ENABLE_LINTERS: "REPOSITORY_TRIVY,REPOSITORY_CHECKOV"
   ```

## References

- [MegaLinter Documentation](https://megalinter.io/)
- [ENABLE_LINTERS Configuration](https://megalinter.io/latest/json-schemas/configuration.html#ENABLE_LINTERS)
- [Available Linters List](https://megalinter.io/latest/supported-linters/)
