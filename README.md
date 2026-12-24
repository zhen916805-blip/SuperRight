<p align="center">
  <img src="Resources/AppIconSource.png" width="128" height="128" alt="SuperRight 图标" />
</p>

<h1 align="center">SuperRight</h1>

<p align="center">
  极简轻量化的原生跨平台（macOS + Windows）右键增强工具 · 批量重命名 · 专业格式转换 · 剪贴板历史<br/>
  macOS 原生 Swift / SwiftUI · Windows 原生 .NET 8 单文件 EXE · 零 Electron、零后台高占用
</p>

<p align="center">
  <a href="https://github.com/zhen916805-blip/SuperRight/releases">
    <img src="https://img.shields.io/github/v/release/zhen916805-blip/SuperRight?label=Download&color=2F80ED" alt="Latest Release" />
  </a>
  <img src="https://img.shields.io/badge/macOS-14.0%2B-black?logo=apple" alt="macOS 14+" />
  <img src="https://img.shields.io/badge/Windows-10%20%2F%2011-0078D6?logo=windows" alt="Windows 10/11" />
</p>

---

## 核心功能（v1.6.0）

- **批量重命名（实时预览 + 一键撤销）**：
  - 4 种核心模式：**统一命名 + 自动编号**（支持起始编号、补零位数、日期前缀、排序依据）、**查找与替换**（支持大小写/正则）、**添加前缀 / 后缀**、**文件名规范化**（空格转 `_`/`-`、大小写转换）
  - 默认保护文件扩展名、实时重名冲突与非法字符拦截、循环改名安全中转、支持一键撤销本次操作
- **专业格式转换（自定义 DPI / 清晰度）**：基于 macOS 原生 `CoreGraphics + ImageIO + PDFKit` 实现零依赖高清转换：
  - 支持 **Word (`.docx`/`.doc`/`.rtf`) ↔ PDF** 双向互转，以及 **PNG / TIFF / JPG / HEIC / PDF / ICNS** 互转
  - 支持精确选择 **DPI（72 / 150 / 300 / 600 或自定义）**、**清晰度质量滑块（60%–100%）**、**TIFF LZW 无损压缩** 与 **像素缩放**
  - 支持多张图片一键合并为多页 PDF，以及多页 PDF 按指定 DPI 导出高清 PNG / 多页 TIFF
- **离线图片文字识别（OCR）**：右键任意图片/截图离线提取中英文文字并自动复制到剪贴板（macOS 原生 Apple Vision / Windows 原生 WinRT OCR，零外部依赖）。
- **文件夹大文件透视**：右键任意文件夹快速排行 Top 15 最大文件与子文件夹，支持一键在访达/资源管理器中定位，关闭窗口即释放内存。
- **干净压缩 ZIP（跨平台无垃圾）**：自动剔除 `.DS_Store`、`__MACOSX`、`Thumbs.db`、`._*` 系统垃圾文件，macOS 端支持密码加密压缩。
- **图片一键瘦身**：内置「微信/PPT (1920px·80%)」「轻量网页 (1280px·75%)」「原尺寸轻压」预设，按最大边长 + 质量批量压小图片体积（保留原图不覆盖）。
- **右键新建文件**：支持 TXT、Markdown、JSON、Word/Excel/PPT、Shell、Python 等常见格式，支持导入自定义模板。
- **复制绝对路径 / 文件名**：一键复制单选或多选文件/文件夹的完整绝对路径与文件名，全面支持外置磁盘目录。
- **文件剪切与粘贴 / 常用目录管理**：补齐右键剪切粘贴，支持一键「发送到」「复制到」及「常用目录直达」。
- **快捷打开工具**：自动检测已安装的终端（Terminal、iTerm2）与编辑器（VS Code、Cursor、Sublime Text 等），展示真实应用图标。
- **实用工具箱**：彻底删除（带确认）、隐藏/显示文件、文件哈希值计算（MD5 / SHA1 / SHA256 / SHA512）、自定义文件夹图标。
- **剪贴板历史记录**：轻量记录最近 50 条复制文本，支持顶部菜单栏快速回溯、搜索与置顶收藏。
- **彩色高清右键菜单图标**：深色/浅色模式均清晰鲜艳，内存缓存零额外开销。

## 安装方式

### macOS 版
1. 前往 [Releases](https://github.com/zhen916805-blip/SuperRight/releases) 下载 `SuperRight.dmg`。
2. 双击打开并将 `SuperRight.app` 拖入 `Applications`。
3. 首次打开 **SuperRight**，在 **系统设置 → 通用 → 登录项与扩展 → 访达扩展** 中勾选 **SuperRight 访达扩展** 即可使用。

> 如从网络下载首次打开遇到“无法验证开发者”提示，可在终端执行一次：
> ```bash
> xattr -cr /Applications/SuperRight.app
> ```

### Windows 版（Windows 10 / 11 · 免安装绿色单文件）
1. 前往 [Releases](https://github.com/zhen916805-blip/SuperRight/releases) 下载 `SuperRight-Windows-x64.zip` 并解压得到 `SuperRight.exe`。
2. 双击运行 `SuperRight.exe`，点击「**一键安装/刷新右键菜单**」（写入当前用户注册表 `HKCU`，无需管理员权限）。
3. 平时最小化在右下角托盘静默运行（Win32 事件驱动剪贴板监听，**0.0% 空闲 CPU**）；Windows 11 如在二级菜单中看到，按 `Shift + 右键` 可直接展开经典菜单。

## 本地自行编译

只需系统自带 Apple Command Line Tools（无需完整 Xcode）：

```bash
chmod +x build.sh
./build.sh run
```
