[CmdletBinding()]
param([switch]$WhatIf)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
if ($WhatIf) {
  @('update','scan')
  exit 0
}

& (Join-Path $PSScriptRoot 'Update-SkillSentinel.ps1')
if ($LASTEXITCODE -ne 0) { throw 'Weekly update requires manual attention; scan was not started.' }
& (Join-Path $PSScriptRoot 'Scan-SkillSentinel.ps1')
if ($LASTEXITCODE -ne 0) { throw 'Weekly scan requires manual attention.' }
