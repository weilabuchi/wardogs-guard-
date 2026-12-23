<#
  安装：把 watch-ace.ps1 注册成"登录时自动启动"的计划任务（最高权限）。
  运行方式：在管理员 PowerShell 里执行
      powershell -NoProfile -ExecutionPolicy Bypass -File install.ps1
#>

$ErrorActionPreference = 'Stop'
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$ps1  = Join-Path $here 'watch-ace.ps1'
$vbs  = Join-Path $here 'start-hidden.vbs'

if (-not (Test-Path $ps1)) { throw "找不到 watch-ace.ps1，请确认它和 install.ps1 在同一个文件夹。" }

$taskName = 'Wardogs-Ace-Check'
$user     = "$env:USERDOMAIN\$env:USERNAME"

# 优先用 VBS 无窗口拉起（powershell -WindowStyle Hidden 在登录时仍可能闪一下黑框）
if (Test-Path $vbs) {
    $action = New-ScheduledTaskAction -Execute 'wscript.exe' -Argument ('"{0}" "{1}"' -f $vbs, $ps1)
} else {
    $arg = '-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "{0}"' -f $ps1
    $action = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument $arg
}

$trigger = New-ScheduledTaskTrigger -AtLogOn -User $user
$principal = New-ScheduledTaskPrincipal -UserId $user -LogonType Interactive -RunLevel Highest
$settings = New-ScheduledTaskSettingsSet `
    -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries `
    -ExecutionTimeLimit ([TimeSpan]::Zero) `
    -MultipleInstances IgnoreNew `
    -RestartCount 3 -RestartInterval (New-TimeSpan -Minutes 1)

Register-ScheduledTask -TaskName $taskName -Action $action -Trigger $trigger `
    -Principal $principal -Settings $settings -Description '战狗守护：Steam 启动时提示关闭完美平台反作弊驱动 MessageTransfer' -Force | Out-Null

Start-ScheduledTask -TaskName $taskName
Start-Sleep -Seconds 2

$t = Get-ScheduledTask -TaskName $taskName
$i = Get-ScheduledTaskInfo -TaskName $taskName
Write-Host ''
Write-Host '✔ 已安装计划任务：' -ForegroundColor Green -NoNewline
Write-Host $taskName
Write-Host ('   状态：{0}   上次结果：{1}' -f $t.State, $i.LastTaskResult)
Write-Host '   下次登录 Windows 时会自动在后台启动。'
Write-Host ''
Write-Host '   查看当前状态：' -NoNewline
Write-Host ('powershell -NoProfile -ExecutionPolicy Bypass -File "{0}" -Headless' -f $ps1)
Write-Host '   卸载：运行同目录的 uninstall.ps1'
