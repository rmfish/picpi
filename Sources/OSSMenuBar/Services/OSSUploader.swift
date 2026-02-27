import CryptoKit
import Foundation
import UniformTypeIdentifiers

struct OSSCredentials {
    var config: OSSConfig
    var accessKeySecret: String
}

struct UploadResult {
    var objectKey: String
    var cdnURL: String
}

enum OSSUploaderError: LocalizedError {
    case invalidURL
    case invalidResponse
    case uploadFailed(code: Int, message: String)
    case deleteFailed(code: Int, message: String)

    var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "OSS 上传地址无效，请检查 endpoint / bucket 配置"
        case .invalidResponse:
            return "OSS 上传返回了无效响应"
        case .uploadFailed(let code, let message):
            return "上传失败 (HTTP \(code)): \(message)"
        case .deleteFailed(let code, let message):
            return "删除失败 (HTTP \(code)): \(message)"
        }
    }
}

enum OSSUploader {
    static func upload(fileURL: URL, credentials: OSSCredentials) async throws -> UploadResult {
        let fileData = try Data(contentsOf: fileURL)
        let objectKey = makeObjectKey(prefix: credentials.config.normalizedObjectPrefix, sourceURL: fileURL)
        let encodedObjectKey = encodeObjectKeyForURL(objectKey)

        let endpoint = credentials.config.normalizedEndpoint
        let bucket = credentials.config.normalizedBucket
        let uploadURLString = "https://\(bucket).\(endpoint)/\(encodedObjectKey)"

        guard let uploadURL = URL(string: uploadURLString) else {
            throw OSSUploaderError.invalidURL
        }

        let contentType = mimeType(for: fileURL)
        let contentMD5 = Data(Insecure.MD5.hash(data: fileData)).base64EncodedString()
        let date = rfc1123DateString()

        var ossHeaders: [String: String] = [
            "x-oss-object-acl": "public-read"
        ]
        if !credentials.config.securityToken.trimmed.isEmpty {
            ossHeaders["x-oss-security-token"] = credentials.config.securityToken.trimmed
        }

        let canonicalizedHeaders = canonicalizeOSSHeaders(ossHeaders)
        let canonicalizedResource = "/\(bucket)/\(objectKey)"
        let stringToSign = [
            "PUT",
            contentMD5,
            contentType,
            date,
            "\(canonicalizedHeaders)\(canonicalizedResource)"
        ].joined(separator: "\n")

        let signature = sign(stringToSign, with: credentials.accessKeySecret)
        let authorization = "OSS \(credentials.config.accessKeyId.trimmed):\(signature)"

        var request = URLRequest(url: uploadURL)
        request.httpMethod = "PUT"
        request.httpBody = fileData
        request.setValue(contentType, forHTTPHeaderField: "Content-Type")
        request.setValue(contentMD5, forHTTPHeaderField: "Content-MD5")
        request.setValue(date, forHTTPHeaderField: "Date")
        request.setValue(authorization, forHTTPHeaderField: "Authorization")

        for (key, value) in ossHeaders {
            request.setValue(value, forHTTPHeaderField: key)
        }

        let (responseData, response) = try await URLSession.shared.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw OSSUploaderError.invalidResponse
        }

        guard (200...299).contains(httpResponse.statusCode) else {
            let message = String(data: responseData, encoding: .utf8) ?? "未知错误"
            throw OSSUploaderError.uploadFailed(code: httpResponse.statusCode, message: message)
        }

        return UploadResult(
            objectKey: objectKey,
            cdnURL: makeCDNURL(baseURL: credentials.config.normalizedCDNBaseURL, objectKey: encodedObjectKey)
        )
    }

    static func delete(objectKey: String, credentials: OSSCredentials) async throws {
        let endpoint = credentials.config.normalizedEndpoint
        let bucket = credentials.config.normalizedBucket
        let encodedObjectKey = encodeObjectKeyForURL(objectKey)
        let deleteURLString = "https://\(bucket).\(endpoint)/\(encodedObjectKey)"

        guard let deleteURL = URL(string: deleteURLString) else {
            throw OSSUploaderError.invalidURL
        }

        let date = rfc1123DateString()

        var ossHeaders: [String: String] = [:]
        if !credentials.config.securityToken.trimmed.isEmpty {
            ossHeaders["x-oss-security-token"] = credentials.config.securityToken.trimmed
        }

        let canonicalizedHeaders = canonicalizeOSSHeaders(ossHeaders)
        let canonicalizedResource = "/\(bucket)/\(objectKey)"
        let stringToSign = [
            "DELETE",
            "",
            "",
            date,
            "\(canonicalizedHeaders)\(canonicalizedResource)"
        ].joined(separator: "\n")

        let signature = sign(stringToSign, with: credentials.accessKeySecret)
        let authorization = "OSS \(credentials.config.accessKeyId.trimmed):\(signature)"

        var request = URLRequest(url: deleteURL)
        request.httpMethod = "DELETE"
        request.setValue(date, forHTTPHeaderField: "Date")
        request.setValue(authorization, forHTTPHeaderField: "Authorization")

        for (key, value) in ossHeaders {
            request.setValue(value, forHTTPHeaderField: key)
        }

        let (responseData, response) = try await URLSession.shared.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw OSSUploaderError.invalidResponse
        }

        // 404 视为已删除，避免重复操作时阻塞历史状态更新。
        if httpResponse.statusCode == 404 {
            return
        }

        guard (200...299).contains(httpResponse.statusCode) else {
            let message = String(data: responseData, encoding: .utf8) ?? "未知错误"
            throw OSSUploaderError.deleteFailed(code: httpResponse.statusCode, message: message)
        }
    }

    private static func mimeType(for fileURL: URL) -> String {
        let ext = fileURL.pathExtension.lowercased()
        if let type = UTType(filenameExtension: ext), let mime = type.preferredMIMEType {
            return mime
        }
        return "application/octet-stream"
    }

    private static func sign(_ text: String, with secret: String) -> String {
        let key = SymmetricKey(data: Data(secret.utf8))
        let signature = HMAC<Insecure.SHA1>.authenticationCode(for: Data(text.utf8), using: key)
        return Data(signature).base64EncodedString()
    }

    private static func canonicalizeOSSHeaders(_ headers: [String: String]) -> String {
        headers
            .map { key, value in
                (key.lowercased().trimmed, value.trimmed)
            }
            .filter { key, _ in
                key.hasPrefix("x-oss-")
            }
            .sorted { lhs, rhs in
                lhs.0 < rhs.0
            }
            .map { key, value in
                "\(key):\(value)"
            }
            .joined(separator: "\n")
            .appendingIfNotEmpty("\n")
    }

    private static func makeObjectKey(prefix: String, sourceURL: URL) -> String {
        let ext = sourceURL.pathExtension.isEmpty ? "jpg" : sourceURL.pathExtension.lowercased()

        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyy/MM/dd"

        let datePart = formatter.string(from: Date())
        let namePart = UUID().uuidString.replacingOccurrences(of: "-", with: "")

        let core = "\(datePart)/\(namePart).\(ext)"
        if prefix.isEmpty {
            return core
        }
        return "\(prefix)/\(core)"
    }

    private static func encodeObjectKeyForURL(_ objectKey: String) -> String {
        objectKey
            .split(separator: "/")
            .map { segment in
                String(segment).addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? String(segment)
            }
            .joined(separator: "/")
    }

    private static func makeCDNURL(baseURL: String, objectKey: String) -> String {
        if baseURL.isEmpty {
            return objectKey
        }
        return "\(baseURL)/\(objectKey)"
    }

    private static func rfc1123DateString() -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "EEE, dd MMM yyyy HH:mm:ss 'GMT'"
        return formatter.string(from: Date())
    }
}

private extension String {
    func appendingIfNotEmpty(_ suffix: String) -> String {
        if isEmpty {
            return self
        }
        return self + suffix
    }
}
