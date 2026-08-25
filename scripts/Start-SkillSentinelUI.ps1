[CmdletBinding()]
param([switch]$SmokeTest)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$project = Split-Path -Parent $PSScriptRoot
$scanScript = Join-Path $PSScriptRoot 'Scan-SkillSentinel.ps1'
$githubScript = Join-Path $PSScriptRoot 'Scan-GitHubSkillSentinel.ps1'

if ($SmokeTest) {
  Add-Type -AssemblyName System.Windows.Forms
  if (-not (Test-Path -LiteralPath $scanScript -PathType Leaf)) { throw 'Local scan entry point is missing.' }
  if (-not (Test-Path -LiteralPath $githubScript -PathType Leaf)) { throw 'GitHub scan entry point is missing.' }
  Write-Output 'UI smoke test passed: Chinese / English'
  return
}

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
[Windows.Forms.Application]::EnableVisualStyles()

$form = [Windows.Forms.Form]::new()
$form.Text = 'Skill Sentinel 本地安全扫描台 / Local Security Console'
$form.ClientSize = [Drawing.Size]::new(860,650)
$form.MinimumSize = [Drawing.Size]::new(860,650)
$form.StartPosition = 'CenterScreen'
$form.Font = [Drawing.Font]::new('Microsoft YaHei UI',9)

$headline = [Windows.Forms.Label]::new()
$headline.Text = '静态扫描：不执行目标代码、不安装 GitHub 仓库 / Static: no code execution or repository installation'
$headline.AutoSize = $true
$headline.Location = [Drawing.Point]::new(20,18)
$headline.Font = [Drawing.Font]::new('Microsoft YaHei UI',12,[Drawing.FontStyle]::Bold)
$form.Controls.Add($headline)

$notice = [Windows.Forms.Label]::new()
$notice.Text = '全盘扫描可能耗时很久；权限不足会报告，不会当作安全。 / Full-disk scans can take time; denied files are reported.'
$notice.AutoSize = $true
$notice.Location = [Drawing.Point]::new(20,50)
$notice.ForeColor = [Drawing.Color]::FromArgb(110,70,0)
$form.Controls.Add($notice)

$driveLabel = [Windows.Forms.Label]::new()
$driveLabel.Text = '磁盘扫描 / Drive scan'
$driveLabel.AutoSize = $true
$driveLabel.Location = [Drawing.Point]::new(20,90)
$form.Controls.Add($driveLabel)

$driveList = [Windows.Forms.ComboBox]::new()
$driveList.DropDownStyle = [Windows.Forms.ComboBoxStyle]::DropDownList
$driveList.Location = [Drawing.Point]::new(20,115)
$driveList.Size = [Drawing.Size]::new(270,28)
foreach ($drive in [IO.DriveInfo]::GetDrives() | Where-Object { $_.IsReady -and $_.DriveType -in @([IO.DriveType]::Fixed,[IO.DriveType]::Removable) }) {
  [void]$driveList.Items.Add($drive.RootDirectory.FullName)
}
if ($driveList.Items.Count -gt 0) { $driveList.SelectedIndex = 0 }
$form.Controls.Add($driveList)

$scanDriveButton = [Windows.Forms.Button]::new()
$scanDriveButton.Text = '扫描选中盘 / Scan selected drive'
$scanDriveButton.Location = [Drawing.Point]::new(305,113)
$scanDriveButton.Size = [Drawing.Size]::new(115,32)
$form.Controls.Add($scanDriveButton)

$scanAllButton = [Windows.Forms.Button]::new()
$scanAllButton.Text = '扫描全部本地盘 / Scan all local drives'
$scanAllButton.Location = [Drawing.Point]::new(430,113)
$scanAllButton.Size = [Drawing.Size]::new(135,32)
$form.Controls.Add($scanAllButton)

$targetLabel = [Windows.Forms.Label]::new()
$targetLabel.Text = '文件夹 / 插件 / Skill（可拖入多个） / Folders, plugins, skills (drag one or more)'
$targetLabel.AutoSize = $true
$targetLabel.Location = [Drawing.Point]::new(20,170)
$form.Controls.Add($targetLabel)

$targetList = [Windows.Forms.ListBox]::new()
$targetList.AllowDrop = $true
$targetList.HorizontalScrollbar = $true
$targetList.Location = [Drawing.Point]::new(20,195)
$targetList.Size = [Drawing.Size]::new(545,155)
$form.Controls.Add($targetList)

$addFolderButton = [Windows.Forms.Button]::new()
$addFolderButton.Text = '添加文件夹 / Add folder'
$addFolderButton.Location = [Drawing.Point]::new(580,195)
$addFolderButton.Size = [Drawing.Size]::new(120,32)
$form.Controls.Add($addFolderButton)

$removeFolderButton = [Windows.Forms.Button]::new()
$removeFolderButton.Text = '移除选中项 / Remove selected'
$removeFolderButton.Location = [Drawing.Point]::new(580,237)
$removeFolderButton.Size = [Drawing.Size]::new(120,32)
$form.Controls.Add($removeFolderButton)

$scanFoldersButton = [Windows.Forms.Button]::new()
$scanFoldersButton.Text = '扫描目标列表 / Scan target list'
$scanFoldersButton.Location = [Drawing.Point]::new(580,279)
$scanFoldersButton.Size = [Drawing.Size]::new(150,32)
$form.Controls.Add($scanFoldersButton)

$gitHubLabel = [Windows.Forms.Label]::new()
$gitHubLabel.Text = 'GitHub 公开仓库链接（每行一个） / Public GitHub URLs (one per line)'
$gitHubLabel.AutoSize = $true
$gitHubLabel.Location = [Drawing.Point]::new(20,375)
$form.Controls.Add($gitHubLabel)

$gitHubInput = [Windows.Forms.TextBox]::new()
$gitHubInput.Multiline = $true
$gitHubInput.ScrollBars = [Windows.Forms.ScrollBars]::Vertical
$gitHubInput.Location = [Drawing.Point]::new(20,400)
$gitHubInput.Size = [Drawing.Size]::new(545,95)
$form.Controls.Add($gitHubInput)

$scanGitHubButton = [Windows.Forms.Button]::new()
$scanGitHubButton.Text = '隔离下载并扫描 / Stage and scan URLs'
$scanGitHubButton.Location = [Drawing.Point]::new(580,400)
$scanGitHubButton.Size = [Drawing.Size]::new(160,32)
$form.Controls.Add($scanGitHubButton)

$status = [Windows.Forms.Label]::new()
$status.Text = '就绪 / Ready'
$status.AutoSize = $false
$status.BorderStyle = [Windows.Forms.BorderStyle]::FixedSingle
$status.Location = [Drawing.Point]::new(20,525)
$status.Size = [Drawing.Size]::new(700,45)
$status.Padding = [Windows.Forms.Padding]::new(8,10,8,8)
$form.Controls.Add($status)

$openReportButton = [Windows.Forms.Button]::new()
$openReportButton.Text = '打开最新报告 / Open report'
$openReportButton.Enabled = $false
$openReportButton.Location = [Drawing.Point]::new(730,531)
$openReportButton.Size = [Drawing.Size]::new(110,32)
$form.Controls.Add($openReportButton)

$script:worker = $null
$script:async = $null
$script:lastReport = $null
$script:controls = @($scanDriveButton,$scanAllButton,$addFolderButton,$removeFolderButton,$scanFoldersButton,$scanGitHubButton)

function Set-ScanControls {
  param([bool]$Enabled)
  foreach ($control in $script:controls) { $control.Enabled = $Enabled }
}

function Add-LocalTarget {
  param([string]$Path)
  if (-not (Test-Path -LiteralPath $Path -PathType Container)) {
    [Windows.Forms.MessageBox]::Show("只能添加文件夹 / Only folders can be added: $Path", 'Skill Sentinel') | Out-Null
    return
  }
  $resolved = (Resolve-Path -LiteralPath $Path).Path
  if (-not ($targetList.Items -contains $resolved)) { [void]$targetList.Items.Add($resolved) }
}

function Start-ScanJob {
  param([string[]]$TargetPath, [string[]]$RepositoryUrl)
  if ($script:worker) { return }
  $script:worker = [Management.Automation.PowerShell]::Create()
  if ($RepositoryUrl) {
    [void]$script:worker.AddCommand($githubScript).AddParameter('RepositoryUrl',[string[]]$RepositoryUrl)
    $status.Text = "正在隔离下载并扫描 $($RepositoryUrl.Count) 个 GitHub 仓库 / Staging and scanning..."
  } else {
    [void]$script:worker.AddCommand($scanScript).AddParameter('TargetPath',[string[]]$TargetPath)
    $status.Text = "正在扫描 $($TargetPath.Count) 个本地目标 / Scanning local targets..."
  }
  $script:async = $script:worker.BeginInvoke()
  Set-ScanControls -Enabled $false
  $scanTimer.Start()
}

$scanTimer = [Windows.Forms.Timer]::new()
$scanTimer.Interval = 500
$scanTimer.Add_Tick({
  if (-not $script:async -or -not $script:async.IsCompleted) { return }
  $scanTimer.Stop()
  $output = @()
  $failure = $null
  try { $output = @($script:worker.EndInvoke($script:async)) } catch { $failure = $_.Exception.Message }
  $errors = @($script:worker.Streams.Error | ForEach-Object { $_.ToString() })
  $script:worker.Dispose()
  $script:worker = $null
  $script:async = $null
  Set-ScanControls -Enabled $true
  if ($failure -or $errors.Count -gt 0) {
    $status.Text = '扫描未完成 / Scan did not finish: ' + ($(if ($failure) { $failure } else { $errors -join ' | ' }))
    return
  }
  $reports = @($output | ForEach-Object { $_.ToString() } | Where-Object { Test-Path -LiteralPath (Join-Path $_ 'summary.html') })
  if ($reports.Count -eq 0) {
    $status.Text = '扫描完成，但没有找到可打开的报告 / Scan finished, but no report was found.'
    return
  }
  $script:lastReport = $reports[-1]
  $openReportButton.Enabled = $true
  $status.Text = "扫描完成 / Scan completed. Latest report: $script:lastReport"
})

$addFolderButton.Add_Click({
  $dialog = [Windows.Forms.FolderBrowserDialog]::new()
  $dialog.Description = '选择要静态扫描的插件、Skill 或其他文件夹 / Select a folder to scan statically'
  if ($dialog.ShowDialog($form) -eq [Windows.Forms.DialogResult]::OK) { Add-LocalTarget -Path $dialog.SelectedPath }
})
$removeFolderButton.Add_Click({
  while ($targetList.SelectedIndices.Count -gt 0) { $targetList.Items.RemoveAt($targetList.SelectedIndices[0]) }
})
$targetList.Add_DragEnter({ param($sender,$eventArgs)
  if ($eventArgs.Data.GetDataPresent([Windows.Forms.DataFormats]::FileDrop)) { $eventArgs.Effect = [Windows.Forms.DragDropEffects]::Copy } else { $eventArgs.Effect = [Windows.Forms.DragDropEffects]::None }
})
$targetList.Add_DragDrop({ param($sender,$eventArgs)
  foreach ($path in @($eventArgs.Data.GetData([Windows.Forms.DataFormats]::FileDrop))) { Add-LocalTarget -Path $path }
})
$scanDriveButton.Add_Click({
  if ($driveList.SelectedItem) { Start-ScanJob -TargetPath @([string]$driveList.SelectedItem) }
})
$scanAllButton.Add_Click({
  $drives = @([IO.DriveInfo]::GetDrives() | Where-Object { $_.IsReady -and $_.DriveType -in @([IO.DriveType]::Fixed,[IO.DriveType]::Removable) } | ForEach-Object { $_.RootDirectory.FullName })
  if ($drives.Count -gt 0) { Start-ScanJob -TargetPath $drives }
})
$scanFoldersButton.Add_Click({
  $targets = @($targetList.Items | ForEach-Object { [string]$_ })
  if ($targets.Count -eq 0) { [Windows.Forms.MessageBox]::Show('请先添加或拖入至少一个文件夹 / Add or drag in at least one folder first.', 'Skill Sentinel') | Out-Null; return }
  Start-ScanJob -TargetPath $targets
})
$scanGitHubButton.Add_Click({
  $urls = @($gitHubInput.Lines | ForEach-Object { $_.Trim() } | Where-Object { $_ })
  if ($urls.Count -eq 0) { [Windows.Forms.MessageBox]::Show('请粘贴至少一个 GitHub 仓库链接 / Paste at least one GitHub URL.', 'Skill Sentinel') | Out-Null; return }
  Start-ScanJob -RepositoryUrl $urls
})
$openReportButton.Add_Click({
  if ($script:lastReport) { Start-Process -FilePath (Join-Path $script:lastReport 'summary.html') }
})
$form.Add_FormClosing({
  if ($script:worker) { $script:worker.Stop(); $script:worker.Dispose() }
  $scanTimer.Dispose()
})
[void]$form.ShowDialog()
