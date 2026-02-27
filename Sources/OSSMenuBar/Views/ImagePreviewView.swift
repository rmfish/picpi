import SwiftUI

struct ImagePreviewView: View {
    let record: UploadRecord
    let previewURL: URL

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(record.sourceName)
                    .font(.headline)
                    .lineLimit(1)

                Spacer()

                Text(record.createdAt.formatted(date: .abbreviated, time: .shortened))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            ZStack {
                RoundedRectangle(cornerRadius: 12)
                    .fill(Color.gray.opacity(0.12))

                AsyncImage(url: previewURL) { phase in
                    switch phase {
                    case .success(let image):
                        image
                            .resizable()
                            .scaledToFit()
                            .padding(8)
                    case .failure:
                        VStack(spacing: 8) {
                            Image(systemName: "exclamationmark.triangle")
                                .font(.title2)
                                .foregroundStyle(.secondary)
                            Text("预览加载失败")
                                .font(.callout)
                                .foregroundStyle(.secondary)
                        }
                    case .empty:
                        ProgressView("加载预览中")
                    @unknown default:
                        EmptyView()
                    }
                }
            }
            .frame(minHeight: 420)

            if !record.displayMetadataTags.isEmpty {
                metadataTagsView(tags: record.displayMetadataTags)
            }

            Text(previewURL.absoluteString)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(2)
                .textSelection(.enabled)
        }
        .padding(14)
    }

    private func metadataTagsView(tags: [String]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(Array(tags.enumerated()), id: \.offset) { _, tag in
                    Text(tag)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Color.secondary.opacity(0.14))
                        .clipShape(Capsule())
                }
            }
        }
        .frame(height: 24)
    }
}
