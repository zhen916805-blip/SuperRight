using Microsoft.Win32;
using SuperRight.Models;

namespace SuperRight.Services;

/// <summary>
/// Registers cascading SuperRight context menus under HKCU\Software\Classes (no Admin/UAC required).
/// Full feature parity with macOS SuperRight.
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
        InstallScope(TargetScopes[0], exePath, "%V", isFileOrItem: false, isFolderItem: false, config);

        // 2. Directory item (right-click a folder)
        InstallScope(TargetScopes[1], exePath, "%1", isFileOrItem: true, isFolderItem: true, config);

        // 3. Any file (right-click a file)
        InstallScope(TargetScopes[2], exePath, "%1", isFileOrItem: true, isFolderItem: false, config);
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

    private static void InstallScope(string baseKeyPath, string exePath, string pathArg, bool isFileOrItem, bool isFolderItem, SuperRightConfig config)
    {
        using var root = Registry.CurrentUser.CreateSubKey(baseKeyPath);
        root.SetValue("MUIVerb", "SuperRight");
        root.SetValue("Icon", $"\"{exePath}\",0");
        root.SetValue("SubCommands", "");

        var shellPath = $@"{baseKeyPath}\shell";

        // 01: 新建文件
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

        // 02: 复制绝对路径 & 复制文件名
        AddLeafCommand($@"{shellPath}\02_CopyPath", "复制绝对路径", $"\"{exePath}\" --action copy-path --target \"{pathArg}\"");
        AddLeafCommand($@"{shellPath}\03_CopyName", "复制文件名", $"\"{exePath}\" --action copy-name --target \"{pathArg}\"");

        // 04: 常用目录直达 (all scopes)
        if (config.FavoriteDirectories.Count > 0)
        {
            using var jumpRoot = Registry.CurrentUser.CreateSubKey($@"{shellPath}\04_FavJump");
            jumpRoot.SetValue("MUIVerb", "常用目录");
            jumpRoot.SetValue("SubCommands", "");
            int idx = 1;
            foreach (var fav in config.FavoriteDirectories)
            {
                AddLeafCommand(
                    $@"{shellPath}\04_FavJump\shell\{idx:D2}_fav",
                    fav.Name,
                    $"\"{exePath}\" --action jump-dir --dest \"{fav.Path}\""
                );
                idx++;
            }
        }

        // 05: 快捷打开终端 / 编辑器
        using (var openRoot = Registry.CurrentUser.CreateSubKey($@"{shellPath}\05_QuickOpen"))
        {
            openRoot.SetValue("MUIVerb", "快捷打开");
            openRoot.SetValue("SubCommands", "");
            AddLeafCommand($@"{shellPath}\05_QuickOpen\shell\01_WT", "用终端打开", $"\"{exePath}\" --action open-terminal --target \"{pathArg}\"");
            AddLeafCommand($@"{shellPath}\05_QuickOpen\shell\02_Code", "用 VS Code 打开", $"\"{exePath}\" --action open-vscode --target \"{pathArg}\"");
            AddLeafCommand($@"{shellPath}\05_QuickOpen\shell\03_Cursor", "用 Cursor 打开", $"\"{exePath}\" --action open-cursor --target \"{pathArg}\"");
        }

        if (!isFileOrItem)
        {
            // Background folder space inspection
            AddLeafCommand($@"{shellPath}\06_DiskSpace", "查看大文件排行 (空间透视)...", $"\"{exePath}\" --action disk-space --target \"{pathArg}\"");
        }

        if (isFileOrItem)
        {
            // 06: 发送到 / 复制到常用目录
            if (config.FavoriteDirectories.Count > 0)
            {
                using (var sendRoot = Registry.CurrentUser.CreateSubKey($@"{shellPath}\06_SendTo"))
                {
                    sendRoot.SetValue("MUIVerb", "发送到");
                    sendRoot.SetValue("SubCommands", "");
                    int idx = 1;
                    foreach (var fav in config.FavoriteDirectories)
                    {
                        AddLeafCommand(
                            $@"{shellPath}\06_SendTo\shell\{idx:D2}_fav",
                            fav.Name,
                            $"\"{exePath}\" --action move-to --target \"{pathArg}\" --dest \"{fav.Path}\""
                        );
                        idx++;
                    }
                }

                using (var copyRoot = Registry.CurrentUser.CreateSubKey($@"{shellPath}\07_CopyTo"))
                {
                    copyRoot.SetValue("MUIVerb", "复制到");
                    copyRoot.SetValue("SubCommands", "");
                    int idx = 1;
                    foreach (var fav in config.FavoriteDirectories)
                    {
                        AddLeafCommand(
                            $@"{shellPath}\07_CopyTo\shell\{idx:D2}_fav",
                            fav.Name,
                            $"\"{exePath}\" --action copy-to --target \"{pathArg}\" --dest \"{fav.Path}\""
                        );
                        idx++;
                    }
                }
            }

            // 08: 批量重命名
            AddLeafCommand($@"{shellPath}\08_BatchRename", "批量重命名...", $"\"{exePath}\" --action batch-rename --target \"{pathArg}\"");

            // 09: 格式转换 (PDF / PNG / TIFF / JPG / Word)
            AddLeafCommand($@"{shellPath}\09_Convert", "格式转换 (PDF / PNG / TIFF / Word)...", $"\"{exePath}\" --action convert --target \"{pathArg}\"");

            // 10: 图片一键瘦身 & 离线文字识别 OCR
            AddLeafCommand($@"{shellPath}\10_Compress", "图片一键瘦身...", $"\"{exePath}\" --action compress-image --target \"{pathArg}\"");
            if (!isFolderItem)
            {
                AddLeafCommand($@"{shellPath}\10b_Ocr", "识别图片文字 (离线 OCR)...", $"\"{exePath}\" --action ocr --target \"{pathArg}\"");
            }

            // 11: 干净压缩 ZIP
            AddLeafCommand($@"{shellPath}\11_CleanZip", "干净压缩为 ZIP (排除垃圾文件)", $"\"{exePath}\" --action clean-zip --target \"{pathArg}\"");

            // 12: 自定义文件夹图标 (only when right-clicking a folder)
            if (isFolderItem)
            {
                using var iconRoot = Registry.CurrentUser.CreateSubKey($@"{shellPath}\12_FolderIcon");
                iconRoot.SetValue("MUIVerb", "修改文件夹图标");
                iconRoot.SetValue("SubCommands", "");
                int idx = 1;
                foreach (var preset in FileActions.FolderColorPresets)
                {
                    AddLeafCommand(
                        $@"{shellPath}\12_FolderIcon\shell\{idx:D2}_{preset.Id}",
                        preset.Title,
                        $"\"{exePath}\" --action folder-icon --preset \"{preset.Id}\" --target \"{pathArg}\""
                    );
                    idx++;
                }
                AddLeafCommand(
                    $@"{shellPath}\12_FolderIcon\shell\99_reset",
                    "恢复默认图标",
                    $"\"{exePath}\" --action reset-folder-icon --target \"{pathArg}\""
                );
            }

            // 13: 实用工具
            using var utilRoot = Registry.CurrentUser.CreateSubKey($@"{shellPath}\13_Utils");
            utilRoot.SetValue("MUIVerb", "实用工具");
            utilRoot.SetValue("SubCommands", "");
            if (isFolderItem)
            {
                AddLeafCommand($@"{shellPath}\13_Utils\shell\00_DiskSpace", "查看大文件排行 (空间透视)...", $"\"{exePath}\" --action disk-space --target \"{pathArg}\"");
            }
            AddLeafCommand($@"{shellPath}\13_Utils\shell\01_Hash", "计算文件哈希值 (MD5/SHA256)", $"\"{exePath}\" --action hash --target \"{pathArg}\"");
            AddLeafCommand($@"{shellPath}\13_Utils\shell\02_Hidden", "隐藏 / 显示文件", $"\"{exePath}\" --action toggle-hidden --target \"{pathArg}\"");
            AddLeafCommand($@"{shellPath}\13_Utils\shell\03_Delete", "彻底删除...", $"\"{exePath}\" --action delete --target \"{pathArg}\"");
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
