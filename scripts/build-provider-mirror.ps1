<#
Builds an offline Terraform provider mirror for the stacks in this repo and packs it into a tar.gz.
Run on an internet-connected machine; copy the archive into the air-gapped environment.

Usage: .\scripts\build-provider-mirror.ps1 [-Platforms linux_amd64,windows_amd64] [-Stacks gitlab,jfrog]
#>
[CmdletBinding()]
param(
    [string[]]$Stacks = @('gitlab', 'jfrog'),
    [string[]]$Platforms = @('linux_amd64'),
    [string]$OutFile = 'terraform-provider-mirror.tar.gz'
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$mirror = Join-Path $root 'provider-mirror'
$lockDir = Join-Path $root 'provider-mirror-locks'

Remove-Item $mirror, $lockDir -Recurse -Force -ErrorAction SilentlyContinue
New-Item -ItemType Directory $mirror, $lockDir | Out-Null

foreach ($stack in $Stacks) {
    $dir = Join-Path $root "stacks\$stack"
    Write-Host "==> $stack" -ForegroundColor Cyan
    Push-Location $dir
    try {
        # init resolves local modules so their provider requirements are included
        terraform init -backend=false -input=false
        if ($LASTEXITCODE) { throw "terraform init failed for $stack" }

        $mirrorArgs = @('providers', 'mirror')
        foreach ($p in $Platforms) { $mirrorArgs += "-platform=$p" }
        terraform @mirrorArgs $mirror
        if ($LASTEXITCODE) { throw "terraform providers mirror failed for $stack" }

        # Lock file with hashes for the target platforms, to be used offline
        $lockArgs = @('providers', 'lock', "-fs-mirror=$mirror")
        foreach ($p in $Platforms) { $lockArgs += "-platform=$p" }
        terraform @lockArgs
        if ($LASTEXITCODE) { throw "terraform providers lock failed for $stack" }

        New-Item -ItemType Directory (Join-Path $lockDir $stack) | Out-Null
        Copy-Item .terraform.lock.hcl (Join-Path $lockDir $stack)
    }
    finally { Pop-Location }
}

$outPath = Join-Path $root $OutFile
Remove-Item $outPath -ErrorAction SilentlyContinue
tar -czf $outPath -C $root provider-mirror provider-mirror-locks
if ($LASTEXITCODE) { throw 'tar failed' }

Write-Host "Created $outPath" -ForegroundColor Green
Get-ChildItem $mirror -Recurse -Filter *.zip | ForEach-Object { $_.FullName.Substring($mirror.Length + 1) }
