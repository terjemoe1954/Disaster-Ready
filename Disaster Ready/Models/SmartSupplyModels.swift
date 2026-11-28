import Foundation

enum SupplyRecommendationPriority: Int, Codable, CaseIterable, Comparable, Sendable {
    case critical
    case high
    case normal

    static func < (
        lhs: SupplyRecommendationPriority,
        rhs: SupplyRecommendationPriority
    ) -> Bool {
        lhs.rawValue < rhs.rawValue
    }

    var localizationKey: String {
        "smart_supply.priority.\(String(describing: self))"
    }
}

enum SmartSupplyListKind: String, Codable, Sendable {
    case homePreparedness
    case grabEvacuation
}

struct SupplyRecommendation: Codable, Equatable, Identifiable, Sendable {
    let id: String
    let nameKey: String
    let categoryKey: String
    let priority: SupplyRecommendationPriority
    let listKind: SmartSupplyListKind
}

struct SmartSupplyPlan: Equatable, Sendable {
    let emergencyType: EmergencyType
    let home: [SupplyRecommendation]
    let grab: [SupplyRecommendation]
    let safetyNoticeKey: String
}

enum SupplyOwnershipMatcher {
    static func isConfirmedAvailable(recommendation: SupplyRecommendation, in savedSupplies: [SupplyItem], language: AppLanguage) -> Bool {
        let location = recommendation.listKind == .homePreparedness ? SupplyLocation.home : .car
        return isConfirmedAvailable(recommendationName: recommendation.localizedName(in: language), in: savedSupplies.filter { $0.storageLocation == location.rawValue })
    }

    static func isConfirmedAvailable(
        recommendationName: String,
        in savedSupplies: [SupplyItem]
    ) -> Bool {
        let expected = SupplyIdentity.normalize(recommendationName)
        guard !expected.isEmpty else { return false }

        return savedSupplies.contains { supply in
            supply.isPacked && SupplyIdentity.matches(supply.name, recommendationName)
        }
    }


}
