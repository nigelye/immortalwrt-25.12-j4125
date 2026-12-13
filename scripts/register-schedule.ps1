# ============================================================
# 注册/更新 Windows 定时编译任务
# 用法（普通 PowerShell 即可，无需管理员）：
#   powershell -ExecutionPolicy Bypass -File .\register-schedule.ps1
#   powershell -ExecutionPolicy Bypass -File .\register-schedule.ps1 -IntervalDays 30 -At 03:00
# ============================================================
param(
  [string]$TaskName = "OpenWrt-25.12-Build",
  [ValidateRange(1, 365)]
  [int]$IntervalDays = 30,
  [string]$At = "03:00",
  [string]$Distro = "Ubuntu"
)

$ErrorActionPreference = "Stop"

# 由脚本自身位置推导，避免中文路径硬编码
$scriptDir = $PSScriptRoot
$bashPath  = "/mnt/d/00.project/opwnwrt编译/scripts/build.sh"
$wsl       = Join-Path $env:SystemRoot "System32\wsl.exe"

if (-not (Test-Path $wsl)) { throw "wsl.exe not found" }
if (-not (Test-Path (Join-Path $scriptDir "build.sh"))) { throw "build.sh not found in $scriptDir" }

$action = New-ScheduledTaskAction `
  -Execute $wsl `
  -Argument "-d $Distro -- bash `"$bashPath`""

# 每 N 天一次（任务计划的 Daily 触发器 + DaysInterval）
$trigger = New-ScheduledTaskTrigger -Daily -DaysInterval $IntervalDays -At $At

$settings = New-ScheduledTaskSettingsSet `
  -AllowStartIfOnBatteries `
  -DontStopIfGoingOnBatteries `
  -StartWhenAvailable `
  -ExecutionTimeLimit (New-TimeSpan -Hours 8) `
  -MultipleInstances IgnoreNew

# 仅当用户登录时运行：WSL 依赖用户会话，这一点不能改
$principal = New-ScheduledTaskPrincipal -UserId "$env:USERDOMAIN\$env:USERNAME" -LogonType Interactive -RunLevel Limited

Register-ScheduledTask -TaskName $TaskName -Action $action -Trigger $trigger `
  -Settings $settings -Principal $principal -Force | Out-Null

$task = Get-ScheduledTask -TaskName $TaskName
$info = Get-ScheduledTaskInfo -TaskName $TaskName
Write-Output "已注册定时编译任务"
Write-Output "  名称     : $($task.TaskName)"
Write-Output "  周期     : 每 $IntervalDays 天一次，$At 触发"
Write-Output "  执行命令 : $wsl -d $Distro -- bash $bashPath"
Write-Output "  下次运行 : $($info.NextRunTime)"
Write-Output ""
Write-Output "手动立刻跑一次："
Write-Output "  Start-ScheduledTask -TaskName $TaskName"
Write-Output "删除任务："
Write-Output "  Unregister-ScheduledTask -TaskName $TaskName -Confirm:`$false"
