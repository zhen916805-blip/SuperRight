using SuperRight.Models;
using SuperRight.Services;

namespace SuperRight.UI;

public sealed class TrayAppContext : ApplicationContext
{
    private readonly NotifyIcon _trayIcon;
    private readonly ClipboardWatcher? _clipboard;
    private SettingsForm? _settingsForm;

    public TrayAppContext()
    {
        var config = ConfigStore.Load();
        if (config.ClipboardHistoryEnabled)
            _clipboard = new ClipboardWatcher();

        var menu = new ContextMenuStrip();
        menu.Opening += (_, _) => RebuildTrayMenu(menu);

        _trayIcon = new NotifyIcon
        {
            Icon = Icon.ExtractAssociatedIcon(Application.ExecutablePath) ?? SystemIcons.Application,
            Text = "SuperRight (右键增强 + 剪贴板历史)",
            ContextMenuStrip = menu,
            Visible = true,
        };
        _trayIcon.DoubleClick += (_, _) => OpenSettings();

        // First-time run: auto-open settings so user can 1-click install right-click menu
        if (!RegistryMenuInstaller.IsInstalled())
        {
            OpenSettings();
        }
    }

    private void RebuildTrayMenu(ContextMenuStrip menu)
    {
        menu.Items.Clear();

        if (_clipboard != null)
        {
            var header = new ToolStripMenuItem("最近剪贴板历史") { Enabled = false };
            menu.Items.Add(header);

            var recent = _clipboard.Entries.Take(10).ToList();
            if (recent.Count == 0)
            {
                menu.Items.Add(new ToolStripMenuItem("  (暂无记录)") { Enabled = false });
            }
            else
            {
                foreach (var entry in recent)
                {
                    var item = new ToolStripMenuItem(entry.PreviewText);
                    item.Click += (_, _) => _clipboard.CopyEntry(entry);
                    menu.Items.Add(item);
                }
                var clearItem = new ToolStripMenuItem("清空未置顶剪贴板");
                clearItem.Click += (_, _) => _clipboard.ClearUnpinned();
                menu.Items.Add(clearItem);
            }
            menu.Items.Add(new ToolStripSeparator());
        }

        var convertItem = new ToolStripMenuItem("格式转换 (PDF / 图片 / Word)...");
        convertItem.Click += (_, _) =>
        {
            var form = new ConvertForm([]);
            form.Show();
            form.Activate();
        };
        menu.Items.Add(convertItem);

        var renameItem = new ToolStripMenuItem("批量重命名...");
        renameItem.Click += (_, _) =>
        {
            var form = new BatchRenameForm([]);
            form.Show();
            form.Activate();
        };
        menu.Items.Add(renameItem);

        if (_clipboard != null)
        {
            var clipWinItem = new ToolStripMenuItem("剪贴板历史管理（搜索 / 置顶）...");
            clipWinItem.Click += (_, _) =>
            {
                var form = new ClipboardHistoryForm(_clipboard);
                form.Show();
                form.Activate();
            };
            menu.Items.Add(clipWinItem);
        }

        var settingsItem = new ToolStripMenuItem("打开 SuperRight 设置...");
        settingsItem.Click += (_, _) => OpenSettings();
        menu.Items.Add(settingsItem);

        var exitItem = new ToolStripMenuItem("退出 SuperRight");
        exitItem.Click += (_, _) => ExitThread();
        menu.Items.Add(exitItem);
    }

    private void OpenSettings()
    {
        if (_settingsForm == null || _settingsForm.IsDisposed)
        {
            _settingsForm = new SettingsForm(_clipboard);
            _settingsForm.FormClosed += (_, _) => _settingsForm = null;
        }
        _settingsForm.Show();
        _settingsForm.Activate();
    }

    protected override void ExitThreadCore()
    {
        _trayIcon.Visible = false;
        _trayIcon.Dispose();
        _clipboard?.Dispose();
        base.ExitThreadCore();
    }
}
