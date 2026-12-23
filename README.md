# 战狗守护 · Wardogs Guard

一个 Windows 小工具：**Steam 一启动就弹窗**，问你要不要先关掉完美平台竞技平台的反作弊内核驱动
`MessageTransfer`；点「现在停掉」执行 `net stop MessageTransfer`，Steam / 战狗全部退出后自动
`net start` 还原。

全部通过 Windows 自带的 `net stop` / `net start` 完成 —— 不删除、不禁用、不改启动类型、不需要重启。
默认**完全不碰腾讯 ACE**。

> 背景：战狗（WARDOGS）用的是 Elytra 反作弊。部分机器上，完美平台的反作弊过滤驱动
> `MessageTransfer.sys` 和它同时挂在内核里，实测会在进游戏 40 秒左右整机冻死（只能长按电源）。
> 把 `MessageTransfer` 停掉之后，对局恢复正常。这是基于日志和对比实验的经验做法，不是官方结论。

## 它做什么

```
你双击 Steam
  └─ 弹窗：完美平台反作弊驱动还在加载，要停掉吗？
       ├─ 现在停掉 → net stop MessageTransfer
       ├─ 不用管   → 本轮不再管
       └─ 已经关了 → 仅关掉窗口

Steam 开着期间（你点过"现在停掉"之后）
  └─ 每 30 秒保活：MessageTransfer 又被加载回来 → 立刻再 net stop

Steam + 战狗 全部退出 20 秒后
  └─ 自动 net start MessageTransfer 还原

睡眠/唤醒导致守护进程重启
  └─ 读 %LOCALAPPDATA%\WardogsAceCheck\state.json，记得"是它停的"，该还原就还原
```

- 只在**触发的那一刻**弹窗：`steam` 进程出现、或战狗进程（`WardogsLauncher-Shipping` / `WardogsClient-Win64-Shipping`）出现
- 一局只弹一次；对局过程中绝不弹
- 换了一个新的 Steam 进程（PID 变了）= 新一轮会话

## 安装要求

- Windows 10 / 11
- Windows PowerShell 5.1（系统自带）
- 管理员权限（脚本要执行 `net stop` / `net start`，并注册最高权限的计划任务）

## 安装 / 卸载

```powershell
# 管理员 PowerShell，在脚本所在目录执行
powershell -NoProfile -ExecutionPolicy Bypass -File install.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File uninstall.ps1
```

安装后：计划任务 `Wardogs-Ace-Check`（登录时触发，最高权限）→ `wscript.exe start-hidden.vbs`
→ 无窗口启动 `watch-ace.ps1`。

手动测试弹窗（会真弹一次）：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File watch-ace.ps1 -Test
```

查看状态：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File watch-ace.ps1 -Headless
```

## 配置（`watch-ace.ps1` 开头）

```powershell
$TriggerProcs = @('steam', 'WardogsLauncher-Shipping', 'WardogsClient-Win64-Shipping')
$StopTarget   = 'Filter'   # 'Filter' 只停 MessageTransfer；'All' 连腾讯 ACE 一起（会影响无畏契约等）
$AutoRestore  = $true      # 全退出后自动 net start
$AbsentGrace  = 20         # 进程消失多少秒才算退出
$SilentMode   = $false     # $true = 不弹窗，Steam 一开直接 net stop
```

## 手动开关（`ace-toggle.ps1`）

```powershell
$t = ".\ace-toggle.ps1"
powershell -NoProfile -ExecutionPolicy Bypass -File $t -Action Status                 # 看状态
powershell -NoProfile -ExecutionPolicy Bypass -File $t -Action Off -Target Filter    # 只停完美平台
powershell -NoProfile -ExecutionPolicy Bypass -File $t -Action On  -Target Filter    # 恢复完美平台
powershell -NoProfile -ExecutionPolicy Bypass -File $t -Action Off -Target Ace       # 只停腾讯 ACE
powershell -NoProfile -ExecutionPolicy Bypass -File $t -Action On  -Target Ace       # 恢复腾讯 ACE
powershell -NoProfile -ExecutionPolicy Bypass -File $t -Action Off -Target All       # 两个都停
```

`-Action Status -Json` 返回机器可读的 JSON。

## 两套反作弊，别混了

| | 完美平台 | 腾讯 ACE |
|---|---|---|
| 驱动 | `MessageTransfer.sys`（`…\perfectworldarena\plugin\`） | `ACE-*.sys`（`C:\Program Files\AntiCheatExpert\`） |
| 签名 | PerfectWorld Ltd.（完美世界征奇） | Tencent |
| 影响 | 本工具针对的目标 | 无畏契约、三角洲行动等 WeGame 游戏需要它 |
| 默认设置 | `Filter` → 会被 `net stop` | **不动** |

## 资源占用 / 会不会卡

| 项目 | 实测 |
|---|---|
| 守护进程内存 | ~110 MB 工作集（PowerShell 5.1 常驻） |
| 守护 CPU | 启动后 10 分钟累计 ~0.4 秒 |
| 主循环 | 每 2 秒一次 `Get-Process` |
| 保活检查 | 仅在"你点过现在停掉"期间，每 30 秒起一次子 PowerShell 查状态（~0.35 秒） |
| 内核 / 注入 / 网络 | 无 |

不注入、不挂钩子、不写驱动、不联网，不会造成可感知的卡顿。

## 文件

| 文件 | 作用 |
|---|---|
| `watch-ace.ps1` | 守护主程序（轮询、状态机、弹窗、`state.json`） |
| `ace-toggle.ps1` | 开关：`Status` / `Off` / `On` × `Filter` / `Ace` / `All` |
| `install.ps1` / `uninstall.ps1` | 注册 / 删除计划任务 |
| `start-hidden.vbs` | 无窗口启动器 |
| `LICENSE` | MIT |

## 日志

- `%LOCALAPPDATA%\WardogsAceCheck\check.log` —— 每次触发、弹窗结果、net stop/start 都有记录
- `%LOCALAPPDATA%\WardogsAceCheck\state.json` —— 仅当"是守护停的反作弊、还没还原"时存在

## 常见问题

- **弹窗没出现**：确认计划任务 `Wardogs-Ace-Check` 存在；看日志里有没有 `watcher 启动`。
- **点了「不用管」后还想再弹**：关掉 Steam 再开（新的 Steam 进程 PID 即新一轮）。
- **`net stop` 拒绝访问**：需要管理员权限。
- **玩完美平台提示反作弊未加载**：跑 `ace-toggle.ps1 -Action On -Target Filter`，或重启电脑。
- **重启电脑后**：`MessageTransfer` 是 AUTO_START，会自己加载回来 → 下次开 Steam 再停一次即可。

## 免责声明

非官方工具，与 WARDOGS、完美世界、腾讯均无关。只动自己电脑上的驱动加载状态，不改动游戏文件。
不同机器、不同版本的反作弊行为可能不同，请自行判断风险。MIT License。
