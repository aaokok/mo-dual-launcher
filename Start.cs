using System;
using System.Diagnostics;
using System.IO;
using System.Threading;
using System.Windows.Forms;

internal static class Start
{
    [STAThread]
    private static int Main(string[] args)
    {
        try
        {
            bool owner;
            using (var gate = new Mutex(true, @"Local\MO336_Dual_Start", out owner))
            {
                if (!owner || Common.IsBusy()) throw new Exception("请先退出当前游戏和官方启动器，再切换引擎。");
                if (args.Length != 1 || (args[0] != "original" && args[0] != "rust")) throw new Exception("请使用游戏目录里的原版或 Rust 快捷方式。");
                var root = new DirectoryInfo(Common.Base).Parent.FullName;
                bool rust = args[0] == "rust";
                string dir = rust ? Path.Combine(Common.Base, "Rust") : root;
                var config = new Ini(Path.Combine(dir, @"Resources\ClientDefinitions.ini"));
                if (!config.Get("Settings", "GameExecutableNames").Equals(rust ? "MOBridge.exe" : "gamemd.exe", StringComparison.OrdinalIgnoreCase)
                    || (rust && config.Get("Settings", "GameLauncherExecutableName") != ""))
                    throw new Exception("启动器配置已变化。请检查版本并重新安装双引擎补丁。");
                using (var client = Process.Start(Common.StartInfo(dir, "MentalOmegaClient.exe", "")))
                    client.WaitForExit(3500);
            }
            return 0;
        }
        catch (Exception ex) { MessageBox.Show(ex.Message, Common.Title); return 1; }
    }
}
