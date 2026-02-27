import Foundation

final class ConfigStore {
    private let defaults = UserDefaults.standard
    private let fileManager = FileManager.default
    private let legacyConfigKey = "oss.menu.config.v1"
    private let legacySecretFallbackKey = "oss.access.key.secret.fallback.v1"
    private let configDirectoryName = "PicPi"
    private let configFileName = "config.json"

    private lazy var configFileURL: URL = {
        let appSupport = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? fileManager.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support", isDirectory: true)
        return appSupport
            .appendingPathComponent(configDirectoryName, isDirectory: true)
            .appendingPathComponent(configFileName, isDirectory: false)
    }()

    func loadConfig() -> OSSConfig {
        if let data = try? Data(contentsOf: configFileURL),
           let config = try? JSONDecoder().decode(OSSConfig.self, from: data) {
            return config
        }

        guard let legacy = loadLegacyConfig() else {
            return OSSConfig()
        }

        try? saveConfig(legacy)
        clearLegacyStorage()
        return legacy
    }

    func saveConfig(_ config: OSSConfig) throws {
        let directoryURL = configFileURL.deletingLastPathComponent()
        try fileManager.createDirectory(at: directoryURL, withIntermediateDirectories: true)

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(config)
        try data.write(to: configFileURL, options: .atomic)
    }

    private func loadLegacyConfig() -> OSSConfig? {
        guard let data = defaults.data(forKey: legacyConfigKey),
              var config = try? JSONDecoder().decode(OSSConfig.self, from: data) else {
            return nil
        }

        if config.accessKeySecret.trimmed.isEmpty {
            config.accessKeySecret = defaults.string(forKey: legacySecretFallbackKey)?.trimmed ?? ""
        }
        return config
    }

    private func clearLegacyStorage() {
        defaults.removeObject(forKey: legacyConfigKey)
        defaults.removeObject(forKey: legacySecretFallbackKey)
    }
}
