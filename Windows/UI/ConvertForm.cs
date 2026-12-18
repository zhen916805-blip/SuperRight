using System.Diagnostics;
using SuperRight.Services;

namespace SuperRight.UI;

public sealed class ConvertForm : Form
{
    private readonly List<string> _sourcePaths;
    private readonly ComboBox _formatCombo;
    private readonly NumericUpDown _dpiInput;
    private readonly TrackBar _qualityBar;
    private readonly Label _qualityLabel;
    private readonly CheckBox _lzwCheck;
    private readonly NumericUpDown _scaleInput;

    public ConvertForm(List<string> sourcePaths)
    {
        _sourcePaths = sourcePaths;
        Text = "SuperRight · 专业格式转换 (DPI / 清晰度)";
        Size = new Size(460, 360);
        StartPosition = FormStartPosition.CenterScreen;
        FormBorderStyle = FormBorderStyle.FixedDialog;
        MaximizeBox = false;
        Font = new Font("Microsoft YaHei UI", 9.5f);

        var root = new TableLayoutPanel
        {
            Dock = DockStyle.Fill,
            Padding = new Padding(18),
            ColumnCount = 2,
            RowCount = 7,
        };
        root.ColumnStyles.Add(new ColumnStyle(SizeType.Absolute, 120));
        root.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 100));

        var fileSummary = new Label
        {
            Text = sourcePaths.Count == 1
                ? $"已选文件：{Path.GetFileName(sourcePaths[0])}"
                : $"已选 {sourcePaths.Count} 个文件",
            AutoSize = true,
            ForeColor = Color.DimGray,
            Margin = new Padding(0, 0, 0, 10),
        };
        root.SetColumnSpan(fileSummary, 2);
        root.Controls.Add(fileSummary, 0, 0);

        root.Controls.Add(new Label { Text = "目标格式：", AutoSize = true, Padding = new Padding(0, 5, 0, 0) }, 0, 1);
        _formatCombo = new ComboBox { DropDownStyle = ComboBoxStyle.DropDownList, Dock = DockStyle.Fill };
        _formatCombo.Items.AddRange(new object[]
        {
            "PNG (无损高清)",
            "TIFF (科研/印刷级)",
            "JPG (高兼容压缩)",
            "PDF (文档/图片转PDF)",
            "Word (.docx · 需本机 Word/WPS)"
        });
        var firstExt = Path.GetExtension(sourcePaths.FirstOrDefault() ?? "").ToLowerInvariant();
        _formatCombo.SelectedIndex = firstExt switch
        {
            ".docx" or ".doc" or ".rtf" => 3,
            ".pdf" => 4,
            ".png" => 1,
            _ => 0
        };
        root.Controls.Add(_formatCombo, 1, 1);

        root.Controls.Add(new Label { Text = "分辨率 (DPI)：", AutoSize = true, Padding = new Padding(0, 5, 0, 0) }, 0, 2);
        var dpiPanel = new FlowLayoutPanel { Dock = DockStyle.Fill, AutoSize = true };
        _dpiInput = new NumericUpDown { Minimum = 72, Maximum = 2400, Value = 300, Width = 76 };
        foreach (int preset in new[] { 72, 150, 300, 600 })
        {
            var b = new Button { Text = preset.ToString(), Width = 46, Height = 25 };
            b.Click += (_, _) => _dpiInput.Value = preset;
            dpiPanel.Controls.Add(b);
        }
        dpiPanel.Controls.Add(_dpiInput);
        root.Controls.Add(dpiPanel, 1, 2);

        root.Controls.Add(new Label { Text = "清晰度 (JPG)：", AutoSize = true, Padding = new Padding(0, 6, 0, 0) }, 0, 3);
        var qPanel = new FlowLayoutPanel { Dock = DockStyle.Fill, AutoSize = true };
        _qualityBar = new TrackBar { Minimum = 60, Maximum = 100, Value = 95, TickFrequency = 5, Width = 210 };
        _qualityLabel = new Label { Text = "95%", AutoSize = true, Padding = new Padding(4, 6, 0, 0) };
        _qualityBar.ValueChanged += (_, _) => _qualityLabel.Text = $"{_qualityBar.Value}%";
        qPanel.Controls.Add(_qualityBar);
        qPanel.Controls.Add(_qualityLabel);
        root.Controls.Add(qPanel, 1, 3);

        root.Controls.Add(new Label { Text = "像素缩放 (%)：", AutoSize = true, Padding = new Padding(0, 5, 0, 0) }, 0, 4);
        _scaleInput = new NumericUpDown { Minimum = 25, Maximum = 200, Increment = 25, Value = 100, Width = 80 };
        root.Controls.Add(_scaleInput, 1, 4);

        _lzwCheck = new CheckBox { Text = "TIFF 使用 LZW 无损压缩（推荐）", Checked = true, AutoSize = true, Margin = new Padding(0, 6, 0, 8) };
        root.SetColumnSpan(_lzwCheck, 2);
        root.Controls.Add(_lzwCheck, 0, 5);

        var btnPanel = new FlowLayoutPanel { Dock = DockStyle.Fill, FlowDirection = FlowDirection.RightToLeft, AutoSize = true };
        var goBtn = new Button { Text = "开始转换", Width = 96, Height = 32 };
        var cancelBtn = new Button { Text = "取消", Width = 76, Height = 32 };
        cancelBtn.Click += (_, _) => Close();
        goBtn.Click += (_, _) => RunConvert();
        btnPanel.Controls.Add(goBtn);
        btnPanel.Controls.Add(cancelBtn);
        root.SetColumnSpan(btnPanel, 2);
        root.Controls.Add(btnPanel, 0, 6);

        Controls.Add(root);
    }

    private void RunConvert()
    {
        var fmt = _formatCombo.SelectedIndex switch
        {
            0 => WinConvertFormat.PNG,
            1 => WinConvertFormat.TIFF,
            2 => WinConvertFormat.JPG,
            3 => WinConvertFormat.PDF,
            _ => WinConvertFormat.DOCX
        };
        var opt = new WinConvertOptions
        {
            Format = fmt,
            Dpi = (float)_dpiInput.Value,
            Quality = _qualityBar.Value,
            TiffLzw = _lzwCheck.Checked,
            ScalePercent = (int)_scaleInput.Value,
        };

        var (outputs, err) = FormatConverter.ConvertFiles(_sourcePaths, opt);
        if (outputs.Count > 0)
        {
            try { Process.Start("explorer.exe", $"/select,\"{outputs[0]}\""); } catch { }
            Close();
        }
        else
        {
            MessageBox.Show(err ?? "转换失败", "SuperRight", MessageBoxButtons.OK, MessageBoxIcon.Warning);
        }
    }
}
