# MO Dual · 心灵终结 3.3.6 双引擎启动适配工具

这是一个 Windows x64 非官方项目，基于 [928274/vera20k-MO](https://github.com/928274/vera20k-MO/tree/mo) 和 [双引擎 HUD](https://github.com/aaokok/mo-spectator-hud/tree/feature/dual-engine-hud)。玩家需要自备心灵终结 3.3.6。Rust 入口用于本地遭遇战和观战，战役和联机请使用原版入口。

## [直接下载安装包 · Windows 64 位（约 141 MB）](https://github.com/aaokok/mo-dual-launcher/releases/latest/download/MO336-Dual-Setup.exe)

1. 只需下载上面的 `MO336-Dual-Setup.exe`，无需登录 GitHub 或下载源码。请预留 3 GB 空间。
2. 退出游戏、客户端和托盘里的 HUD。升级前先备份并移走原有的 `MODual` 文件夹和两个快捷方式。
3. 双击安装程序，选择游戏目录里的 `MentalOmegaClient.exe`。打开游戏目录，用「心灵终结（原版）」或「心灵终结（Rust）」启动。切换引擎前先退出客户端和游戏，HUD 可常驻托盘。

[最新版本与校验值](https://github.com/aaokok/mo-dual-launcher/releases/latest) · [历史版本](https://github.com/aaokok/mo-dual-launcher/releases) · [安装、备份与卸载说明](使用说明.txt)

安装程序未经签名。自动构建会运行 HUD 测试，检查安装包内容和校验值，未覆盖真实对局或联机测试。

## 自动同步和构建

| 北京时间（计划） | 任务 | 行为 |
| --- | --- | --- |
| 每周一 03:17 | [Sync MO](https://github.com/aaokok/vera20k-MO/actions/workflows/sync.yml) | 将 [Fork 的 mo 分支](https://github.com/aaokok/vera20k-MO/tree/mo) 快进到上游 `928274/vera20k-MO:mo`。有分叉就停止，保留本地提交。 |
| 每周一 03:47 | [构建与发布](https://github.com/aaokok/mo-dual-launcher/actions/workflows/build.yml) | 检查上游和 Fork 一致。引擎、HUD 或安装包相关源码有变化时编译并发布。 |

Fork 的默认分支 `automation` 只维护同步任务。Windows 构建任务使用只读权限。独立的发布任务复核构建来源和 SHA-256，将安装包、对应引擎源码、版本清单、说明和校验值传至草稿。所有附件验证通过后才公开并标记为 Latest。构建失败会保留上次发布版。中间产物保留 7 天，已发布的附件可从 Releases 持续下载。

推送代码不会触发编译。维护者也可手动运行 Sync MO，成功后在构建工作流点 **Run workflow**。留空会重新编译并发布，填写匹配的历史运行 ID 可复用成功且未过期的同版本构建。定时任务可能延迟，[公开仓库连续 60 天无活动时 GitHub 会停用定时任务](https://docs.github.com/en/actions/how-tos/manage-workflow-runs/disable-and-enable-workflows)。

## 引擎补丁

三个补丁以 [7e79b5e](https://github.com/928274/vera20k-MO/commit/7e79b5e713b7053dcab6421d2a03b145185c4c1c) 为初始基线，按以下顺序应用。

| 文件 | 作用 |
| --- | --- |
| [001](patches/001-hud-telemetry.patch) | 遥测 v32 扩展，提供单位统计、支援技能、Esc 菜单状态和侧栏布局。 |
| [002](patches/002-telemetry-stability.patch) | 跳过只有渲染数据的临时副本，防止单位统计瞬间清空。 |
| [003](patches/003-launcher-display.patch) | 传递窗口分辨率和窗口模式，按物理像素处理高 DPI。 |

应用前先在临时 Git 索引中预检整套补丁。如有冲突，请查看失败日志里的文件和行号，检查上游是否已经实现该功能，再更新补丁。构建标识、图标和声明由 [identity.ps1](ci/identity.ps1) 在构建目录单独处理。

## 启动工具

本项目维护游戏启动入口和安装程序。HUD 自行识别正在运行的游戏进程，可独立构建和运行。

- `Start.cs` 根据游戏目录中的快捷方式选择原版或 Rust 客户端，并复用已运行的 HUD。
- `Bridge.cs` 读取 Rust 客户端保存的显示设置，在本地遭遇战和观战时启动 VERA20K 并开启遥测。
- `Setup.cs` 从玩家本机的游戏目录复制 Rust 所需资源，创建游戏目录里的两个快捷方式。

## 本地构建

在 Windows x64 上使用 PowerShell 7、.NET Framework 4.8、.NET 8 SDK 和 Node.js 20+。默认从同级目录读取以下项目。

1. `mo-spectator-hud` 的 `feature/dual-engine-hud` 分支。首次构建时先在其 `web` 子目录运行 `npm ci`。
2. 从 Fork 的 **mo** 分支获取专用的干净源码副本，勿直接在个人开发目录打补丁。需安装 Git、Python 3.12、Rust stable MSVC、Visual Studio C++ 构建工具和 Windows SDK。

在本仓库根目录，从上游镜像编译 Windows 版本的示例命令如下。每次重新应用补丁时请使用新的空目录。

```powershell
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $true
git clone -c core.autocrlf=false --depth 1 --branch mo https://github.com/aaokok/vera20k-MO.git ../vera20k-MO
./ci/apply.ps1 -EngineRoot ../vera20k-MO
./ci/identity.ps1 -EngineRoot ../vera20k-MO -HudRoot ../mo-spectator-hud
Push-Location ../vera20k-MO
try {
    $env:CARGO_PROFILE_FAST_INCREMENTAL = 'false'
    python -m tools.cargo_run --trim-cache --dry-run --if-low-space
    python -m tools.cargo_run -- build --locked --profile fast -j 4 -p vera20k --no-default-features --features telemetry-dashboard --bin vera20k
    $engine = python -m tools.cargo_run --resolve vera20k --profile fast
} finally { Pop-Location }
pwsh -NoProfile -File ./build.ps1 -Engine $engine
```

如果已有配套的引擎程序，可跳过上面的编译步骤，直接指定程序路径。

```powershell
.\build.ps1 -Engine "C:\build\vera20k.exe"
```

如项目目录不同，可传入 `-HudProject` 和 `-VeraProject` 指定源码路径。安装包输出到本仓库的 `release\dual\MO336-Dual-Setup.exe`。详见[使用说明](使用说明.txt)。

## 来源与许可

启动工具采用 [MIT](LICENSE)。引擎和基于其源码的补丁遵循上游 GPLv3 及[附加说明](https://github.com/928274/vera20k-MO/blob/7e79b5e713b7053dcab6421d2a03b145185c4c1c/LEGAL.md)，详见 [NOTICE.txt](NOTICE.txt)。此修改版使用 MO Dual 标识，保留 `vera20k.exe` 文件名供 HUD 检测进程。
