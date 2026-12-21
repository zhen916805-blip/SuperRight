using Microsoft.Win32;
using SuperRight.Models;

namespace SuperRight.Services;

/// <summary>
/// Registers cascading SuperRight context menus under HKCU\Software\Classes (no Admin/UAC required).
/// </summary>
public static class RegistryMenuInstaller
{
    private const string RootMenuName = "SuperRight";

    private static readonly string[] TargetScopes =
    [
        @"Software\Classes\Directory\Background\shell\" + RootMenuName,
        @"Software\Classes\Directory\shell\" + RootMenuName,
        @"Software\Classes\*\shell\" + RootMenuName,
    ];

    public static bool IsInstalled()
    {
        using var key = Registry.CurrentUser.OpenSubKey(TargetScopes[0]);
        return key != null;
    }

    public static void Install(SuperRightConfig config)
    {
        var exePath = Environment.ProcessPath ?? Application.ExecutablePath;
        Uninstall();

        // 1. Directory Background (empty space inside folder / Desktop)
        InstallScope(TargetScopes[0], exePath, "%V", isFileOrItem: false, config);

        // 2. Directory item (right-click a folder)
        InstallScope(TargetScopes[1], exePath, "%1", isFileOrItem: true, config);

        // 3. Any file (right-click a file)
        InstallScope(TargetScopes[2], exePath, "%1", isFileOrItem: true, config);
    }

    public static bool IsWin11ClassicMenuEnabled()
    {
        using var key = Registry.CurrentUser.OpenSubKey(@"Software\Classes\CLSID\{86ca1aa0-34aa-4e8b-a509-50c905bae2a2}\InprocServer32");
        return key != null;
    }

    public static void SetWin11ClassicMenu(bool enable)
    {
        const string clsidKey = @"Software\Classes\CLSID\{86ca1aa0-34aa-4e8b-a509-50c905bae2a2}";
        if (enable)
        {
            using var key = Registry.CurrentUser.CreateSubKey($@"{clsidKey}\InprocServer32");
            key.SetValue("", "");
        }
        else
        {
            Registry.CurrentUser.DeleteSubKeyTree(clsidKey, throwOnMissingSubKey: false);
        }
    }

    public static void Uninstall()
    {
        foreach (var scope in TargetScopes)
        {
            try
            {
                Registry.CurrentUser.DeleteSubKeyTree(scope, throwOnMissingSubKey: false);
            }
            catch { }
        }
    }

    private static void InstallScope(string baseKeyPath, string exePath, string pathArg, bool isFileOrItem, SuperRightConfig config)
    {
        using var root = Registry.CurrentUser.CreateSubKey(baseKeyPath);
        root.SetValue("MUIVerb", "SuperRight");
        root.SetValue("Icon", $"\"{exePath}\",0");
        root.SetValue("SubCommands", "");

        var shellPath = $@"{baseKeyPath}\shell";

        // 01: 新建文件 (cascading submenu)
        using (var newRoot = Registry.CurrentUser.CreateSubKey($@"{shellPath}\01_NewFile"))
        {
            newRoot.SetValue("MUIVerb", "新建文件");
            newRoot.SetValue("SubCommands", "");
            int idx = 1;
            foreach (var tpl in config.Templates.Where(t => t.Enabled))
            {
                AddLeafCommand(
                    $@"{shellPath}\01_NewFile\shell\{idx:D2}_{tpl.Id}",
                    tpl.Name,
                    $"\"{exePath}\" --action new-file --template \"{tpl.Id}\" --target \"{pathArg}\""
                );
                idx++;
            }
        }

        // 02: 复制绝对路径
        AddLeafCommand(
            $@"{shellPath}\02_CopyPath",
            "复制绝对路径",
            $"\"{exePath}\" --action copy-path --target \"{pathArg}\""
        );

        // 03: 复制文件名
        AddLeafCommand(
            $@"{shellPath}\03_CopyName",
            "复制文件名",
            $"\"{exePath}\" --action copy-name --target \"{pathArg}\""
        );

        // 04: 快捷打开终端 / 编辑器
        using (var openRoot = Registry.CurrentUser.CreateSubKey($@"{shellPath}\04_QuickOpen"))
        {
            openRoot.SetValue("MUIVerb", "快捷打开");
            openRoot.SetValue("SubCommands", "");
            AddLeafCommand($@"{shellPath}\04_QuickOpen\shell\01_WT", "用终端打开", $"\"{exePath}\" --action open-terminal --target \"{pathArg}\"");
            AddLeafCommand($@"{shellPath}\04_QuickOpen\shell\02_Code", "用 VS Code 打开", $"\"{exePath}\" --action open-vscode --target \"{pathArg}\"");
            AddLeafCommand($@"{shellPath}\04_QuickOpen\shell\03_Cursor", "用 Cursor 打开", $"\"{exePath}\" --action open-cursor --target \"{pathArg}\"");
        }

        if (isFileOrItem)
        {
            // 05: 批量重命名
            AddLeafCommand(
                $@"{shellPath}\05_BatchRename",
                "批量重命名...",
                $"\"{exePath}\" --action batch-rename --target \"{pathArg}\""
            );

            // 06: 格式转换 (DPI / 清晰度 / Word <-> PDF)
            AddLeafCommand(
                $@"{shellPath}\06_Convert",
                "格式转换 (DPI / 清晰度 / Word↔PDF)...",
                $"\"{exePath}\" --action convert --target \"{pathArg}\""
            );

            // 07: 图片一键瘦身
            AddLeafCommand(
                $@"{shellPath}\07_Compress",
                "图片一键瘦身...",
                $"\"{exePath}\" --action compress-image --target \"{pathArg}\""
            );

            // 08: 干净压缩 ZIP
            AddLeafCommand(
                $@"{shellPath}\08_CleanZip",
                "干净压缩为 ZIP (排除垃圾文件)",
                $"\"{exePath}\" --action clean-zip --target \"{pathArg}\""
            );

            // 09: 实用工具
            using var utilRoot = Registry.CurrentUser.CreateSubKey($@"{shellPath}\09_Utils");
            utilRoot.SetValue("MUIVerb", "实用工具");
            utilRoot.SetValue("SubCommands", "");
            AddLeafCommand($@"{shellPath}\09_Utils\shell\01_Hash", "计算文件哈希值 (MD5/SHA256)", $"\"{exePath}\" --action hash --target \"{pathArg}\"");
            AddLeafCommand($@"{shellPath}\09_Utils\shell\02_Hidden", "隐藏 / 显示文件", $"\"{exePath}\" --action toggle-hidden --target \"{pathArg}\"");
            AddLeafCommand($@"{shellPath}\09_Utils\shell\03_Delete", "彻底删除...", $"\"{exePath}\" --action delete --target \"{pathArg}\"");
        }
    }

    private static void AddLeafCommand(string keyPath, string label, string command)
    {
        using var item = Registry.CurrentUser.CreateSubKey(keyPath);
        item.SetValue("MUIVerb", label);
        using var cmd = Registry.CurrentUser.CreateSubKey($@"{keyPath}\command");
        cmd.SetValue("", command);
    }
}
