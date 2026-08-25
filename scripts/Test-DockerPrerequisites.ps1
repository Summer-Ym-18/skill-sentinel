[CmdletBinding()]
param([switch]$AsJson)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

function Get-OptionalFeatureState {
  param([Parameter(Mandatory)][string]$Name)
  try { (Get-WindowsOptionalFeature -Online -FeatureName $Name -ErrorAction Stop).State.ToString() }
  catch { 'Unknown' }
}

$computer = Get-ComputerInfo
$systemDrive = [Environment]::GetEnvironmentVariable('SystemDrive')
if (-not $systemDrive) { $systemDrive = 'C:' }
$drive = Get-PSDrive -Name $systemDrive.TrimEnd(':') -PSProvider FileSystem -ErrorAction Stop
$wslOutput = @(& wsl.exe --version 2>&1) -join "`n"
$modernWsl = $wslOutput -match '(?m)^WSL [Vv]ersion\s*:'
$featureStates = [ordered]@{}
foreach ($featureName in @('Microsoft-Windows-Subsystem-Linux','VirtualMachinePlatform','HypervisorPlatform')) {
  $featureStates[$featureName] = Get-OptionalFeatureState -Name $featureName
}
$recommendations = [System.Collections.Generic.List[string]]::new()
if ([int]$computer.OsBuildNumber -lt 19044) { $recommendations.Add('Update Windows to a currently supported Docker Desktop build.') }
if ($drive.Free -lt 5GB) { $recommendations.Add('Free at least 5 GB on the system drive before installing Docker Desktop.') }
if (-not $modernWsl) { $recommendations.Add('Install or update WSL with an elevated Windows session, then restart before installing Docker Desktop with the WSL 2 backend.') }
foreach ($featureName in $featureStates.Keys) {
  if ($featureStates[$featureName] -eq 'Unknown') {
    $recommendations.Add("Check feature state from an elevated Windows session: $featureName.")
  } elseif ($featureStates[$featureName] -ne 'Enabled') {
    $recommendations.Add("Enable Windows optional feature: $featureName.")
  }
}
if ($recommendations.Count -eq 0) { $recommendations.Add('Prerequisites look ready. If Docker still fails, collect the Docker Desktop Installer log and Windows event logs before retrying.') }
$result = [pscustomobject]@{
  checkedAt = (Get-Date).ToUniversalTime().ToString('o')
  windowsProduct = $computer.WindowsProductName
  windowsBuild = [string]$computer.OsBuildNumber
  systemDrive = $systemDrive
  freeGigabytes = [math]::Round($drive.Free / 1GB, 2)
  modernWslAvailable = [bool]$modernWsl
  optionalFeatures = [pscustomobject]$featureStates
  recommendation = @($recommendations)
}
if ($AsJson) { $result | ConvertTo-Json -Depth 4 } else { $result }
