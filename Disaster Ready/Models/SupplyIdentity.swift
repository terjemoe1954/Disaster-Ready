import Foundation

/// Only precise, known equivalents share an identity. Broad combined items
/// (e.g. "water and snacks" or "power and light") remain separate records.
enum SupplyIdentity {
    private static let preciseAliases: [(String, [String])] = [
        ("water", ["supply.water", "supply.drinkingWater", "supply_water"]),
        ("food", ["supply.shelfStableFood", "supply_shelf_food"]),
        ("cooking", ["supply.cookingMethod", "supply_cooking_backup"]),
        ("lighting", ["supply.lighting", "supply.batteryLighting"]),
    ]
    private static let smartIDs = [
        "warmth", "radio", "batteries", "powerBank", "medicines", "firstAid", "hygiene", "paymentPreparedness",
        "identification", "assistiveDevices", "phone", "chargerPowerBank", "warmClothing", "grabFood", "bankCards",
        "cash", "documentCopies", "petHomeSupplies", "petEvacuationSupplies", "childHomeSupplies",
        "childEvacuationSupplies", "essentialSupportSupplies", "assistanceInformation", "woodStoveFuel",
        "alternativeHeatingPreparedness", "evChargingPlan", "gasInstallationSupplies",
    ]
    private static let aliases: [String: String] = {
        var result: [String: String] = [:]
        let groups = preciseAliases + smartIDs.map { ($0, ["supply." + $0]) }
        for (id, keys) in groups {
            for key in keys {
                for language in AppLanguage.allCases {
                    let value = L10n.text(key, language: language)
                    guard value != key else { continue }
                    result[normalize(value)] = id
                }
            }
        }
        return result
    }()
    static func normalize(_ value: String) -> String {
        value.split(whereSeparator: \.isWhitespace).joined(separator: " ")
            .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))
    }
    static func key(for name: String) -> String { aliases[normalize(name)] ?? "custom:" + normalize(name) }
    static func matches(_ first: String, _ second: String) -> Bool {
        !normalize(first).isEmpty && !normalize(second).isEmpty && key(for: first) == key(for: second)
    }
    struct Group: Identifiable {
        let id: String
        var items: [SupplyItem]
    }
    static func groups(_ items: [SupplyItem]) -> [Group] {
        var result: [Group] = []
        var indexes: [String: Int] = [:]
        for item in items {
            let id =
                item.storageLocation + ":" + (normalize(item.name).isEmpty ? item.id.uuidString : key(for: item.name))
            if let index = indexes[id] {
                result[index].items.append(item)
            } else {
                indexes[id] = result.count
                result.append(Group(id: item.id.uuidString, items: [item]))
            }
        }
        return result
    }
}
