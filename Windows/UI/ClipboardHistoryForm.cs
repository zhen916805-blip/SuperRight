using SuperRight.Services;

namespace SuperRight.UI;

public sealed class ClipboardHistoryForm : Form
{
    private readonly ClipboardWatcher _watcher;
    private readonly TextBox _searchBox;
    private readonly ListView _list;

    public ClipboardHistoryForm(ClipboardWatcher watcher)
    {
        _watcher = watcher;
        Text = "SuperRight · 剪贴板历史记录";
        Size = new Size(640, 480);
        StartPosition = FormStartPosition.CenterScreen;
        Font = new Font("Microsoft YaHei UI", 9.5f);

        var root = new TableLayoutPanel { Dock = DockStyle.Fill, Padding = new Padding(14), RowCount = 3, ColumnCount = 1 };
        root.RowStyles.Add(new RowStyle(SizeType.AutoSize));
        root.RowStyles.Add(new RowStyle(SizeType.Percent, 100));
        root.RowStyles.Add(new RowStyle(SizeType.AutoSize));

        var topBar = new FlowLayoutPanel { Dock = DockStyle.Fill, AutoSize = true, Margin = new Padding(0, 0, 0, 8) };
        _searchBox = new TextBox { PlaceholderText = "搜索剪贴板历史...", Width = 380 };
        _searchBox.TextChanged += (_, _) => RefreshList();
        var clearBtn = new Button { Text = "清空未置顶", AutoSize = true, Padding = new Padding(8, 2, 8, 2) };
        clearBtn.Click += (_, _) => { _watcher.ClearUnpinned(); RefreshList(); };
        topBar.Controls.Add(_searchBox);
        topBar.Controls.Add(clearBtn);
        root.Controls.Add(topBar);

        _list = new ListView { Dock = DockStyle.Fill, View = View.Details, FullRowSelect = true, GridLines = true };
        _list.Columns.Add("置顶", 48);
        _list.Columns.Add("内容预览", 430);
        _list.Columns.Add("时间", 110);
        _list.DoubleClick += (_, _) => CopySelected();
        root.Controls.Add(_list);

        var footer = new FlowLayoutPanel { Dock = DockStyle.Fill, FlowDirection = FlowDirection.RightToLeft, AutoSize = true, Margin = new Padding(0, 8, 0, 0) };
        var copyBtn = new Button { Text = "复制选中项", AutoSize = true, Padding = new Padding(10, 4, 10, 4) };
        copyBtn.Click += (_, _) => CopySelected();
        var pinBtn = new Button { Text = "置顶 / 取消置顶", AutoSize = true, Padding = new Padding(8, 4, 8, 4) };
        pinBtn.Click += (_, _) => TogglePinSelected();
        var delBtn = new Button { Text = "删除选中项", AutoSize = true, Padding = new Padding(8, 4, 8, 4) };
        delBtn.Click += (_, _) => DeleteSelected();
        footer.Controls.Add(copyBtn);
        footer.Controls.Add(pinBtn);
        footer.Controls.Add(delBtn);
        root.Controls.Add(footer);

        Controls.Add(root);
        _watcher.HistoryChanged += OnWatcherUpdated;
        FormClosed += (_, _) => _watcher.HistoryChanged -= OnWatcherUpdated;
        RefreshList();
    }

    private void OnWatcherUpdated()
    {
        if (InvokeRequired) BeginInvoke(RefreshList);
        else RefreshList();
    }

    private void RefreshList()
    {
        var query = _searchBox.Text.Trim();
        var filtered = string.IsNullOrEmpty(query)
            ? _watcher.Entries
            : _watcher.Entries.Where(e => e.Content.Contains(query, StringComparison.OrdinalIgnoreCase)).ToList();

        _list.BeginUpdate();
        _list.Items.Clear();
        foreach (var entry in filtered)
        {
            var row = new ListViewItem(entry.IsPinned ? "📌" : "") { Tag = entry };
            row.SubItems.Add(entry.PreviewText);
            row.SubItems.Add(entry.Timestamp.ToString("MM-dd HH:mm"));
            _list.Items.Add(row);
        }
        _list.EndUpdate();
    }

    private ClipboardEntry? SelectedEntry() =>
        _list.SelectedItems.Count > 0 ? _list.SelectedItems[0].Tag as ClipboardEntry : null;

    private void CopySelected()
    {
        var e = SelectedEntry();
        if (e == null) return;
        _watcher.CopyEntry(e);
    }

    private void TogglePinSelected()
    {
        var e = SelectedEntry();
        if (e == null) return;
        _watcher.TogglePin(e);
        RefreshList();
    }

    private void DeleteSelected()
    {
        var e = SelectedEntry();
        if (e == null) return;
        _watcher.RemoveEntry(e);
        RefreshList();
    }
}
