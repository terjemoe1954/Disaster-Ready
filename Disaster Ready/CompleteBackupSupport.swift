import Foundation
import SwiftData

struct BackupPreferences: Codable, Equatable {
    var selectedEmergencyType: EmergencyType
    var preferredLanguageCode: String
    var preferredAppearance: String
    var includePlanSummaryInMessages: Bool
    var showOnlyMissingSupplies: Bool
    var supplyReviewRemindersEnabled: Bool

    static func capture(selectedEmergencyType: EmergencyType, language: AppLanguage, defaults: UserDefaults = .standard) -> Self {
        .init(selectedEmergencyType: selectedEmergencyType, preferredLanguageCode: language.rawValue,
              preferredAppearance: defaults.string(forKey: "preferredAppearance") ?? "system",
              includePlanSummaryInMessages: defaults.object(forKey: "includePlanSummaryInMessages") as? Bool ?? true,
              showOnlyMissingSupplies: defaults.bool(forKey: "showOnlyMissingSupplies"),
              supplyReviewRemindersEnabled: defaults.bool(forKey: "supplyReviewRemindersEnabled"))
    }
    func apply(to defaults: UserDefaults = .standard) {
        defaults.set(selectedEmergencyType.rawValue, forKey: "selectedEmergencyType")
        defaults.set(preferredLanguageCode, forKey: "preferredLanguageCode")
        defaults.set(preferredAppearance, forKey: "preferredAppearance")
        defaults.set(includePlanSummaryInMessages, forKey: "includePlanSummaryInMessages")
        defaults.set(showOnlyMissingSupplies, forKey: "showOnlyMissingSupplies")
        defaults.set(supplyReviewRemindersEnabled, forKey: "supplyReviewRemindersEnabled")
    }
}

extension FamilyContactSnapshot {
    init(_ value: FamilyContact) { self.init(name: value.name, role: value.role, phoneNumber: value.phoneNumber, notes: value.notes, isHouseholdMember: value.isHouseholdMember, birthDate: value.birthDate, address: value.address, photoData: value.photoData, id: value.id) }
    func makeModel() -> FamilyContact { FamilyContact(id: id ?? UUID(), name: name, role: role, phoneNumber: phoneNumber, notes: notes, isHouseholdMember: isHouseholdMember ?? true, birthDate: birthDate, address: address, photoData: photoData) }
}
extension ImportantNumberSnapshot {
    init(_ value: ImportantNumber) { self.init(label: value.label, phoneNumber: value.phoneNumber, notes: value.notes, id: value.id) }
    func makeModel() -> ImportantNumber { ImportantNumber(id: id ?? UUID(), label: label, phoneNumber: phoneNumber, notes: notes) }
}
extension HouseholdRoleSnapshot {
    init(_ value: HouseholdRole) { self.init(title: value.title, person: value.person, task: value.task, systemImage: value.systemImage, id: value.id) }
    func makeModel() -> HouseholdRole { HouseholdRole(id: id ?? UUID(), title: title, person: person, task: task, systemImage: systemImage) }
}
extension SupplyItemSnapshot {
    init(_ value: SupplyItem) { self.init(name: value.name, detail: value.detail, isPacked: value.isPacked, storageLocation: value.storageLocation, quantity: value.quantity, reviewDate: value.reviewDate, id: value.id) }
    func makeModel() -> SupplyItem { SupplyItem(id: id ?? UUID(), name: name, detail: detail, isPacked: isPacked, storageLocation: storageLocation, quantity: quantity ?? "", reviewDate: reviewDate) }
}
extension HouseholdPlanSnapshot {
    init(_ value: HouseholdPlan) { self.init(scenarioIdentifier: value.scenarioIdentifier, reunionPoint: value.reunionPoint, evacuationDestination: value.evacuationDestination, shelterZone: value.shelterZone, gasShutoffNote: value.gasShutoffNote, medicalLead: value.medicalLead, petLead: value.petLead, familyPassword: value.familyPassword, alternativeAccommodation: value.alternativeAccommodation, familyFriendLocation: value.familyFriendLocation, secondaryHome: value.secondaryHome, safePlaceNote: value.safePlaceNote, waterStopcockNote: value.waterStopcockNote, mainElectricalPanelNote: value.mainElectricalPanelNote, lastReviewedAt: value.lastReviewedAt, id: value.id) }
    func makeModel() -> HouseholdPlan { HouseholdPlan(id: id ?? UUID(), scenarioIdentifier: scenarioIdentifier, reunionPoint: reunionPoint, evacuationDestination: evacuationDestination, shelterZone: shelterZone, gasShutoffNote: gasShutoffNote, medicalLead: medicalLead, petLead: petLead, familyPassword: familyPassword, alternativeAccommodation: alternativeAccommodation, familyFriendLocation: familyFriendLocation, secondaryHome: secondaryHome, safePlaceNote: safePlaceNote, waterStopcockNote: waterStopcockNote, mainElectricalPanelNote: mainElectricalPanelNote, lastReviewedAt: lastReviewedAt) }
}

@MainActor
enum CompleteBackupTransfer {
    static func capture(context: ModelContext, household: HouseholdProfile, payment: PaymentPreparednessChecklist, preferences: BackupPreferences, documents: ProtectedDocumentLibrary? = nil, defaults: UserDefaults = .standard) throws -> DisasterBackupPayload {
        let library = documents ?? .shared
        try context.save()
        let payload = DisasterBackupPayload(householdMemberCount: household.householdSize, householdProfile: household, exportDate: Date(),
            familyContacts: try context.fetch(FetchDescriptor<FamilyContact>()).map(FamilyContactSnapshot.init),
            importantNumbers: try context.fetch(FetchDescriptor<ImportantNumber>()).map(ImportantNumberSnapshot.init),
            householdPlans: try context.fetch(FetchDescriptor<HouseholdPlan>()).map(HouseholdPlanSnapshot.init),
            householdRoles: try context.fetch(FetchDescriptor<HouseholdRole>()).map(HouseholdRoleSnapshot.init),
            supplies: try context.fetch(FetchDescriptor<SupplyItem>()).map(SupplyItemSnapshot.init),
            drillCompletionDates: DrillCompletionStore.load(defaults: defaults), paymentPreparedness: payment,
            documentCopies: try library.snapshots(), shoppingListSelection: ShoppingListSelectionStore.load(defaults: defaults).sorted(),
            preferences: preferences, householdSafetySnapshot: HouseholdSafetyStatusStore.load(defaults: defaults))
        try payload.validateForImport()
        guard try payload.encodedData().count <= 100 * 1024 * 1024 else { throw DocumentLibraryError.tooLarge }
        return payload
    }

    /// Model and document writes succeed together; failed imports retain existing records.
    static func restoreRecords(_ payload: DisasterBackupPayload, context: ModelContext, documents: ProtectedDocumentLibrary? = nil) throws {
        let library = documents ?? .shared
        try payload.validateForImport()
        var added: [UUID] = []
        do {
            try context.transaction {
                try context.fetch(FetchDescriptor<FamilyContact>()).forEach(context.delete)
                try context.fetch(FetchDescriptor<ImportantNumber>()).forEach(context.delete)
                try context.fetch(FetchDescriptor<HouseholdPlan>()).forEach(context.delete)
                try context.fetch(FetchDescriptor<HouseholdRole>()).forEach(context.delete)
                try context.fetch(FetchDescriptor<SupplyItem>()).forEach(context.delete)
                payload.familyContacts.map { $0.makeModel() }.forEach(context.insert)
                payload.importantNumbers.map { $0.makeModel() }.forEach(context.insert)
                payload.householdPlans.map { $0.makeModel() }.forEach(context.insert)
                payload.householdRoles.map { $0.makeModel() }.forEach(context.insert)
                payload.supplies.map { $0.makeModel() }.forEach(context.insert)
                added = try library.merge(payload.documentCopies ?? [])
            }
        } catch {
            library.rollbackAddedCopies(added)
            context.rollback()
            throw error
        }
    }
    static func restoreChoices(_ payload: DisasterBackupPayload, defaults: UserDefaults = .standard) {
        // Absent fields in older backups do not erase choices they never contained.
        if let selection = payload.shoppingListSelection { ShoppingListSelectionStore.save(Set(selection), defaults: defaults) }
        payload.preferences?.apply(to: defaults)
        if let profile = payload.householdProfile { HouseholdProfileStore.save(profile, defaults: defaults) }
        else if let count = payload.householdMemberCount {
            var profile = HouseholdProfileStore.load(defaults: defaults)
            profile.householdSize = count
            HouseholdProfileStore.save(profile, defaults: defaults)
        }
        if let dates = payload.drillCompletionDates { DrillCompletionStore.save(dates, defaults: defaults) }
        if let payment = payload.paymentPreparedness {
            PaymentPreparednessStore.save(payment.normalized(for: payload.householdProfile?.countryCode ?? payment.countryCode), defaults: defaults)
        }
        if let status = payload.householdSafetySnapshot { HouseholdSafetyStatusStore.save(status, defaults: defaults, fromBackup: true) }
    }
}
