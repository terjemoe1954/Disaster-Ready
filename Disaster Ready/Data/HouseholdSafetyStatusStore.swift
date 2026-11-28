import Foundation

enum HouseholdSafetyStatus: String, Codable, CaseIterable, Identifiable {
    case notChecked
    case safe
    case needsHelp
    case unreachable

    var id: String { rawValue }
}

struct HouseholdSafetySnapshot: Codable, Equatable {
    var statuses: [String: HouseholdSafetyStatus]
    var updatedAt: Date?

    static let empty = HouseholdSafetySnapshot(statuses: [:], updatedAt: nil)
}

enum HouseholdSafetyStatusStore {
    private static let storageKey = "householdSafetySnapshot"
    private static let importedKey = "householdSafetySnapshotImported"

    static func wasImported(defaults: UserDefaults = .standard) -> Bool { defaults.bool(forKey: importedKey) }

    static func load(defaults: UserDefaults = .standard) -> HouseholdSafetySnapshot {
        guard let data = defaults.data(forKey: storageKey),
              let snapshot = try? JSONDecoder().decode(HouseholdSafetySnapshot.self, from: data) else {
            return .empty
        }
        return snapshot
    }

    static func save(_ snapshot: HouseholdSafetySnapshot, defaults: UserDefaults = .standard, fromBackup: Bool = false) {
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        defaults.set(data, forKey: storageKey)
        defaults.set(fromBackup, forKey: importedKey)
    }

    static func clear(defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: storageKey)
        defaults.removeObject(forKey: importedKey)
    }
}
