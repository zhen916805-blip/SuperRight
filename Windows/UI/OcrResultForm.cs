using SuperRight.Services;

namespace SuperRight.UI;

public sealed class OcrResultForm : Form
{
    private readonly string _imagePath;
    private readonly TextBox _textBox;
    private readonly Label _statusLabel;

    public OcrResultForm(string imagePath)
    {
        _imagePath = imagePath;
        Text = "SuperRight · 离线图片文字识别 (OCR)";
        Size = new Size(560, 420);
        StartPosition = FormStartPosition.CenterScreen;
        Font = new Font("Microsoft YaHei UI", 9.5f);

        var root = new TableLayoutPanel { Dock = DockStyle.Fill, Padding = new Padding(14), RowCount = 3, ColumnCount = 1 };
        root.RowStyles.Add(new RowStyle(SizeType.AutoSize));
        root.RowStyles.Add(new RowStyle(SizeType.Percent, 100));
        root.RowStyles.Add(new RowStyle(SizeType.AutoSize));

        _statusLabel = new Label
        {
            Text = $"正在本地识别：{Path.GetFileName(imagePath)}...",
            AutoSize = true,
            ForeColor = Color.DimGray,
            Margin = new Padding(0, 0, 0, 8),
        };
        root.Controls.Add(_statusLabel);

        _textBox = new TextBox
        {
            Dock = DockStyle.Fill,
            Multiline = true,
            ScrollBars = ScrollBars.Vertical,
            Font = new Font("Microsoft YaHei UI", 10f),
        };
        root.Controls.Add(_textBox);

        var footer = new FlowLayoutPanel { Dock = DockStyle.Fill, FlowDirection = FlowDirection.RightToLeft, AutoSize = true, Margin = new Padding(0, 8, 0, 0) };
        var copyBtn = new Button { Text = "复制全部文字", AutoSize = true, Padding = new Padding(10, 4, 10, 4) };
        copyBtn.Click += (_, _) =>
        {
            if (!string.IsNullOrEmpty(_textBox.Text))
            {
                Clipboard.SetText(_textBox.Text);
                _statusLabel.Text = "✓ 已复制识别结果到剪贴板";
                _statusLabel.ForeColor = Color.ForestGreen;
            }
        };
        var closeBtn = new Button { Text = "关闭", AutoSize = true, Padding = new Padding(10, 4, 10, 4) };
        closeBtn.Click += (_, _) => Close();
        footer.Controls.Add(closeBtn);
        footer.Controls.Add(copyBtn);
        root.Controls.Add(footer);

        Controls.Add(root);
        Shown += async (_, _) => await RunOcrAsync();
    }

    private async Task RunOcrAsync()
    {
        try
        {
            var text = await OcrAndDiskTools.RecognizeTextAsync(_imagePath);
            if (string.IsNullOrWhiteSpace(text))
            {
                _statusLabel.Text = "未在图片中检测到可识别文字。";
                _statusLabel.ForeColor = Color.DarkOrange;
            }
            else
            {
                _textBox.Text = text;
                Clipboard.SetText(text);
                _statusLabel.Text = $"✓ 识别完成（已自动复制到剪贴板）· {Path.GetFileName(_imagePath)}";
                _statusLabel.ForeColor = Color.ForestGreen;
            }
        }
        catch (Exception ex)
        {
            _statusLabel.Text = $"识别失败：{ex.Message}";
            _statusLabel.ForeColor = Color.Firebrick;
        }
    }
}
