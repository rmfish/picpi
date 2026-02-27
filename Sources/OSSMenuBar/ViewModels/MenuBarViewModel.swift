import AppKit
import Foundation
import ImageIO
import UniformTypeIdentifiers

@MainActor
final class MenuBarViewModel: ObservableObject {
    @Published var config: OSSConfig
    @Published var accessKeySecret = ""

    @Published var isUploading = false
    @Published var statusMessage = "请先在设置中填写 OSS 与 CDN 配置"
    @Published var lastUploadedURL = ""
    @Published var uploadHistory: [UploadRecord]
    @Published var deletingRecordIDs: Set<UUID> = []

    private let configStore = ConfigStore()
    private let historyStore = UploadHistoryStore()
    private let launchAtLoginService = LaunchAtLoginService()

    init() {
        let loadedConfig = configStore.loadConfig()
        self.config = loadedConfig
        self.accessKeySecret = loadedConfig.accessKeySecret.trimmed
        self.uploadHistory = historyStore.load()

        switch launchAtLoginService.currentState() {
        case .enabled:
            self.config.launchAtLogin = true
        case .disabled, .unavailable, .requiresApproval:
            self.config.launchAtLogin = false
        }

        if let latest = uploadHistory.first(where: { !$0.isDeleted }) {
            self.lastUploadedURL = latest.cdnURL
            self.statusMessage = "准备就绪，可继续上传"
        }
    }

    @discardableResult
    func saveSettings() -> Bool {
        do {
            config = normalized(config)
            accessKeySecret = config.accessKeySecret
            try configStore.saveConfig(config)

            let launchAtLoginApplyResult = applyLaunchAtLoginSettingIfNeeded(desired: config.launchAtLogin)
            try? configStore.saveConfig(config)
            let launchAtLoginMessage = launchAtLoginApplyResult.message

            statusMessage = launchAtLoginMessage ?? "配置已保存"
            return launchAtLoginApplyResult.success
        } catch {
            statusMessage = "保存配置失败: \(error.localizedDescription)"
            return false
        }
    }

    func upload(fileURL: URL) {
        guard isImageURL(fileURL) else {
            statusMessage = "仅支持上传图片文件"
            return
        }
        upload(fileURL: fileURL, sourceName: fileURL.lastPathComponent, cleanupURL: nil)
    }

    func upload(fileURLs: [URL]) {
        let imageURLs = fileURLs.filter(isImageURL)
        guard !imageURLs.isEmpty else {
            statusMessage = "未选择可上传图片"
            return
        }

        Task {
            for url in imageURLs {
                await uploadImpl(fileURL: url, sourceName: url.lastPathComponent, cleanupURL: nil)
            }
        }
    }

    func pickImagesAndUpload() {
        let panel = NSOpenPanel()
        panel.title = "选择要上传的图片"
        panel.prompt = "上传"
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = true
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.resolvesAliases = true

        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK else {
            return
        }

        upload(fileURLs: panel.urls)
    }

    func uploadFromPasteboard() {
        if let fileURL = firstImageFileURLFromPasteboard() {
            upload(fileURL: fileURL)
            return
        }

        guard let image = NSPasteboard.general.readObjects(forClasses: [NSImage.self], options: nil)?.first as? NSImage else {
            statusMessage = "剪贴板中没有可上传图片"
            return
        }

        guard let data = pngData(from: image) else {
            statusMessage = "无法读取剪贴板图片数据"
            return
        }

        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("picpi-\(UUID().uuidString).png")

        do {
            try data.write(to: tempURL, options: .atomic)
            upload(fileURL: tempURL, sourceName: "clipboard.png", cleanupURL: tempURL)
        } catch {
            statusMessage = "写入临时文件失败: \(error.localizedDescription)"
        }
    }

    func copyLastURL() {
        guard let latest = latestActiveRecord() else {
            statusMessage = "没有可复制的有效链接"
            return
        }
        copy(record: latest, format: .url)
    }

    func copy(record: UploadRecord, format: LinkFormat? = nil) {
        let targetFormat = format ?? config.defaultLinkFormat
        copy(record: record, format: targetFormat, silent: false)
    }

    func copyAliyunURL(record: UploadRecord, preset: AliyunImagePreset) {
        guard config.enableAliyunImageParams else {
            statusMessage = "请先在设置中启用阿里云图片参数"
            return
        }
        guard !record.isDeleted else {
            statusMessage = "该文件已删除，无法复制链接"
            return
        }

        let url = record.aliyunProcessedURL(preset)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(url, forType: .string)
        statusMessage = "\(preset.title) 链接已复制到剪贴板"
    }

    func openLastURL() {
        guard let latest = latestActiveRecord() else {
            statusMessage = "没有可打开的有效链接"
            return
        }
        guard let url = URL(string: latest.cdnURL) else {
            return
        }
        NSWorkspace.shared.open(url)
    }

    func open(record: UploadRecord) {
        guard !record.isDeleted else {
            statusMessage = "该文件已删除，无法打开"
            return
        }
        guard let url = URL(string: record.cdnURL) else {
            return
        }
        NSWorkspace.shared.open(url)
    }

    func previewURL(record: UploadRecord) -> URL? {
        guard !record.isDeleted else {
            statusMessage = "该文件已删除，无法预览"
            return nil
        }
        let urlString = record.previewURL(enableAliyunImageParams: config.enableAliyunImageParams)
        guard let url = URL(string: urlString) else {
            statusMessage = "预览链接无效"
            return nil
        }
        return url
    }

    func isDeleting(record: UploadRecord) -> Bool {
        deletingRecordIDs.contains(record.id)
    }

    func deleteFromOSS(record: UploadRecord) {
        guard !record.isDeleted else {
            statusMessage = "该文件已是删除状态"
            return
        }
        guard !deletingRecordIDs.contains(record.id) else {
            return
        }

        Task {
            await deleteFromOSSImpl(record: record)
        }
    }

    func remove(record: UploadRecord) {
        uploadHistory.removeAll { $0.id == record.id }
        historyStore.save(uploadHistory)
        lastUploadedURL = latestActiveRecord()?.cdnURL ?? ""
        statusMessage = "已移除一条历史记录"
    }

    func clearHistory() {
        uploadHistory = []
        historyStore.save(uploadHistory)
        lastUploadedURL = ""
        statusMessage = "历史记录已清空"
    }

    private func upload(fileURL: URL, sourceName: String, cleanupURL: URL?) {
        Task {
            await uploadImpl(fileURL: fileURL, sourceName: sourceName, cleanupURL: cleanupURL)
        }
    }

    private func uploadImpl(fileURL: URL, sourceName: String, cleanupURL: URL?) async {
        defer {
            isUploading = false
            if let cleanupURL {
                try? FileManager.default.removeItem(at: cleanupURL)
            }
        }

        do {
            let metadata = extractMetadata(fileURL: fileURL, sourceName: sourceName)
            let credentials = try resolvedCredentials()
            isUploading = true
            statusMessage = "正在上传 \(sourceName)..."

            let result = try await OSSUploader.upload(fileURL: fileURL, credentials: credentials)
            let record = UploadRecord(
                sourceName: sourceName,
                objectKey: result.objectKey,
                cdnURL: result.cdnURL,
                metadata: metadata
            )
            uploadHistory.insert(record, at: 0)
            historyStore.save(uploadHistory)
            lastUploadedURL = result.cdnURL

            if config.autoCopyAfterUpload {
                copy(record: record, format: config.defaultLinkFormat, silent: true)
                statusMessage = "上传成功，\(config.defaultLinkFormat.title) 已复制"
            } else {
                statusMessage = "上传成功"
            }
        } catch {
            statusMessage = error.localizedDescription
        }
    }

    private func copy(record: UploadRecord, format: LinkFormat, silent: Bool) {
        guard !record.isDeleted else {
            if !silent {
                statusMessage = "该文件已删除，无法复制链接"
            }
            return
        }
        let content = record.render(format: format)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(content, forType: .string)
        if !silent {
            statusMessage = "\(format.title) 已复制到剪贴板"
        }
    }

    private func deleteFromOSSImpl(record: UploadRecord) async {
        deletingRecordIDs.insert(record.id)
        defer {
            deletingRecordIDs.remove(record.id)
        }

        do {
            let credentials = try resolvedCredentials()
            statusMessage = "正在删除 \(record.sourceName)..."
            try await OSSUploader.delete(objectKey: record.objectKey, credentials: credentials)
            markRecordDeleted(record.id)
            statusMessage = "已删除 OSS 文件"
        } catch {
            statusMessage = error.localizedDescription
        }
    }

    private func markRecordDeleted(_ id: UUID) {
        guard let index = uploadHistory.firstIndex(where: { $0.id == id }) else {
            return
        }
        guard !uploadHistory[index].isDeleted else {
            return
        }

        uploadHistory[index].isDeleted = true
        uploadHistory[index].deletedAt = Date()
        historyStore.save(uploadHistory)

        if uploadHistory[index].cdnURL == lastUploadedURL {
            lastUploadedURL = latestActiveRecord()?.cdnURL ?? ""
        }
    }

    private func latestActiveRecord() -> UploadRecord? {
        uploadHistory.first(where: { !$0.isDeleted })
    }

    private func extractMetadata(fileURL: URL, sourceName: String) -> UploadAssetMetadata {
        let format = inferFormat(fileURL: fileURL, sourceName: sourceName)
        let fileSizeBytes: Int64?
        if let fileSize = (try? fileURL.resourceValues(forKeys: [.fileSizeKey]))?.fileSize {
            fileSizeBytes = Int64(fileSize)
        } else {
            fileSizeBytes = nil
        }

        var width: Int?
        var height: Int?

        if
            let imageSource = CGImageSourceCreateWithURL(fileURL as CFURL, nil),
            let properties = CGImageSourceCopyPropertiesAtIndex(imageSource, 0, nil) as? [CFString: Any]
        {
            if let value = properties[kCGImagePropertyPixelWidth] as? NSNumber {
                width = value.intValue
            } else if let value = properties[kCGImagePropertyPixelWidth] as? Int {
                width = value
            }

            if let value = properties[kCGImagePropertyPixelHeight] as? NSNumber {
                height = value.intValue
            } else if let value = properties[kCGImagePropertyPixelHeight] as? Int {
                height = value
            }
        }

        return UploadAssetMetadata(
            format: format,
            pixelWidth: width,
            pixelHeight: height,
            fileSizeBytes: fileSizeBytes
        )
    }

    private func inferFormat(fileURL: URL, sourceName: String) -> String? {
        let sourcePathExtension = URL(fileURLWithPath: sourceName).pathExtension
        let ext = fileURL.pathExtension.isEmpty ? sourcePathExtension : fileURL.pathExtension
        guard !ext.isEmpty else {
            return nil
        }

        if let type = UTType(filenameExtension: ext.lowercased()) {
            if let preferredExt = type.preferredFilenameExtension {
                return preferredExt.uppercased()
            }
        }

        return ext.uppercased()
    }

    private func firstImageFileURLFromPasteboard() -> URL? {
        guard
            let fileURLs = NSPasteboard.general.readObjects(forClasses: [NSURL.self], options: nil) as? [URL]
        else {
            return nil
        }

        return fileURLs.first { url in
            isImageURL(url)
        }
    }

    private func isImageURL(_ url: URL) -> Bool {
        guard !url.pathExtension.isEmpty else {
            return false
        }
        guard let type = UTType(filenameExtension: url.pathExtension.lowercased()) else {
            return false
        }
        return type.conforms(to: .image)
    }

    private func pngData(from image: NSImage) -> Data? {
        guard let tiffData = image.tiffRepresentation else {
            return nil
        }
        guard let bitmap = NSBitmapImageRep(data: tiffData) else {
            return nil
        }
        return bitmap.representation(using: .png, properties: [:])
    }

    private func resolvedCredentials() throws -> OSSCredentials {
        let normalizedConfig = normalized(config)

        guard !normalizedConfig.normalizedEndpoint.isEmpty else {
            throw AppError.invalidConfig("请填写 OSS Endpoint，例如 oss-cn-hangzhou.aliyuncs.com")
        }
        guard !normalizedConfig.normalizedBucket.isEmpty else {
            throw AppError.invalidConfig("请填写 Bucket")
        }
        guard !normalizedConfig.accessKeyId.trimmed.isEmpty else {
            throw AppError.invalidConfig("请填写 AccessKey ID")
        }
        guard !normalizedConfig.accessKeySecret.trimmed.isEmpty else {
            throw AppError.invalidConfig("请填写 AccessKey Secret")
        }
        guard !normalizedConfig.normalizedCDNBaseURL.isEmpty else {
            throw AppError.invalidConfig("请填写 CDN 域名，例如 https://cdn.example.com")
        }

        config = normalizedConfig
        accessKeySecret = normalizedConfig.accessKeySecret
        return OSSCredentials(config: normalizedConfig, accessKeySecret: normalizedConfig.accessKeySecret)
    }

    private func normalized(_ config: OSSConfig) -> OSSConfig {
        var value = config
        value.endpoint = value.normalizedEndpoint
        value.bucket = value.normalizedBucket
        value.accessKeyId = value.accessKeyId.trimmed
        value.accessKeySecret = accessKeySecret.trimmed
        value.cdnBaseURL = value.normalizedCDNBaseURL
        value.objectPrefix = value.normalizedObjectPrefix
        value.securityToken = value.securityToken.trimmed
        return value
    }

    private func applyLaunchAtLoginSettingIfNeeded(desired: Bool) -> (message: String?, success: Bool) {
        let state = launchAtLoginService.currentState()
        let currentEnabled = (state == .enabled)
        if currentEnabled == desired {
            if desired && state == .requiresApproval {
                return ("开机自启待系统批准，请在“系统设置 > 通用 > 登录项”中允许", true)
            }
            return (nil, true)
        }

        do {
            try launchAtLoginService.setEnabled(desired)
            let newState = launchAtLoginService.currentState()
            switch newState {
            case .enabled:
                config.launchAtLogin = true
                return ("已开启开机自启", true)
            case .requiresApproval:
                config.launchAtLogin = true
                return ("开机自启待系统批准，请在“系统设置 > 通用 > 登录项”中允许", true)
            case .disabled:
                config.launchAtLogin = false
                return ("已关闭开机自启", true)
            case .unavailable:
                config.launchAtLogin = false
                return ("当前运行方式不支持开机自启（请使用打包后的 .app）", false)
            }
        } catch {
            config.launchAtLogin = (launchAtLoginService.currentState() == .enabled)
            return ("开机自启设置失败: \(error.localizedDescription)", false)
        }
    }
}

enum AppError: LocalizedError {
    case invalidConfig(String)

    var errorDescription: String? {
        switch self {
        case .invalidConfig(let message):
            return message
        }
    }
}
