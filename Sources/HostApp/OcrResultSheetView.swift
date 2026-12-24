import AppKit
import SwiftUI

struct OcrResultSheetView: View {
    let imageURL: URL
    let onClose: () -> Void

    @State private var recognizedText: String = ""
    @State private var isLoading: Bool = true
    @State private var errorMessage: String?
    @State private var justCopied: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "text.viewfinder")
                    .font(.system(size: 24))
                    .foregroundColor(.accentColor)
                VStack(alignment: .leading, spacing: 2) {
                    Text("离线图片文字识别 (OCR)")
                        .font(.headline)
                    Text(imageURL.lastPathComponent)
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
                Spacer()
                if !isLoading && !recognizedText.isEmpty {
                    Text("已自动复制到剪贴板")
                        .font(.caption2.weight(.medium))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Color.green.opacity(0.14))
                        .foregroundColor(.green)
                        .cornerRadius(6)
                }
            }

            if isLoading {
                VStack(spacing: 10) {
                    Spacer()
                    ProgressView()
                    Text("正在使用本地 Apple Vision 识别中英文...")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                    Spacer()
                }
                .frame(maxWidth: .infinity, minHeight: 240)
            } else if let err = errorMessage {
                FeedbackBanner(text: err, kind: .error)
                Spacer()
            } else if recognizedText.isEmpty {
                FeedbackBanner(text: "未在图片中检测到可识别文字。", kind: .warning)
                Spacer()
            } else {
                TextEditor(text: $recognizedText)
                    .font(.system(size: 13))
                    .padding(6)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Color(nsColor: .textBackgroundColor))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.1), lineWidth: 0.8)
                    )
                    .frame(minHeight: 240)
            }

            HStack {
                Text("本地离线识别 · 不上传任何图片")
                    .font(.caption2)
                    .foregroundColor(.secondary)
                Spacer()
                Button("关闭") { onClose() }
                    .keyboardShortcut(.cancelAction)

                Button {
                    let pb = NSPasteboard.general
                    pb.clearContents()
                    pb.setString(recognizedText, forType: .string)
                    withAnimation(.easeOut(duration: 0.14)) { justCopied = true }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                        withAnimation(.easeOut(duration: 0.14)) { justCopied = false }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: justCopied ? "checkmark" : "doc.on.doc")
                        Text(justCopied ? "已复制" : "复制全部文字")
                    }
                }
                .buttonStyle(TactilePrimaryButtonStyle())
                .disabled(recognizedText.isEmpty)
            }
        }
        .padding(18)
        .frame(width: 540, height: 400)
        .onAppear { runOCR() }
    }

    private func runOCR() {
        isLoading = true
        errorMessage = nil
        OcrAndDiskTools.recognizeText(from: imageURL) { result in
            isLoading = false
            switch result {
            case .success(let text):
                recognizedText = text
                if !text.isEmpty {
                    let pb = NSPasteboard.general
                    pb.clearContents()
                    pb.setString(text, forType: .string)
                }
            case .failure(let err):
                errorMessage = "识别失败：\(err.localizedDescription)"
            }
        }
    }
}
