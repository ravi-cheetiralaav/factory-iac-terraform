# ENABLE_LINTERS: Usage Patterns & Decision Tree

## Decision Tree: Choosing Your Approach

```
START: I want flexible linter selection
│
├─ Do you have different repo types?
│  │
│  ├─ NO → Use basic quality-checks.yml with ENABLE_LINTERS override
│  │       Files: workflows/applications/quality-checks.yml
│  │       Set: ENABLE_LINTERS="YAML_YAMLLINT"
│  │
│  └─ YES → Use advanced presets
│           Files: workflows/applications/quality-checks-advanced.yml
│           Set: QUALITY_PRESET="yaml" | "infrastructure" | etc
│
├─ Do you want persistent configuration?
│  │
│  ├─ NO → Set variables in GitLab project settings
│  │       Or override in each job definition
│  │
│  └─ YES → Create .mega-linter.yml at repo root
│           Define ENABLE_LINTERS in YAML format
│
└─ Performance is critical?
   │
   ├─ YES → Run only essential linters
   │        ENABLE_LINTERS: "YAML_YAMLLINT,JSON_JSONLINT"
   │
   └─ NO → Run all or use comprehensive profile
           (default behavior)
```

---

## Pattern Comparison

### Pattern 1: Basic Override (Simplest)

**Use when:** Single repository type, minimal customization needed

**File structure:**
```
.gitlab-ci.yml
└── includes: workflows/applications/quality-checks.yml
```

**Implementation:**
```yaml
# .gitlab-ci.yml
include:
  - local: 'workflows/applications/quality-checks.yml'

# Override in root file (optional)
variables:
  ENABLE_LINTERS: "YAML_YAMLLINT"
```

**Pros:**
- ✅ Simplest setup
- ✅ Single workflow file
- ✅ Easy to understand

**Cons:**
- ❌ All jobs use same linters
- ❌ Limited customization
- ❌ Can't easily switch between scenarios

---

### Pattern 2: Job-Level Override (Flexible)

**Use when:** Need multiple jobs with different linters

**File structure:**
```
.gitlab-ci.yml
├── includes: jobs/utilities/images.yml
├── includes: jobs/quality/megalinter.yml
└── quality:megalinter:yaml-only (custom job)
    quality:megalinter:security (custom job)
```

**Implementation:**
```yaml
# .gitlab-ci.yml
include:
  - local: 'jobs/utilities/images.yml'
  - local: 'jobs/quality/megalinter.yml'

stages:
  - quality

# Job 1: YAML linting
quality:megalinter:yaml-only:
  extends: .mega-linter-base
  variables:
    ENABLE_LINTERS: "YAML_YAMLLINT,YAML_V8R"
  description: "YAML validation only"

# Job 2: Security scanning
quality:megalinter:security:
  extends: .mega-linter-base
  variables:
    ENABLE_LINTERS: "REPOSITORY_TRIVY,REPOSITORY_CHECKOV"
  allow_failure: true
  description: "Security scanning only"
```

**Pros:**
- ✅ Full customization per job
- ✅ Run multiple scanning scenarios
- ✅ Easy to add/remove linters
- ✅ Parallel execution capability

**Cons:**
- ❌ More verbose
- ❌ Code duplication potential
- ❌ Maintenance overhead

---

### Pattern 3: Preset Profiles (Recommended)

**Use when:** Multiple repository types with different linting needs

**File structure:**
```
.gitlab-ci.yml
└── includes: workflows/applications/quality-checks-advanced.yml
    ├── includes: jobs/utilities/images.yml
    ├── includes: jobs/quality/megalinter.yml
    ├── quality:megalinter:yaml-only (predefined)
    ├── quality:megalinter:infrastructure (predefined)
    ├── quality:megalinter:javascript (predefined)
    ├── quality:megalinter:python (predefined)
    ├── quality:megalinter:terraform (predefined)
    ├── quality:megalinter:security (predefined)
    └── quality:megalinter:comprehensive (predefined)
```

**Implementation:**
```yaml
# .gitlab-ci.yml
include:
  - local: 'workflows/applications/quality-checks-advanced.yml'

# Set in GitLab CI/CD settings or environment
variables:
  QUALITY_PRESET: "yaml"  # Or: infrastructure, javascript, python, etc.
```

**Pros:**
- ✅ Pre-built scenarios
- ✅ Consistent configurations
- ✅ Easy to switch between profiles
- ✅ Less code to maintain
- ✅ Self-documenting

**Cons:**
- ❌ Less flexible for custom needs
- ❌ Requires understanding profiles

---

### Pattern 4: Config File (.mega-linter.yml)

**Use when:** Complex, project-wide configuration needed

**File structure:**
```
.gitlab-ci.yml
├── includes: workflows/applications/quality-checks.yml
└── .mega-linter.yml (repository root config)
```

**Implementation:**
```yaml
# .gitlab-ci.yml (simple)
include:
  - local: 'workflows/applications/quality-checks.yml'
```

```yaml
# .mega-linter.yml (at repo root)
ENABLE_LINTERS:
  - YAML_YAMLLINT
  - YAML_V8R
  - JSON_JSONLINT
  - DOCKERFILE_HADOLINT

DISABLE_LINTERS: []

FAIL_ON_ERRORS: true

# Linter-specific config
YAML_YAMLLINT_ARGUMENTS: "--strict"
YAML_YAMLLINT_CONFIG_FILE: ".yamllint"

# Performance tuning
PARALLEL: true
PARALLEL_WORKERS: 4
```

**Pros:**
- ✅ Persistent configuration
- ✅ Shared across all pipelines
- ✅ Advanced tuning options
- ✅ Most flexible
- ✅ Version controlled

**Cons:**
- ❌ Requires config file knowledge
- ❌ More complex setup
- ❌ Higher maintenance burden

---

## Side-by-Side Examples

### Scenario: YAML Infrastructure Repository

#### Approach 1: Basic Override
```yaml
include:
  - local: 'workflows/applications/quality-checks.yml'

variables:
  ENABLE_LINTERS: "YAML_YAMLLINT,YAML_V8R"
```
**Lines:** 5 | **Setup Time:** 1 min | **Flexibility:** ⭐⭐

#### Approach 2: Job-Level
```yaml
include:
  - local: 'jobs/utilities/images.yml'
  - local: 'jobs/quality/megalinter.yml'

stages:
  - quality

quality:megalinter:yaml:
  extends: .mega-linter-base
  variables:
    ENABLE_LINTERS: "YAML_YAMLLINT,YAML_V8R"
```
**Lines:** 13 | **Setup Time:** 2 min | **Flexibility:** ⭐⭐⭐

#### Approach 3: Presets
```yaml
include:
  - local: 'workflows/applications/quality-checks-advanced.yml'

variables:
  QUALITY_PRESET: "yaml"
```
**Lines:** 6 | **Setup Time:** 30 sec | **Flexibility:** ⭐⭐⭐⭐

#### Approach 4: Config File
```yaml
include:
  - local: 'workflows/applications/quality-checks.yml'
```
```yaml
# .mega-linter.yml
ENABLE_LINTERS:
  - YAML_YAMLLINT
  - YAML_V8R
```
**Lines:** 5 + 5 | **Setup Time:** 3 min | **Flexibility:** ⭐⭐⭐⭐⭐

---

## Recommendation Matrix

| Scenario | Best Approach | Reason |
|----------|---------------|--------|
| Single repo type | Pattern 1 (Basic) | Simplest, least maintenance |
| Multiple repo types | Pattern 3 (Presets) | Easy switching, pre-configured |
| Complex customization | Pattern 4 (Config File) | Maximum control |
| One-off quick test | Pattern 1 or 2 | Fastest to implement |
| Large multi-team org | Pattern 3 or 4 | Consistency, standardization |
| Learning MegaLinter | Pattern 1 | Minimal complexity |

---

## Quick Start by Use Case

### Use Case 1: "I just want YAML validation"
```yaml
include:
  - local: 'workflows/applications/quality-checks.yml'

variables:
  ENABLE_LINTERS: "YAML_YAMLLINT"
```

### Use Case 2: "I have Docker + Kubernetes configs"
```yaml
include:
  - local: 'workflows/applications/quality-checks.yml'

variables:
  ENABLE_LINTERS: "DOCKERFILE_HADOLINT,KUBERNETES_HELM,KUBERNETES_KUBECONFORM"
```

### Use Case 3: "I have Python code"
```yaml
include:
  - local: 'workflows/applications/quality-checks-advanced.yml'

variables:
  QUALITY_PRESET: "python"
```

### Use Case 4: "I want everything (all linters)"
```yaml
include:
  - local: 'workflows/applications/quality-checks.yml'
  # Don't set ENABLE_LINTERS - runs all available
```

### Use Case 5: "I need security scanning"
```yaml
include:
  - local: 'workflows/applications/quality-checks-advanced.yml'

variables:
  QUALITY_PRESET: "security"
```

---

## Migration Path

If you're currently running MegaLinter without `ENABLE_LINTERS`:

### Step 1: Identify your needs
```bash
# Look at current MegaLinter report
cat megalinter-reports/megalinter.log
# Note which linters actually found issues
```

### Step 2: Create smaller ENABLE_LINTERS list
```yaml
# Instead of running all 70+ linters
# Run only the ones that matter to your repo
ENABLE_LINTERS: "YAML_YAMLLINT,JSON_JSONLINT"
```

### Step 3: Monitor pipeline time
```bash
# Before: ~60 seconds (all linters)
# After: ~15 seconds (selective linters)
# Savings: ~75% faster pipelines!
```

### Step 4: Expand as needed
```yaml
# Add linters as your repo grows
ENABLE_LINTERS: "YAML_YAMLLINT,JSON_JSONLINT,DOCKERFILE_HADOLINT"
```

---

## Validation Checklist

Before deploying your configuration:

- [ ] Know which linters you actually need
- [ ] Test with `ENABLE_LINTERS` set to your choice
- [ ] Review `megalinter-reports/index.html` for results
- [ ] Confirm pipeline time improvement
- [ ] Document your choice for team (update README.md)
- [ ] Set CI/CD variables or commit config
- [ ] Create job template for consistency

---

**Pick your approach above, then refer to the implementation guide in ENABLE_LINTERS_IMPLEMENTATION.md**
