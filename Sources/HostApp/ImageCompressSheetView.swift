import AppKit
import SwiftUI

struct ImageCompressSheetView: View {
    let sourceURLs: [URL]
    let onClose: () -> Void

    @State private var maxDimension: Int = 1920
    @State private var quality: Double = 0.80
    @State private var convertPngToJpg: Bool = true
    @State private var isRunning: Bool = false
    @State private var resultSummary: String?

    private var totalOriginalBytes: Int64 {
        let fm = FileManager.default
        return sourceURLs.reduce(0) { acc, url in
            acc + ((try? fm.attributesOfItem(atPath: url.path)[.size] as? Int64) ?? 0)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Image(systemName: "arrow.down.right.and.arrow.up.left")
                    .font(.system(size: 24))
                    .foregroundColor(.accentColor)
                VStack(alignment: .leading, spacing: 2) {
                    Text("图片一键瘦身")
                        .font(.headline)
                    Text("已选 \(sourceURLs.count) 张图片 · 当前总大小 \(formatBytes(totalOriginalBytes))")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                Spacer()
            }

            Divider()

            // Quick Presets
            VStack(alignment: .leading, spacing: 6) {
                Text("常用瘦身预设")
                    .font(.subheadline.weight(.medium))
                HStack(spacing: 8) {
                    Button("微信 / PPT") {
                        maxDimension = 1920
                        quality = 0.80
                        convertPngToJpg = true
                    }
                    .buttonStyle(TactilePillButtonStyle(isSelected: maxDimension == 1920 && Int(quality * 100) == 80 && convertPngToJpg))

                    Button("轻量网页") {
                        maxDimension = 1280
                        quality = 0.75
                        convertPngToJpg = true
                    }
                    .buttonStyle(TactilePillButtonStyle(isSelected: maxDimension == 1280 && Int(quality * 100) == 75 && convertPngToJpg))

                    Button("原尺寸轻压") {
                        maxDimension = 0
                        quality = 0.85
                        convertPngToJpg = false
                    }
                    .buttonStyle(TactilePillButtonStyle(isSelected: maxDimension == 0 && Int(quality * 100) == 85 && !convertPngToJpg))
                }
            }

            // Max Dimension
            VStack(alignment: .leading, spacing: 6) {
                Text("最大边长限制")
                    .font(.subheadline.weight(.medium))
                Picker("", selection: $maxDimension) {
                    Text("保持原尺寸").tag(0)
                    Text("2560 px (2K 高清)").tag(2560)
                    Text("1920 px (1080p 推荐)").tag(1920)
                    Text("1280 px (轻量分享)").tag(1280)
                    Text("800 px (极小体积)").tag(800)
                }
                .pickerStyle(.menu)
                .labelsHidden()
            }

            // Quality Slider
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("压缩质量")
                        .font(.subheadline.weight(.medium))
                    Spacer()
                    Text("\(Int(quality * 100))%")
                        .font(.subheadline.weight(.semibold).monospacedDigit())
                        .contentTransition(.numericText())
                        .foregroundColor(.accentColor)
                }
                Slider(value: $quality, in: 0.5...0.95, step: 0.05)
            }

            Toggle("将 PNG 转为 JPG（大幅减小体积，透明背景将变为白色）", isOn: $convertPngToJpg)
                .font(.subheadline)

            if let summary = resultSummary {
                FeedbackBanner(text: summary, kind: .success)
            }

            Spacer()

            HStack {
                Text("输出带 _瘦身 后缀，不覆盖原图")
                    .font(.caption2)
                    .foregroundColor(.secondary)
                Spacer()
                Button("取消") {
                    onClose()
                }
                .keyboardShortcut(.cancelAction)

                Button(isRunning ? "正在压缩..." : "开始瘦身") {
                    runCompress()
                }
                .buttonStyle(TactilePrimaryButtonStyle())
                .keyboardShortcut(.defaultAction)
                .disabled(isRunning)
            }
        }
        .padding(18)
        .frame(width: 480, height: 370)
    }

    private func runCompress() {
        isRunning = true
        resultSummary = nil
        let maxDim = maxDimension
        let q = quality
        let toJpg = convertPngToJpg

        DispatchQueue.global(qos: .userInitiated).async {
            let stats = FileActions.compressImages(
                sourceURLs,
                maxDimension: maxDim,
                quality: q,
                convertPngToJpg: toJpg
            )
            DispatchQueue.main.async {
                isRunning = false
                if !stats.outputURLs.isEmpty {
                    let saved = max(0, stats.originalBytes - stats.outputBytes)
                    let pct = stats.originalBytes > 0 ? Int(Double(saved) * 100.0 / Double(stats.originalBytes)) : 0
                    resultSummary = "完成：\(formatBytes(stats.originalBytes)) → \(formatBytes(stats.outputBytes))（节省 \(pct)%）"
                    NSWorkspace.shared.activateFileViewerSelecting(stats.outputURLs)
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                        onClose()
                    }
                } else {
                    resultSummary = "未能生成压缩图片"
                }
            }
        }
    }

    private func formatBytes(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }
}
