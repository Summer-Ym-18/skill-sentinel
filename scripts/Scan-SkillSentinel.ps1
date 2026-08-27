[CmdletBinding()]
param(
  [switch]$Full,
  [switch]$NoEngines,
  [string]$Root,
  [switch]$IncludeCaches,
  [string[]]$TargetPath
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'lib/Common.ps1')

function Invoke-UpstreamScan {
  param(
    [Parameter(Mandatory)][string]$Engine,
    [Parameter(Mandatory)][string]$Command,
    [Parameter(Mandatory)][string[]]$Arguments,
    [Parameter(Mandatory)][string]$TargetId,
    [Parameter(Mandatory)][string]$RawDirectory,
    [string]$StructuredArtifact
  )
  $safeName = (($Engine + '-' + $TargetId) -replace '[^a-zA-Z0-9_.-]','_')
  $rawPath = Join-Path $RawDirectory ($safeName + '.txt')
  $previousErrorAction = $ErrorActionPreference
  $previousPythonUtf8 = $env:PYTHONUTF8
  try {
    $ErrorActionPreference = 'Continue'
    $env:PYTHONUTF8 = '1'
    $output = & $Command @Arguments 2>&1 | Out-String
    $exitCode = $LASTEXITCODE
    $output | Set-Content -LiteralPath $rawPath -Encoding utf8
    $noPackageSources = $Engine -eq 'osv-scanner' -and $output -match 'No package sources found'
    $noSkillContent = $Engine -eq 'cisco-ai-skill-scanner' -and $output -match 'No SKILL\.md and no \.md files found'
    $notApplicable = $noPackageSources -or $noSkillContent
    $maxSeverity = $null
    $findingCount = $null
    if ($StructuredArtifact -and (Test-Path -LiteralPath $StructuredArtifact)) {
      try {
        $structured = Get-Content -LiteralPath $StructuredArtifact -Raw -Encoding utf8 | ConvertFrom-Json
        $maxSeverity = $structured.max_severity
        $findingCount = $structured.findings_count
      } catch { }
    }
    [pscustomobject]@{
      engine = $Engine
      targetId = $TargetId
      state = if ($notApplicable) { 'not-applicable' } elseif ($exitCode -eq 0) { 'completed' } else { 'needs-review' }
      exitCode = $exitCode
      artifact = ConvertTo-SafePath -Text $rawPath
      structuredArtifact = ConvertTo-SafePath -Text $StructuredArtifact
      maxSeverity = $maxSeverity
      findingsCount = $findingCount
      note = if ($noPackageSources) { 'No package sources found; dependency scan was not applicable.' } elseif ($noSkillContent) { 'No Skill or Markdown instructions found; AI-skill scan was not applicable.' } elseif ($exitCode -eq 0) { 'Engine completed.' } else { 'Engine returned a nonzero result; inspect private raw evidence.' }
    }
  } catch {
    $_.Exception.ToString() | Set-Content -LiteralPath $rawPath -Encoding utf8
    [pscustomobject]@{
      engine = $Engine
      targetId = $TargetId
      state = 'unavailable'
      exitCode = -1
      artifact = ConvertTo-SafePath -Text $rawPath
      structuredArtifact = ConvertTo-SafePath -Text $StructuredArtifact
      maxSeverity = $null
      findingsCount = $null
      note = ConvertTo-SafePath -Text $_.Exception.Message
    }
  } finally {
    $ErrorActionPreference = $previousErrorAction
    $env:PYTHONUTF8 = $previousPythonUtf8
  }
}

function Test-DockerReady {
  $docker = Get-Command docker -ErrorAction SilentlyContinue
  if (-not $docker) { return $false }
  & $docker.Source info *> $null
  $LASTEXITCODE -eq 0
}

function New-SanitizedReport {
  param([object]$Inventory, [object[]]$Results, [hashtable]$Changed, [string]$RunId)
  [pscustomobject]@{
    schemaVersion = 1
    runId = $RunId
    generatedAt = (Get-Date).ToUniversalTime().ToString('o')
    targets = @($Inventory.targets | ForEach-Object {
      [pscustomobject]@{
        id = $_.id
        kind = $_.kind
        path = ConvertTo-SafePath -Text $_.path
        sha256 = $_.sha256
        changed = [bool]$Changed[$_.id]
      }
    })
    dshArtifacts = @($Inventory.dshArtifacts)
    engineResults = @($Results)
  }
}

$project = Get-SkillSentinelRoot
$runtime = Get-SkillSentinelRuntimeRoot
$activeManifest = Join-Path $runtime 'active.json'
if (-not $NoEngines -and -not (Test-Path -LiteralPath $activeManifest)) {
  throw 'No validated engine set exists. Run Install-SkillSentinel.ps1 first.'
}
$runId = (Get-Date).ToUniversalTime().ToString('yyyyMMddTHHmmssZ')
$rawDirectory = Join-Path $runtime "runs/$runId"
$reportDirectory = Join-Path $project "reports/$runId"
New-Item -ItemType Directory -Path $rawDirectory,$reportDirectory -Force | Out-Null

$inventoryPath = Join-Path $rawDirectory 'inventory.json'
if ($TargetPath) {
  $explicitTargets = [System.Collections.Generic.List[object]]::new()
  foreach ($candidatePath in $TargetPath) {
    $resolved = (Resolve-Path -LiteralPath $candidatePath -ErrorAction Stop).Path
    if (-not (Test-Path -LiteralPath $resolved -PathType Container)) { throw "Target is not a directory: $candidatePath" }
    $explicitTargets.Add([pscustomobject]@{
      id = "explicit/" + (Split-Path -Leaf $resolved)
      kind = 'explicit-target'
      path = $resolved
      sha256 = Get-DirectoryFingerprint -Path $resolved
    })
  }
  $inventory = [pscustomobject]@{
    schemaVersion = 1
    generatedAt = (Get-Date).ToUniversalTime().ToString('o')
    targets = @($explicitTargets)
    dshArtifacts = @()
  }
  Write-SkillSentinelJson -Object $inventory -Path $inventoryPath
} else {
  $inventoryArgs = @{ OutputPath = $inventoryPath }
  if ($Root) { $inventoryArgs.Root = $Root }
  if ($IncludeCaches) { $inventoryArgs.IncludeCaches = $true }
  $inventory = & (Join-Path $PSScriptRoot 'Inventory-SkillSentinel.ps1') @inventoryArgs
}
$baselinePath = Join-Path $project 'baseline/target-fingerprints.json'
$baseline = @{}
if (Test-Path -LiteralPath $baselinePath) {
  $old = Read-SkillSentinelJson -Path $baselinePath
  foreach ($entry in @($old.targets)) { $baseline[$entry.id] = $entry.sha256 }
}
$changed = @{}
foreach ($target in @($inventory.targets)) {
  $changed[$target.id] = $Full -or (-not $baseline.ContainsKey($target.id)) -or ($baseline[$target.id] -ne $target.sha256)
}

$results = [System.Collections.Generic.List[object]]::new()
if (-not $NoEngines) {
  $versions = Read-SkillSentinelJson -Path $activeManifest
  $byId = @{}
  foreach ($source in @($versions.sources)) { $byId[$source.id] = $source }
  $changedTargets = @($inventory.targets | Where-Object { $changed[$_.id] })
  $scanItems = if ($TargetPath) {
    @($changedTargets | ForEach-Object {
      [pscustomobject]@{ Target=$_; TargetId=$_.id }
    })
  } else {
    @($changedTargets | Group-Object kind | ForEach-Object {
      $group = $_
      [pscustomobject]@{ Target=@($group.Group | Select-Object -First 1)[0]; TargetId="$($group.Name)-group" }
    })
  }
  foreach ($scanItem in $scanItems) {
    $target = $scanItem.Target
    $targetId = $scanItem.TargetId
    $scanRoot = if ($target.kind -eq 'explicit-target') { $target.path } else { Split-Path -Parent $target.path }
    $cisco = $byId['cisco-ai-skill-scanner']
    $ciscoArtifact = Join-Path $rawDirectory (($targetId -replace '[^a-zA-Z0-9_.-]','_') + '-cisco.json')
    $ciscoArguments = if ($target.kind -eq 'explicit-target') {
      @('scan',$scanRoot,'--lenient','--format','json','--output',$ciscoArtifact)
    } else {
      @('scan-all',$scanRoot,'--recursive','--lenient','--format','json','--output',$ciscoArtifact)
    }
    $results.Add((Invoke-UpstreamScan -Engine $cisco.id -Command $cisco.command -Arguments $ciscoArguments -TargetId $targetId -RawDirectory $rawDirectory -StructuredArtifact $ciscoArtifact))
    $audit = $byId['skill-audit']
    $results.Add((Invoke-UpstreamScan -Engine $audit.id -Command $audit.command -Arguments @('audit',$scanRoot,'--security-only','--output','json') -TargetId $targetId -RawDirectory $rawDirectory))
    $osv = $byId['osv-scanner']
    $results.Add((Invoke-UpstreamScan -Engine $osv.id -Command $osv.command -Arguments @('scan','source','--offline-vulnerabilities','-r',$scanRoot,'--experimental-exclude','node_modules','--format','json') -TargetId $targetId -RawDirectory $rawDirectory))
    $claw = $byId['clawscan']
    if (Test-DockerReady) {
      $results.Add((Invoke-UpstreamScan -Engine $claw.id -Command $claw.command -Arguments @($scanRoot,'--scanner','clawscan-static','--scanner','cisco','--output',(Join-Path $rawDirectory (($targetId -replace '[^a-zA-Z0-9_.-]','_') + '-clawscan.json'))) -TargetId $targetId -RawDirectory $rawDirectory))
    } else {
      $results.Add([pscustomobject]@{ engine=$claw.id; targetId=$targetId; state='unavailable'; exitCode=-1; artifact=$null; structuredArtifact=$null; maxSeverity=$null; findingsCount=$null; note='Docker Desktop is not running; ClawScan remains isolated and was not run on the host.' })
    }
  }
}

$report = New-SanitizedReport -Inventory $inventory -Results @($results) -Changed $changed -RunId $runId
$summaryJson = Join-Path $reportDirectory 'summary.json'
Write-SkillSentinelJson -Object $report -Path $summaryJson
$sarif = [pscustomobject]@{
  version = '2.1.0'
  runs = @([pscustomobject]@{
    tool = [pscustomobject]@{ driver = [pscustomobject]@{ name='Skill Sentinel'; informationUri='https://github.com/openclaw/clawscan'; rules=@() } }
    invocations = @([pscustomobject]@{ executionSuccessful=$true })
    results = @()
  })
}
Write-SkillSentinelJson -Object $sarif -Path (Join-Path $reportDirectory 'summary.sarif')
$lines = [System.Collections.Generic.List[string]]::new()
$lines.Add('# Skill Sentinel scan summary')
$lines.Add('')
$lines.Add("Run: $runId")
$lines.Add('')
$lines.Add('## Changed targets')
$lines.Add('')
foreach ($target in @($report.targets | Where-Object { $_.changed })) {
  $lines.Add("- $($target.kind): $($target.id) ($($target.path))")
}
if (-not @($report.targets | Where-Object { $_.changed })) { $lines.Add('- None') }
$lines.Add('')
$lines.Add('## Engine states')
$lines.Add('')
$lines.Add('| Engine | Target | State | Severity | Exit | Note |')
$lines.Add('| --- | --- | --- | --- | --- |')
foreach ($item in @($report.engineResults)) {
  $lines.Add("| $($item.engine) | $($item.targetId) | $($item.state) | $($item.maxSeverity) | $($item.exitCode) | $($item.note) |")
}
if (-not @($report.engineResults)) { $lines.Add('| none | none | no scan requested | none | 0 | inventory-only run |') }
$markdown = $lines -join [Environment]::NewLine
$markdownPath = Join-Path $reportDirectory 'summary.md'
$markdown | Set-Content -LiteralPath $markdownPath -Encoding utf8
$html = ConvertTo-Html -Title 'Skill Sentinel scan summary' -Body ("<pre>" + [System.Net.WebUtility]::HtmlEncode($markdown) + "</pre>")
$html | Set-Content -LiteralPath (Join-Path $reportDirectory 'summary.html') -Encoding utf8

if (-not $NoEngines -and -not $TargetPath) {
  $baselineObject = [pscustomobject]@{ schemaVersion=1; updatedAt=(Get-Date).ToUniversalTime().ToString('o'); targets=@($inventory.targets | ForEach-Object { [pscustomobject]@{ id=$_.id; sha256=$_.sha256 } }) }
  Write-SkillSentinelJson -Object $baselineObject -Path $baselinePath
}
Write-Output $reportDirectory
