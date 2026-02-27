import Foundation

struct OSSConfig: Codable, Equatable {
    var endpoint: String = ""
    var bucket: String = ""
    var accessKeyId: String = ""
    var accessKeySecret: String = ""
    var cdnBaseURL: String = ""
    var objectPrefix: String = "uploads"
    var securityToken: String = ""
    var defaultLinkFormat: LinkFormat = .url
    var autoCopyAfterUpload: Bool = true
    var enableAliyunImageParams: Bool = false
    var launchAtLogin: Bool = false

    enum CodingKeys: String, CodingKey {
        case endpoint
        case bucket
        case accessKeyId
        case accessKeySecret
        case cdnBaseURL
        case objectPrefix
        case securityToken
        case defaultLinkFormat
        case autoCopyAfterUpload
        case enableAliyunImageParams
        case launchAtLogin
    }

    init() {}

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        endpoint = try container.decodeIfPresent(String.self, forKey: .endpoint) ?? ""
        bucket = try container.decodeIfPresent(String.self, forKey: .bucket) ?? ""
        accessKeyId = try container.decodeIfPresent(String.self, forKey: .accessKeyId) ?? ""
        accessKeySecret = try container.decodeIfPresent(String.self, forKey: .accessKeySecret) ?? ""
        cdnBaseURL = try container.decodeIfPresent(String.self, forKey: .cdnBaseURL) ?? ""
        objectPrefix = try container.decodeIfPresent(String.self, forKey: .objectPrefix) ?? "uploads"
        securityToken = try container.decodeIfPresent(String.self, forKey: .securityToken) ?? ""
        defaultLinkFormat = try container.decodeIfPresent(LinkFormat.self, forKey: .defaultLinkFormat) ?? .url
        autoCopyAfterUpload = try container.decodeIfPresent(Bool.self, forKey: .autoCopyAfterUpload) ?? true
        enableAliyunImageParams = try container.decodeIfPresent(Bool.self, forKey: .enableAliyunImageParams) ?? false
        launchAtLogin = try container.decodeIfPresent(Bool.self, forKey: .launchAtLogin) ?? false
    }

    var normalizedEndpoint: String {
        var value = endpoint.trimmed
        value = value.replacingOccurrences(of: "https://", with: "")
        value = value.replacingOccurrences(of: "http://", with: "")
        return value.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
    }

    var normalizedCDNBaseURL: String {
        var value = cdnBaseURL.trimmed
        if value.isEmpty {
            return value
        }
        if !value.hasPrefix("http://") && !value.hasPrefix("https://") {
            value = "https://\(value)"
        }
        return value.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
    }

    var normalizedBucket: String {
        bucket.trimmed
    }

    var normalizedObjectPrefix: String {
        objectPrefix.trimmed.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
    }
}

extension String {
    var trimmed: String {
        trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
