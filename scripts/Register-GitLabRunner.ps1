#!/usr/bin/env pwsh
# Copyright (c) Microsoft Corporation.
# SPDX-License-Identifier: MIT
#Requires -Version 7.0

<#
.SYNOPSIS
    Create a GitLab runner and save its authentication token in Vault KV v2.
.DESCRIPTION
    Calls GitLab and Vault directly without Terraform or local secret files.
    Requires GITLAB_TOKEN and VAULT_TOKEN environment variables.
.PARAMETER Scope
    Group or project runner.
.PARAMETER TargetId
    Numeric GitLab group or project ID.
.PARAMETER Name
    Runner description in GitLab.
.PARAMETER VaultPath
    Secret path relative to the KV v2 mount.
.PARAMETER VaultMount
    Existing Vault KV v2 mount, defaulting to secret.
.PARAMETER GitLabUrl
    GitLab server URL, without dashboard or API paths.
.PARAMETER VaultUrl
    Vault server URL.
.EXAMPLE
    .\scripts\Register-GitLabRunner.ps1 -Scope group -TargetId 123 -Name build -VaultPath gitlab/runners/build
.NOTES
    Optional VAULT_NAMESPACE selects a Vault namespace. Each run creates a runner.
    Does not install the runner process. Existing Vault secrets are not overwritten.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [ValidateSet('group', 'project')]
    [string]$Scope,

    [Parameter(Mandatory = $true)]
    [ValidateRange(1, [int]::MaxValue)]
    [int]$TargetId,

    [Parameter(Mandatory = $true)]
    [ValidateNotNullOrEmpty()]
    [string]$Name,

    [Parameter(Mandatory = $true)]
    [ValidateNotNullOrEmpty()]
    [string]$VaultPath,

    [Parameter(Mandatory = $false)]
    [ValidateNotNullOrEmpty()]
    [string]$VaultMount = 'secret',

    [Parameter(Mandatory = $false)]
    [uri]$GitLabUrl = 'http://gitlab.external.environment-gdc.com.au',

    [Parameter(Mandatory = $false)]
    [uri]$VaultUrl = 'http://vault.external.environment-gdc.com.au'
)

$ErrorActionPreference = 'Stop'

#region Main Execution
if ($MyInvocation.InvocationName -ne '.') {
    $Runner = $null
    $Stage = 'Validation'
    try {
        foreach ($Variable in @('GITLAB_TOKEN', 'VAULT_TOKEN')) {
            if ([string]::IsNullOrWhiteSpace([Environment]::GetEnvironmentVariable($Variable))) {
                throw "Set $Variable in your environment before running."
            }
        }
        foreach ($Url in @($GitLabUrl, $VaultUrl)) {
            if (-not $Url.IsAbsoluteUri -or $Url.Scheme -notin @('http', 'https')) {
                throw 'GitLabUrl and VaultUrl must be absolute HTTP or HTTPS URLs.'
            }
            if ($Url.Scheme -eq 'http') {
                Write-Warning "HTTP sends credentials unencrypted to $($Url.Host). Prefer HTTPS."
            }
        }

        $Body = @{
            runner_type = "${Scope}_type"
            description = $Name
            untagged = $true
        }
        $Body["${Scope}_id"] = $TargetId
        $Stage = 'GitLab runner creation'
        $Runner = Invoke-RestMethod -Method Post `
            -Uri "$($GitLabUrl.AbsoluteUri.TrimEnd('/'))/api/v4/user/runners" `
            -Headers @{ 'PRIVATE-TOKEN' = $env:GITLAB_TOKEN } `
            -ContentType 'application/json' -Body ($Body | ConvertTo-Json) `
            -MaximumRedirection 0 -TimeoutSec 30
        if (-not $Runner.id -or [string]::IsNullOrWhiteSpace($Runner.token)) {
            throw 'GitLab did not return a runner ID and token.'
        }

        $Stage = 'Vault KV v2 write'
        $Headers = @{ 'X-Vault-Token' = $env:VAULT_TOKEN }
        if ($env:VAULT_NAMESPACE) {
            $Headers['X-Vault-Namespace'] = $env:VAULT_NAMESPACE
        }
        $Secret = @{
            options = @{ cas = 0 }
            data = @{ runner_id = $Runner.id; token = $Runner.token }
        } | ConvertTo-Json -Depth 3
        $Result = Invoke-RestMethod -Method Post `
            -Uri "$($VaultUrl.AbsoluteUri.TrimEnd('/'))/v1/$($VaultMount.Trim('/'))/data/$($VaultPath.Trim('/'))" `
            -Headers $Headers -ContentType 'application/json' -Body $Secret `
            -MaximumRedirection 0 -TimeoutSec 30
        if (-not $Result.data.version) {
            throw 'Vault did not acknowledge a secret version.'
        }
        Write-Host "Created runner $($Runner.id); saved token to $VaultMount/$VaultPath (version $($Result.data.version))."
    }
    catch {
        if ($Stage -eq 'Validation') {
            Write-Error -ErrorAction Continue $_.Exception.Message
        }
        else {
            $Status = $_.Exception.Response.StatusCode
            Write-Error -ErrorAction Continue "$Stage failed. HTTP status: $Status. Check connectivity, permissions, and the target configuration."
            if ($Runner.id) {
                Write-Warning "Runner $($Runner.id) exists in GitLab. Check Vault before retrying; delete the unused runner or reset its token if needed."
            }
        }
        exit 1
    }
    finally {
        $Runner = $null
        $Secret = $null
        $Headers = $null
    }
}
#endregion Main Execution
