using System.Diagnostics;
using SuperRight.Services;

namespace SuperRight.UI;

public sealed class ImageCompressForm : Form
{
    private readonly List<string> _paths;
    private readonly ComboBox _dimCombo;
    private readonly TrackBar _qualityBar;
    private readonly Label _qualityLabel;
    private readonly CheckBox _pngToJpgCheck;

    public ImageCompressForm(List<string> paths)
    {
        _paths = paths;
        Text = "SuperRight · 图片一键瘦身";
        Size = new Size(440, 310);
        StartPosition = FormStartPosition.CenterScreen;
        FormBorderStyle = FormBorderStyle.FixedDialog;
        MaximizeBox = false;
        Font = new Font("Microsoft YaHei UI", 9.5f);

        _dimCombo = new ComboBox { DropDownStyle = ComboBoxStyle.DropDownList, Dock = DockStyle.Fill };
        _dimCombo.Items.AddRange(new object[] { "保持原尺寸", "2560 px (2K)", "1920 px (推荐)", "1280 px (轻量)", "800 px (极小)" });
        _dimCombo.SelectedIndex = 2;

        _qualityBar = new TrackBar { Minimum = 50, Maximum = 95, Value = 80, TickFrequency = 5, Width = 200 };
        _qualityLabel = new Label { Text = "80%", AutoSize = true, Padding = new Padding(4, 6, 0, 0) };
        _qualityBar.ValueChanged += (_, _) => _qualityLabel.Text = $"{_qualityBar.Value}%";

        _pngToJpgCheck = new CheckBox { Text = "将 PNG 转为 JPG 以大幅减小体积", Checked = true, AutoSize = true, Margin = new Padding(0, 8, 0, 10) };

        var root = new TableLayoutPanel { Dock = DockStyle.Fill, Padding = new Padding(16), ColumnCount = 2, RowCount = 6 };
        root.ColumnStyles.Add(new ColumnStyle(SizeType.Absolute, 115));
        root.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 100));

        var presetBar = new FlowLayoutPanel { Dock = DockStyle.Fill, AutoSize = true };
        var p1 = new Button { Text = "微信/PPT (1920px·80%)", AutoSize = true };
        p1.Click += (_, _) => { _dimCombo.SelectedIndex = 2; _qualityBar.Value = 80; _pngToJpgCheck.Checked = true; };
        var p2 = new Button { Text = "轻量网页 (1280px·75%)", AutoSize = true };
        p2.Click += (_, _) => { _dimCombo.SelectedIndex = 3; _qualityBar.Value = 75; _pngToJpgCheck.Checked = true; };
        presetBar.Controls.Add(p1);
        presetBar.Controls.Add(p2);
        root.SetColumnSpan(presetBar, 2);
        root.Controls.Add(presetBar, 0, 0);

        root.Controls.Add(new Label { Text = "最大边长：", AutoSize = true, Padding = new Padding(0, 6, 0, 0) }, 0, 1);
        root.Controls.Add(_dimCombo, 1, 1);

        root.Controls.Add(new Label { Text = "压缩质量：", AutoSize = true, Padding = new Padding(0, 6, 0, 0) }, 0, 2);
        var qPanel = new FlowLayoutPanel { Dock = DockStyle.Fill, AutoSize = true };
        qPanel.Controls.Add(_qualityBar);
        qPanel.Controls.Add(_qualityLabel);
        root.Controls.Add(qPanel, 1, 2);

        root.SetColumnSpan(_pngToJpgCheck, 2);
        root.Controls.Add(_pngToJpgCheck, 0, 3);

        var btnPanel = new FlowLayoutPanel { Dock = DockStyle.Fill, FlowDirection = FlowDirection.RightToLeft, AutoSize = true };
        var goBtn = new Button { Text = "开始瘦身", Width = 96, Height = 32 };
        var cancelBtn = new Button { Text = "取消", Width = 76, Height = 32 };
        cancelBtn.Click += (_, _) => Close();
        goBtn.Click += (_, _) => RunCompress();
        btnPanel.Controls.Add(goBtn);
        btnPanel.Controls.Add(cancelBtn);
        root.SetColumnSpan(btnPanel, 2);
        root.Controls.Add(btnPanel, 0, 5);

        Controls.Add(root);
    }

    private void RunCompress()
    {
        int[] dims = [0, 2560, 1920, 1280, 800];
        int maxDim = dims[Math.Clamp(_dimCombo.SelectedIndex, 0, dims.Length - 1)];
        var (outputs, origBytes, outBytes) = FormatConverter.CompressImages(_paths, maxDim, _qualityBar.Value, _pngToJpgCheck.Checked);
        if (outputs.Count > 0)
        {
            long saved = Math.Max(0, origBytes - outBytes);
            int pct = origBytes > 0 ? (int)(saved * 100 / origBytes) : 0;
            try { Process.Start("explorer.exe", $"/select,\"{outputs[0]}\""); } catch { }
            MessageBox.Show($"图片瘦身完成！\n体积：{origBytes / 1024} KB → {outBytes / 1024} KB（节省 {pct}%）", "SuperRight", MessageBoxButtons.OK, MessageBoxIcon.Information);
            Close();
        }
        else
        {
            MessageBox.Show("未选中可压缩的图片文件。", "SuperRight", MessageBoxButtons.OK, MessageBoxIcon.Warning);
        }
    }
}
