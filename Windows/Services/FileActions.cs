using System.Diagnostics;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.IO.Compression;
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

    public static void MoveToDirectory(string sourcePath, string destDir)
    {
        if (!Directory.Exists(destDir)) return;
        if (File.Exists(sourcePath))
        {
            var dest = UniquePath(destDir, Path.GetFileNameWithoutExtension(sourcePath), Path.GetExtension(sourcePath).TrimStart('.'));
            File.Move(sourcePath, dest);
        }
        else if (Directory.Exists(sourcePath))
        {
            var name = Path.GetFileName(sourcePath.TrimEnd('\\', '/'));
            var dest = UniquePath(destDir, name, "");
            Directory.Move(sourcePath, dest);
        }
    }

    public static void CopyToDirectory(string sourcePath, string destDir)
    {
        if (!Directory.Exists(destDir)) return;
        if (File.Exists(sourcePath))
        {
            var dest = UniquePath(destDir, Path.GetFileNameWithoutExtension(sourcePath), Path.GetExtension(sourcePath).TrimStart('.'));
            File.Copy(sourcePath, dest);
        }
        else if (Directory.Exists(sourcePath))
        {
            var name = Path.GetFileName(sourcePath.TrimEnd('\\', '/'));
            var dest = UniquePath(destDir, name, "");
            CopyDirectoryRecursive(sourcePath, dest);
        }
    }

    private static void CopyDirectoryRecursive(string sourceDir, string destDir)
    {
        Directory.CreateDirectory(destDir);
        foreach (var file in Directory.GetFiles(sourceDir))
            File.Copy(file, Path.Combine(destDir, Path.GetFileName(file)), overwrite: true);
        foreach (var sub in Directory.GetDirectories(sourceDir))
            CopyDirectoryRecursive(sub, Path.Combine(destDir, Path.GetFileName(sub)));
    }

    public static void OpenDirectory(string dirPath)
    {
        if (!Directory.Exists(dirPath)) return;
        try { Process.Start("explorer.exe", $"\"{dirPath}\""); } catch { }
    }

    public static readonly (string Id, string Title, Color Color)[] FolderColorPresets =
    [
        ("blue", "深海蓝 · 代码", Color.FromArgb(36, 115, 235)),
        ("purple", "优雅紫 · 设计", Color.FromArgb(133, 77, 224)),
        ("green", "翡翠绿 · 项目", Color.FromArgb(41, 173, 112)),
        ("orange", "暖阳橙 · 媒体", Color.FromArgb(242, 128, 41)),
        ("red", "警示红 · 重要", Color.FromArgb(224, 61, 71)),
        ("gray", "石墨灰 · 归档", Color.FromArgb(92, 102, 117)),
    ];

    public static void ApplyFolderIcon(string folderPath, string presetId)
    {
        if (!Directory.Exists(folderPath)) return;
        var preset = FolderColorPresets.FirstOrDefault(p => p.Id == presetId);
        if (string.IsNullOrEmpty(preset.Id)) return;

        var iconDir = Path.Combine(ConfigStore.AppDataDir, "FolderIcons");
        Directory.CreateDirectory(iconDir);
        var icoPath = Path.Combine(iconDir, $"folder_{preset.Id}.ico");
        if (!File.Exists(icoPath))
            WriteColoredFolderIco(icoPath, preset.Color);

        var iniPath = Path.Combine(folderPath, "desktop.ini");
        if (File.Exists(iniPath))
            File.SetAttributes(iniPath, FileAttributes.Normal);

        File.WriteAllText(iniPath, $"[.ShellClassInfo]\r\nIconResource={icoPath},0\r\n");
        File.SetAttributes(iniPath, FileAttributes.Hidden | FileAttributes.System);
        var dirAttrs = File.GetAttributes(folderPath);
        File.SetAttributes(folderPath, dirAttrs | FileAttributes.ReadOnly);
    }

    public static void ResetFolderIcon(string folderPath)
    {
        if (!Directory.Exists(folderPath)) return;
        var iniPath = Path.Combine(folderPath, "desktop.ini");
        if (File.Exists(iniPath))
        {
            File.SetAttributes(iniPath, FileAttributes.Normal);
            File.Delete(iniPath);
        }
        var dirAttrs = File.GetAttributes(folderPath);
        File.SetAttributes(folderPath, dirAttrs & ~FileAttributes.ReadOnly);
    }

    private static void WriteColoredFolderIco(string icoPath, Color baseColor)
    {
        using var bmp = new Bitmap(64, 64, PixelFormat.Format32bppArgb);
        using (var g = Graphics.FromImage(bmp))
        {
            g.SmoothingMode = SmoothingMode.AntiAlias;
            g.Clear(Color.Transparent);
            var dark = ControlPaint.Dark(baseColor, 0.15f);
            using var backBrush = new SolidBrush(dark);
            using var frontBrush = new SolidBrush(baseColor);
            g.FillRectangle(backBrush, 6, 12, 24, 14);
            g.FillRectangle(backBrush, 6, 18, 52, 36);
            g.FillRectangle(frontBrush, 6, 22, 52, 34);
        }
        using var pngStream = new MemoryStream();
        bmp.Save(pngStream, ImageFormat.Png);
        var png = pngStream.ToArray();

        using var fs = File.Create(icoPath);
        using var bw = new BinaryWriter(fs);
        bw.Write((ushort)0); // reserved
        bw.Write((ushort)1); // ICO
        bw.Write((ushort)1); // count
        bw.Write((byte)64);  // width
        bw.Write((byte)64);  // height
        bw.Write((byte)0);   // colors
        bw.Write((byte)0);   // reserved
        bw.Write((ushort)1); // planes
        bw.Write((ushort)32); // bpp
        bw.Write((uint)png.Length);
        bw.Write((uint)22);  // offset
        bw.Write(png);
    }

    public static string? CleanZip(string targetPath)
    {
        if (!File.Exists(targetPath) && !Directory.Exists(targetPath)) return null;
        var parent = Path.GetDirectoryName(targetPath.TrimEnd('\\', '/')) ?? "";
        var name = Directory.Exists(targetPath)
            ? Path.GetFileName(targetPath.TrimEnd('\\', '/'))
            : Path.GetFileNameWithoutExtension(targetPath);
        var zipPath = UniquePath(parent, name, "zip");

        using (var archive = ZipFile.Open(zipPath, ZipArchiveMode.Create))
        {
            if (File.Exists(targetPath))
            {
                archive.CreateEntryFromFile(targetPath, Path.GetFileName(targetPath), CompressionLevel.Optimal);
            }
            else if (Directory.Exists(targetPath))
            {
                var rootFolderName = Path.GetFileName(targetPath.TrimEnd('\\', '/'));
                foreach (var file in Directory.EnumerateFiles(targetPath, "*", SearchOption.AllDirectories))
                {
                    var fname = Path.GetFileName(file);
                    if (IsJunkFile(fname) || file.Contains("__MACOSX", StringComparison.OrdinalIgnoreCase))
                        continue;
                    var rel = Path.GetRelativePath(targetPath, file).Replace('\\', '/');
                    archive.CreateEntryFromFile(file, $"{rootFolderName}/{rel}", CompressionLevel.Optimal);
                }
            }
        }

        try { Process.Start("explorer.exe", $"/select,\"{zipPath}\""); } catch { }
        return zipPath;
    }

    private static bool IsJunkFile(string fileName) =>
        fileName.Equals(".DS_Store", StringComparison.OrdinalIgnoreCase) ||
        fileName.Equals("Thumbs.db", StringComparison.OrdinalIgnoreCase) ||
        fileName.Equals("desktop.ini", StringComparison.OrdinalIgnoreCase) ||
        fileName.StartsWith("._", StringComparison.Ordinal);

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
