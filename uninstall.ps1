<#
  卸载：删除计划任务并结束正在运行的守护进程。
#>

$ErrorActionPreference = 'Continue'
$taskName = 'Wardogs-Ace-Check'

if (Get-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue) {
    Unregister-ScheduledTask -TaskName $taskName -Confirm:$false
    Write-Host "✔ 已删除计划任务 $taskName" -ForegroundColor Green
} else {
    Write-Host "计划任务 $taskName 不存在（可能已经卸载过）。" -ForegroundColor Yellow
}

Get-CimInstance Win32_Process -Filter "Name = 'powershell.exe'" |
    Where-Object { $_.CommandLine -like '*watch-ace.ps1*' } |
    ForEach-Object {
        Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue
        Write-Host ("✔ 已结束守护进程 PID {0}" -f $_.ProcessId) -ForegroundColor Green
    }

Write-Host '卸载完成。日志保留在 %LOCALAPPDATA%\WardogsAceCheck\check.log'
