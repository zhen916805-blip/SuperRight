using SuperRight.Services;

namespace SuperRight.UI;

public sealed class BatchRenameForm : Form
{
    private List<string> _paths;
    private List<RenameMapping> _lastMappings = [];
    private readonly BatchRenameOptions _opt = new();

    private readonly ComboBox _modeCombo;
    private readonly ComboBox _sortCombo;
    private readonly TextBox _input1;
    private readonly TextBox _input2;
    private readonly Label _label1;
    private readonly Label _label2;
    private readonly NumericUpDown _startNum;
    private readonly NumericUpDown _padNum;
    private readonly CheckBox _optCheck1;
    private readonly CheckBox _optCheck2;
    private readonly CheckBox _extCheck;
    private readonly ListView _previewList;
    private readonly Button _applyBtn;
    private readonly Button _undoBtn;
    private readonly Label _statusLabel;

    public BatchRenameForm(List<string> paths)
    {
        _paths = paths;
        Text = "SuperRight · 批量重命名";
        Size = new Size(700, 560);
        StartPosition = FormStartPosition.CenterScreen;
        Font = new Font("Microsoft YaHei UI", 9.5f);

        var root = new TableLayoutPanel { Dock = DockStyle.Fill, Padding = new Padding(14), RowCount = 5, ColumnCount = 1 };
        root.RowStyles.Add(new RowStyle(SizeType.AutoSize));
        root.RowStyles.Add(new RowStyle(SizeType.AutoSize));
        root.RowStyles.Add(new RowStyle(SizeType.Percent, 100));
        root.RowStyles.Add(new RowStyle(SizeType.AutoSize));
        root.RowStyles.Add(new RowStyle(SizeType.AutoSize));

        // Top bar: Mode + Sort
        var topBar = new FlowLayoutPanel { Dock = DockStyle.Fill, AutoSize = true };
        topBar.Controls.Add(new Label { Text = "重命名模式：", AutoSize = true, Padding = new Padding(0, 6, 0, 0) });
        _modeCombo = new ComboBox { DropDownStyle = ComboBoxStyle.DropDownList, Width = 175 };
        _modeCombo.Items.AddRange(new object[] { "统一命名 + 自动编号", "查找与替换", "添加前缀 / 后缀", "文件名规范化" });
        _modeCombo.SelectedIndex = 0;
        _modeCombo.SelectedIndexChanged += (_, _) => { SyncModeUI(); RefreshPreview(); };
        topBar.Controls.Add(_modeCombo);

        topBar.Controls.Add(new Label { Text = "  排序：", AutoSize = true, Padding = new Padding(8, 6, 0, 0) });
        _sortCombo = new ComboBox { DropDownStyle = ComboBoxStyle.DropDownList, Width = 120 };
        _sortCombo.Items.AddRange(new object[] { "按原文件名", "按修改时间", "按文件大小" });
        _sortCombo.SelectedIndex = 0;
        _sortCombo.SelectedIndexChanged += (_, _) => RefreshPreview();
        topBar.Controls.Add(_sortCombo);

        var addFilesBtn = new Button { Text = "添加更多文件...", AutoSize = true, Margin = new Padding(12, 0, 0, 0) };
        addFilesBtn.Click += (_, _) => AddMoreFiles();
        topBar.Controls.Add(addFilesBtn);
        root.Controls.Add(topBar);

        // Rule inputs
        var ruleBox = new GroupBox { Text = "规则配置", Dock = DockStyle.Fill, AutoSize = true, Padding = new Padding(10) };
        var ruleGrid = new TableLayoutPanel { Dock = DockStyle.Fill, AutoSize = true, ColumnCount = 4, RowCount = 3 };
        ruleGrid.ColumnStyles.Add(new ColumnStyle(SizeType.Absolute, 85));
        ruleGrid.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 50));
        ruleGrid.ColumnStyles.Add(new ColumnStyle(SizeType.Absolute, 85));
        ruleGrid.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 50));

        _label1 = new Label { Text = "名称前缀：", AutoSize = true, Padding = new Padding(0, 5, 0, 0) };
        _input1 = new TextBox { Text = "Figure_", Dock = DockStyle.Fill };
        _input1.TextChanged += (_, _) => RefreshPreview();

        _label2 = new Label { Text = "起始编号：", AutoSize = true, Padding = new Padding(0, 5, 0, 0) };
        _input2 = new TextBox { Dock = DockStyle.Fill, Visible = false };
        _input2.TextChanged += (_, _) => RefreshPreview();

        var numPanel = new FlowLayoutPanel { Dock = DockStyle.Fill, AutoSize = true };
        _startNum = new NumericUpDown { Minimum = 0, Maximum = 99999, Value = 1, Width = 64 };
        _startNum.ValueChanged += (_, _) => RefreshPreview();
        _padNum = new NumericUpDown { Minimum = 1, Maximum = 6, Value = 2, Width = 46 };
        _padNum.ValueChanged += (_, _) => RefreshPreview();
        numPanel.Controls.Add(_startNum);
        numPanel.Controls.Add(new Label { Text = "补零位数:", AutoSize = true, Padding = new Padding(6, 5, 0, 0) });
        numPanel.Controls.Add(_padNum);

        ruleGrid.Controls.Add(_label1, 0, 0);
        ruleGrid.Controls.Add(_input1, 1, 0);
        ruleGrid.Controls.Add(_label2, 2, 0);
        var rightSlot = new Panel { Dock = DockStyle.Fill, Height = 28 };
        rightSlot.Controls.Add(_input2);
        rightSlot.Controls.Add(numPanel);
        ruleGrid.Controls.Add(rightSlot, 3, 0);

        _optCheck1 = new CheckBox { Text = "加今日日期前缀 (yyyyMMdd_)", AutoSize = true };
        _optCheck1.CheckedChanged += (_, _) => RefreshPreview();
        _optCheck2 = new CheckBox { Text = "启用正则表达式", AutoSize = true, Visible = false };
        _optCheck2.CheckedChanged += (_, _) => RefreshPreview();
        _extCheck = new CheckBox { Text = "同时修改扩展名（默认保护扩展名）", AutoSize = true };
        _extCheck.CheckedChanged += (_, _) => RefreshPreview();

        var optsRow = new FlowLayoutPanel { Dock = DockStyle.Fill, AutoSize = true };
        optsRow.Controls.Add(_optCheck1);
        optsRow.Controls.Add(_optCheck2);
        optsRow.Controls.Add(_extCheck);
        ruleGrid.SetColumnSpan(optsRow, 4);
        ruleGrid.Controls.Add(optsRow, 0, 1);

        ruleBox.Controls.Add(ruleGrid);
        root.Controls.Add(ruleBox);

        // Live Preview ListView
        _previewList = new ListView
        {
            Dock = DockStyle.Fill,
            View = View.Details,
            FullRowSelect = true,
            GridLines = true,
        };
        _previewList.Columns.Add("原名称", 260);
        _previewList.Columns.Add("新名称（实时预览）", 260);
        _previewList.Columns.Add("状态", 120);
        root.Controls.Add(_previewList);

        _statusLabel = new Label { AutoSize = true, ForeColor = Color.DimGray, Margin = new Padding(0, 6, 0, 4) };
        root.Controls.Add(_statusLabel);

        // Footer
        var footer = new FlowLayoutPanel { Dock = DockStyle.Fill, FlowDirection = FlowDirection.RightToLeft, AutoSize = true };
        _applyBtn = new Button { Text = "执行重命名", Width = 110, Height = 32 };
        _applyBtn.Click += (_, _) => ApplyRename();
        var closeBtn = new Button { Text = "关闭", Width = 76, Height = 32 };
        closeBtn.Click += (_, _) => Close();
        _undoBtn = new Button { Text = "撤销上次重命名", Width = 120, Height = 32, Enabled = false };
        _undoBtn.Click += (_, _) => UndoRename();
        footer.Controls.Add(_applyBtn);
        footer.Controls.Add(closeBtn);
        footer.Controls.Add(_undoBtn);
        root.Controls.Add(footer);

        Controls.Add(root);
        SyncModeUI();
        RefreshPreview();
    }

    private void SyncModeUI()
    {
        var idx = _modeCombo.SelectedIndex;
        _opt.Mode = (BatchRenameMode)idx;
        _startNum.Parent!.Visible = idx == 0;
        _input2.Visible = idx is 1 or 2;
        _input1.Visible = idx != 3;
        _label1.Visible = idx != 3;
        _label2.Visible = idx != 3;

        switch (idx)
        {
            case 0:
                _label1.Text = "名称前缀：";
                _label2.Text = "起始编号：";
                _optCheck1.Text = "加今日日期前缀 (yyyyMMdd_)";
                _optCheck1.Visible = true;
                _optCheck2.Visible = false;
                break;
            case 1:
                _label1.Text = "查找内容：";
                _label2.Text = "替换为：";
                _optCheck1.Text = "区分大小写";
                _optCheck1.Visible = true;
                _optCheck2.Text = "启用正则表达式";
                _optCheck2.Visible = true;
                break;
            case 2:
                _label1.Text = "添加前缀：";
                _label2.Text = "添加后缀：";
                _optCheck1.Visible = false;
                _optCheck2.Visible = false;
                break;
            case 3:
                _optCheck1.Text = "空格转为下划线 _";
                _optCheck1.Checked = true;
                _optCheck1.Visible = true;
                _optCheck2.Text = "全部转为小写";
                _optCheck2.Checked = false;
                _optCheck2.Visible = true;
                break;
        }
    }

    private List<RenamePreviewItem> BuildPreview()
    {
        _opt.SortOrder = (BatchSortOrder)_sortCombo.SelectedIndex;
        _opt.IncludeExtension = _extCheck.Checked;
        switch (_opt.Mode)
        {
            case BatchRenameMode.Numbering:
                _opt.BasePattern = _input1.Text;
                _opt.StartIndex = (int)_startNum.Value;
                _opt.ZeroPadDigits = (int)_padNum.Value;
                _opt.InsertDatePrefix = _optCheck1.Checked;
                break;
            case BatchRenameMode.Replace:
                _opt.FindText = _input1.Text;
                _opt.ReplaceText = _input2.Text;
                _opt.CaseSensitive = _optCheck1.Checked;
                _opt.UseRegex = _optCheck2.Checked;
                break;
            case BatchRenameMode.Affix:
                _opt.PrefixText = _input1.Text;
                _opt.SuffixText = _input2.Text;
                break;
            case BatchRenameMode.Normalize:
                _opt.SpaceReplace = _optCheck1.Checked ? SpaceMode.Underscore : SpaceMode.Keep;
                _opt.CaseTransform = _optCheck2.Checked ? CaseMode.Lower : CaseMode.Keep;
                break;
        }
        return BatchRenamer.Preview(_paths, _opt);
    }

    private void RefreshPreview()
    {
        var items = BuildPreview();
        _previewList.BeginUpdate();
        _previewList.Items.Clear();
        bool hasConflict = false;
        int changed = 0;
        foreach (var item in items)
        {
            var row = new ListViewItem(item.OriginalName);
            row.SubItems.Add(item.ProposedName);
            if (item.Error != null)
            {
                row.SubItems.Add(item.Error);
                row.ForeColor = Color.Firebrick;
                hasConflict = true;
            }
            else if (item.HasChanged)
            {
                row.SubItems.Add("待更改");
                row.ForeColor = Color.RoyalBlue;
                changed++;
            }
            else
            {
                row.SubItems.Add("无变化");
                row.ForeColor = Color.Gray;
            }
            _previewList.Items.Add(row);
        }
        _previewList.EndUpdate();

        _applyBtn.Enabled = !hasConflict && changed > 0;
        _applyBtn.Text = $"执行重命名 ({changed})";
        _statusLabel.Text = hasConflict ? "存在重名或非法字符，请调整规则后再执行。" : $"共 {items.Count} 项，预计重命名 {changed} 项。";
        _statusLabel.ForeColor = hasConflict ? Color.Firebrick : Color.DimGray;
    }

    private void AddMoreFiles()
    {
        using var dlg = new OpenFileDialog { Multiselect = true, Title = "选择要批量重命名的文件" };
        if (dlg.ShowDialog() == DialogResult.OK)
        {
            var set = new HashSet<string>(_paths, StringComparer.OrdinalIgnoreCase);
            foreach (var f in dlg.FileNames)
                if (set.Add(f)) _paths.Add(f);
            RefreshPreview();
        }
    }

    private void ApplyRename()
    {
        var items = BuildPreview();
        var (mappings, err) = BatchRenamer.Execute(items);
        if (err != null)
        {
            MessageBox.Show(err, "SuperRight", MessageBoxButtons.OK, MessageBoxIcon.Warning);
            return;
        }
        _lastMappings = mappings;
        var dict = mappings.ToDictionary(m => m.FromPath, m => m.ToPath, StringComparer.OrdinalIgnoreCase);
        _paths = _paths.Select(p => dict.TryGetValue(p, out var next) ? next : p).ToList();
        _undoBtn.Enabled = _lastMappings.Count > 0;
        RefreshPreview();
        _statusLabel.Text = $"已成功重命名 {mappings.Count} 项（可随时点击「撤销上次重命名」恢复）。";
        _statusLabel.ForeColor = Color.ForestGreen;
    }

    private void UndoRename()
    {
        var err = BatchRenamer.Undo(_lastMappings);
        if (err != null)
        {
            MessageBox.Show(err, "SuperRight", MessageBoxButtons.OK, MessageBoxIcon.Warning);
            return;
        }
        var rev = _lastMappings.ToDictionary(m => m.ToPath, m => m.FromPath, StringComparer.OrdinalIgnoreCase);
        _paths = _paths.Select(p => rev.TryGetValue(p, out var orig) ? orig : p).ToList();
        _lastMappings = [];
        _undoBtn.Enabled = false;
        RefreshPreview();
        _statusLabel.Text = "已撤销，全部恢复为原文件名。";
        _statusLabel.ForeColor = Color.ForestGreen;
    }
}
