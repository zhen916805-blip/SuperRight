using System.Diagnostics;
using System.Security.Cryptography;
using SuperRight.Models;

namespace SuperRight.Services;

public static class FileActions
{
    public static string? CreateNewFile(string targetPath, string templateId)
    {
        var dir = Directory.Exists(targetPath) ? targetPath : Path.GetDirectoryName(targetPath);
        if (string.IsNullOrWhiteSpace(dir) || !Directory.Exists(dir)) return null;

        var config = ConfigStore.Load();
        var tpl = config.Templates.FirstOrDefault(t => t.Id == templateId)
                  ?? new FileTemplate { Name = "文本文档", Extension = "txt" };

        var ext = tpl.Extension.TrimStart('.');
        var dest = UniquePath(dir, "未命名", ext);
        File.WriteAllText(dest, tpl.DefaultContent ?? "");
        return dest;
    }

    public static void CopyText(string text)
    {
        if (string.IsNullOrEmpty(text)) return;
        Clipboard.SetText(text);
    }

    public static void OpenTerminal(string targetPath)
    {
        var dir = Directory.Exists(targetPath) ? targetPath : (Path.GetDirectoryName(targetPath) ?? Environment.GetFolderPath(Environment.SpecialFolder.UserProfile));
        try
        {
            Process.Start(new ProcessStartInfo("wt.exe", $"-d \"{dir}\"") { UseShellExecute = true });
        }
        catch
        {
            Process.Start(new ProcessStartInfo("powershell.exe") { WorkingDirectory = dir, UseShellExecute = true });
        }
    }

    public static void OpenWithExecutable(string command, string targetPath)
    {
        try
        {
            Process.Start(new ProcessStartInfo(command, $"\"{targetPath}\"") { UseShellExecute = true });
        }
        catch (Exception ex)
        {
            MessageBox.Show($"未能启动 {command}：{ex.Message}", "SuperRight", MessageBoxButtons.OK, MessageBoxIcon.Warning);
        }
    }

    public static void ToggleHidden(string targetPath)
    {
        if (!File.Exists(targetPath) && !Directory.Exists(targetPath)) return;
        var attrs = File.GetAttributes(targetPath);
        if ((attrs & FileAttributes.Hidden) != 0)
            File.SetAttributes(targetPath, attrs & ~FileAttributes.Hidden);
        else
            File.SetAttributes(targetPath, attrs | FileAttributes.Hidden);
    }

    public static void PermanentDelete(string targetPath)
    {
        if (!File.Exists(targetPath) && !Directory.Exists(targetPath)) return;
        var name = Path.GetFileName(targetPath);
        var confirm = MessageBox.Show(
            $"确认彻底删除 \"{name}\"？\n\n此操作不会经过回收站，无法恢复。",
            "SuperRight · 彻底删除",
            MessageBoxButtons.YesNo,
            MessageBoxIcon.Warning,
            MessageBoxDefaultButton.Button2
        );
        if (confirm != DialogResult.Yes) return;

        if (Directory.Exists(targetPath))
            Directory.Delete(targetPath, recursive: true);
        else
            File.Delete(targetPath);
    }

    public static void ComputeAndShowHashes(string filePath)
    {
        if (!File.Exists(filePath)) return;
        using var stream = File.OpenRead(filePath);
        var md5 = Convert.ToHexString(MD5.HashData(stream)).ToLowerInvariant();
        stream.Position = 0;
        var sha1 = Convert.ToHexString(SHA1.HashData(stream)).ToLowerInvariant();
        stream.Position = 0;
        var sha256 = Convert.ToHexString(SHA256.HashData(stream)).ToLowerInvariant();
        stream.Position = 0;
        var sha512 = Convert.ToHexString(SHA512.HashData(stream)).ToLowerInvariant();

        var summary = $"文件：{Path.GetFileName(filePath)}\n\nMD5:\n{md5}\n\nSHA1:\n{sha1}\n\nSHA256:\n{sha256}\n\nSHA512:\n{sha512}";
        var res = MessageBox.Show(summary + "\n\n点击「是」复制 SHA256 到剪贴板。", "SuperRight · 文件哈希值", MessageBoxButtons.YesNo, MessageBoxIcon.Information);
        if (res == DialogResult.Yes)
        {
            Clipboard.SetText(sha256);
        }
    }

    public static string UniquePath(string directory, string baseName, string ext)
    {
        string build(int? idx)
        {
            var suffix = idx.HasValue ? $" {idx.Value}" : "";
            var fileName = string.IsNullOrEmpty(ext) ? $"{baseName}{suffix}" : $"{baseName}{suffix}.{ext}";
            return Path.Combine(directory, fileName);
        }

        var candidate = build(null);
        int i = 2;
        while (File.Exists(candidate) || Directory.Exists(candidate))
        {
            candidate = build(i++);
        }
        return candidate;
    }
}
