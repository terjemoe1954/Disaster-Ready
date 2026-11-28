import Foundation
import SwiftData
import PDFKit
import UIKit
import Testing
@testable import Disaster_Ready

@MainActor
struct CompleteBackupTests {
    private func container(at url: URL) throws -> ModelContainer {
        let schema = Schema([FamilyContact.self, ImportantNumber.self, HouseholdPlan.self, HouseholdRole.self, SupplyItem.self])
        return try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, url: url))
    }
    private func pdf() throws -> Data {
        try PreparednessReportPDF.render(.init(title: "FIKTIV DOKUMENTKOPI", scenario: "Kun testdata", sections: [.init(title: "Test", lines: ["Ingen personopplysninger"])], footer: "Test"))
    }
    private func defaults() -> (UserDefaults, String) {
        let name = "complete-backup-test-" + UUID().uuidString
        return (UserDefaults(suiteName: name)!, name)
    }
    @Test func observableShoppingChoicesPreserveLegacyAndFollowImportsWithoutEchoWrites() throws {
        let (store, name) = defaults()
        defer { store.removePersistentDomain(forName: name) }
        store.set(["water"], forKey: ShoppingListSelectionStore.storageKey)
        #expect(ShoppingListSelectionStore.load(defaults: store) == ["water"])
        let imported: Set<String> = ["batteries", "firstAid", "hygiene", "medicines", "petHomeSupplies", "radio", "shelfStableFood"]
        ShoppingListSelectionStore.save(imported, defaults: store)
        let raw = try #require(store.string(forKey: ShoppingListSelectionStore.observableStorageKey))
        #expect(ShoppingListSelectionStore.decode(raw) == imported)
        #expect(ShoppingListSelectionStore.load(defaults: store) == imported)
        // A stale legacy view cannot replace the authoritative imported selection.
        store.set(["water"], forKey: ShoppingListSelectionStore.storageKey)
        #expect(ShoppingListSelectionStore.load(defaults: store) == imported)
        ShoppingListSelectionStore.save([], defaults: store)
        #expect(ShoppingListSelectionStore.load(defaults: store).isEmpty)
        #expect(ShoppingListSelectionStore.decode(store.string(forKey: ShoppingListSelectionStore.observableStorageKey)!) == [])
    }

    @Test func allHouseholdDataAndChoicesSurvivePortableBackupBetweenIndependentStores() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let source = try container(at: directory.appendingPathComponent("source.store"))
        let target = try container(at: directory.appendingPathComponent("target.store"))
        let sourceContext = ModelContext(source), targetContext = ModelContext(target)
        sourceContext.autosaveEnabled = false; targetContext.autosaveEnabled = false
        let (sourceDefaults, sourceName) = defaults(), (targetDefaults, targetName) = defaults()
        defer { sourceDefaults.removePersistentDomain(forName: sourceName); targetDefaults.removePersistentDomain(forName: targetName) }
        let sourceDocuments = ProtectedDocumentLibrary(directory: directory.appendingPathComponent("source-documents"), key: Data(repeating: 3, count: 32))
        let targetDocuments = ProtectedDocumentLibrary(directory: directory.appendingPathComponent("target-documents"), key: Data(repeating: 4, count: 32))
        let documentData = try pdf()
        let document = try sourceDocuments.add(pdfData: documentData, title: "Fiktivt dokument")
        let date = Date(timeIntervalSince1970: 1_000_000)
        let person = FamilyContact(name: "Testperson", role: "Familie", phoneNumber: "11122233", notes: "Bevar merknad", birthDate: date, address: "Teststed 1")
        let picture = UIGraphicsImageRenderer(size: CGSize(width: 40, height: 40)).image { context in
            UIColor.systemBlue.setFill(); context.fill(CGRect(x: 0, y: 0, width: 40, height: 40))
        }
        person.photoData = try PhotoImportSupport.portrait(try #require(picture.pngData()))
        sourceContext.insert(person)
        sourceContext.insert(FamilyContact(name: "Ekstern test", role: "Venn", phoneNumber: "44455566", notes: "Ekstern merknad", isHouseholdMember: false, address: "Teststed 2"))
        sourceContext.insert(ImportantNumber(label: "Fiktivt nummer", phoneNumber: "12345678", notes: "Telefonmerknad"))
        sourceContext.insert(HouseholdRole(title: "Transport", person: "Testperson", task: "Hjelp familien", systemImage: "car"))
        for type in EmergencyType.allCases {
            sourceContext.insert(HouseholdPlan(scenarioIdentifier: type.rawValue, reunionPoint: "Møte " + type.rawValue, evacuationDestination: "Alternativ " + type.rawValue, shelterZone: "Eget sted", gasShutoffNote: "Ventil", medicalLead: "Testperson", petLead: "Ekstern test", familyPassword: "FIKTIV FAMILIEKODE", alternativeAccommodation: "Overnatting", familyFriendLocation: "Venner", secondaryHome: "Hytte", safePlaceNote: "Stedsmerknad", waterStopcockNote: "Vannventil", mainElectricalPanelNote: "Sikringer", lastReviewedAt: date))
        }
        sourceContext.insert(SupplyItem(name: "Vann", detail: "Bod - bevares", isPacked: true, storageLocation: SupplyLocation.home.rawValue, quantity: "20 liter", reviewDate: date))
        sourceContext.insert(SupplyItem(name: "Egen ting", detail: "Eget notat", isPacked: false, storageLocation: SupplyLocation.car.rawValue, quantity: "2", reviewDate: date))
        let selected: Set<String> = ["water", "hygiene", "paymentPreparedness"]
        ShoppingListSelectionStore.save(selected, defaults: sourceDefaults)
        DrillCompletionStore.save(["offline-meeting": date], defaults: sourceDefaults)
        let status = HouseholdSafetySnapshot(statuses: [person.id.uuidString: .needsHelp], updatedAt: date)
        HouseholdSafetyStatusStore.save(status, defaults: sourceDefaults)
        var profile = HouseholdProfile(countryCode: "NO", municipality: "Testkommune", householdSize: 3, hasChildren: true, hasPets: true, hasSpecialAssistanceNeeds: true, preparednessBuddy: "Testvenn", municipalInformationPoint: "Testpunkt", offlineDirections: "Fiktiv rute", individualNeedsNote: "Personlige behov")
        var point = PublicAssistancePoint(); point.name = "Fiktivt mottak"; point.address = "Testgate 3"; point.source = "Testkilde"; point.checkedAt = date; profile.publicAssistancePoint = point
        let payment = PaymentPreparednessChecklist(countryCode: "NO", completedItemIDs: ["cashAvailable", "multipleCards"])
        let preferences = BackupPreferences(selectedEmergencyType: .flood, preferredLanguageCode: "nb", preferredAppearance: "dark", includePlanSummaryInMessages: true, showOnlyMissingSupplies: false, supplyReviewRemindersEnabled: false)
        let exported = try CompleteBackupTransfer.capture(context: sourceContext, household: profile, payment: payment, preferences: preferences, documents: sourceDocuments, defaults: sourceDefaults)
        let payload = try DisasterBackupPayload.decode(from: exported.encodedData())
        targetContext.insert(FamilyContact(name: "Tidligere lokal test", role: "", phoneNumber: "", notes: "")); try targetContext.save()
        try CompleteBackupTransfer.restoreRecords(payload, context: targetContext, documents: targetDocuments)
        CompleteBackupTransfer.restoreChoices(payload, defaults: targetDefaults)
        let freshTarget = ModelContext(target)
        let recoveredProfile = HouseholdProfileStore.load(defaults: targetDefaults)
        let recovered = try CompleteBackupTransfer.capture(context: freshTarget, household: recoveredProfile, payment: PaymentPreparednessStore.load(countryCode: "NO", defaults: targetDefaults), preferences: .capture(selectedEmergencyType: EmergencyType(rawValue: targetDefaults.string(forKey: "selectedEmergencyType")!)!, language: .norwegian, defaults: targetDefaults), documents: targetDocuments, defaults: targetDefaults)
        func same<T: Equatable>(_ a: [T], _ b: [T]) -> Bool { a.count == b.count && a.allSatisfy { b.contains($0) } }
        #expect(same(payload.familyContacts, recovered.familyContacts))
        #expect(same(payload.importantNumbers, recovered.importantNumbers))
        #expect(same(payload.householdPlans, recovered.householdPlans))
        #expect(same(payload.householdRoles, recovered.householdRoles))
        #expect(same(payload.supplies, recovered.supplies))
        #expect(payload.householdProfile == recovered.householdProfile)
        #expect(payload.paymentPreparedness == recovered.paymentPreparedness)
        #expect(payload.shoppingListSelection == recovered.shoppingListSelection)
        #expect(payload.preferences == recovered.preferences)
        #expect(payload.drillCompletionDates == recovered.drillCompletionDates)
        #expect(payload.householdSafetySnapshot == recovered.householdSafetySnapshot)
        #expect(HouseholdSafetyStatusStore.wasImported(defaults: targetDefaults))
        #expect(payload.documentCopies == recovered.documentCopies)
        #expect(try targetDocuments.pdfData(for: document.id) == documentData)
        #expect(ShoppingListSelectionStore.load(defaults: targetDefaults) == selected)
        #expect(recovered.householdPlans.allSatisfy { $0.familyPassword == "FIKTIV FAMILIEKODE" })
        #expect(recovered.supplies.first { $0.name == "Vann" }?.quantity == "20 liter")
        #expect(recovered.supplies.first { $0.name == "Vann" }?.isPacked == true)
        let originalRecommendations = SupplyPrioritizer.recommendations(for: preferences.selectedEmergencyType, household: profile)
        let restoredRecommendations = SupplyPrioritizer.recommendations(for: recovered.preferences!.selectedEmergencyType, household: recoveredProfile)
        #expect(originalRecommendations == restoredRecommendations)
        #expect(originalRecommendations.home.contains { $0.priority == .normal })
        #expect(originalRecommendations.home.contains { $0.priority != .normal })
    }
    @Test func failedDocumentRestorePreservesExistingDatabaseAndCopies() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let target = try container(at: directory.appendingPathComponent("target.store"))
        let context = ModelContext(target); context.autosaveEnabled = false
        let original = FamilyContact(name: "Behold original", role: "Familie", phoneNumber: "12345678", notes: "Bevar dette")
        context.insert(original); try context.save(); let originalID = original.id
        let folder = directory.appendingPathComponent("copies")
        let library = ProtectedDocumentLibrary(directory: folder, key: Data(repeating: 1, count: 32))
        let record = try library.add(pdfData: pdf(), title: "Eksisterende kopi")
        let wrongKey = ProtectedDocumentLibrary(directory: folder, key: Data(repeating: 2, count: 32))
        var payload = DisasterBackupPayload.empty; payload.householdMemberCount = 1
        payload.familyContacts = [.init(name: "Ny test", role: "", phoneNumber: "", notes: "")]
        payload.documentCopies = [.init(record: .init(id: UUID(), title: "Ny kopi", createdAt: Date(), pageCount: 1), pdfData: try pdf())]
        #expect(throws: (any Error).self) { try CompleteBackupTransfer.restoreRecords(payload, context: context, documents: wrongKey) }
        let fresh = ModelContext(target)
        let kept = try #require(fresh.fetch(FetchDescriptor<FamilyContact>()).first)
        #expect(kept.id == originalID && kept.name == "Behold original" && kept.notes == "Bevar dette")
        #expect(try library.snapshots().map(\.record.id) == [record.id])
    }
    @Test func oldBackupDoesNotEraseChoicesItNeverContained() throws {
        let (store, name) = defaults(); defer { store.removePersistentDomain(forName: name) }
        ShoppingListSelectionStore.save(["water", "hygiene"], defaults: store)
        let old = Data(#"{"schemaVersion":6,"householdMemberCount":2,"exportDate":"2026-11-13T10:00:00Z","familyContacts":[],"importantNumbers":[],"householdPlans":[],"householdRoles":[],"supplies":[]}"#.utf8)
        let payload = try DisasterBackupPayload.decode(from: old); try payload.validateForImport()
        CompleteBackupTransfer.restoreChoices(payload, defaults: store)
        #expect(ShoppingListSelectionStore.load(defaults: store) == ["water", "hygiene"])
        #expect(HouseholdProfileStore.load(defaults: store).householdSize == 2)
    }
    @Test func combinedPlanIncludesAllLocationsAndHouseholdContactsWithoutLeakingPrivatePDFDetails() throws {
        let first = HouseholdPlan(scenarioIdentifier: EmergencyType.flood.rawValue, reunionPoint: "Møteplass FLOM", evacuationDestination: "Reisemål FLOM", shelterZone: "Innendørs FLOM", gasShutoffNote: "", medicalLead: "Testperson", petLead: "", familyPassword: "HEMMELIG TESTKODE", alternativeAccommodation: "Overnatting FLOM")
        let second = HouseholdPlan(scenarioIdentifier: EmergencyType.powerOutage.rawValue, reunionPoint: "Møteplass STRØM", evacuationDestination: "Reisemål STRØM", shelterZone: "", gasShutoffNote: "", medicalLead: "", petLead: "", familyPassword: "")
        let legacy = HouseholdPlan(scenarioIdentifier: "storm", reunionPoint: "Tidligere møtested", evacuationDestination: "", shelterZone: "", gasShutoffNote: "", medicalLead: "", petLead: "", familyPassword: "")
        let contact = FamilyContact(name: "Fiktiv familieperson", role: "Familie", phoneNumber: "11122233", notes: "")
        let outside = FamilyContact(name: "Fiktiv ekstern", role: "Venn", phoneNumber: "44455566", notes: "", isHouseholdMember: false, address: "Fiktiv adresse")
        let profile = HouseholdProfile(countryCode: "NO", householdSize: 2)
        func report(_ personal: Bool, codes: Bool = false, language: AppLanguage = .norwegian) -> PreparednessReportContent { CombinedFamilyPlan.content(plans: [first, second, legacy], household: profile, contacts: [contact, outside], roles: [], numbers: [], includePersonal: personal, includeFamilyCodes: codes, language: language) }
        func text(_ report: PreparednessReportContent) -> String { report.sections.flatMap { [$0.title] + $0.lines }.joined(separator: "\n") }
        let redacted = text(report(false, codes: true))
        #expect(!redacted.contains("Møteplass FLOM") && !redacted.contains(contact.name) && !redacted.contains("HEMMELIG TESTKODE"))
        let full = text(report(true))
        for expected in ["Møteplass FLOM", "Møteplass STRØM", "Overnatting FLOM", contact.name, outside.name, "Fiktiv adresse", "Tidligere møtested", "tidligere plan"] { #expect(full.contains(expected)) }
        #expect(!full.contains("HEMMELIG TESTKODE"))
        #expect(text(report(true, codes: true)).contains("HEMMELIG TESTKODE"))
        #expect(first.reunionPoint == "Møteplass FLOM")
        let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("Reports-QA")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for language in AppLanguage.allCases {
            let content = report(true, language: language)
            let data = try PreparednessReportPDF.render(content)
            #expect(PDFDocument(data: data)?.string?.contains("Møteplass FLOM") == true)
            try data.write(to: folder.appendingPathComponent("combined-family-\(language.rawValue).pdf"))
        }
    }
}
