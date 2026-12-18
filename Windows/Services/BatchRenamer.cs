using System.Text.RegularExpressions;

namespace SuperRight.Services;

public enum BatchRenameMode { Numbering, Replace, Affix, Normalize }
public enum BatchSortOrder { NameAsc, DateModifiedAsc, FileSizeAsc }
public enum SpaceMode { Keep, Underscore, Hyphen, Remove }
public enum CaseMode { Keep, Lower, Upper }

public sealed class BatchRenameOptions
{
    public BatchRenameMode Mode { get; set; } = BatchRenameMode.Numbering;
    public BatchSortOrder SortOrder { get; set; } = BatchSortOrder.NameAsc;
    public bool IncludeExtension { get; set; } = false;

    public string BasePattern { get; set; } = "Figure_";
    public int StartIndex { get; set; } = 1;
    public int ZeroPadDigits { get; set; } = 2;
    public bool InsertDatePrefix { get; set; } = false;

    public string FindText { get; set; } = "";
    public string ReplaceText { get; set; } = "";
    public bool CaseSensitive { get; set; } = false;
    public bool UseRegex { get; set; } = false;

    public string PrefixText { get; set; } = "";
    public string SuffixText { get; set; } = "";

    public SpaceMode SpaceReplace { get; set; } = SpaceMode.Underscore;
    public CaseMode CaseTransform { get; set; } = CaseMode.Keep;
    public bool TrimWhitespace { get; set; } = true;
}

public sealed record RenamePreviewItem(
    string SourcePath,
    string OriginalName,
    string ProposedName,
    bool IsDirectory,
    string? Error
)
{
    public bool HasChanged => !string.Equals(OriginalName, ProposedName, StringComparison.Ordinal);
}

public sealed record RenameMapping(string FromPath, string ToPath, bool IsDirectory);

public static class BatchRenamer
{
    private static readonly char[] InvalidChars = Path.GetInvalidFileNameChars();

    public static List<RenamePreviewItem> Preview(IEnumerable<string> paths, BatchRenameOptions opt)
    {
        var sorted = SortPaths(paths, opt.SortOrder);
        var today = DateTime.Now.ToString("yyyyMMdd");
        var destCount = new Dictionary<string, int>(StringComparer.OrdinalIgnoreCase);
        var raw = new List<(string path, string orig, string proposed, bool isDir, string? err)>();

        for (int i = 0; i < sorted.Count; i++)
        {
            var path = sorted[i];
            var isDir = Directory.Exists(path);
            var orig = Path.GetFileName(path);
            var ext = isDir ? "" : Path.GetExtension(path); // includes leading '.'
            var stem = (!isDir && !string.IsNullOrEmpty(ext)) ? Path.GetFileNameWithoutExtension(path) : orig;

            var input = (opt.IncludeExtension || isDir || string.IsNullOrEmpty(ext)) ? orig : stem;
            var transformed = Transform(input, opt.StartIndex + i, today, opt);
            if (!opt.IncludeExtension && !isDir && !string.IsNullOrEmpty(ext))
                transformed += ext;

            string? err = null;
            if (string.IsNullOrWhiteSpace(transformed))
                err = "新文件名不能为空";
            else if (transformed.IndexOfAny(InvalidChars) >= 0)
                err = "包含非法文件名字符";

            var parent = Path.GetDirectoryName(path) ?? "";
            var destFull = Path.Combine(parent, transformed);
            destCount[destFull] = destCount.GetValueOrDefault(destFull) + 1;
            raw.Add((path, orig, transformed, isDir, err));
        }

        var sourceSet = new HashSet<string>(sorted, StringComparer.OrdinalIgnoreCase);
        var result = new List<RenamePreviewItem>(raw.Count);

        foreach (var item in raw)
        {
            var err = item.err;
            var parent = Path.GetDirectoryName(item.path) ?? "";
            var destFull = Path.Combine(parent, item.proposed);
            if (err == null)
            {
                if (destCount[destFull] > 1)
                    err = "存在重名冲突";
                else if (!string.Equals(item.orig, item.proposed, StringComparison.OrdinalIgnoreCase)
                         && !sourceSet.Contains(destFull)
                         && (File.Exists(destFull) || Directory.Exists(destFull)))
                    err = "目标名称已存在";
            }
            result.Add(new RenamePreviewItem(item.path, item.orig, item.proposed, item.isDir, err));
        }
        return result;
    }

    private static List<string> SortPaths(IEnumerable<string> paths, BatchSortOrder order) => order switch
    {
        BatchSortOrder.DateModifiedAsc => paths.OrderBy(p => File.GetLastWriteTimeUtc(p)).ToList(),
        BatchSortOrder.FileSizeAsc => paths.OrderBy(p => File.Exists(p) ? new FileInfo(p).Length : 0L).ToList(),
        _ => paths.OrderBy(p => Path.GetFileName(p), StringComparer.OrdinalIgnoreCase).ToList(),
    };

    private static string Transform(string input, int index, string today, BatchRenameOptions opt) => opt.Mode switch
    {
        BatchRenameMode.Numbering =>
            $"{(opt.InsertDatePrefix ? today + "_" : "")}{opt.BasePattern}{index.ToString($"D{Math.Clamp(opt.ZeroPadDigits, 1, 6)}")}",
        BatchRenameMode.Replace => ReplaceText(input, opt),
        BatchRenameMode.Affix => $"{opt.PrefixText}{input}{opt.SuffixText}",
        BatchRenameMode.Normalize => NormalizeText(input, opt),
        _ => input
    };

    private static string ReplaceText(string input, BatchRenameOptions opt)
    {
        if (string.IsNullOrEmpty(opt.FindText)) return input;
        if (opt.UseRegex)
        {
            try
            {
                var rxOpt = opt.CaseSensitive ? RegexOptions.None : RegexOptions.IgnoreCase;
                return Regex.Replace(input, opt.FindText, opt.ReplaceText, rxOpt);
            }
            catch { return input; }
        }
        var cmp = opt.CaseSensitive ? StringComparison.Ordinal : StringComparison.OrdinalIgnoreCase;
        return input.Replace(opt.FindText, opt.ReplaceText, cmp);
    }

    private static string NormalizeText(string input, BatchRenameOptions opt)
    {
        var s = opt.TrimWhitespace ? input.Trim() : input;
        s = opt.SpaceReplace switch
        {
            SpaceMode.Underscore => s.Replace(" ", "_"),
            SpaceMode.Hyphen => s.Replace(" ", "-"),
            SpaceMode.Remove => s.Replace(" ", ""),
            _ => s
        };
        return opt.CaseTransform switch
        {
            CaseMode.Lower => s.ToLowerInvariant(),
            CaseMode.Upper => s.ToUpperInvariant(),
            _ => s
        };
    }

    public static (List<RenameMapping> mappings, string? error) Execute(List<RenamePreviewItem> items)
    {
        var changed = items.Where(i => i.HasChanged).ToList();
        if (changed.Count == 0) return ([], null);
        var firstErr = changed.FirstOrDefault(i => i.Error != null)?.Error;
        if (firstErr != null) return ([], firstErr);

        var token = Guid.NewGuid().ToString("N")[..8];
        var staged = new List<(string tmp, string orig, string final, bool isDir)>();

        for (int i = 0; i < changed.Count; i++)
        {
            var item = changed[i];
            var parent = Path.GetDirectoryName(item.SourcePath) ?? "";
            var tmp = Path.Combine(parent, $".sr_tmp_{token}_{i}");
            var final = Path.Combine(parent, item.ProposedName);
            try
            {
                MovePath(item.SourcePath, tmp, item.IsDirectory);
                staged.Add((tmp, item.SourcePath, final, item.IsDirectory));
            }
            catch (Exception ex)
            {
                foreach (var prev in staged.AsEnumerable().Reverse())
                    try { MovePath(prev.tmp, prev.orig, prev.isDir); } catch { }
                return ([], $"重命名失败：{item.OriginalName}（{ex.Message}）");
            }
        }

        var done = new List<RenameMapping>();
        foreach (var entry in staged)
        {
            try
            {
                MovePath(entry.tmp, entry.final, entry.isDir);
                done.Add(new RenameMapping(entry.orig, entry.final, entry.isDir));
            }
            catch (Exception ex)
            {
                return (done, $"落位失败：{Path.GetFileName(entry.final)}（{ex.Message}）");
            }
        }
        return (done, null);
    }

    public static string? Undo(List<RenameMapping> mappings)
    {
        if (mappings.Count == 0) return null;
        var token = Guid.NewGuid().ToString("N")[..8];
        var staged = new List<(string tmp, string from, bool isDir)>();
        try
        {
            for (int i = 0; i < mappings.Count; i++)
            {
                var m = mappings[i];
                var parent = Path.GetDirectoryName(m.ToPath) ?? "";
                var tmp = Path.Combine(parent, $".sr_undo_{token}_{i}");
                MovePath(m.ToPath, tmp, m.IsDirectory);
                staged.Add((tmp, m.FromPath, m.IsDirectory));
            }
            foreach (var entry in staged)
                MovePath(entry.tmp, entry.from, entry.isDir);
            return null;
        }
        catch (Exception ex)
        {
            return $"撤销失败：{ex.Message}";
        }
    }

    private static void MovePath(string src, string dst, bool isDir)
    {
        if (isDir) Directory.Move(src, dst);
        else File.Move(src, dst);
    }
}
