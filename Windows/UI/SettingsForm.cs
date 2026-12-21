using SuperRight.Models;
using SuperRight.Services;

namespace SuperRight.UI;

public sealed class SettingsForm : Form
{
    private readonly SuperRightConfig _config;
    private readonly Label _statusLabel;

    public SettingsForm()
    {
        _config = ConfigStore.Load();
        Text = "SuperRight · Windows 设置";
        Size = new Size(660, 410);
        StartPosition = FormStartPosition.CenterScreen;
        FormBorderStyle = FormBorderStyle.FixedDialog;
        MaximizeBox = false;
        Font = new Font("Microsoft YaHei UI", 9.5f);

        var layout = new TableLayoutPanel
        {
            Dock = DockStyle.Fill,
            Padding = new Padding(18),
            RowCount = 5,
            ColumnCount = 1,
        };
        layout.RowStyles.Add(new RowStyle(SizeType.AutoSize));
        layout.RowStyles.Add(new RowStyle(SizeType.AutoSize));
        layout.RowStyles.Add(new RowStyle(SizeType.Percent, 100));
        layout.RowStyles.Add(new RowStyle(SizeType.AutoSize));
        layout.RowStyles.Add(new RowStyle(SizeType.AutoSize));

        var title = new Label
        {
            Text = "SuperRight for Windows (v1.4.2)",
            Font = new Font("Microsoft YaHei UI", 13f, FontStyle.Bold),
            AutoSize = true,
            Margin = new Padding(0, 0, 0, 6),
        };
        layout.Controls.Add(title);

        var statusPanel = new FlowLayoutPanel
        {
            Dock = DockStyle.Fill,
            AutoSize = true,
            FlowDirection = FlowDirection.LeftToRight,
            WrapContents = false,
            Margin = new Padding(0, 6, 0, 12),
        };

        _statusLabel = new Label
        {
            AutoSize = true,
            Padding = new Padding(0, 6, 12, 0),
        };
        var installBtn = new Button { Text = "一键安装/刷新右键菜单", AutoSize = true, Padding = new Padding(8, 3, 8, 3) };
        installBtn.Click += (_, _) =>
        {
            RegistryMenuInstaller.Install(_config);
            RefreshStatus();
            MessageBox.Show("已注册 SuperRight 右键菜单！\nWindows 11 用户如在二级菜单中看到，可按 Shift + 右键快速展开经典菜单。", "SuperRight", MessageBoxButtons.OK, MessageBoxIcon.Information);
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
                next
                    ? "已开启 Windows 11 经典一级右键菜单！请重启资源管理器（或注销重登）后生效，右键文件即可直接看到 SuperRight。"
                    : "已恢复 Windows 11 默认右键菜单（重启资源管理器后生效）。",
                "SuperRight",
                MessageBoxButtons.OK,
                MessageBoxIcon.Information
            );
        };

        statusPanel.Controls.Add(_statusLabel);
        statusPanel.Controls.Add(installBtn);
        statusPanel.Controls.Add(uninstallBtn);
        statusPanel.Controls.Add(win11Btn);
        layout.Controls.Add(statusPanel);

        var infoBox = new GroupBox { Text = "已内置功能（零后台高占用 · 免管理员权限）", Dock = DockStyle.Fill, Padding = new Padding(12) };
        var infoLabel = new Label
        {
            Dock = DockStyle.Fill,
            Text =
                "• 右键新建文件：TXT、Markdown、JSON、Word、Excel、PPT、PowerShell、Python\n" +
                "• 复制绝对路径 / 复制文件名\n" +
                "• 快捷打开：Windows 终端 / PowerShell、VS Code、Cursor\n" +
                "• 批量重命名：4 种模式（编号/替换/前后缀/规范化）+ 实时预览 + 一键撤销\n" +
                "• 专业格式转换：PNG / TIFF (LZW) / JPG / PDF（自定义 DPI 与清晰度）及 Word ↔ PDF\n" +
                "• 干净压缩 ZIP（自动排除系统垃圾文件）与图片一键瘦身（压小体积）\n" +
                "• 实用工具：彻底删除、隐藏/显示文件、计算 MD5/SHA256 哈希值\n" +
                "• 剪贴板历史：Win32 事件驱动监听（0.0% 空闲 CPU），托盘一键回溯最近 50 条"
        };
        infoBox.Controls.Add(infoLabel);
        layout.Controls.Add(infoBox);

        var cbToggle = new CheckBox
        {
            Text = "启用轻量剪贴板历史记录（事件驱动，不占 CPU）",
            Checked = _config.ClipboardHistoryEnabled,
            AutoSize = true,
            Margin = new Padding(0, 10, 0, 8),
        };
        cbToggle.CheckedChanged += (_, _) =>
        {
            _config.ClipboardHistoryEnabled = cbToggle.Checked;
            ConfigStore.Save(_config);
        };
        layout.Controls.Add(cbToggle);

        var footerPanel = new FlowLayoutPanel { Dock = DockStyle.Fill, FlowDirection = FlowDirection.RightToLeft, AutoSize = true };
        var closeBtn = new Button { Text = "关闭（保持托盘运行）", AutoSize = true, Padding = new Padding(12, 4, 12, 4) };
        closeBtn.Click += (_, _) => Close();
        var openConvBtn = new Button { Text = "打开格式转换 (PDF/图片/Word)...", AutoSize = true, Padding = new Padding(10, 4, 10, 4) };
        openConvBtn.Click += (_, _) =>
        {
            using var form = new ConvertForm([]);
            form.ShowDialog(this);
        };
        footerPanel.Controls.Add(closeBtn);
        footerPanel.Controls.Add(openConvBtn);
        layout.Controls.Add(footerPanel);

        Controls.Add(layout);
        RefreshStatus();
    }

    private void RefreshStatus()
    {
        bool installed = RegistryMenuInstaller.IsInstalled();
        _statusLabel.Text = installed ? "● 右键菜单状态：已启用" : "○ 右键菜单状态：未安装";
        _statusLabel.ForeColor = installed ? Color.ForestGreen : Color.DarkOrange;
    }
}
