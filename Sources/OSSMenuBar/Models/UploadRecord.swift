import Foundation

enum LinkFormat: String, Codable, CaseIterable, Identifiable {
    case url
    case markdown
    case html

    var id: String { rawValue }

    var title: String {
        switch self {
        case .url:
            return "URL"
        case .markdown:
            return "Markdown"
        case .html:
            return "HTML"
        }
    }
}

struct UploadAssetMetadata: Codable, Equatable {
    var format: String?
    var pixelWidth: Int?
    var pixelHeight: Int?
    var fileSizeBytes: Int64?

    enum CodingKeys: String, CodingKey {
        case format
        case pixelWidth
        case pixelHeight
        case fileSizeBytes
    }

    init(
        format: String? = nil,
        pixelWidth: Int? = nil,
        pixelHeight: Int? = nil,
        fileSizeBytes: Int64? = nil
    ) {
        self.format = format
        self.pixelWidth = pixelWidth
        self.pixelHeight = pixelHeight
        self.fileSizeBytes = fileSizeBytes
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        format = try container.decodeIfPresent(String.self, forKey: .format)
        pixelWidth = try container.decodeIfPresent(Int.self, forKey: .pixelWidth)
        pixelHeight = try container.decodeIfPresent(Int.self, forKey: .pixelHeight)
        fileSizeBytes = try container.decodeIfPresent(Int64.self, forKey: .fileSizeBytes)
    }

    var tags: [String] {
        var result: [String] = []

        if let format, !format.isEmpty {
            result.append(format.uppercased())
        }

        if let pixelWidth, let pixelHeight, pixelWidth > 0, pixelHeight > 0 {
            result.append("\(pixelWidth)×\(pixelHeight)")
        }

        if let fileSizeBytes, fileSizeBytes > 0 {
            let formatter = ByteCountFormatter()
            formatter.countStyle = .file
            result.append(formatter.string(fromByteCount: fileSizeBytes))
        }

        return result
    }
}

struct UploadRecord: Codable, Equatable, Identifiable {
    let id: UUID
    let sourceName: String
    let objectKey: String
    let cdnURL: String
    let createdAt: Date
    var metadata: UploadAssetMetadata?
    var isDeleted: Bool
    var deletedAt: Date?

    enum CodingKeys: String, CodingKey {
        case id
        case sourceName
        case objectKey
        case cdnURL
        case createdAt
        case metadata
        case isDeleted
        case deletedAt
    }

    init(
        id: UUID = UUID(),
        sourceName: String,
        objectKey: String,
        cdnURL: String,
        createdAt: Date = Date(),
        metadata: UploadAssetMetadata? = nil,
        isDeleted: Bool = false,
        deletedAt: Date? = nil
    ) {
        self.id = id
        self.sourceName = sourceName
        self.objectKey = objectKey
        self.cdnURL = cdnURL
        self.createdAt = createdAt
        self.metadata = metadata
        self.isDeleted = isDeleted
        self.deletedAt = deletedAt
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        sourceName = try container.decodeIfPresent(String.self, forKey: .sourceName) ?? ""
        objectKey = try container.decodeIfPresent(String.self, forKey: .objectKey) ?? ""
        cdnURL = try container.decodeIfPresent(String.self, forKey: .cdnURL) ?? ""
        createdAt = try container.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        metadata = try container.decodeIfPresent(UploadAssetMetadata.self, forKey: .metadata)
        isDeleted = try container.decodeIfPresent(Bool.self, forKey: .isDeleted) ?? false
        deletedAt = try container.decodeIfPresent(Date.self, forKey: .deletedAt)
    }

    func render(format: LinkFormat) -> String {
        let alt = altText
        switch format {
        case .url:
            return cdnURL
        case .markdown:
            return "![\(alt)](\(cdnURL))"
        case .html:
            return "<img src=\"\(cdnURL)\" alt=\"\(escapedHTML(alt))\" />"
        }
    }

    func aliyunProcessedURL(_ preset: AliyunImagePreset) -> String {
        makeProcessedURL(processValue: preset.processValue)
    }

    func thumbnailURL(enableAliyunImageParams: Bool, size: Int = 96) -> String {
        if enableAliyunImageParams {
            return makeProcessedURL(processValue: "image/resize,m_fill,w_\(size),h_\(size)/quality,Q_75")
        }
        return cdnURL
    }

    func previewURL(enableAliyunImageParams: Bool, maxWidth: Int = 1800) -> String {
        if enableAliyunImageParams {
            return makeProcessedURL(processValue: "image/resize,m_lfit,w_\(maxWidth)/quality,Q_85")
        }
        return cdnURL
    }

    var displayMetadataTags: [String] {
        var tags = metadata?.tags ?? []

        if tags.isEmpty, let fallback = fallbackFormatTag {
            tags.append(fallback)
        }

        return tags
    }

    private func makeProcessedURL(processValue: String) -> String {
        guard var components = URLComponents(string: cdnURL) else {
            return cdnURL
        }

        var items = components.queryItems ?? []
        items.removeAll { $0.name == "x-oss-process" }
        items.append(URLQueryItem(name: "x-oss-process", value: processValue))
        components.queryItems = items

        return components.url?.absoluteString ?? cdnURL
    }

    private var altText: String {
        let url = URL(fileURLWithPath: sourceName)
        let basename = url.deletingPathExtension().lastPathComponent
        return basename.isEmpty ? "image" : basename
    }

    private var fallbackFormatTag: String? {
        let sourceExt = URL(fileURLWithPath: sourceName).pathExtension
        let objectExt = URL(fileURLWithPath: objectKey).pathExtension
        let ext = sourceExt.isEmpty ? objectExt : sourceExt
        guard !ext.isEmpty else {
            return nil
        }
        return ext.uppercased()
    }

    private func escapedHTML(_ text: String) -> String {
        text
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
    }
}
