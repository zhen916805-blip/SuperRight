using SuperRight.Services;
using SuperRight.UI;

namespace SuperRight;

internal static class Program
{
    [STAThread]
    static void Main(string[] args)
    {
        ApplicationConfiguration.Initialize();

        if (args.Length > 0 && args.Contains("--action"))
        {
            HandleCliAction(args);
            return;
        }

        // Single-instance guard for tray mode
        using var mutex = new Mutex(true, "SuperRight_Windows_Tray_Mutex", out bool isNew);
        if (!isNew)
        {
            MessageBox.Show("SuperRight 已在右下角系统托盘运行。", "SuperRight", MessageBoxButtons.OK, MessageBoxIcon.Information);
            return;
        }

        Application.Run(new TrayAppContext());
    }

    private static void HandleCliAction(string[] args)
    {
        string action = GetArg(args, "--action") ?? "";
        string target = GetArg(args, "--target") ?? "";
        string template = GetArg(args, "--template") ?? "txt";
        string dest = GetArg(args, "--dest") ?? "";
        string preset = GetArg(args, "--preset") ?? "";

        switch (action)
        {
            case "new-file":
                FileActions.CreateNewFile(target, template);
                break;

            case "copy-path":
                FileActions.CopyText(target);
                break;

            case "copy-name":
                FileActions.CopyText(Path.GetFileName(target.TrimEnd('\\', '/')));
                break;

            case "open-terminal":
                FileActions.OpenTerminal(target);
                break;

            case "open-vscode":
                FileActions.OpenWithExecutable("code", target);
                break;

            case "open-cursor":
                FileActions.OpenWithExecutable("cursor", target);
                break;

            case "hash":
                FileActions.ComputeAndShowHashes(target);
                break;

            case "toggle-hidden":
                FileActions.ToggleHidden(target);
                break;

            case "delete":
                FileActions.PermanentDelete(target);
                break;

            case "batch-rename":
                var renameTargets = CollectTargets(target);
                if (renameTargets.Count > 0)
                    Application.Run(new BatchRenameForm(renameTargets));
                break;

            case "convert":
                var convTargets = CollectTargets(target);
                if (convTargets.Count > 0)
                    Application.Run(new ConvertForm(convTargets));
                break;

            case "compress-image":
                var imgTargets = CollectTargets(target);
                if (imgTargets.Count > 0)
                    Application.Run(new ImageCompressForm(imgTargets));
                break;

            case "clean-zip":
                FileActions.CleanZip(target);
                break;

            case "jump-dir":
                FileActions.OpenDirectory(dest);
                break;

            case "move-to":
                FileActions.MoveToDirectory(target, dest);
                break;

            case "copy-to":
                FileActions.CopyToDirectory(target, dest);
                break;

            case "folder-icon":
                FileActions.ApplyFolderIcon(target, preset);
                break;

            case "reset-folder-icon":
                FileActions.ResetFolderIcon(target);
                break;

            case "ocr":
                if (File.Exists(target))
                    Application.Run(new OcrResultForm(target));
                break;

            case "disk-space":
                var scanDir = Directory.Exists(target) ? target : Path.GetDirectoryName(target);
                if (!string.IsNullOrWhiteSpace(scanDir) && Directory.Exists(scanDir))
                    Application.Run(new DiskSpaceForm(scanDir));
                break;
        }
    }

    private static List<string> CollectTargets(string target)
    {
        if (string.IsNullOrWhiteSpace(target)) return [];
        // If user right-clicked a folder for batch rename, offer the folder itself
        return [target];
    }

    private static string? GetArg(string[] args, string key)
    {
        for (int i = 0; i < args.Length - 1; i++)
        {
            if (args[i] == key) return args[i + 1];
        }
        return null;
    }
}
