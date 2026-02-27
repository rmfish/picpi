import AppKit
import SwiftUI
import UniformTypeIdentifiers

private enum MenuTab: String, CaseIterable, Identifiable {
    case upload
    case history

    var id: String { rawValue }

    var title: String {
        switch self {
        case .upload:
            return "上传"
        case .history:
            return "历史"
        }
    }
}

struct MenuBarContentView: View {
    @ObservedObject var viewModel: MenuBarViewModel
    var openSettings: (() -> Void)?
    var openPreview: ((UploadRecord) -> Void)?

    @State private var selectedTab: MenuTab = .upload
    @State private var isDropTargeted = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Picker("", selection: $selectedTab) {
                ForEach(MenuTab.allCases) { tab in
                    Text(tab.title).tag(tab)
                }
            }
            .pickerStyle(.segmented)

            Group {
                switch selectedTab {
                case .upload:
                    uploadPanel
                case .history:
                    historyPanel
                }
            }

            Divider()

            HStack {
                Button {
                    openSettings?()
                } label: {
                    Label("设置", systemImage: "gearshape")
                }
                .buttonStyle(.plain)

                Spacer()

                Button("退出") {
                    NSApp.terminate(nil)
                }
            }
        }
    }

    private var uploadPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            dropArea

            Text(viewModel.statusMessage)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)

            HStack(spacing: 8) {
                Button {
                    viewModel.pickImagesAndUpload()
                } label: {
                    if viewModel.isUploading {
                        ProgressView()
                            .frame(maxWidth: .infinity)
                    } else {
                        Label("选择图片", systemImage: "plus")
                            .frame(maxWidth: .infinity)
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(viewModel.isUploading)

                Button {
                    viewModel.uploadFromPasteboard()
                } label: {
                    Label("剪贴板上传", systemImage: "doc.on.clipboard")
                }
                .buttonStyle(.bordered)
                .disabled(viewModel.isUploading)
            }

            if !viewModel.lastUploadedURL.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("最近链接")
                        .font(.caption2)
                        .foregroundStyle(.secondary)

                    Text(viewModel.lastUploadedURL)
                        .font(.footnote)
                        .textSelection(.enabled)
                        .lineLimit(1)

                    HStack(spacing: 8) {
                        Button("复制 URL") {
                            viewModel.copyLastURL()
                        }

                        Button("浏览器打开") {
                            viewModel.openLastURL()
                        }
                    }
                    .buttonStyle(.bordered)
                }
            }
        }
    }

    private var historyPanel: some View {
        VStack(alignment: .leading, spacing: 8) {
            if viewModel.uploadHistory.isEmpty {
                Text("暂无上传历史")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 120)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 8) {
                        ForEach(Array(viewModel.uploadHistory.prefix(30))) { record in
                            historyRow(record)
                        }
                    }
                    .padding(.vertical, 2)
                }
                .frame(maxHeight: 240)

                HStack {
                    Spacer()

                    Button("清空历史", role: .destructive) {
                        viewModel.clearHistory()
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func historyRow(_ record: UploadRecord) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Button {
                if let openPreview {
                    openPreview(record)
                } else {
                    viewModel.open(record: record)
                }
            } label: {
                thumbnailView(record)
            }
            .buttonStyle(.plain)
            .disabled(record.isDeleted || viewModel.isDeleting(record: record))

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(record.sourceName)
                        .font(.footnote)
                        .lineLimit(1)

                    if record.isDeleted {
                        Text("已删除")
                            .font(.caption2)
                            .foregroundStyle(.red)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.red.opacity(0.12))
                            .clipShape(Capsule())
                    }

                    Spacer()

                    Text(record.createdAt, style: .time)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                Text(record.cdnURL)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .strikethrough(record.isDeleted)

                if !record.displayMetadataTags.isEmpty {
                    metadataTagsView(tags: record.displayMetadataTags)
                }

                if record.isDeleted, let deletedAt = record.deletedAt {
                    Text("已从 OSS 删除 · \(deletedAt.formatted(date: .omitted, time: .shortened))")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                HStack(spacing: 8) {
                    Button("复制") {
                        viewModel.copy(record: record)
                    }
                    .disabled(record.isDeleted || viewModel.isDeleting(record: record))

                    Button("打开") {
                        viewModel.open(record: record)
                    }
                    .disabled(record.isDeleted || viewModel.isDeleting(record: record))

                    Menu("更多") {
                        Button("复制 URL") {
                            viewModel.copy(record: record, format: .url)
                        }
                        .disabled(record.isDeleted || viewModel.isDeleting(record: record))
                        Button("复制 Markdown") {
                            viewModel.copy(record: record, format: .markdown)
                        }
                        .disabled(record.isDeleted || viewModel.isDeleting(record: record))
                        Button("复制 HTML") {
                            viewModel.copy(record: record, format: .html)
                        }
                        .disabled(record.isDeleted || viewModel.isDeleting(record: record))
                        if viewModel.config.enableAliyunImageParams {
                            Menu("阿里云处理链接") {
                                ForEach(AliyunImagePreset.allCases) { preset in
                                    Button(preset.title) {
                                        viewModel.copyAliyunURL(record: record, preset: preset)
                                    }
                                    .disabled(record.isDeleted || viewModel.isDeleting(record: record))
                                }
                            }
                        }
                        Divider()
                        Button("删除 OSS 文件", role: .destructive) {
                            viewModel.deleteFromOSS(record: record)
                        }
                        .disabled(record.isDeleted || viewModel.isDeleting(record: record))
                        Divider()
                        Button("移除记录", role: .destructive) {
                            viewModel.remove(record: record)
                        }
                    }

                    if viewModel.isDeleting(record: record) {
                        ProgressView()
                            .controlSize(.small)
                    }
                }
                .buttonStyle(.bordered)
            }
        }
        .padding(8)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(Color.gray.opacity(0.12))
        )
    }

    private func thumbnailView(_ record: UploadRecord) -> some View {
        let thumbnailURL = URL(string: record.thumbnailURL(
            enableAliyunImageParams: viewModel.config.enableAliyunImageParams,
            size: 88
        ))

        return ZStack {
            RoundedRectangle(cornerRadius: 8)
                .fill(Color.gray.opacity(0.14))

            if record.isDeleted {
                Image(systemName: "trash")
                    .font(.title3)
                    .foregroundStyle(.secondary)
            } else if let thumbnailURL {
                AsyncImage(url: thumbnailURL) { phase in
                    switch phase {
                    case .success(let image):
                        image
                            .resizable()
                            .scaledToFill()
                    case .failure:
                        Image(systemName: "photo")
                            .font(.title3)
                            .foregroundStyle(.secondary)
                    case .empty:
                        ProgressView()
                            .controlSize(.small)
                    @unknown default:
                        EmptyView()
                    }
                }
            }
        }
        .frame(width: 52, height: 52)
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    private func metadataTagsView(tags: [String]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(Array(tags.enumerated()), id: \.offset) { _, tag in
                    Text(tag)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.secondary.opacity(0.14))
                        .clipShape(Capsule())
                }
            }
        }
        .frame(height: 20)
    }

    private var dropArea: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 10)
                .strokeBorder(
                    isDropTargeted ? Color.accentColor : Color.secondary.opacity(0.4),
                    style: StrokeStyle(lineWidth: isDropTargeted ? 1.8 : 1.2, dash: [6, 5])
                )
                .background(
                    RoundedRectangle(cornerRadius: 10)
                        .fill(isDropTargeted ? Color.accentColor.opacity(0.1) : Color.secondary.opacity(0.05))
                )

            VStack(spacing: 6) {
                Image(systemName: "tray.and.arrow.down")
                    .font(.title3)
                Text("拖拽图片到这里上传")
                    .font(.footnote)
            }
            .foregroundStyle(.secondary)
        }
        .frame(height: 86)
        .onDrop(of: [UTType.fileURL.identifier], isTargeted: $isDropTargeted, perform: handleDroppedProviders)
    }

    private func handleDroppedProviders(_ providers: [NSItemProvider]) -> Bool {
        guard let provider = providers.first(where: { $0.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) }) else {
            return false
        }

        provider.loadDataRepresentation(forTypeIdentifier: UTType.fileURL.identifier) { data, _ in
            guard
                let data,
                let fileURL = URL(dataRepresentation: data, relativeTo: nil)
            else {
                return
            }

            DispatchQueue.main.async {
                viewModel.upload(fileURL: fileURL)
            }
        }

        return true
    }
}
