using System.Text.Json;

namespace SuperRight.Models;

public sealed class FileTemplate
{
    public string Id { get; set; } = Guid.NewGuid().ToString("N");
    public string Name { get; set; } = "";
    public string Extension { get; set; } = "txt";
    public string DefaultContent { get; set; } = "";
    public bool Enabled { get; set; } = true;
}

public sealed class FavoriteDirectory
{
    public string Id { get; set; } = Guid.NewGuid().ToString("N");
    public string Name { get; set; } = "";
    public string Path { get; set; } = "";
}

public sealed class SuperRightConfig
{
    public bool ClipboardHistoryEnabled { get; set; } = true;
    public List<FileTemplate> Templates { get; set; } = DefaultTemplates();
    public List<FavoriteDirectory> FavoriteDirectories { get; set; } = DefaultFavorites();

    public static List<FileTemplate> DefaultTemplates() =>
    [
        new() { Id = "txt", Name = "文本文档 (TXT)", Extension = "txt", DefaultContent = "" },
        new() { Id = "md", Name = "Markdown 文档", Extension = "md", DefaultContent = "# 新建文档\r\n\r\n" },
        new() { Id = "json", Name = "JSON 文件", Extension = "json", DefaultContent = "{\r\n  \r\n}\r\n" },
        new() { Id = "docx", Name = "Word 文档 (.docx)", Extension = "docx", DefaultContent = "" },
        new() { Id = "xlsx", Name = "Excel 表格 (.xlsx)", Extension = "xlsx", DefaultContent = "" },
        new() { Id = "pptx", Name = "PowerPoint 演示 (.pptx)", Extension = "pptx", DefaultContent = "" },
        new() { Id = "ps1", Name = "PowerShell 脚本 (.ps1)", Extension = "ps1", DefaultContent = "# PowerShell Script\r\n" },
        new() { Id = "py", Name = "Python 脚本 (.py)", Extension = "py", DefaultContent = "#!/usr/bin/env python3\r\n\r\n" },
    ];

    public static List<FavoriteDirectory> DefaultFavorites()
    {
        var list = new List<FavoriteDirectory>();
        AddIfExists(list, "桌面", Environment.GetFolderPath(Environment.SpecialFolder.DesktopDirectory));
        AddIfExists(list, "文稿", Environment.GetFolderPath(Environment.SpecialFolder.MyDocuments));
        var downloads = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.UserProfile), "Downloads");
        AddIfExists(list, "下载", downloads);
        return list;
    }

    private static void AddIfExists(List<FavoriteDirectory> list, string name, string path)
    {
        if (!string.IsNullOrWhiteSpace(path) && Directory.Exists(path))
            list.Add(new FavoriteDirectory { Name = name, Path = path });
    }
}

public static class ConfigStore
{
    private static readonly JsonSerializerOptions JsonOpts = new() { WriteIndented = true };

    public static string AppDataDir
    {
        get
        {
            var dir = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "SuperRight");
            Directory.CreateDirectory(dir);
            return dir;
        }
    }

    public static string ConfigPath => Path.Combine(AppDataDir, "config.json");
    public static string ClipboardPath => Path.Combine(AppDataDir, "clipboard_history.json");

    public static SuperRightConfig Load()
    {
        try
        {
            if (File.Exists(ConfigPath))
            {
                var json = File.ReadAllText(ConfigPath);
                var cfg = JsonSerializer.Deserialize<SuperRightConfig>(json);
                if (cfg != null) return cfg;
            }
        }
        catch { }

        var defaults = new SuperRightConfig();
        Save(defaults);
        return defaults;
    }

    public static void Save(SuperRightConfig config)
    {
        try
        {
            File.WriteAllText(ConfigPath, JsonSerializer.Serialize(config, JsonOpts));
        }
        catch { }
    }
}
