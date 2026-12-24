using SuperRight.Models;
using SuperRight.Services;

namespace SuperRight.UI;

public sealed class SettingsForm : Form
{
    private readonly SuperRightConfig _config;
    private readonly ClipboardWatcher? _clipboard;
    private readonly Label _statusLabel;
    private readonly ListView _favList;
    private readonly CheckedListBox _templateList;

    public SettingsForm(ClipboardWatcher? clipboard = null)
    {
        _config = ConfigStore.Load();
        _clipboard = clipboard;
        Text = "SuperRight · Windows 设置 (v1.6.0)";
        Size = new Size(680, 480);
        StartPosition = FormStartPosition.CenterScreen;
        FormBorderStyle = FormBorderStyle.FixedDialog;
        MaximizeBox = false;
        Font = new Font("Microsoft YaHei UI", 9.5f);

        var tabs = new TabControl { Dock = DockStyle.Fill };

        // Tab 1: 常规与右键注册
        var generalPage = new TabPage("常规") { Padding = new Padding(14) };
        var gLayout = new TableLayoutPanel { Dock = DockStyle.Fill, RowCount = 4, ColumnCount = 1 };
        gLayout.RowStyles.Add(new RowStyle(SizeType.AutoSize));
        gLayout.RowStyles.Add(new RowStyle(SizeType.Percent, 100));
        gLayout.RowStyles.Add(new RowStyle(SizeType.AutoSize));
        gLayout.RowStyles.Add(new RowStyle(SizeType.AutoSize));

        var statusPanel = new FlowLayoutPanel { Dock = DockStyle.Fill, AutoSize = true, Margin = new Padding(0, 0, 0, 10) };
        _statusLabel = new Label { AutoSize = true, Padding = new Padding(0, 6, 12, 0) };

        var installBtn = new Button { Text = "一键安装/刷新右键菜单", AutoSize = true, Padding = new Padding(8, 3, 8, 3) };
        installBtn.Click += (_, _) =>
        {
            ConfigStore.Save(_config);
            RegistryMenuInstaller.Install(_config);
            RefreshStatus();
            MessageBox.Show("已注册 SuperRight 右键菜单！\n修改常用目录或模板后，点击此按钮即可同步刷新右键菜单。", "SuperRight", MessageBoxButtons.OK, MessageBoxIcon.Information);
        };

        var uninstallBtn = new Button { Text = "卸载右键菜单", AutoSize = true, Padding = new Padding(8, 3, 8, 3) };
        uninstallBtn.Click += (_, _) =>
        {
            RegistryMenuInstaller.Uninstall();
            RefreshStatus();
            MessageBox.Show("已从系统右键菜单移除 SuperRight。", "SuperRight", MessageBoxButtons.OK, MessageBoxIcon.Information);
        };

        var win11Btn = new Button
        {
            Text = RegistryMenuInstaller.IsWin11ClassicMenuEnabled() ? "恢复 Win11 折叠菜单" : "Win11 一级显示右键菜单",
            AutoSize = true,
            Padding = new Padding(8, 3, 8, 3)
        };
        win11Btn.Click += (_, _) =>
        {
            bool next = !RegistryMenuInstaller.IsWin11ClassicMenuEnabled();
            RegistryMenuInstaller.SetWin11ClassicMenu(next);
            win11Btn.Text = next ? "恢复 Win11 折叠菜单" : "Win11 一级显示右键菜单";
            MessageBox.Show(
                next ? "已开启 Win11 经典一级右键菜单（重启资源管理器或注销重登后生效）。" : "已恢复 Win11 默认右键菜单（重启资源管理器后生效）。",
                "SuperRight",
                MessageBoxButtons.OK,
                MessageBoxIcon.Information
            );
        };

        statusPanel.Controls.AddRange(new Control[] { _statusLabel, installBtn, uninstallBtn, win11Btn });
        gLayout.Controls.Add(statusPanel);

        var infoBox = new GroupBox { Text = "全量内置功能（与 macOS 版保持一致 · 零后台高占用）", Dock = DockStyle.Fill, Padding = new Padding(12) };
        infoBox.Controls.Add(new Label
        {
            Dock = DockStyle.Fill,
            Text =
                "• 右键新建文件：TXT、Markdown、JSON、Word、Excel、PPT、PowerShell、Python\n" +
                "• 常用目录管理：一键发送到常用目录、复制到常用目录、常用目录直达\n" +
                "• 复制绝对路径 / 复制文件名\n" +
                "• 快捷打开：Windows 终端 / PowerShell、VS Code、Cursor\n" +
                "• 批量重命名：4 种模式（编号/替换/前后缀/规范化）+ 实时预览 + 冲突拦截 + 一键撤销\n" +
                "• 专业格式转换：PDF ↔ PNG/TIFF(LZW)/JPG (自定义 DPI/清晰度)、多图合并 PDF、Word ↔ PDF\n" +
                "• 干净压缩 ZIP（排除系统垃圾文件）与图片一键瘦身（压小体积）\n" +
                "• 实用工具：离线图片文字识别 OCR、文件夹大文件空间透视、6 色文件夹图标、哈希值、隐藏、彻底删除\n" +
                "• 剪贴板历史：Win32 事件驱动监听（0.0% 空闲 CPU），支持搜索与置顶收藏"
        });
        gLayout.Controls.Add(infoBox);

        var cbToggle = new CheckBox
        {
            Text = "启用轻量剪贴板历史记录（事件驱动，0.0% 空闲 CPU）",
            Checked = _config.ClipboardHistoryEnabled,
            AutoSize = true,
            Margin = new Padding(0, 8, 0, 6),
        };
        cbToggle.CheckedChanged += (_, _) =>
        {
            _config.ClipboardHistoryEnabled = cbToggle.Checked;
            ConfigStore.Save(_config);
        };
        gLayout.Controls.Add(cbToggle);

        var quickTools = new FlowLayoutPanel { Dock = DockStyle.Fill, FlowDirection = FlowDirection.RightToLeft, AutoSize = true };
        var closeBtn = new Button { Text = "关闭（保持托盘）", AutoSize = true, Padding = new Padding(10, 4, 10, 4) };
        closeBtn.Click += (_, _) => Close();
        var openConvBtn = new Button { Text = "格式转换...", AutoSize = true, Padding = new Padding(8, 4, 8, 4) };
        openConvBtn.Click += (_, _) => { using var f = new ConvertForm([]); f.ShowDialog(this); };
        var openRenameBtn = new Button { Text = "批量重命名...", AutoSize = true, Padding = new Padding(8, 4, 8, 4) };
        openRenameBtn.Click += (_, _) => { using var f = new BatchRenameForm([]); f.ShowDialog(this); };
        var openClipBtn = new Button { Text = "剪贴板历史...", AutoSize = true, Padding = new Padding(8, 4, 8, 4), Enabled = _clipboard != null };
        openClipBtn.Click += (_, _) => { if (_clipboard != null) { using var f = new ClipboardHistoryForm(_clipboard); f.ShowDialog(this); } };
        quickTools.Controls.AddRange(new Control[] { closeBtn, openConvBtn, openRenameBtn, openClipBtn });
        gLayout.Controls.Add(quickTools);
        generalPage.Controls.Add(gLayout);

        // Tab 2: 常用目录
        var favPage = new TabPage("常用目录") { Padding = new Padding(14) };
        var fLayout = new TableLayoutPanel { Dock = DockStyle.Fill, RowCount = 2, ColumnCount = 1 };
        fLayout.RowStyles.Add(new RowStyle(SizeType.AutoSize));
        fLayout.RowStyles.Add(new RowStyle(SizeType.Percent, 100));

        var fTop = new FlowLayoutPanel { Dock = DockStyle.Fill, AutoSize = true, Margin = new Padding(0, 0, 0, 8) };
        var addFavBtn = new Button { Text = "添加常用目录...", AutoSize = true, Padding = new Padding(8, 3, 8, 3) };
        addFavBtn.Click += (_, _) => AddFavoriteDir();
        var delFavBtn = new Button { Text = "删除选中目录", AutoSize = true, Padding = new Padding(8, 3, 8, 3) };
        delFavBtn.Click += (_, _) => RemoveSelectedFavoriteDir();
        fTop.Controls.AddRange(new Control[] { addFavBtn, delFavBtn });
        fLayout.Controls.Add(fTop);

        _favList = new ListView { Dock = DockStyle.Fill, View = View.Details, FullRowSelect = true, GridLines = true };
        _favList.Columns.Add("名称", 140);
        _favList.Columns.Add("路径", 460);
        fLayout.Controls.Add(_favList);
        favPage.Controls.Add(fLayout);

        // Tab 3: 新建文件模板
        var tplPage = new TabPage("新建模板") { Padding = new Padding(14) };
        var tLayout = new TableLayoutPanel { Dock = DockStyle.Fill, RowCount = 2, ColumnCount = 1 };
        tLayout.RowStyles.Add(new RowStyle(SizeType.AutoSize));
        tLayout.RowStyles.Add(new RowStyle(SizeType.Percent, 100));
        tLayout.Controls.Add(new Label { Text = "勾选要在「新建文件」右键菜单中显示的格式（修改后点击常规页「一键安装/刷新右键菜单」生效）：", AutoSize = true, Margin = new Padding(0, 0, 0, 8) });

        _templateList = new CheckedListBox { Dock = DockStyle.Fill, CheckOnClick = true };
        foreach (var tpl in _config.Templates)
            _templateList.Items.Add($"{tpl.Name} (.{tpl.Extension})", tpl.Enabled);
        _templateList.ItemCheck += (_, e) =>
        {
            if (e.Index >= 0 && e.Index < _config.Templates.Count)
            {
                _config.Templates[e.Index].Enabled = e.NewValue == CheckState.Checked;
                ConfigStore.Save(_config);
            }
        };
        tLayout.Controls.Add(_templateList);
        tplPage.Controls.Add(tLayout);

        tabs.TabPages.AddRange(new[] { generalPage, favPage, tplPage });
        Controls.Add(tabs);

        RefreshStatus();
        RefreshFavorites();
    }

    private void RefreshStatus()
    {
        bool installed = RegistryMenuInstaller.IsInstalled();
        _statusLabel.Text = installed ? "● 右键菜单：已启用" : "○ 右键菜单：未安装";
        _statusLabel.ForeColor = installed ? Color.ForestGreen : Color.DarkOrange;
    }

    private void RefreshFavorites()
    {
        _favList.Items.Clear();
        foreach (var dir in _config.FavoriteDirectories)
        {
            var row = new ListViewItem(dir.Name) { Tag = dir };
            row.SubItems.Add(dir.Path);
            _favList.Items.Add(row);
        }
    }

    private void AddFavoriteDir()
    {
        using var dlg = new FolderBrowserDialog { Description = "选择常用目录" };
        if (dlg.ShowDialog() == DialogResult.OK && !string.IsNullOrWhiteSpace(dlg.SelectedPath))
        {
            if (!_config.FavoriteDirectories.Any(d => d.Path.Equals(dlg.SelectedPath, StringComparison.OrdinalIgnoreCase)))
            {
                var name = Path.GetFileName(dlg.SelectedPath.TrimEnd('\\', '/'));
                if (string.IsNullOrEmpty(name)) name = dlg.SelectedPath;
                _config.FavoriteDirectories.Add(new FavoriteDirectory { Name = name, Path = dlg.SelectedPath });
                ConfigStore.Save(_config);
                if (RegistryMenuInstaller.IsInstalled()) RegistryMenuInstaller.Install(_config);
                RefreshFavorites();
            }
        }
    }

    private void RemoveSelectedFavoriteDir()
    {
        if (_favList.SelectedItems.Count == 0) return;
        if (_favList.SelectedItems[0].Tag is FavoriteDirectory dir)
        {
            _config.FavoriteDirectories.Remove(dir);
            ConfigStore.Save(_config);
            if (RegistryMenuInstaller.IsInstalled()) RegistryMenuInstaller.Install(_config);
            RefreshFavorites();
        }
    }
}
