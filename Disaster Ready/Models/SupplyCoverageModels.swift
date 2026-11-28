import Foundation

enum PreparednessSupplyGroup: String, CaseIterable, Identifiable, Sendable {
    case water
    case food
    case warmthAndLight
    case healthAndHygiene
    case informationAndContact

    var id: String { rawValue }

    static func group(for categoryKey: String) -> PreparednessSupplyGroup {
        if categoryKey.hasSuffix(".water") { return .water }
        if categoryKey.hasSuffix(".food") { return .food }
        if categoryKey.hasSuffix(".warmth") || categoryKey.hasSuffix(".light") || categoryKey.hasSuffix(".power") {
            return .warmthAndLight
        }
        if categoryKey.hasSuffix(".health") || categoryKey.hasSuffix(".hygiene") {
            return .healthAndHygiene
        }
        return .informationAndContact
    }
}

struct SupplyCoverageItem: Identifiable, Equatable, Sendable {
    let recommendation: SupplyRecommendation
    let group: PreparednessSupplyGroup
    let isRecorded: Bool

    var isEssential: Bool { recommendation.priority != .normal }
    var id: String { recommendation.id }
    var recommendedCount: Int { 1 }
    var recordedCount: Int { isRecorded ? 1 : 0 }
    var missingCount: Int { max(0, recommendedCount - recordedCount) }
}

struct SupplyCoverageSummary: Equatable, Sendable {
    let items: [SupplyCoverageItem]

    var recommendedCount: Int { items.reduce(0) { $0 + $1.recommendedCount } }
    var recordedCount: Int { items.reduce(0) { $0 + $1.recordedCount } }
    var missingCount: Int { max(0, recommendedCount - recordedCount) }
    var missingItems: [SupplyCoverageItem] { items.filter { $0.missingCount > 0 } }

    func items(in group: PreparednessSupplyGroup) -> [SupplyCoverageItem] {
        items.filter { $0.group == group }
    }
}

enum SupplyCoverageCalculator {
    static func summary(
        recommendations: [SupplyRecommendation],
        savedSupplies: [SupplyItem],
        language: AppLanguage
    ) -> SupplyCoverageSummary {
        var seenIDs = Set<String>()
        let items = recommendations.compactMap { recommendation -> SupplyCoverageItem? in
            guard seenIDs.insert(recommendation.id).inserted else { return nil }
            let isRecorded = SupplyOwnershipMatcher.isConfirmedAvailable(
                recommendationName: recommendation.localizedName(in: language),
                in: savedSupplies
            )
            return SupplyCoverageItem(
                recommendation: recommendation,
                group: .group(for: recommendation.categoryKey),
                isRecorded: isRecorded
            )
        }
        return SupplyCoverageSummary(items: items)
    }
}

enum ShoppingListSelectionStore {
    static let storageKey = "shoppingListSelection.v1"
    static let observableStorageKey = "shoppingListSelection.v2"
    static let didChangeNotification = Notification.Name("ShoppingListSelectionDidChange")

    static func load(defaults: UserDefaults = .standard) -> Set<String> {
        decode(defaults.string(forKey: observableStorageKey) ?? "")
            ?? Set(defaults.stringArray(forKey: storageKey) ?? [])
    }

    static func decode(_ value: String) -> Set<String>? {
        guard let data = value.data(using: .utf8), let ids = try? JSONDecoder().decode([String].self, from: data) else { return nil }
        return Set(ids)
    }

    static func encode(_ selection: Set<String>) -> String {
        String(decoding: try! JSONEncoder().encode(selection.sorted()), as: UTF8.self)
    }

    static func save(_ selection: Set<String>, defaults: UserDefaults = .standard) {
        defaults.set(selection.sorted(), forKey: storageKey)
        defaults.set(encode(selection), forKey: observableStorageKey)
        NotificationCenter.default.post(name: didChangeNotification, object: nil)
    }
}
