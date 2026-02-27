import Foundation

final class UploadHistoryStore {
    private let defaults = UserDefaults.standard
    private let historyKey = "oss.menu.history.v1"
    private let maxCount = 200

    func load() -> [UploadRecord] {
        guard let data = defaults.data(forKey: historyKey) else {
            return []
        }

        do {
            return try JSONDecoder().decode([UploadRecord].self, from: data)
        } catch {
            return []
        }
    }

    func save(_ records: [UploadRecord]) {
        let trimmed = Array(records.prefix(maxCount))
        guard let data = try? JSONEncoder().encode(trimmed) else {
            return
        }
        defaults.set(data, forKey: historyKey)
    }
}
