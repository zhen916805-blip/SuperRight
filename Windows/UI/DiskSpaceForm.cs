using System.Diagnostics;
using SuperRight.Services;

namespace SuperRight.UI;

public sealed class DiskSpaceForm : Form
{
    private readonly string _folderPath;
    private readonly CancellationTokenSource _cts = new();
    private readonly Label _summaryLabel;
    private readonly ListView _fileList;
    private readonly ListView _dirList;

    public DiskSpaceForm(string folderPath)
    {
        _folderPath = folderPath;
        Text = "SuperRight · 文件夹大文件透视";
        Size = new Size(660, 500);
        StartPosition = FormStartPosition.CenterScreen;
        Font = new Font("Microsoft YaHei UI", 9.5f);

        var root = new TableLayoutPanel { Dock = DockStyle.Fill, Padding = new Padding(14), RowCount = 3, ColumnCount = 1 };
        root.RowStyles.Add(new RowStyle(SizeType.AutoSize));
        root.RowStyles.Add(new RowStyle(SizeType.Percent, 100));
        root.RowStyles.Add(new RowStyle(SizeType.AutoSize));

        _summaryLabel = new Label
        {
            Text = $"正在扫描：{folderPath} ...",
            AutoSize = true,
            ForeColor = Color.DimGray,
            Margin = new Padding(0, 0, 0, 8),
        };
        root.Controls.Add(_summaryLabel);

        var tabs = new TabControl { Dock = DockStyle.Fill };
        var p1 = new TabPage("最大文件 Top 15");
        _fileList = CreateListView();
        p1.Controls.Add(_fileList);

        var p2 = new TabPage("最大子文件夹 Top 15");
        _dirList = CreateListView();
        p2.Controls.Add(_dirList);

        tabs.TabPages.Add(p1);
        tabs.TabPages.Add(p2);
        root.Controls.Add(tabs);

        var footer = new FlowLayoutPanel { Dock = DockStyle.Fill, FlowDirection = FlowDirection.RightToLeft, AutoSize = true, Margin = new Padding(0, 8, 0, 0) };
        var closeBtn = new Button { Text = "关闭", AutoSize = true, Padding = new Padding(10, 4, 10, 4) };
        closeBtn.Click += (_, _) => Close();
        var locateBtn = new Button { Text = "在资源管理器中定位选中项", AutoSize = true, Padding = new Padding(10, 4, 10, 4) };
        locateBtn.Click += (_, _) => LocateSelected(tabs.SelectedIndex == 0 ? _fileList : _dirList);
        footer.Controls.Add(closeBtn);
        footer.Controls.Add(locateBtn);
        root.Controls.Add(footer);

        Controls.Add(root);
        FormClosed += (_, _) => _cts.Cancel();
        Shown += async (_, _) => await RunScanAsync();
    }

    private ListView CreateListView()
    {
        var lv = new ListView { Dock = DockStyle.Fill, View = View.Details, FullRowSelect = true, GridLines = true };
        lv.Columns.Add("名称", 220);
        lv.Columns.Add("大小", 100);
        lv.Columns.Add("相对路径", 280);
        lv.DoubleClick += (_, _) => LocateSelected(lv);
        return lv;
    }

    private async Task RunScanAsync()
    {
        var report = await Task.Run(() => OcrAndDiskTools.ScanFolder(_folderPath, 15, _cts.Token));
        if (_cts.IsCancellationRequested || IsDisposed) return;

        _summaryLabel.Text = $"目录：{_folderPath}  |  总计：{OcrAndDiskTools.FormatBytes(report.TotalBytes)}（共 {report.TotalFiles} 个文件）";
        _summaryLabel.ForeColor = Color.FromArgb(0, 103, 192);

        Populate(_fileList, report.TopFiles);
        Populate(_dirList, report.TopSubfolders);
    }

    private static void Populate(ListView lv, List<DiskEntryItem> items)
    {
        lv.BeginUpdate();
        lv.Items.Clear();
        foreach (var item in items)
        {
            var row = new ListViewItem(item.Name) { Tag = item.FullPath };
            row.SubItems.Add(OcrAndDiskTools.FormatBytes(item.SizeBytes));
            row.SubItems.Add(item.RelativePath);
            lv.Items.Add(row);
        }
        lv.EndUpdate();
    }

    private static void LocateSelected(ListView lv)
    {
        if (lv.SelectedItems.Count == 0) return;
        if (lv.SelectedItems[0].Tag is string path)
        {
            try { Process.Start("explorer.exe", $"/select,\"{path}\""); } catch { }
        }
    }
}
