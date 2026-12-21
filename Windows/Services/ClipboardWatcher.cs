using System.Runtime.InteropServices;
using System.Text.Json;
using SuperRight.Models;

namespace SuperRight.Services;

public sealed class ClipboardEntry
{
    public string Id { get; set; } = Guid.NewGuid().ToString("N");
    public string Content { get; set; } = "";
    public DateTime Timestamp { get; set; } = DateTime.Now;
    public bool IsPinned { get; set; }

    public string PreviewText
    {
        get
        {
            var clean = Content.Trim().Replace("\r\n", " ↵ ").Replace("\n", " ↵ ");
            return clean.Length > 55 ? clean[..55] + "…" : clean;
        }
    }
}

/// <summary>
/// Event-driven Win32 clipboard listener (WM_CLIPBOARDUPDATE): zero polling, 0.0% idle CPU.
/// </summary>
public sealed class ClipboardWatcher : NativeWindow, IDisposable
{
    private const int WM_CLIPBOARDUPDATE = 0x031D;
    private const int MaxEntries = 50;
    private const int MaxLength = 100_000;

    [DllImport("user32.dll", SetLastError = true)]
    private static extern bool AddClipboardFormatListener(IntPtr hwnd);

    [DllImport("user32.dll", SetLastError = true)]
    private static extern bool RemoveClipboardFormatListener(IntPtr hwnd);

    private bool _internalCopy;
    public List<ClipboardEntry> Entries { get; private set; } = [];
    public event Action? HistoryChanged;

    public ClipboardWatcher()
    {
        Load();
        CreateHandle(new CreateParams());
        AddClipboardFormatListener(Handle);
    }

    protected override void WndProc(ref Message m)
    {
        if (m.Msg == WM_CLIPBOARDUPDATE)
        {
            OnClipboardChanged();
        }
        base.WndProc(ref m);
    }

    private void OnClipboardChanged()
    {
        if (_internalCopy)
        {
            _internalCopy = false;
            return;
        }
        try
        {
            if (!Clipboard.ContainsText()) return;
            var text = Clipboard.GetText();
            if (string.IsNullOrWhiteSpace(text) || text.Length > MaxLength) return;

            var existing = Entries.FirstOrDefault(e => e.Content == text);
            bool pinned = existing?.IsPinned ?? false;
            if (existing != null) Entries.Remove(existing);

            Entries.Insert(0, new ClipboardEntry { Content = text, IsPinned = pinned, Timestamp = DateTime.Now });
            SortAndTrim();
            Save();
            HistoryChanged?.Invoke();
        }
        catch { }
    }

    public void CopyEntry(ClipboardEntry entry)
    {
        _internalCopy = true;
        Clipboard.SetText(entry.Content);
    }

    public void TogglePin(ClipboardEntry entry)
    {
        entry.IsPinned = !entry.IsPinned;
        SortAndTrim();
        Save();
        HistoryChanged?.Invoke();
    }

    public void RemoveEntry(ClipboardEntry entry)
    {
        Entries.Remove(entry);
        Save();
        HistoryChanged?.Invoke();
    }

    public void ClearUnpinned()
    {
        Entries.RemoveAll(e => !e.IsPinned);
        Save();
        HistoryChanged?.Invoke();
    }

    private void SortAndTrim()
    {
        var pinned = Entries.Where(e => e.IsPinned).ToList();
        var unpinned = Entries.Where(e => !e.IsPinned).Take(Math.Max(0, MaxEntries - pinned.Count)).ToList();
        Entries = [.. pinned, .. unpinned];
    }

    private void Load()
    {
        try
        {
            if (File.Exists(ConfigStore.ClipboardPath))
                Entries = JsonSerializer.Deserialize<List<ClipboardEntry>>(File.ReadAllText(ConfigStore.ClipboardPath)) ?? [];
        }
        catch { Entries = []; }
    }

    private void Save()
    {
        try { File.WriteAllText(ConfigStore.ClipboardPath, JsonSerializer.Serialize(Entries)); } catch { }
    }

    public void Dispose()
    {
        if (Handle != IntPtr.Zero)
        {
            RemoveClipboardFormatListener(Handle);
            DestroyHandle();
        }
    }
}
