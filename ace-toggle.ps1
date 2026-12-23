<#
  反作弊开关（不删除、不禁用、不需要重启）
  ------------------------------------------------------------------
  两套独立的东西，分开控制：
    Ace    : 腾讯 ACE —— 进程 ACE-Tray / SGuard64…，服务 AntiCheatExpert Service
    Filter : 完美平台 MessageTransfer 驱动（D:\wanmei\perfectworldarena\plugin）

  用法：
    ... -Action Status                      看两边的状态
    ... -Action Off    -Target Filter       只停完美平台（不动 ACE）
    ... -Action Off    -Target Ace          只停腾讯 ACE
    ... -Action Off    -Target All          两个都停
    ... -Action On     -Target Filter       恢复完美平台
    ... -Action On     -Target All          全部恢复
#>

param(
    [ValidateSet('Status', 'Off', 'On')]
    [string]$Action = 'Status',

    [ValidateSet('All', 'Ace', 'Filter')]
    [string]$Target = 'All',

    [switch]$Json,
    [switch]$Quiet
)

$ErrorActionPreference = 'SilentlyContinue'

$AceServices  = @('AntiCheatExpert Service', 'AntiCheatExpert Protection')
$AceProcesses = @('ACE-Tray', 'SGuard64', 'SGuardSvc64', 'ACE-Service64', 'SGuardUpdate64')
$AceTrayPath  = 'C:\Program Files\AntiCheatExpert\ACE-Tray.exe'
$PwDriver     = 'MessageTransfer'

function Get-FilterState {
    $drv = Get-CimInstance Win32_SystemDriver -Filter "Name='$PwDriver'" -ErrorAction SilentlyContinue
    if ($drv) { [string]$drv.State } else { 'NotInstalled' }
}

function Get-AntiCheatState {
    $procs = @(Get-Process -Name $AceProcesses -ErrorAction SilentlyContinue |
               Select-Object -ExpandProperty ProcessName -Unique)
    $svcs = @(Get-Service -Name $AceServices -ErrorAction SilentlyContinue |
              Where-Object { $_.Status -eq 'Running' } |
              Select-Object -ExpandProperty Name -Unique)
    $fs = Get-FilterState

    [pscustomobject]@{
        TencentLive  = (($procs.Count + $svcs.Count) -gt 0)
        TencentProcs = $procs
        TencentSvcs  = $svcs
        FilterState  = $fs
        FilterLive   = ($fs -eq 'Running')
    }
}

function Stop-AcePart {
    $killed = @()
    foreach ($n in $AceProcesses) {
        $p = Get-Process -Name $n -ErrorAction SilentlyContinue
        if ($p) {
            $p | Stop-Process -Force -ErrorAction SilentlyContinue
            $killed += $n
        }
    }
    foreach ($s in $AceServices) {
        $svc = Get-Service -Name $s -ErrorAction SilentlyContinue
        if ($svc -and $svc.Status -eq 'Running') { & net stop "$s" 2>&1 | Out-Null }
    }
    return $killed
}

function Stop-FilterPart {
    if ((Get-FilterState) -eq 'Running') { & net stop "$PwDriver" 2>&1 | Out-Null }
}

function Start-AcePart {
    foreach ($s in $AceServices) {
        $svc = Get-Service -Name $s -ErrorAction SilentlyContinue
        if ($svc -and $svc.Status -ne 'Running') { & net start "$s" 2>&1 | Out-Null }
    }
    if ((Test-Path $AceTrayPath) -and -not (Get-Process -Name 'ACE-Tray' -ErrorAction SilentlyContinue)) {
        Start-Process $AceTrayPath -WindowStyle Minimized -ErrorAction SilentlyContinue
    }
}

function Start-FilterPart {
    if ((Get-FilterState) -ne 'Running') { & net start "$PwDriver" 2>&1 | Out-Null }
}

function Format-State($s) {
    $ace = if ($s.TencentLive) {
        '⚠ 运行中' + $(if ($s.TencentProcs.Count -gt 0) { '（' + ($s.TencentProcs -join '、') + '）' } else { '（服务）' })
    } else { '✓ 已关闭' }
    $pw = if ($s.FilterLive) { '⚠ 已加载' } else { '✓ 未加载' }
    @("腾讯 ACE       ：$ace", "完美平台驱动   ：$pw（MessageTransfer = $($s.FilterState)）")
}

switch ($Action) {
    'Status' {
        $state = Get-AntiCheatState
        if ($Json) { $state | ConvertTo-Json -Compress } else { Format-State $state | ForEach-Object { Write-Host $_ } }
    }

    'Off' {
        $killed = @()
        if ($Target -in @('All', 'Ace'))    { $killed += Stop-AcePart }
        if ($Target -in @('All', 'Filter')) { Stop-FilterPart }
        Start-Sleep -Milliseconds 800
        $state = Get-AntiCheatState
        if ($Json) { $state | ConvertTo-Json -Compress; break }
        if (-not $Quiet) {
            Write-Host ('已关闭（Target={0}）：' -f $Target) -ForegroundColor Green
            Format-State $state | ForEach-Object { Write-Host "  $_" }
            if ($killed.Count -gt 0) { Write-Host ('  结束的进程：' + ($killed -join '、')) -ForegroundColor DarkGray }
        }
    }

    'On' {
        if ($Target -in @('All', 'Ace'))    { Start-AcePart }
        if ($Target -in @('All', 'Filter')) { Start-FilterPart }
        Start-Sleep -Milliseconds 800
        $state = Get-AntiCheatState
        if ($Json) { $state | ConvertTo-Json -Compress; break }
        if (-not $Quiet) {
            Write-Host ('已恢复（Target={0}）：' -f $Target) -ForegroundColor Green
            Format-State $state | ForEach-Object { Write-Host "  $_" }
            Write-Host '（AntiCheatExpert Protection 单独起不来是正常的，开腾讯游戏时会自动拉起）' -ForegroundColor DarkGray
        }
    }
}
