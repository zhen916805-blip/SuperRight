import AppKit
import SwiftUI

struct ConvertSheetView: View {
    let sourceURLs: [URL]
    let onClose: () -> Void

    @State private var targetFormat: TargetConvertFormat
    @State private var dpiPreset: Int = 300
    @State private var customDPIText: String = "300"
    @State private var quality: Double = 0.95
    @State private var tiffLZW: Bool = true
    @State private var mergeMultiPage: Bool = true
    @State private var scalePercent: Double = 100
    @State private var isConverting: Bool = false
    @State private var statusMessage: String?

    private let dpiPresets = [72, 150, 300, 600]

    init(sourceURLs: [URL], onClose: @escaping () -> Void) {
        self.sourceURLs = sourceURLs
        self.onClose = onClose

        // Smart default target format based on first input file
        let firstExt = sourceURLs.first?.pathExtension.lowercased() ?? ""
        if firstExt == "pdf" {
            _targetFormat = State(initialValue: .png)
        } else if ["docx", "doc", "rtf", "html", "htm", "txt"].contains(firstExt) {
            _targetFormat = State(initialValue: .pdf)
        } else if firstExt == "png" {
            _targetFormat = State(initialValue: .tiff)
        } else {
            _targetFormat = State(initialValue: .png)
        }
    }

    private var hasPDFInput: Bool {
        sourceURLs.contains { FormatConverter.isPDF($0) }
    }

    private var hasDocInput: Bool {
        sourceURLs.contains { FormatConverter.isWordOrDoc($0) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Header
            HStack(spacing: 12) {
                Image(systemName: "wand.and.stars")
                    .font(.system(size: 26))
                    .foregroundColor(.accentColor)
                VStack(alignment: .leading, spacing: 2) {
                    Text("专业格式转换（DPI / 清晰度）")
                        .font(.headline)
                    Text(fileSummaryText)
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
                Spacer()
            }

            Divider()

            // Target format
            VStack(alignment: .leading, spacing: 6) {
                Text("目标格式")
                    .font(.subheadline.weight(.medium))
                Picker("", selection: $targetFormat) {
                    ForEach(TargetConvertFormat.allCases) { fmt in
                        Text(fmt.title).tag(fmt)
                    }
                }
                .pickerStyle(.menu)
                .labelsHidden()
            }

            // DPI selector
            if targetFormat != .icns && targetFormat != .docx {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("分辨率（DPI）")
                            .font(.subheadline.weight(.medium))
                        Spacer()
                        Text(dpiHintText)
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }

                    HStack(spacing: 8) {
                        ForEach(dpiPresets, id: \.self) { preset in
                            Button("\(preset)") {
                                dpiPreset = preset
                                customDPIText = "\(preset)"
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(dpiPreset == preset ? .accentColor : .gray.opacity(0.35))
                        }

                        Spacer()

                        Text("自定义:")
                            .font(.caption)
                            .foregroundColor(.secondary)
                        TextField("DPI", text: $customDPIText)
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 68)
                            .onChange(of: customDPIText) { _, val in
                                if let num = Int(val), num >= 36 && num <= 2400 {
                                    dpiPreset = num
                                }
                            }
                    }
                }
            }

            // Clarity / Quality slider (JPG / HEIC)
            if targetFormat.supportsQuality {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("清晰度 / 压缩质量")
                            .font(.subheadline.weight(.medium))
                        Spacer()
                        Text("\(Int(quality * 100))%")
                            .font(.subheadline.monospacedDigit())
                            .foregroundColor(.accentColor)
                    }
                    Slider(value: $quality, in: 0.6...1.0, step: 0.05)
                }
            }

            // TIFF compression
            if targetFormat.supportsTIFFCompression {
                Toggle("使用 LZW 无损压缩（推荐：画质零损失且体积更小）", isOn: $tiffLZW)
                    .font(.subheadline)
            }

            // Image scale (when converting images)
            if !hasPDFInput && !hasDocInput && targetFormat != .icns && targetFormat != .docx {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("像素尺寸缩放")
                            .font(.subheadline.weight(.medium))
                        Spacer()
                        Text("\(Int(scalePercent))%\(Int(scalePercent) == 100 ? "（原始像素）" : "")")
                            .font(.caption.monospacedDigit())
                            .foregroundColor(.secondary)
                    }
                    Slider(value: $scalePercent, in: 25...200, step: 25)
                }
            }

            // Merge toggle for multi-image -> PDF or multi-page PDF -> TIFF
            if (targetFormat == .pdf && sourceURLs.count > 1 && !hasPDFInput) {
                Toggle("将所选 \(sourceURLs.count) 张图片合并为单个多页 PDF", isOn: $mergeMultiPage)
                    .font(.subheadline)
            } else if (targetFormat == .tiff && hasPDFInput) {
                Toggle("多页 PDF 合并输出为单个多页 TIFF（取消则按页拆分为多张）", isOn: $mergeMultiPage)
                    .font(.subheadline)
            }

            if let msg = statusMessage {
                Text(msg)
                    .font(.caption)
                    .foregroundColor(.orange)
            }

            Spacer()

            // Footer buttons
            HStack {
                Text("纯原生 CoreGraphics + PDFKit 渲染 · 零外部依赖")
                    .font(.caption2)
                    .foregroundColor(.secondary)
                Spacer()
                Button("取消") {
                    onClose()
                }
                .keyboardShortcut(.cancelAction)

                Button(isConverting ? "正在转换..." : "开始转换") {
                    runConversion()
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
                .disabled(isConverting)
            }
        }
        .padding(20)
        .frame(width: 470, height: 430)
    }

    private var fileSummaryText: String {
        if sourceURLs.count == 1, let first = sourceURLs.first {
            return "已选文件：\(first.lastPathComponent)"
        }
        return "已选 \(sourceURLs.count) 个文件（\(sourceURLs.prefix(2).map(\.lastPathComponent).joined(separator: "、")) 等）"
    }

    private var dpiHintText: String {
        switch dpiPreset {
        case ..<100: return "适合屏幕预览"
        case 100..<250: return "适合日常办公打印"
        case 250..<500: return "期刊投稿 / 高清印刷标准"
        default: return "超高精度科研插图"
        }
    }

    private func runConversion() {
        let finalDPI = Double(Int(customDPIText) ?? dpiPreset)
        let clampedDPI = max(36, min(2400, finalDPI))
        let options = ConvertOptions(
            format: targetFormat,
            dpi: clampedDPI,
            quality: quality,
            tiffLZW: tiffLZW,
            mergeIntoSinglePDF: mergeMultiPage,
            scalePercent: scalePercent
        )

        isConverting = true
        statusMessage = nil

        DispatchQueue.global(qos: .userInitiated).async {
            let result = FormatConverter.convert(urls: sourceURLs, options: options)
            DispatchQueue.main.async {
                isConverting = false
                if !result.outputURLs.isEmpty {
                    NSWorkspace.shared.activateFileViewerSelecting(result.outputURLs)
                    onClose()
                } else {
                    statusMessage = result.errorMessage ?? "转换失败，请检查源文件格式"
                }
            }
        }
    }
}
