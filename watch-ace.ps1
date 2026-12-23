<#
  战狗守护（Steam 触发 + 弹窗确认）
  ------------------------------------------------------------------
  Steam 一启动就弹窗提示（这时战狗还没加载，来得及处理），
  点「现在停掉」执行 net stop MessageTransfer；战狗/Steam 全退出后自动 net start 还原。

  · 只在 Steam / 战狗刚启动时弹一次，不打不断
  · MessageTransfer 本来就停着 → 不弹窗
  · 全程记日志：%LOCALAPPDATA%\WardogsAceCheck\check.log

  用法：
    powershell -NoProfile -ExecutionPolicy Bypass -File watch-ace.ps1      后台常驻
    powershell ... -File watch-ace.ps1 -Headless                           只看状态
    powershell ... -File watch-ace.ps1 -Test                               立刻弹一次测试（窗口会一直等你点，没有倒计时）
#>

param(
    [switch]$Headless,
    [switch]$Test
)

$ErrorActionPreference = 'SilentlyContinue'

# ---------------- 配置 ----------------
$TriggerProcs = @('steam', 'WardogsLauncher-Shipping', 'WardogsClient-Win64-Shipping')
$StopTarget   = 'Filter'   # 'Filter' 只停完美平台 MessageTransfer；'All' 连腾讯 ACE 一起（会影响瓦）
$AutoRestore  = $true      # 触发进程全退后自动 net start
$AbsentGrace  = 20         # 进程消失多久才算真的退出
$SilentMode   = $false     # $true = 不弹窗，Steam 一开就直接 net stop

$LogDir  = Join-Path $env:LOCALAPPDATA 'WardogsAceCheck'
$LogFile = Join-Path $LogDir 'check.log'
$StateFile = Join-Path $LogDir 'state.json'
if (-not (Test-Path $LogDir)) { New-Item -ItemType Directory -Path $LogDir -Force | Out-Null }

$Toggle = Join-Path $PSScriptRoot 'ace-toggle.ps1'

# ---------------- 工具函数 ----------------
function Write-Log([string]$Message) {
    $line = '{0}  {1}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Message
    Add-Content -Path $LogFile -Value $line -Encoding UTF8
}

function Get-State {
    (& powershell.exe -NoProfile -ExecutionPolicy Bypass -File $Toggle -Action Status -Json) | ConvertFrom-Json
}

function Invoke-Toggle([string]$Action, [string]$Target) {
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $Toggle -Action $Action -Target $Target -Quiet | Out-Null
    Start-Sleep -Milliseconds 400
}

# "是我停的" 标记 → 落盘，这样睡眠唤醒/守护重启后也不会丢
function Set-StoppedState([bool]$On) {
    if ($On) {
        ('{"stoppedByUs":true,"at":"' + (Get-Date -Format 'yyyy-MM-dd HH:mm:ss') + '"}') |
            Set-Content -Path $StateFile -Encoding UTF8
    } else {
        Remove-Item $StateFile -Force -ErrorAction SilentlyContinue
    }
}

function Test-StoppedState {
    if (-not (Test-Path $StateFile)) { return $false }
    try { $j = Get-Content $StateFile -Raw | ConvertFrom-Json; return [bool]$j.stoppedByUs } catch { return $false }
}

# ---------------- 弹窗 ----------------
function Show-Prompt($state, [string]$Why) {
    Add-Type -AssemblyName System.Windows.Forms
    Add-Type -AssemblyName System.Drawing
    [System.Windows.Forms.Application]::EnableVisualStyles()

    $script:r = 'skip'

    $script:f = New-Object System.Windows.Forms.Form
    $script:f.Text            = '战狗守护'
    $script:f.ClientSize      = New-Object System.Drawing.Size(540, 300)
    $script:f.StartPosition   = 'CenterScreen'
    $script:f.TopMost         = $true
    $script:f.FormBorderStyle = 'FixedDialog'
    $script:f.MaximizeBox     = $false
    $script:f.MinimizeBox     = $false
    $script:f.BackColor       = [System.Drawing.Color]::White

    $a = New-Object System.Windows.Forms.Label
    $a.Text      = $Why
    $a.Font      = New-Object System.Drawing.Font('Microsoft YaHei UI', 9)
    $a.ForeColor = [System.Drawing.Color]::Gray
    $a.Location  = New-Object System.Drawing.Point(22, 16)
    $a.Size      = New-Object System.Drawing.Size(500, 22)
    $script:f.Controls.Add($a)

    $b = New-Object System.Windows.Forms.Label
    $b.Text      = '⚠ 完美平台反作弊驱动（MessageTransfer）还在加载'
    $b.Font      = New-Object System.Drawing.Font('Microsoft YaHei UI', 14, [System.Drawing.FontStyle]::Bold)
    $b.ForeColor = [System.Drawing.Color]::FromArgb(200, 60, 40)
    $b.Location  = New-Object System.Drawing.Point(20, 40)
    $b.Size      = New-Object System.Drawing.Size(500, 34)
    $script:f.Controls.Add($b)

    $c = New-Object System.Windows.Forms.Label
    $c.Text      = "战狗一启动就会加载 Elytra 反作弊，两个内核级反作弊叠在一起会在开局瞬间冻住整机。`r`n现在停掉它，比等游戏起来再处理稳得多。"
    $c.Font      = New-Object System.Drawing.Font('Microsoft YaHei UI', 9.5)
    $c.ForeColor = [System.Drawing.Color]::FromArgb(70, 70, 70)
    $c.Location  = New-Object System.Drawing.Point(22, 84)
    $c.Size      = New-Object System.Drawing.Size(500, 56)
    $script:f.Controls.Add($c)

    $d = New-Object System.Windows.Forms.Label
    $d.Text      = "当前 MessageTransfer = $($state.FilterState)"
    $d.Font      = New-Object System.Drawing.Font('Microsoft YaHei UI', 9)
    $d.ForeColor = [System.Drawing.Color]::FromArgb(120, 120, 120)
    $d.Location  = New-Object System.Drawing.Point(22, 146)
    $d.Size      = New-Object System.Drawing.Size(500, 20)
    $script:f.Controls.Add($d)

    $script:btnStop = New-Object System.Windows.Forms.Button
    $script:btnStop.Text     = '现在停掉'
    $script:btnStop.Size     = New-Object System.Drawing.Size(120, 38)
    $script:btnStop.Location = New-Object System.Drawing.Point(22, 196)
    $script:btnStop.Add_Click({
        $script:btnStop.Enabled = $false
        $script:btnStop.Text = '正在执行...'
        Invoke-Toggle 'Off' $StopTarget
        $script:r = 'stopped'
        $script:f.Close()
    })
    $script:f.Controls.Add($script:btnStop)

    $script:btnSkip = New-Object System.Windows.Forms.Button
    $script:btnSkip.Text     = '不用管'
    $script:btnSkip.Size     = New-Object System.Drawing.Size(110, 38)
    $script:btnSkip.Location = New-Object System.Drawing.Point(290, 196)
    $script:btnSkip.Add_Click({ $script:r = 'skip'; $script:f.Close() })
    $script:f.Controls.Add($script:btnSkip)

    $script:btnDone = New-Object System.Windows.Forms.Button
    $script:btnDone.Text     = '已经关了'
    $script:btnDone.Size     = New-Object System.Drawing.Size(110, 38)
    $script:btnDone.Location = New-Object System.Drawing.Point(406, 196)
    $script:btnDone.Add_Click({ $script:r = 'done'; $script:f.Close() })
    $script:f.Controls.Add($script:btnDone)

    $script:f.Add_Shown({
        [System.Media.SystemSounds]::Exclamation.Play()
        $script:f.Activate()
    })

    [void]$script:f.ShowDialog()
    $script:f.Dispose()
    return $script:r
}

# ---------------- 入口 ----------------
Write-Log '--- watcher 启动 ---'

if ($Test -or $Headless) {
    $st = Get-State
    if ($Headless) {
        Write-Log ('状态：MessageTransfer={0} ACE Live={1}' -f $st.FilterState, $st.TencentLive)
        $st | Format-List FilterState, FilterLive, TencentLive, TencentProcs, TencentSvcs
        exit 0
    }
    $r = if ($st.FilterLive) { Show-Prompt $st '手动测试' } else { 'already-stopped' }
    Write-Log ('测试结果：{0} | MessageTransfer={1}' -f $r, $st.FilterState)
    exit 0
}

$mutex = New-Object System.Threading.Mutex($false, 'Global\WardogsAceCheckWatcher')
if (-not $mutex.WaitOne(0)) {
    Write-Log '已有另一个实例在运行，退出'
    exit 0
}

$session      = $null      # null=未处理；stopped=本轮已停；ignored=用户选了不用管；already-off=本来就停着
$absentSince  = $null
$lastKeep     = [DateTime]::MinValue
$steamPid     = $null      # 用于识别"新开的 Steam = 新一轮会话"

# 守护重启后（睡眠唤醒 / 计划任务重跑）把上次的状态接回来
$procsNow = @(Get-Process -Name $TriggerProcs -ErrorAction SilentlyContinue)
if (Test-StoppedState) {
    if ($procsNow.Count -gt 0) {
        $session = 'stopped'
        $lastKeep = Get-Date
        Write-Log '恢复上次"由守护停掉"的状态，继续保活'
    } else {
        Invoke-Toggle 'On' $StopTarget
        $after = Get-State
        Set-StoppedState $false
        Write-Log ('守护重启：Steam/战狗 不在 → 自动 net start MessageTransfer → {0}' -f $after.FilterState)
    }
}
elseif ($procsNow.Count -gt 0) {
    $session = 'already-off'
    Write-Log '启动时 Steam/战狗 已在运行，本局不弹窗'
}

Write-Log ('监听：' + ($TriggerProcs -join ', '))

while ($true) {
    $procs = @(Get-Process -Name $TriggerProcs -ErrorAction SilentlyContinue)

    # 只要出现了一个新的 Steam 进程（PID 变了）= 新一轮会话，
    # 即使上一轮点了"不用管"、即使重新开得很快没等够 20 秒，也重新判断一次
    $steamNow = @($procs | Where-Object { $_.ProcessName -eq 'steam' } | Select-Object -First 1)
    if ($steamNow.Count -gt 0) {
        $sid = $steamNow[0].Id
        if ($steamPid -ne $sid) {
            if ($null -ne $steamPid) {
                Write-Log ('检测到新的 Steam 进程 PID {0}，重新开始一轮' -f $sid)
                if (Test-StoppedState) { $session = 'stopped' } else { $session = $null }
                $absentSince = $null
            }
            $steamPid = $sid
        }
    }

    if ($procs.Count -gt 0) {
        $absentSince = $null

        if ($null -eq $session) {
            Start-Sleep -Milliseconds 600
            $st = Get-State

            if (-not $st.FilterLive) {
                $session = 'already-off'
                Write-Log ('触发[{0}]：MessageTransfer 本来就没加载，不弹窗' -f $procs[0].ProcessName)
            }
            elseif ($SilentMode) {
                Invoke-Toggle 'Off' $StopTarget
                $after = Get-State
                $session = 'stopped'
                Set-StoppedState $true
                Write-Log ('静默模式：net stop MessageTransfer → {0}' -f $after.FilterState)
            }
            else {
                Write-Log ('触发[{0}]：MessageTransfer={1}，弹窗询问' -f $procs[0].ProcessName, $st.FilterState)
                $r = Show-Prompt $st ($procs[0].ProcessName + ' 已启动')
                Write-Log ('弹窗结果：{0}' -f $r)

                if ($r -eq 'stopped') {
                    $after = Get-State
                    $session = 'stopped'
                    Set-StoppedState $true
                    Write-Log ('net stop MessageTransfer → {0}' -f $after.FilterState)
                }
                else {
                    $session = 'ignored'
                }
            }
        }
        elseif ($session -eq 'stopped' -and ((Get-Date) - $lastKeep).TotalSeconds -ge 30) {
            # 保活：Steam 开着期间只要它又被加载回来，就再关掉
            $lastKeep = Get-Date
            $st = Get-State
            if ($st.FilterLive) {
                Invoke-Toggle 'Off' $StopTarget
                $after = Get-State
                Write-Log ('保活：MessageTransfer 又被加载，已再次 net stop → {0}' -f $after.FilterState)
            }
        }
    }
    else {
        if (-not $absentSince) { $absentSince = Get-Date }

        if (((Get-Date) - $absentSince).TotalSeconds -ge $AbsentGrace) {
            # 只要这一轮有过触发（不管是工具停的，还是本来就停着），退出后看到它还是 Stopped 就一律恢复
            if ($session -and $AutoRestore) {
                $st = Get-State
                if ($st.FilterState -eq 'Stopped') {
                    Invoke-Toggle 'On' $StopTarget
                    $after = Get-State
                    Write-Log ('全部退出 → net start MessageTransfer → {0}' -f $after.FilterState)
                }
                Set-StoppedState $false
            }
            $session = $null
        }
    }

    Start-Sleep -Seconds 2
}
