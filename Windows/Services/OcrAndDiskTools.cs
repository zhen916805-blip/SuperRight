using Windows.Graphics.Imaging;
using Windows.Media.Ocr;
using Windows.Storage;

namespace SuperRight.Services;

public sealed record DiskEntryItem(string FullPath, string Name, string RelativePath, long SizeBytes, bool IsDirectory);

public sealed record DiskScanReport(
    string RootPath,
    long TotalBytes,
    int TotalFiles,
    List<DiskEntryItem> TopFiles,
    List<DiskEntryItem> TopSubfolders
);

public static class OcrAndDiskTools
{
    public static async Task<string> RecognizeTextAsync(string imagePath)
    {
        var engine = OcrEngine.TryCreateFromUserProfileLanguages()
                     ?? (OcrEngine.AvailableRecognizerLanguages.Count > 0
                         ? OcrEngine.TryCreateFromLanguage(OcrEngine.AvailableRecognizerLanguages[0])
                         : null);
        if (engine == null)
            throw new InvalidOperationException("当前 Windows 系统未安装可用的 OCR 语言包（可在系统设置中添加中文/英语语言包）。");

        var storageFile = await StorageFile.GetFileFromPathAsync(imagePath);
        using var stream = await storageFile.OpenAsync(FileAccessMode.Read);
        var decoder = await BitmapDecoder.CreateAsync(stream);
        using var bitmap = await decoder.GetSoftwareBitmapAsync();
        var result = await engine.RecognizeAsync(bitmap);
        return string.Join(Environment.NewLine, result.Lines.Select(l => l.Text));
    }

    public static DiskScanReport ScanFolder(string rootPath, int topLimit, CancellationToken ct)
    {
        long totalBytes = 0;
        int totalFiles = 0;
        var topFiles = new List<DiskEntryItem>();
        var subfolderSizes = new Dictionary<string, long>(StringComparer.OrdinalIgnoreCase);

        var opts = new EnumerationOptions
        {
            RecurseSubdirectories = true,
            IgnoreInaccessible = true,
            AttributesToSkip = System.IO.FileAttributes.ReparsePoint
        };

        try
        {
            foreach (var file in Directory.EnumerateFiles(rootPath, "*", opts))
            {
                if (ct.IsCancellationRequested) break;
                long size;
                try { size = new FileInfo(file).Length; } catch { continue; }

                totalBytes += size;
                totalFiles++;

                var rel = Path.GetRelativePath(rootPath, file);
                var sepIdx = rel.IndexOfAny(['\\', '/']);
                if (sepIdx > 0)
                {
                    var topChild = rel[..sepIdx];
                    subfolderSizes[topChild] = subfolderSizes.GetValueOrDefault(topChild) + size;
                }

                if (topFiles.Count < topLimit || size > topFiles[^1].SizeBytes)
                {
                    topFiles.Add(new DiskEntryItem(file, Path.GetFileName(file), rel, size, false));
                    topFiles.Sort((a, b) => b.SizeBytes.CompareTo(a.SizeBytes));
                    if (topFiles.Count > topLimit) topFiles.RemoveAt(topFiles.Count - 1);
                }
            }
        }
        catch { }

        var topSubs = subfolderSizes
            .OrderByDescending(kv => kv.Value)
            .Take(topLimit)
            .Select(kv => new DiskEntryItem(Path.Combine(rootPath, kv.Key), kv.Key, kv.Key, kv.Value, true))
            .ToList();

        return new DiskScanReport(rootPath, totalBytes, totalFiles, topFiles, topSubs);
    }

    public static string FormatBytes(long bytes)
    {
        string[] units = ["B", "KB", "MB", "GB", "TB"];
        double val = bytes;
        int idx = 0;
        while (val >= 1024 && idx < units.Length - 1)
        {
            val /= 1024;
            idx++;
        }
        return idx == 0 ? $"{bytes} B" : $"{val:F2} {units[idx]}";
    }
}
