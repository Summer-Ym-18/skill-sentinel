[CmdletBinding()]
param([switch]$WhatIf)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
if ($WhatIf) {
  [pscustomobject]@{ action='stage-approved-upstreams'; sources=@('openclaw/clawscan','cisco-ai-defense/skill-scanner','dawalama/skill-audit','google/osv-scanner') }
  exit 0
}

& (Join-Path $PSScriptRoot 'Install-SkillSentinel.ps1') -Update
if ($LASTEXITCODE -ne 0) { throw 'Engine update did not complete; prior active engines were retained.' }
