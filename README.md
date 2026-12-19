# 心灵终结 3.3.6 双引擎启动适配工具

本项目维护游戏启动入口和安装程序。HUD 自行识别正在运行的游戏进程，可独立构建和运行。

- `Start.cs` 根据游戏目录中的快捷方式选择原版或 Rust 客户端，并复用已运行的 HUD。
- `Bridge.cs` 读取 Rust 客户端保存的显示设置，在本地遭遇战和观战时启动 VERA20K 并开启遥测。
- `Setup.cs` 从玩家本机的游戏目录复制 Rust 所需资源，创建游戏目录里的两个快捷方式。

## 构建

在 Windows x64 上使用 PowerShell 7、.NET Framework 4.8、.NET 8 SDK 和 Node.js 20+。默认从同级目录读取以下项目。

1. `mo-spectator-hud` 的 `feature/dual-engine-hud` 分支。首次构建时先在其 `web` 子目录运行 `npm ci`。
2. `vera20k-MO` 的配套源码和已编译的引擎。需要启用 `telemetry-dashboard`，支持 HUD 扩展和 `MOHUD_DISPLAY_MODE`。

在本仓库根目录执行以下命令，将示例路径换成实际路径。

```powershell
.\build.ps1 -Engine "C:\build\vera20k.exe"
```

如项目目录不同，可传入 `-HudProject` 和 `-VeraProject` 指定源码路径。安装包输出到本仓库的 `release\dual\MO336-Dual-Setup.exe`。详见[使用说明](使用说明.txt)。
