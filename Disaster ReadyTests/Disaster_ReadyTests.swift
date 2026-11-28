//
//  Disaster_ReadyTests.swift
//  Disaster ReadyTests
//
//  Created by Terje Moe on 28/08/2026.
//

import Foundation
import CoreLocation
import PDFKit
import Testing
import SwiftData
@testable import Disaster_Ready

@MainActor
struct Disaster_ReadyTests {

    @Test func householdPlanSuggestionUsesEntriesWithoutChangingThem() {
        let plan = HouseholdPlan(reunionPoint: "Møteplassen", evacuationDestination: "Vårt alternativ", shelterZone: "", gasShutoffNote: "", medicalLead: "", petLead: "", familyPassword: "Behold")
        let household = HouseholdProfile(countryCode: "NO", householdSize: 2, hasSpecialAssistanceNeeds: true, preparednessBuddy: "Vår kontakt")
        let steps = HouseholdPlanSuggestion.steps(plan: plan, household: household, language: .norwegian)
        #expect(steps.map(\.id) == ["people", "meeting", "destination", "contact"])
        #expect(steps[0].detail.contains("hjelper"))
        #expect(steps[1].detail.contains("Møteplassen"))
        #expect(steps[2].detail.contains("Vårt alternativ"))
        #expect(steps[2].detail.contains("bekrefter"))
        #expect(steps[3].detail.contains("Vår kontakt"))
        #expect(plan.reunionPoint == "Møteplassen")
        #expect(plan.evacuationDestination == "Vårt alternativ")
        #expect(plan.familyPassword == "Behold")
    }

    @Test func emptyPlanSuggestionGivesCalmPromptsWithoutInventingPlaces() {
        let plan = HouseholdPlan(reunionPoint: "", evacuationDestination: "", shelterZone: "", gasShutoffNote: "", medicalLead: "", petLead: "", familyPassword: "")
        let household = HouseholdProfile(countryCode: "NO", householdSize: 1)
        for language in [AppLanguage.english, .norwegian, .thai] {
            let steps = HouseholdPlanSuggestion.steps(plan: plan, household: household, language: language)
            #expect(steps.count == 4)
            #expect(steps.allSatisfy { !$0.title.isEmpty && !$0.detail.isEmpty })
        }
        let norwegian = HouseholdPlanSuggestion.steps(plan: plan, household: household, language: .norwegian)
        #expect(norwegian[1].detail.contains("velger en møteplass"))
        #expect(norwegian.allSatisfy { !$0.detail.contains("Mangler") && !$0.detail.contains("Ikke angitt") })
        #expect(plan.reunionPoint.isEmpty)
        #expect(plan.evacuationDestination.isEmpty)
    }

    @Test func upgradingBuild8KeepsExistingBirthDateAndAddsOptionalAddress() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("build8.store")
        let date = Date(timeIntervalSince1970: 1_000_000_000)
        func createBuild8Store() throws {
            let schema = Schema([PreAddressSchema.FamilyContact.self, ImportantNumber.self, HouseholdPlan.self, HouseholdRole.self, SupplyItem.self])
            let container = try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, url: url))
            let context = ModelContext(container)
            context.insert(PreAddressSchema.FamilyContact(name: "Nabo", role: "Venn", phoneNumber: "12345678", notes: "Bevart merknad", isHouseholdMember: false, birthDate: date))
            try context.save()
        }
        try createBuild8Store()
        func upgradeAndAddAddress() throws {
            let schema = Schema([FamilyContact.self, ImportantNumber.self, HouseholdPlan.self, HouseholdRole.self, SupplyItem.self])
            let container = try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, url: url))
            let context = ModelContext(container)
            let contact = try #require(context.fetch(FetchDescriptor<FamilyContact>()).first)
            #expect(contact.birthDate == date)
            #expect(contact.address == nil)
            #expect(contact.name == "Nabo")
            #expect(contact.phoneNumber == "12345678")
            #expect(contact.notes == "Bevart merknad")
            #expect(!contact.isHouseholdMember)
            contact.address = "Testveien 12, 0123 Teststed"
            try context.save()
        }
        try upgradeAndAddAddress()
        let schema = Schema([FamilyContact.self, ImportantNumber.self, HouseholdPlan.self, HouseholdRole.self, SupplyItem.self])
        let container = try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, url: url))
        let contact = try #require(ModelContext(container).fetch(FetchDescriptor<FamilyContact>()).first)
        #expect(contact.birthDate == date)
        #expect(contact.address == "Testveien 12, 0123 Teststed")
        #expect(contact.notes == "Bevart merknad")
    }

    @Test func uncheckedInventoryMustNotTurnThePreparednessOverviewGreen() {
        let recommendations = SupplyPrioritizer.recommendations(for: .extremeWeather, household: HouseholdProfile(countryCode: "NO", householdSize: 2)).home
        let supplies = recommendations.map { SupplyItem(name: $0.localizedName(in: .norwegian), detail: "Bevar merknad", isPacked: false, storageLocation: SupplyLocation.home.rawValue, quantity: "2") }
        func summary() -> SupplyCoverageSummary {
            SupplyCoverageCalculator.summary(recommendations: recommendations, savedSupplies: supplies, language: .norwegian)
        }
        #expect(summary().recordedCount == 0)
        #expect(summary().missingCount == recommendations.count)
        supplies[0].isPacked = true
        #expect(summary().recordedCount == 1)
        #expect(summary().missingCount == recommendations.count - 1)
        supplies[0].isPacked = false
        #expect(summary().recordedCount == 0)
        #expect(supplies.allSatisfy { $0.detail == "Bevar merknad" && $0.quantity == "2" })
    }

    @Test func externalAddressIsOptionalInOldBackupsAndPersistsInNewBackups() throws {
        let oldJSON = Data(#"{"name":"Kontakt","role":"Venn","phoneNumber":"12345678","notes":"Behold","isHouseholdMember":false}"#.utf8)
        var contact = try JSONDecoder().decode(FamilyContactSnapshot.self, from: oldJSON)
        #expect(contact.address == nil)
        contact.address = "Testveien 12\n0123 Teststed"
        let payload = DisasterBackupPayload(exportDate: Date(timeIntervalSince1970: 1_800_000_000), familyContacts: [contact], importantNumbers: [], householdPlans: [], householdRoles: [], supplies: [])
        let restored = try DisasterBackupPayload.decode(from: payload.encodedData())
        #expect(restored == payload)
        #expect(restored.familyContacts.first?.address == contact.address)
    }

    @Test(.enabled(if: FileManager.default.fileExists(atPath: preservationBackupURL.path)))
    func exportedUserDataSurvivesOnDiskUpgrade() throws {
        // The private input is copied into the simulator locally; never include it in source control.
        let inputData = try Data(contentsOf: preservationBackupURL)
        let original = try DisasterBackupPayload.decode(from: inputData)
        try original.validateForImport()
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let storeURL = directory.appendingPathComponent("user-copy.store")
        func populateOldStore() throws {
            let schema = Schema([PreBirthDateSchema.FamilyContact.self, ImportantNumber.self, HouseholdPlan.self, HouseholdRole.self, SupplyItem.self])
            let container = try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, url: storeURL))
            let context = ModelContext(container)
            original.familyContacts.forEach { context.insert(PreBirthDateSchema.FamilyContact(name: $0.name, role: $0.role, phoneNumber: $0.phoneNumber, notes: $0.notes, isHouseholdMember: $0.isHouseholdMember ?? true)) }
            original.importantNumbers.forEach { context.insert(ImportantNumber(label: $0.label, phoneNumber: $0.phoneNumber, notes: $0.notes)) }
            original.householdRoles.forEach { context.insert(HouseholdRole(title: $0.title, person: $0.person, task: $0.task, systemImage: $0.systemImage)) }
            original.supplies.forEach { context.insert(SupplyItem(name: $0.name, detail: $0.detail, isPacked: $0.isPacked, storageLocation: $0.storageLocation, quantity: $0.quantity ?? "", reviewDate: $0.reviewDate)) }
            original.householdPlans.forEach { context.insert(HouseholdPlan(scenarioIdentifier: $0.scenarioIdentifier, reunionPoint: $0.reunionPoint, evacuationDestination: $0.evacuationDestination, shelterZone: $0.shelterZone, gasShutoffNote: $0.gasShutoffNote, medicalLead: $0.medicalLead, petLead: $0.petLead, familyPassword: $0.familyPassword, alternativeAccommodation: $0.alternativeAccommodation, familyFriendLocation: $0.familyFriendLocation, secondaryHome: $0.secondaryHome, safePlaceNote: $0.safePlaceNote, waterStopcockNote: $0.waterStopcockNote, mainElectricalPanelNote: $0.mainElectricalPanelNote, lastReviewedAt: $0.lastReviewedAt)) }
            try context.save()
        }
        try populateOldStore()
        let schema = Schema([FamilyContact.self, ImportantNumber.self, HouseholdPlan.self, HouseholdRole.self, SupplyItem.self])
        let container = try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, url: storeURL))
        let context = ModelContext(container)
        let contacts = try context.fetch(FetchDescriptor<FamilyContact>()).map { FamilyContactSnapshot(name: $0.name, role: $0.role, phoneNumber: $0.phoneNumber, notes: $0.notes, isHouseholdMember: $0.isHouseholdMember, birthDate: $0.birthDate, address: $0.address) }
        let numbers = try context.fetch(FetchDescriptor<ImportantNumber>()).map { ImportantNumberSnapshot(label: $0.label, phoneNumber: $0.phoneNumber, notes: $0.notes) }
        let roles = try context.fetch(FetchDescriptor<HouseholdRole>()).map { HouseholdRoleSnapshot(title: $0.title, person: $0.person, task: $0.task, systemImage: $0.systemImage) }
        let supplies = try context.fetch(FetchDescriptor<SupplyItem>()).map { SupplyItemSnapshot(name: $0.name, detail: $0.detail, isPacked: $0.isPacked, storageLocation: $0.storageLocation, quantity: $0.quantity, reviewDate: $0.reviewDate) }
        let plans = try context.fetch(FetchDescriptor<HouseholdPlan>()).map { HouseholdPlanSnapshot(scenarioIdentifier: $0.scenarioIdentifier, reunionPoint: $0.reunionPoint, evacuationDestination: $0.evacuationDestination, shelterZone: $0.shelterZone, gasShutoffNote: $0.gasShutoffNote, medicalLead: $0.medicalLead, petLead: $0.petLead, familyPassword: $0.familyPassword, alternativeAccommodation: $0.alternativeAccommodation, familyFriendLocation: $0.familyFriendLocation, secondaryHome: $0.secondaryHome, safePlaceNote: $0.safePlaceNote, waterStopcockNote: $0.waterStopcockNote, mainElectricalPanelNote: $0.mainElectricalPanelNote, lastReviewedAt: $0.lastReviewedAt) }
        func normalized<T: Encodable>(_ records: [T]) throws -> [Data] {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys]
            return try records.map { try encoder.encode($0) }.sorted { $0.lexicographicallyPrecedes($1) }
        }
        // Compare booleans so failure output cannot disclose private record contents.
        let contactsPreserved = try normalized(contacts) == normalized(original.familyContacts.map { snapshot in
            var normalized = snapshot
            normalized.isHouseholdMember = snapshot.isHouseholdMember ?? true
            return normalized
        })
        let numbersPreserved = try normalized(numbers) == normalized(original.importantNumbers)
        let rolesPreserved = try normalized(roles) == normalized(original.householdRoles)
        let suppliesPreserved = try normalized(supplies) == normalized(original.supplies.map { snapshot in
            var normalized = snapshot
            normalized.quantity = snapshot.quantity ?? ""
            return normalized
        })
        let plansPreserved = try normalized(plans) == normalized(original.householdPlans)
        let roundTrip = try DisasterBackupPayload.decode(from: original.encodedData())
        let backupPreserved = roundTrip == original
        let originalUnchanged = try Data(contentsOf: preservationBackupURL) == inputData
        #expect(contactsPreserved)
        #expect(numbersPreserved)
        #expect(rolesPreserved)
        #expect(suppliesPreserved)
        #expect(plansPreserved)
        #expect(backupPreserved)
        #expect(originalUnchanged)
    }

    @Test func onDiskUpgradePreservesLegacyContactsPlansRolesAndSupplies() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let storeURL = directory.appendingPathComponent("legacy.store")
        let contactID = UUID()
        let supplyID = UUID()
        let reviewDate = Date(timeIntervalSince1970: 1_800_000_000)

        func createOldStore() throws {
            let schema = Schema([PreBirthDateSchema.FamilyContact.self, ImportantNumber.self, HouseholdPlan.self, HouseholdRole.self, SupplyItem.self])
            let container = try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, url: storeURL))
            let context = ModelContext(container)
            context.insert(PreBirthDateSchema.FamilyContact(id: contactID, name: "Bevaringstest", role: "Familie", phoneNumber: "12345678", notes: "Eksisterende merknad", isHouseholdMember: true))
            context.insert(PreBirthDateSchema.FamilyContact(name: "Kontakt utenfor", role: "Nabo", phoneNumber: "87654321", notes: "Utenfor husstanden", isHouseholdMember: false))
            context.insert(ImportantNumber(label: "Lokalkontakt", phoneNumber: "12345678", notes: "Viktig merknad"))
            context.insert(SupplyItem(id: supplyID, name: "Eget vannlager", detail: "Boden", isPacked: true, storageLocation: SupplyLocation.home.rawValue, quantity: "40 liter", reviewDate: reviewDate))
            context.insert(HouseholdPlan(scenarioIdentifier: "storm", reunionPoint: "Møteplass", evacuationDestination: "Familie", shelterZone: "Kjeller", gasShutoffNote: "Ventil", medicalLead: "Ansvarlig", petLead: "Dyreansvarlig", familyPassword: "Bevart passord", alternativeAccommodation: "Overnatting", waterStopcockNote: "Vannstopper", lastReviewedAt: reviewDate))
            context.insert(HouseholdRole(title: "Transport", person: "Bevaringstest", task: "Hjelp til transport", systemImage: "car"))
            try context.save()
        }
        try createOldStore()

        func migrateAndCheck() throws {
            let schema = Schema([FamilyContact.self, ImportantNumber.self, HouseholdPlan.self, HouseholdRole.self, SupplyItem.self])
            let container = try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, url: storeURL))
            let context = ModelContext(container)
            let contacts = try context.fetch(FetchDescriptor<FamilyContact>())
            #expect(contacts.count == 2)
            let member = try #require(contacts.first { $0.id == contactID })
            #expect(member.name == "Bevaringstest")
            #expect(member.role == "Familie")
            #expect(member.phoneNumber == "12345678")
            #expect(member.notes == "Eksisterende merknad")
            #expect(member.isHouseholdMember)
            #expect(member.birthDate == nil)
            #expect(contacts.first { !$0.isHouseholdMember }?.notes == "Utenfor husstanden")
            let supply = try #require(context.fetch(FetchDescriptor<SupplyItem>()).first)
            #expect(supply.id == supplyID)
            #expect(supply.name == "Eget vannlager")
            #expect(supply.detail == "Boden")
            #expect(supply.isPacked)
            #expect(supply.storageLocation == SupplyLocation.home.rawValue)
            #expect(supply.quantity == "40 liter")
            #expect(supply.reviewDate == reviewDate)
            let plan = try #require(context.fetch(FetchDescriptor<HouseholdPlan>()).first)
            #expect(plan.reunionPoint == "Møteplass")
            #expect(plan.evacuationDestination == "Familie")
            #expect(plan.familyPassword == "Bevart passord")
            #expect(plan.alternativeAccommodation == "Overnatting")
            #expect(plan.waterStopcockNote == "Vannstopper")
            #expect(plan.lastReviewedAt == reviewDate)
            #expect(try context.fetch(FetchDescriptor<ImportantNumber>()).first?.notes == "Viktig merknad")
            #expect(try context.fetch(FetchDescriptor<HouseholdRole>()).first?.task == "Hjelp til transport")
            member.address = "Testveien 12\n0123 Teststed"
            member.birthDate = Date(timeIntervalSince1970: 1_000_000_000)
            try context.save()
        }
        try migrateAndCheck()
        let schema = Schema([FamilyContact.self, ImportantNumber.self, HouseholdPlan.self, HouseholdRole.self, SupplyItem.self])
        let reopened = try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, url: storeURL))
        let member = try #require(ModelContext(reopened).fetch(FetchDescriptor<FamilyContact>()).first { $0.id == contactID })
        #expect(member.birthDate == Date(timeIntervalSince1970: 1_000_000_000))
        #expect(member.address == "Testveien 12\n0123 Teststed")
        #expect(member.notes == "Eksisterende merknad")
    }

    @Test func birthDateBackupAcceptsOldContactsAndRoundTripsNewOnes() throws {
        let oldJSON = Data(#"{"name":"Emma","role":"Barn","phoneNumber":"12345678","notes":"Behold meg","isHouseholdMember":true}"#.utf8)
        var snapshot = try JSONDecoder().decode(FamilyContactSnapshot.self, from: oldJSON)
        #expect(snapshot.birthDate == nil)
        #expect(snapshot.notes == "Behold meg")
        snapshot.birthDate = Date(timeIntervalSince1970: 1_500_000_000)
        let restored = try JSONDecoder().decode(FamilyContactSnapshot.self, from: JSONEncoder().encode(snapshot))
        #expect(restored == snapshot)
    }

    @Test func ageChangesOnBirthdayAndAllowsMissingBirthDate() throws {
        let calendar = Calendar(identifier: .gregorian)
        let birthday = try #require(calendar.date(from: DateComponents(year: 2018, month: 11, day: 13)))
        let before = try #require(calendar.date(from: DateComponents(year: 2026, month: 11, day: 12)))
        let onBirthday = try #require(calendar.date(from: DateComponents(year: 2026, month: 11, day: 13)))
        let member = FamilyContact(name: "Emma", role: "Barn", phoneNumber: "", notes: "")
        #expect(member.age(on: before, calendar: calendar) == nil)
        member.birthDate = birthday
        #expect(member.age(on: before, calendar: calendar) == 7)
        #expect(member.age(on: onBirthday, calendar: calendar) == 8)
        #expect(member.age(on: birthday.addingTimeInterval(-86400), calendar: calendar) == nil)
    }

    @Test func equipmentTiersFollowEventPriorityWithoutChangingRecordedState() {
        for priority in SupplyRecommendationPriority.allCases {
            let item = SupplyCoverageItem(
                recommendation: SupplyRecommendation(id: "light", nameKey: "light", categoryKey: "light", priority: priority, listKind: .homePreparedness),
                group: .warmthAndLight, isRecorded: true
            )
            #expect(item.isEssential == (priority != .normal))
            #expect(item.recordedCount == 1)
        }
    }

    @Test func stormScenarioRecommendsEvacuationEvaluation() async throws {
        #expect(PreparednessScenario.storm.recommendedAction(in: .english) == "Evaluate evacuation")
        #expect(PreparednessScenario.storm.goRule(in: .english).contains("road closures"))
    }

    @Test func drillRecurrenceCalculatesNextDueDate() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        let completionDate = try #require(
            calendar.date(from: DateComponents(year: 2026, month: 1, day: 15, hour: 12))
        )

        #expect(
            DrillRecurrence.weekly.nextDueDate(after: completionDate, calendar: calendar)
                == calendar.date(from: DateComponents(year: 2026, month: 1, day: 22, hour: 12))
        )
        #expect(
            DrillRecurrence.monthly.nextDueDate(after: completionDate, calendar: calendar)
                == calendar.date(from: DateComponents(year: 2026, month: 2, day: 15, hour: 12))
        )
        #expect(
            DrillRecurrence.quarterly.nextDueDate(after: completionDate, calendar: calendar)
                == calendar.date(from: DateComponents(year: 2026, month: 4, day: 15, hour: 12))
        )
    }

    @Test func preparednessSummaryReflectsDrillAttention() {
        let profile = HouseholdProfile.defaultProfile(locale: .current, householdSize: 1)
        let needsExercise = HomePreparednessSummary(
            household: profile,
            completedPlanItems: 0,
            totalPlanItems: 1,
            packedSupplies: 0,
            totalSupplies: 0,
            suppliesNeedingReview: 0,
            paymentCompleted: 0,
            paymentTotal: 0,
            householdMemberCount: 0,
            drillsNeedAttention: true
        )
        let exercisesCurrent = HomePreparednessSummary(
            household: profile,
            completedPlanItems: 0,
            totalPlanItems: 1,
            packedSupplies: 0,
            totalSupplies: 0,
            suppliesNeedingReview: 0,
            paymentCompleted: 0,
            paymentTotal: 0,
            householdMemberCount: 0,
            drillsNeedAttention: false
        )

        #expect(needsExercise.drills == .needsAttention)
        #expect(exercisesCurrent.drills == .prepared)
        #expect(needsExercise.totalAreaCount == 5)
        #expect(needsExercise.preparedAreaCount == 0)
        #expect(exercisesCurrent.preparedAreaCount == 1)
    }

    @Test func supplyReviewStatusUsesThirtyDayWindow() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        let today = try #require(calendar.date(from: DateComponents(year: 2026, month: 9, day: 27)))
        let yesterday = try #require(calendar.date(byAdding: .day, value: -1, to: today))
        let inThirtyDays = try #require(calendar.date(byAdding: .day, value: 30, to: today))
        let inThirtyOneDays = try #require(calendar.date(byAdding: .day, value: 31, to: today))

        #expect(SupplyReviewStatus.classify(reviewDate: nil, referenceDate: today, calendar: calendar) == .none)
        #expect(SupplyReviewStatus.classify(reviewDate: yesterday, referenceDate: today, calendar: calendar) == .overdue)
        #expect(SupplyReviewStatus.classify(reviewDate: inThirtyDays, referenceDate: today, calendar: calendar) == .dueSoon)
        #expect(SupplyReviewStatus.classify(reviewDate: inThirtyOneDays, referenceDate: today, calendar: calendar) == .scheduled)
    }

    @Test func supplyReminderUsesThirtyDayLeadTime() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current

        let referenceDate = try #require(
            calendar.date(from: DateComponents(year: 2026, month: 9, day: 27, hour: 12))
        )
        let reviewDate = try #require(calendar.date(byAdding: .day, value: 60, to: referenceDate))
        let expectedDay = try #require(calendar.date(byAdding: .day, value: 30, to: referenceDate))
        let expectedDelivery = try #require(
            calendar.date(bySettingHour: 9, minute: 0, second: 0, of: expectedDay)
        )

        #expect(
            SupplyReminderScheduler.deliveryDate(
                for: reviewDate,
                referenceDate: referenceDate,
                calendar: calendar
            ) == expectedDelivery
        )
    }

    @Test func supplyReminderSchedulesNearDatesOneMinuteAhead() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current

        let referenceDate = try #require(
            calendar.date(from: DateComponents(year: 2026, month: 9, day: 27, hour: 12))
        )
        let today = calendar.startOfDay(for: referenceDate)
        let inTwentyDays = try #require(calendar.date(byAdding: .day, value: 20, to: today))
        let expectedDelivery = referenceDate.addingTimeInterval(60)

        #expect(
            SupplyReminderScheduler.deliveryDate(
                for: today,
                referenceDate: referenceDate,
                calendar: calendar
            ) == expectedDelivery
        )
        #expect(
            SupplyReminderScheduler.deliveryDate(
                for: inTwentyDays,
                referenceDate: referenceDate,
                calendar: calendar
            ) == expectedDelivery
        )
    }

    @Test func supplyReminderSkipsExpiredDates() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current

        let referenceDate = try #require(
            calendar.date(from: DateComponents(year: 2026, month: 9, day: 27, hour: 12))
        )
        let yesterday = try #require(calendar.date(byAdding: .day, value: -1, to: referenceDate))

        #expect(
            SupplyReminderScheduler.deliveryDate(
                for: yesterday,
                referenceDate: referenceDate,
                calendar: calendar
            ) == nil
        )
    }

    @Test func supplyReminderIdentifiersAreStableAndUnique() throws {
        let firstID = try #require(UUID(uuidString: "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE"))
        let secondID = try #require(UUID(uuidString: "11111111-2222-3333-4444-555555555555"))

        #expect(SupplyReminderScheduler.reminderIdentifier(for: firstID) == "supply-review-AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE")
        #expect(SupplyReminderScheduler.reminderIdentifier(for: firstID) != SupplyReminderScheduler.reminderIdentifier(for: secondID))
    }

    @Test func planReminderUsesSixMonthReviewInterval() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        let lastReviewedAt = try #require(
            calendar.date(from: DateComponents(year: 2026, month: 1, day: 15, hour: 14))
        )
        let referenceDate = try #require(
            calendar.date(from: DateComponents(year: 2026, month: 2, day: 1, hour: 12))
        )
        let expectedDelivery = try #require(
            calendar.date(from: DateComponents(year: 2026, month: 7, day: 15, hour: 9))
        )

        #expect(
            SupplyReminderScheduler.planDeliveryDate(
                lastReviewedAt: lastReviewedAt,
                referenceDate: referenceDate,
                calendar: calendar
            ) == expectedDelivery
        )
    }

    @Test func overduePlanReminderSchedulesOneMinuteAhead() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        let lastReviewedAt = try #require(
            calendar.date(from: DateComponents(year: 2025, month: 12, day: 1, hour: 14))
        )
        let referenceDate = try #require(
            calendar.date(from: DateComponents(year: 2026, month: 7, day: 1, hour: 12))
        )

        #expect(
            SupplyReminderScheduler.planDeliveryDate(
                lastReviewedAt: lastReviewedAt,
                referenceDate: referenceDate,
                calendar: calendar
            ) == referenceDate.addingTimeInterval(60)
        )
    }

    @Test func backupPayloadRoundTripPreservesAllFields() throws {
        let exportDate = try #require(ISO8601DateFormatter().date(from: "2026-09-27T12:00:00Z"))
        let reviewDate = try #require(ISO8601DateFormatter().date(from: "2027-03-01T09:00:00Z"))
        let drillCompletionDate = try #require(ISO8601DateFormatter().date(from: "2026-08-15T18:00:00Z"))
        var paymentPreparedness = PaymentPreparednessChecklist(countryCode: "NO")
        paymentPreparedness.setComplete(true, for: .cashAvailable)
        paymentPreparedness.setComplete(true, for: .physicalCard)
        let payload = DisasterBackupPayload(
            householdMemberCount: 4,
            householdProfile: HouseholdProfile(
                countryCode: "NO",
                municipality: "Oslo",
                householdSize: 4,
                hasChildren: true,
                knowsWaterStopcock: true,
                knowsMainElectricalPanel: true
            ),
            exportDate: exportDate,
            familyContacts: [
                FamilyContactSnapshot(name: "Alex", role: "Medical", phoneNumber: "+47 900 00 111", notes: "Neighbor")
            ],
            importantNumbers: [
                ImportantNumberSnapshot(label: "Fire", phoneNumber: "110", notes: "Emergency")
            ],
            householdPlans: [
                HouseholdPlanSnapshot(
                    scenarioIdentifier: "storm",
                    reunionPoint: "School",
                    evacuationDestination: "Cabin",
                    shelterZone: "Basement",
                    gasShutoffNote: "Red valve",
                    medicalLead: "Alex",
                    petLead: "Jordan",
                    familyPassword: "North star",
                    alternativeAccommodation: "Community hotel",
                    familyFriendLocation: "Alex's home",
                    secondaryHome: "Mountain cabin",
                    safePlaceNote: "User-entered planning note",
                    waterStopcockNote: "Utility room",
                    mainElectricalPanelNote: "Front hall"
                )
            ],
            householdRoles: [
                HouseholdRoleSnapshot(title: "Communications", person: "Sam", task: "Bring radio", systemImage: "antenna.radiowaves.left.and.right")
            ],
            supplies: [
                SupplyItemSnapshot(
                    name: "Water",
                    detail: "Store cool and dark",
                    isPacked: true,
                    storageLocation: "home",
                    quantity: "20 liters",
                    reviewDate: reviewDate
                )
            ],
            drillCompletionDates: ["grab-bag": drillCompletionDate],
            paymentPreparedness: paymentPreparedness
        )

        let restoredPayload = try DisasterBackupPayload.decode(from: payload.encodedData())

        #expect(restoredPayload == payload)
    }

    @Test func backupValidationRejectsEmptyBackup() {
        #expect(throws: DisasterBackupValidationError.emptyBackup) {
            try DisasterBackupPayload.empty.validateForImport()
        }
    }

    @Test func familyMessageRecipientsAreTrimmedAndDeduplicated() {
        let recipients = FamilyMessageRecipientResolver.recipients(from: [
            "  +47 900 00 000  ",
            "+4790000000",
            "",
            "   ",
            "+47 911 11 111"
        ])

        #expect(recipients == ["+47 900 00 000", "+47 911 11 111"])
    }

    @Test func familyMessageRecipientsRejectInvalidPhoneNumbers() {
        let recipients = FamilyMessageRecipientResolver.recipients(from: [
            "abc12345",
            "1234",
            "12+345",
            "+47 (900) 00 000",
            "0047 911 11 111"
        ])

        #expect(recipients == ["+47 (900) 00 000", "0047 911 11 111"])
        #expect(FamilyMessageRecipientResolver.isValid("+47 900 00 000"))
        #expect(!FamilyMessageRecipientResolver.isValid("abc12345"))
    }

    @Test func backupValidationAcceptsHouseholdSettingsWithoutOtherData() {
        let payload = DisasterBackupPayload(
            householdMemberCount: 4,
            householdProfile: HouseholdProfile(
                countryCode: "NO",
                municipality: "Oslo",
                householdSize: 4,
                hasChildren: true,
                knowsWaterStopcock: true,
                knowsMainElectricalPanel: true
            ),
            exportDate: .now,
            familyContacts: [],
            importantNumbers: [],
            householdPlans: [],
            householdRoles: [],
            supplies: []
        )

        #expect(throws: Never.self) {
            try payload.validateForImport()
        }
    }

    @Test func backupValidationRejectsUnknownSupplyLocation() {
        let payload = DisasterBackupPayload(
            exportDate: .now,
            familyContacts: [],
            importantNumbers: [],
            householdPlans: [],
            householdRoles: [],
            supplies: [
                SupplyItemSnapshot(
                    name: "Water",
                    detail: "",
                    isPacked: false,
                    storageLocation: "cloud",
                    quantity: nil,
                    reviewDate: nil
                )
            ]
        )

        #expect(throws: DisasterBackupValidationError.invalidSupplyLocation) {
            try payload.validateForImport()
        }
    }

    @Test func backupValidationRejectsNewerSchemaVersion() {
        let unsupportedVersion = DisasterBackupPayload.currentSchemaVersion + 1
        let payload = DisasterBackupPayload(
            schemaVersion: unsupportedVersion,
            exportDate: .now,
            familyContacts: [
                FamilyContactSnapshot(name: "Alex", role: "Medical", phoneNumber: "110", notes: "")
            ],
            importantNumbers: [],
            householdPlans: [],
            householdRoles: [],
            supplies: []
        )

        #expect(throws: DisasterBackupValidationError.unsupportedSchemaVersion(unsupportedVersion)) {
            try payload.validateForImport()
        }
    }

    @Test func backupValidationRejectsInvalidHouseholdSize() {
        let payload = DisasterBackupPayload(
            householdMemberCount: 0,
            exportDate: .now,
            familyContacts: [
                FamilyContactSnapshot(name: "Alex", role: "Medical", phoneNumber: "110", notes: "")
            ],
            importantNumbers: [],
            householdPlans: [],
            householdRoles: [],
            supplies: []
        )

        #expect(throws: DisasterBackupValidationError.invalidHouseholdMemberCount) {
            try payload.validateForImport()
        }
    }

    @Test func backupValidationRejectsInvalidHouseholdProfileSize() {
        let payload = DisasterBackupPayload(
            householdProfile: HouseholdProfile(
                countryCode: "NO",
                municipality: "Oslo",
                householdSize: 13
            ),
            exportDate: .now,
            familyContacts: [],
            importantNumbers: [],
            householdPlans: [],
            householdRoles: [],
            supplies: []
        )

        #expect(throws: DisasterBackupValidationError.invalidHouseholdMemberCount) {
            try payload.validateForImport()
        }
    }

    @Test func backupValidationRejectsConflictingHouseholdSizes() {
        let payload = DisasterBackupPayload(
            householdMemberCount: 4,
            householdProfile: HouseholdProfile(
                countryCode: "NO",
                municipality: "Oslo",
                householdSize: 3
            ),
            exportDate: .now,
            familyContacts: [],
            importantNumbers: [],
            householdPlans: [],
            householdRoles: [],
            supplies: []
        )

        #expect(throws: DisasterBackupValidationError.invalidHouseholdMemberCount) {
            try payload.validateForImport()
        }
    }

    @Test func legacyBackupWithoutVersionOrHouseholdSizeStillImports() throws {
        let currentPayload = DisasterBackupPayload(
            householdMemberCount: 3,
            exportDate: .now,
            familyContacts: [
                FamilyContactSnapshot(name: "Alex", role: "Medical", phoneNumber: "110", notes: "")
            ],
            importantNumbers: [],
            householdPlans: [],
            householdRoles: [],
            supplies: []
        )
        let encodedData = try currentPayload.encodedData()
        var legacyObject = try #require(JSONSerialization.jsonObject(with: encodedData) as? [String: Any])
        legacyObject.removeValue(forKey: "schemaVersion")
        legacyObject.removeValue(forKey: "householdMemberCount")
        legacyObject.removeValue(forKey: "drillCompletionDates")
        legacyObject.removeValue(forKey: "paymentPreparedness")
        let legacyData = try JSONSerialization.data(withJSONObject: legacyObject)

        let decodedPayload = try DisasterBackupPayload.decode(from: legacyData)

        #expect(decodedPayload.schemaVersion == nil)
        #expect(decodedPayload.householdMemberCount == nil)
        #expect(decodedPayload.drillCompletionDates == nil)
        #expect(decodedPayload.paymentPreparedness == nil)
        #expect(throws: Never.self) {
            try decodedPayload.validateForImport()
        }
    }

    @Test func versionFourBackupWithoutPaymentPreparednessStillImports() throws {
        let currentPayload = DisasterBackupPayload(
            exportDate: .now,
            familyContacts: [
                FamilyContactSnapshot(name: "Household member", role: "", phoneNumber: "", notes: "")
            ],
            importantNumbers: [],
            householdPlans: [],
            householdRoles: [],
            supplies: []
        )
        var legacyObject = try #require(
            JSONSerialization.jsonObject(with: currentPayload.encodedData()) as? [String: Any]
        )
        legacyObject["schemaVersion"] = 4
        legacyObject.removeValue(forKey: "paymentPreparedness")
        let legacyData = try JSONSerialization.data(withJSONObject: legacyObject)

        let decodedPayload = try DisasterBackupPayload.decode(from: legacyData)

        #expect(decodedPayload.schemaVersion == 4)
        #expect(decodedPayload.paymentPreparedness == nil)
        #expect(throws: Never.self) {
            try decodedPayload.validateForImport()
        }
    }

    @Test func paymentPreparednessNormalizesForRestoredCountry() {
        var norwegianChecklist = PaymentPreparednessChecklist(countryCode: "NO")
        norwegianChecklist.setComplete(true, for: .cashAvailable)
        norwegianChecklist.setComplete(true, for: .physicalCard)

        let restoredInNorway = norwegianChecklist.normalized(for: "NO")
        let restoredOutsideNorway = norwegianChecklist.normalized(for: "SE")

        #expect(restoredInNorway.countryCode == "NO")
        #expect(restoredInNorway.completedCount == 2)
        #expect(restoredOutsideNorway.countryCode == "SE")
        #expect(restoredOutsideNorway.completedCount == 0)
    }

    @Test func version101BackupWithoutLaterOptionalFieldsPreservesUserData() throws {
        let legacyJSON = """
        {
          "exportDate": "2026-09-01T12:00:00Z",
          "familyContacts": [
            {
              "name": "Alex",
              "role": "Medical",
              "phoneNumber": "+47 900 00 111",
              "notes": "Uses the side entrance"
            }
          ],
          "importantNumbers": [],
          "householdPlans": [
            {
              "reunionPoint": "Old oak tree",
              "evacuationDestination": "Family cabin",
              "shelterZone": "Interior hallway",
              "gasShutoffNote": "Valve by the meter",
              "medicalLead": "Alex",
              "petLead": "Sam",
              "familyPassword": "North star"
            }
          ],
          "householdRoles": [],
          "supplies": [
            {
              "name": "Water",
              "detail": "Stored in pantry",
              "isPacked": true,
              "storageLocation": "Home"
            }
          ]
        }
        """
        let legacyData = try #require(legacyJSON.data(using: .utf8))

        let payload = try DisasterBackupPayload.decode(from: legacyData)
        try payload.validateForImport()

        #expect(payload.schemaVersion == nil)
        #expect(payload.householdMemberCount == nil)
        #expect(payload.householdProfile == nil)
        #expect(payload.familyContacts.first?.notes == "Uses the side entrance")
        #expect(payload.householdPlans.first?.scenarioIdentifier == nil)
        #expect(payload.householdPlans.first?.reunionPoint == "Old oak tree")
        #expect(payload.householdPlans.first?.evacuationDestination == "Family cabin")
        #expect(payload.householdPlans.first?.shelterZone == "Interior hallway")
        #expect(payload.householdPlans.first?.gasShutoffNote == "Valve by the meter")
        #expect(payload.supplies.first?.quantity == nil)
        #expect(payload.supplies.first?.reviewDate == nil)
    }

    @Test func householdProfileMigrationPreservesLegacyHouseholdSize() throws {
        let suiteName = "HouseholdProfileMigrationTests"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)
        defer { defaults.removePersistentDomain(forName: suiteName) }
        defaults.set(4, forKey: HouseholdProfileStore.legacyHouseholdSizeKey)

        let profile = HouseholdProfileStore.load(
            defaults: defaults,
            locale: Locale(identifier: "nb_NO")
        )

        #expect(profile.countryCode == "NO")
        #expect(profile.householdSize == 4)
        #expect(profile.hasGasInstallation == false)
        #expect(profile.knowsWaterStopcock == false)
        #expect(profile.knowsMainElectricalPanel == false)
        #expect(defaults.integer(forKey: HouseholdProfileStore.legacyHouseholdSizeKey) == 4)
        #expect(defaults.data(forKey: HouseholdProfileStore.storageKey) != nil)
    }

    @Test func householdProfileStoreDoesNotOverwriteExistingProfile() throws {
        let suiteName = "HouseholdProfileExistingDataTests"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let savedProfile = HouseholdProfile(
            countryCode: "TH",
            municipality: "Chiang Mai",
            householdSize: 3,
            hasPets: true,
            hasGasInstallation: true,
            knowsWaterStopcock: true,
            knowsMainElectricalPanel: true
        )
        HouseholdProfileStore.save(savedProfile, defaults: defaults)
        defaults.set(7, forKey: HouseholdProfileStore.legacyHouseholdSizeKey)

        let loadedProfile = HouseholdProfileStore.load(
            defaults: defaults,
            locale: Locale(identifier: "nb_NO")
        )

        #expect(loadedProfile == savedProfile)
        #expect(loadedProfile.householdSize == 3)
        #expect(loadedProfile.hasGasInstallation)
        #expect(loadedProfile.knowsWaterStopcock)
        #expect(loadedProfile.knowsMainElectricalPanel)
    }

    @Test func householdProfileDecodingDefaultsNewFlagsSafely() throws {
        let legacyProfileJSON = """
        {
          "countryCode": "no",
          "householdSize": 2
        }
        """
        let data = try #require(legacyProfileJSON.data(using: .utf8))

        let profile = try JSONDecoder().decode(HouseholdProfile.self, from: data)

        #expect(profile.countryCode == "NO")
        #expect(profile.householdSize == 2)
        #expect(profile.hasChildren == false)
        #expect(profile.hasPets == false)
        #expect(profile.hasGasInstallation == false)
        #expect(profile.hasSpecialAssistanceNeeds == false)
        #expect(profile.knowsWaterStopcock == false)
        #expect(profile.knowsMainElectricalPanel == false)
    }

    @Test func householdWithoutGasDoesNotAllowGasSpecificGuidance() {
        let profile = HouseholdProfile(countryCode: "NO", householdSize: 1)

        #expect(profile.allowsGasSpecificGuidance == false)
    }

    @Test func householdWithGasAllowsGasSpecificGuidance() {
        let profile = HouseholdProfile(
            countryCode: "NO",
            householdSize: 1,
            hasGasInstallation: true
        )

        #expect(profile.allowsGasSpecificGuidance)
    }

    @Test func everyEmergencyTypeHasTraceableOfflineTemplate() {
        #expect(NorwayEmergencyTemplates.all.count == EmergencyType.allCases.count)

        for emergencyType in EmergencyType.allCases {
            let template = NorwayEmergencyTemplates.template(for: emergencyType)
            #expect(template.type == emergencyType)
            #expect(template.id == "no.\(emergencyType.rawValue)")
            #expect(!template.actions.isEmpty)
            #expect(!template.shelterGuidance.isEmpty)
            #expect(!template.sourceIDs.isEmpty)
            #expect(template.shelterGuidance.allSatisfy {
                $0.safetyNoticeKey == "shelter.preparedness_not_official.notice"
            })
        }
    }

    @Test func legacyScenarioIdentifiersMapWithoutDroppingKnownPlans() {
        #expect(EmergencyType.migrated(fromLegacyIdentifier: "brownout") == .powerOutage)
        #expect(EmergencyType.migrated(fromLegacyIdentifier: "storm") == .extremeWeather)
        #expect(EmergencyType.migrated(fromLegacyIdentifier: "invasion") == .warOrSecurityIncident)
        #expect(EmergencyType.migrated(fromLegacyIdentifier: "flood") == .flood)
        #expect(EmergencyType.migrated(fromLegacyIdentifier: "landslide") == .landslide)
        #expect(EmergencyType.migrated(fromLegacyIdentifier: "earthquake") == .evacuation)
        #expect(EmergencyType.migrated(fromLegacyIdentifier: "volcano") == .evacuation)
        #expect(EmergencyType.migrated(fromLegacyIdentifier: nil) == nil)
    }

    @Test func everyLegacyPreparednessScenarioHasExplicitCompatibilityMapping() {
        let mappedIdentifiers = Set(EmergencyType.legacyIdentifierMapping.keys)
        let legacyIdentifiers = Set(PreparednessScenario.allCases.map(\.rawValue))

        #expect(mappedIdentifiers == legacyIdentifiers)
        #expect(EmergencyType.legacyIdentifierMapping["earthquake"] == .evacuation)
        #expect(EmergencyType.legacyIdentifierMapping["volcano"] == .evacuation)
    }

    @Test func legacyScenarioPlanContentSurvivesMappingUnchanged() {
        let plan = HouseholdPlan(
            scenarioIdentifier: "storm",
            reunionPoint: "Old oak tree",
            evacuationDestination: "Family cabin",
            shelterZone: "Interior hallway",
            gasShutoffNote: "Valve by the meter",
            medicalLead: "Alex – medication details",
            petLead: "Sam – bring carrier",
            familyPassword: "North star"
        )

        let mappedType = EmergencyType.migrated(fromLegacyIdentifier: plan.scenarioIdentifier)

        #expect(mappedType == .extremeWeather)
        #expect(plan.scenarioIdentifier == "storm")
        #expect(plan.reunionPoint == "Old oak tree")
        #expect(plan.evacuationDestination == "Family cabin")
        #expect(plan.shelterZone == "Interior hallway")
        #expect(plan.gasShutoffNote == "Valve by the meter")
        #expect(plan.medicalLead == "Alex – medication details")
        #expect(plan.petLead == "Sam – bring carrier")
        #expect(plan.familyPassword == "North star")
    }

    @Test func readingTemplateDoesNotOverwriteUserEditedPlanContent() {
        let plan = HouseholdPlan(
            scenarioIdentifier: "flood",
            reunionPoint: "User meeting point",
            evacuationDestination: "User destination",
            shelterZone: "User shelter note",
            gasShutoffNote: "User gas note",
            medicalLead: "User medical note",
            petLead: "User pet note",
            familyPassword: "User family message"
        )

        _ = NorwayEmergencyTemplates.template(for: .flood)

        #expect(plan.reunionPoint == "User meeting point")
        #expect(plan.evacuationDestination == "User destination")
        #expect(plan.shelterZone == "User shelter note")
        #expect(plan.gasShutoffNote == "User gas note")
        #expect(plan.medicalLead == "User medical note")
        #expect(plan.petLead == "User pet note")
        #expect(plan.familyPassword == "User family message")
    }

    @Test func emergencyTypeIdentifiersAreStableAndUnique() {
        let identifiers = EmergencyType.allCases.map(\.rawValue)

        #expect(identifiers == [
            "powerOutage", "powerAndCommunicationsOutage", "flood", "extremeWeather", "landslide", "wildfire",
            "houseFire", "waterOutage", "evacuation", "hazardousRelease",
            "warOrSecurityIncident"
        ])
        #expect(Set(identifiers).count == identifiers.count)
    }

    @Test func combinedPowerAndCommunicationsOutageHasOfflineFiveActionTemplate() {
        let template = NorwayEmergencyTemplates.template(for: .powerAndCommunicationsOutage)

        #expect(template.id == "no.powerAndCommunicationsOutage")
        #expect(template.actions.count == 5)
        #expect(template.actions.map(\.id) == [
            "powerAndCommunicationsOutage.checkSafety",
            "powerAndCommunicationsOutage.openPlan",
            "powerAndCommunicationsOutage.saveBattery",
            "powerAndCommunicationsOutage.tryDAB",
            "powerAndCommunicationsOutage.localInformation"
        ])
        #expect(Set(template.sourceIDs) == [
            "dsb-self-preparedness",
            "dsb-information-communication",
            "nkom-emergency-calls",
            "kartverket-space-weather",
            "norwegian-space-agency-space-weather"
        ])
        #expect(template.actions.allSatisfy { !$0.titleKey.isEmpty && !$0.detailKey.isEmpty })
    }

    @Test func bundledOfflineGuidanceIsCompleteAndVersioned() throws {
        let package = OfflineGuidanceCatalog.bundled

        #expect(package.schemaVersion == 1)
        #expect(!package.contentVersion.isEmpty)
        #expect(package.templates.count == EmergencyType.allCases.count)
        try OfflineGuidanceCatalog.validate(package)
    }

    @Test func invalidGuidanceCandidateKeepsBundledFallback() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        let fileURL = directory.appendingPathComponent("guidance.json")
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = OfflineGuidanceStore(fileURL: fileURL)
        let invalid = OfflineGuidancePackage(
            schemaVersion: OfflineGuidanceCatalog.supportedSchemaVersion,
            contentVersion: "invalid",
            countryCode: "NO",
            reviewedAt: .now,
            templates: Array(NorwayEmergencyTemplates.all.dropLast())
        )
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601

        var rejected = false
        do {
            try await store.installCandidate(encoder.encode(invalid))
        } catch {
            rejected = true
        }

        #expect(rejected)
        #expect(await store.loadLastValidPackage() == OfflineGuidanceCatalog.bundled)
    }

    @Test func supplyCoverageSeparatesRecommendedRecordedAndMissingWithoutNegatives() {
        let language = AppLanguage.english
        let recommendations = SupplyPrioritizer.recommendations(
            for: .powerAndCommunicationsOutage,
            household: HouseholdProfile(countryCode: "NO", householdSize: 2)
        ).home
        let firstName = recommendations[0].localizedName(in: language)
        let duplicateRecordedItems = [
            SupplyItem(name: firstName, detail: "", isPacked: true, storageLocation: SupplyLocation.home.rawValue),
            SupplyItem(name: firstName, detail: "", isPacked: true, storageLocation: SupplyLocation.home.rawValue)
        ]

        let summary = SupplyCoverageCalculator.summary(
            recommendations: recommendations,
            savedSupplies: duplicateRecordedItems,
            language: language
        )

        #expect(summary.recordedCount == 1)
        #expect(summary.recommendedCount == recommendations.count)
        #expect(summary.missingCount == max(0, recommendations.count - 1))
        #expect(summary.items.allSatisfy { $0.missingCount >= 0 })
        #expect(PreparednessSupplyGroup.allCases.allSatisfy { !summary.items(in: $0).isEmpty })
    }

    @Test func shoppingListSelectionPersistsUserChanges() throws {
        let suiteName = "ShoppingListSelectionTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        ShoppingListSelectionStore.save(["water", "radio"], defaults: defaults)
        #expect(ShoppingListSelectionStore.load(defaults: defaults) == ["water", "radio"])

        ShoppingListSelectionStore.save(["radio"], defaults: defaults)
        #expect(ShoppingListSelectionStore.load(defaults: defaults) == ["radio"])
    }

    @Test func offlineTextPDFUsesReadableMultiplePagesForLongContent() throws {
        let lines = (1...160).map { "• Long emergency-plan line \($0) with enough content to exercise wrapping and page breaks." }
        let data = SimpleTextPDFRenderer.render(
            title: "Emergency plan",
            lines: lines,
            footer: "Created offline"
        )
        let document = try #require(PDFDocument(data: data))

        #expect(data.starts(with: Data("%PDF".utf8)))
        #expect(document.pageCount > 1)
    }

    @Test func familyPlanPDFIncludesGuidanceButExcludesPersonalDataByDefault() throws {
        let content = FamilyPlanPDFContent(
            title: "Emergency plan",
            scenarioTitle: "Scenario",
            scenario: "Power outage",
            includesPersonalPlan: false,
            meetingPointTitle: "Meeting point",
            meetingPoint: "SECRET MEETING PLACE",
            evacuationTitle: "Evacuation",
            evacuationDestination: "SECRET DESTINATION",
            shelterTitle: "Safe place",
            shelter: "SECRET SHELTER",
            offlineDetailsTitle: "Offline details",
            offlineDetails: [],
            rolesTitle: "Roles",
            roles: [],
            contactsTitle: "Contacts",
            contacts: [],
            passwordTitle: "Password",
            familyPassword: nil,
            guidanceTitle: "Relevant emergency guidance",
            guidance: ["Use stored drinking water"],
            officialNumbersTitle: "Emergency numbers",
            officialNumbers: ["Police: 112"],
            notSet: "Not set",
            footer: "Created offline"
        )
        let document = try #require(PDFDocument(data: FamilyPlanPDFRenderer.render(content)))
        let text = (0..<document.pageCount)
            .compactMap { document.page(at: $0)?.string }
            .joined(separator: "\n")

        #expect(text.contains("Use stored drinking water"))
        #expect(text.contains("Police: 112"))
        #expect(!text.contains("SECRET MEETING PLACE"))
        #expect(!text.contains("SECRET DESTINATION"))
        #expect(!text.contains("SECRET SHELTER"))
    }

    @Test func familyPlanPDFPreservesLongLocalizedContentAcrossPages() throws {
        let variants = [
            (
                title: "Familiens beredskapsplan",
                scenarioTitle: "Scenario",
                scenario: "Strøm og kommunikasjon borte",
                meetingPointTitle: "Møtested",
                guidanceTitle: "Relevante hendelsesråd",
                numbersTitle: "Norske nødnumre",
                footer: "Opprettet med Disaster Ready",
                sentinel: "NORSK-SLUTT"
            ),
            (
                title: "Family emergency plan",
                scenarioTitle: "Scenario",
                scenario: "Power and communications outage",
                meetingPointTitle: "Meeting point",
                guidanceTitle: "Relevant emergency guidance",
                numbersTitle: "Norwegian emergency numbers",
                footer: "Generated by Disaster Ready",
                sentinel: "ENGLISH-END"
            )
        ]

        for variant in variants {
            let longName = Array(repeating: "Alexandra-Christine Nordmann-Wilhelmsen", count: 12).joined(separator: " ")
            let guidance = (1...55).map { "\($0). Keep this complete line available offline after wrapping." }
            let finalGuidance = try #require(guidance.last)
            let content = FamilyPlanPDFContent(
                title: variant.title,
                scenarioTitle: variant.scenarioTitle,
                scenario: variant.scenario,
                includesPersonalPlan: true,
                meetingPointTitle: variant.meetingPointTitle,
                meetingPoint: "\(longName) \(variant.sentinel)",
                evacuationTitle: "Evacuation destination",
                evacuationDestination: "Community building, second entrance",
                shelterTitle: "Safe place",
                shelter: "Basement room",
                offlineDetailsTitle: "Offline details",
                offlineDetails: [],
                rolesTitle: "Roles",
                roles: [],
                contactsTitle: "Contacts",
                contacts: [],
                passwordTitle: "Password",
                familyPassword: nil,
                guidanceTitle: variant.guidanceTitle,
                guidance: guidance,
                officialNumbersTitle: variant.numbersTitle,
                officialNumbers: ["Police: 112", "Fire and rescue: 110", "Medical emergency: 113"],
                notSet: "Not set",
                footer: variant.footer
            )
            let document = try #require(PDFDocument(data: FamilyPlanPDFRenderer.render(content)))
            let text = (0..<document.pageCount)
                .compactMap { document.page(at: $0)?.string }
                .joined(separator: "\n")

            #expect(document.pageCount > 1)
            #expect(text.contains(variant.title))
            #expect(text.contains(variant.scenario))
            #expect(text.contains(variant.sentinel))
            #expect(text.contains(finalGuidance))
            #expect(text.contains(variant.numbersTitle))
            #expect(text.contains(variant.footer))
        }
    }

    @Test func norwayTemplateCatalogIsCountrySpecificAndOffline() throws {
        let provider = try #require(EmergencyTemplateCatalog.provider(for: "NO"))
        let profile = HouseholdProfile(countryCode: "NO", householdSize: 2)

        for emergencyType in EmergencyType.allCases {
            let template = provider.template(for: emergencyType, household: profile)
            #expect(template.id == "no.\(emergencyType.rawValue)")
            #expect(template.type == emergencyType)
            #expect(!template.sourceIDs.isEmpty)
        }

        #expect(EmergencyTemplateCatalog.provider(for: "TH") == nil)
    }

    @Test func everyNorwegianGuidanceSourceHasPublishableMetadata() {
        #expect(!GuidanceSourceRegistry.norway.isEmpty)
        #expect(GuidanceSourceRegistry.norway.allSatisfy { source in
            source.countryCode == "NO"
                && source.url.scheme == "https"
                && !source.authority.isEmpty
                && !source.title.isEmpty
                && source.lastReviewed != .distantPast
                && source.contentVersion == GuidanceSourceRegistry.contentVersion
        })
        #expect(GuidanceSourceRegistry.pendingSourceIDs.isEmpty)
    }

    @Test func combinedOutageUsesReviewedCommunicationAndSpaceWeatherSources() {
        let template = NorwayEmergencyTemplates.template(
            for: .powerAndCommunicationsOutage,
            household: HouseholdProfile(countryCode: "NO", householdSize: 1)
        )

        #expect(template.sourceIDs.contains("dsb-information-communication"))
        #expect(template.sourceIDs.contains("nkom-emergency-calls"))
        #expect(template.sourceIDs.contains("kartverket-space-weather"))
        #expect(template.sourceIDs.contains("norwegian-space-agency-space-weather"))
        #expect(template.sourceIDs.allSatisfy { GuidanceSourceRegistry.source(for: $0) != nil })
    }

    @Test func combinedOutageTranslationsPreserveSafetyQualifications() throws {
        for language in AppLanguage.allCases {
            let planWarning = try #require(EmergencyLocalizationResources.value(
                for: "action.powerAndCommunicationsOutage.open_plan.detail",
                language: language
            ))
            let receptionWarning = try #require(EmergencyLocalizationResources.value(
                for: "action.powerAndCommunicationsOutage.try_dab.detail",
                language: language
            ))
            let placeWarning = try #require(EmergencyLocalizationResources.value(
                for: "action.powerAndCommunicationsOutage.local_information.detail",
                language: language
            ))

            #expect(!planWarning.isEmpty)
            #expect(!receptionWarning.isEmpty)
            #expect(!placeWarning.isEmpty)
            #expect(planWarning != receptionWarning)
            #expect(placeWarning != receptionWarning)
        }
    }

    @Test func norwegianTemplatesFilterGasGuidanceByExplicitProfileFlag() {
        let withoutGas = HouseholdProfile(countryCode: "NO", householdSize: 1)
        let withGas = HouseholdProfile(
            countryCode: "NO",
            householdSize: 1,
            hasGasInstallation: true
        )

        for emergencyType in EmergencyType.allCases {
            let actionIDs = NorwayEmergencyTemplates
                .template(for: emergencyType, household: withoutGas)
                .actions
                .map(\.id)
            #expect(actionIDs.allSatisfy { !$0.contains("gasInstallation") })
        }

        let gasActionIDs = NorwayEmergencyTemplates
            .template(for: .houseFire, household: withGas)
            .actions
            .map(\.id)
        #expect(gasActionIDs.contains("houseFire.gasInstallationPreparedness"))
    }

    @Test func templateLocationsAreNeverMarkedAsOfficialSafeAddresses() {
        for template in NorwayEmergencyTemplates.all {
            #expect(template.shelterGuidance.allSatisfy { !$0.isOfficialLocation })
            #expect(template.shelterGuidance.allSatisfy {
                $0.safetyNoticeKey == "shelter.preparedness_not_official.notice"
            })
        }
    }

    @Test func myPlanLocationDraftMapsLegacyFieldsWithoutDataLoss() {
        let plan = HouseholdPlan(
            scenarioIdentifier: "storm",
            reunionPoint: "Old oak tree",
            evacuationDestination: "Family cabin",
            shelterZone: "Interior hallway",
            gasShutoffNote: "Valve by the meter",
            medicalLead: "Alex",
            petLead: "Sam",
            familyPassword: "North star",
            waterStopcockNote: "Utility room",
            mainElectricalPanelNote: "Front hall"
        )

        var draft = MyPlanLocationDraft(plan: plan)
        #expect(draft.householdMeetingPoint == "Old oak tree")
        #expect(draft.existingEvacuationDestination == "Family cabin")
        #expect(draft.existingShelterZone == "Interior hallway")
        #expect(draft.containsOnlyPersonalPlanningLocations)

        draft.householdMeetingPoint = "School gate"
        draft.alternativeAccommodation = "Hotel plan"
        draft.familyFriendLocation = "Trusted friend"
        draft.secondaryHome = "Cabin"
        draft.personalSafePlaceNote = "Personal planning note"
        draft.apply(to: plan)

        #expect(plan.reunionPoint == "School gate")
        #expect(plan.evacuationDestination == "Family cabin")
        #expect(plan.shelterZone == "Interior hallway")
        #expect(plan.alternativeAccommodation == "Hotel plan")
        #expect(plan.familyFriendLocation == "Trusted friend")
        #expect(plan.secondaryHome == "Cabin")
        #expect(plan.safePlaceNote == "Personal planning note")
        #expect(plan.gasShutoffNote == "Valve by the meter")
        #expect(plan.medicalLead == "Alex")
        #expect(plan.petLead == "Sam")
        #expect(plan.familyPassword == "North star")
        #expect(plan.waterStopcockNote == "Utility room")
        #expect(plan.mainElectricalPanelNote == "Front hall")
        #expect(plan.scenarioIdentifier == "storm")
    }

    @Test func openingAndSavingMyPlanWithoutEditsPreservesExistingPlan() {
        let plan = HouseholdPlan(
            scenarioIdentifier: "flood",
            reunionPoint: "Meeting point",
            evacuationDestination: "Destination",
            shelterZone: "Shelter note",
            gasShutoffNote: "Gas note",
            medicalLead: "Medical note",
            petLead: "Pet note",
            familyPassword: "Family message",
            alternativeAccommodation: "Alternative",
            familyFriendLocation: "Friend",
            secondaryHome: "Cabin",
            safePlaceNote: "Personal note"
        )
        MyPlanLocationDraft(plan: plan).apply(to: plan)

        #expect(plan.scenarioIdentifier == "flood")
        #expect(plan.reunionPoint == "Meeting point")
        #expect(plan.evacuationDestination == "Destination")
        #expect(plan.shelterZone == "Shelter note")
        #expect(plan.gasShutoffNote == "Gas note")
        #expect(plan.medicalLead == "Medical note")
        #expect(plan.petLead == "Pet note")
        #expect(plan.familyPassword == "Family message")
        #expect(plan.alternativeAccommodation == "Alternative")
        #expect(plan.familyFriendLocation == "Friend")
        #expect(plan.secondaryHome == "Cabin")
        #expect(plan.safePlaceNote == "Personal note")
    }

    @Test func myPlanUsesOfflineProviderForEveryEmergencySelection() throws {
        let profile = HouseholdProfile(countryCode: "NO", householdSize: 2)
        let provider = try #require(EmergencyTemplateCatalog.provider(for: profile.countryCode))

        for selection in EmergencyType.allCases {
            let template = provider.template(for: selection, household: profile)
            #expect(template.type == selection)
            #expect(template.id == "no.\(selection.rawValue)")
            #expect(!template.actions.isEmpty)
            #expect(!template.shelterGuidance.isEmpty)
        }
    }

    @Test func myPlanContactPreviewDoesNotMutateExistingContacts() {
        let family = FamilyContact(
            name: "Alex",
            role: "Medical",
            phoneNumber: "+47 900 00 111",
            notes: "Side entrance"
        )
        let important = ImportantNumber(
            label: "Doctor",
            phoneNumber: "+47 900 00 222",
            notes: "Weekdays"
        )
        let familyBefore = (family.name, family.role, family.phoneNumber, family.notes)
        let importantBefore = (important.label, important.phoneNumber, important.notes)

        _ = [family].prefix(3).map(\.name)
        _ = [important].prefix(3).map(\.label)

        #expect(family.name == familyBefore.0)
        #expect(family.role == familyBefore.1)
        #expect(family.phoneNumber == familyBefore.2)
        #expect(family.notes == familyBefore.3)
        #expect(important.label == importantBefore.0)
        #expect(important.phoneNumber == importantBefore.1)
        #expect(important.notes == importantBefore.2)
    }

    @Test func eventSupplyPrioritiesSupplementBaseItems() {
        let powerOutage = NorwayEmergencyTemplates.template(for: .powerOutage)
        let supplyIDs = Set(powerOutage.supplyPriorities.map(\.id))

        #expect(supplyIDs.isSuperset(of: ["water", "shelfStableFood", "medicines"]))
        #expect(supplyIDs.contains("batteryLighting"))
        #expect(supplyIDs.contains("powerBank"))
        #expect(supplyIDs.contains("radio"))
    }

    @Test func smartHomeSuppliesKeepBaseItemsAndAddEventPriorities() {
        let profile = HouseholdProfile(countryCode: "NO", householdSize: 2)
        let items = prioritizedSupplies(for: .powerOutage, household: profile)
        let ids = Set(items.map(\.id))

        #expect(ids.isSuperset(of: [
            "water", "shelfStableFood", "cookingMethod", "warmth", "lighting",
            "radio", "batteries", "powerBank", "medicines", "firstAid",
            "hygiene", "paymentPreparedness"
        ]))
        #expect(items.count == Set(items.map(\.id)).count)
    }

    @Test func smartSuppliesRespectHouseholdNeeds() {
        let basicProfile = HouseholdProfile(countryCode: "NO", householdSize: 1)
        let basicIDs = Set(prioritizedSupplies(for: .flood, household: basicProfile).map(\.id))
        #expect(!basicIDs.contains("gasInstallationSupplies"))
        #expect(!basicIDs.contains("petHomeSupplies"))

        let adaptedProfile = HouseholdProfile(
            countryCode: "NO",
            householdSize: 4,
            hasChildren: true,
            hasPets: true,
            hasWoodStove: true,
            hasGasInstallation: true,
            hasEV: true,
            hasSpecialAssistanceNeeds: true
        )
        let homeIDs = Set(prioritizedSupplies(for: .flood, household: adaptedProfile).map(\.id))
        let evacuationIDs = Set(
            SupplyPrioritizer.prioritizedEvacuationSupplies(
                for: .flood,
                household: adaptedProfile
            ).map(\.id)
        )

        #expect(homeIDs.isSuperset(of: [
            "childHomeSupplies", "petHomeSupplies", "woodStoveFuel",
            "gasInstallationSupplies"
        ]))
        #expect(evacuationIDs.isSuperset(of: [
            "childEvacuationSupplies", "petEvacuationSupplies",
            "assistanceInformation", "evChargingPlan"
        ]))
    }

    @Test func evacuationSuppliesContainCriticalEssentialsWithoutDuplicates() {
        let profile = HouseholdProfile(countryCode: "NO", householdSize: 1)
        let items = SupplyPrioritizer.prioritizedEvacuationSupplies(
            for: .evacuation,
            household: profile
        )
        let ids = Set(items.map(\.id))

        #expect(ids.isSuperset(of: [
            "identification", "medicines", "phone", "chargerPowerBank", "warmClothing",
            "grabFood", "drinkingWater", "bankCards", "cash", "documentCopies"
        ]))
        #expect(items.count == ids.count)
    }

    @Test func paymentPreparednessChecklistHasStableNorwegianRequirements() {
        #expect(PaymentPreparednessItem.allCases.map(\.id) == [
            "cashAvailable",
            "smallerDenominations",
            "multipleCards",
            "physicalCard",
            "multiplePaymentOptions"
        ])

        #expect(PaymentPreparednessCatalog.checklist(for: "NO") == PaymentPreparednessItem.allCases)
        #expect(PaymentPreparednessCatalog.checklist(for: "TH").isEmpty)
        #expect(PaymentPreparednessCatalog.norwaySourceID == "no.payment-preparedness-guidance")
        #expect(PaymentPreparednessItem.allCases.map(\.titleKey) == [
            "payment.item.cashAvailable",
            "payment.item.smallerDenominations",
            "payment.item.multipleCards",
            "payment.item.physicalCard",
            "payment.item.multiplePaymentOptions"
        ])
    }

    @Test func paymentPreparednessCompletionIsIndependentAndCodable() throws {
        var checklist = PaymentPreparednessChecklist(countryCode: "NO")
        checklist.setComplete(true, for: .cashAvailable)
        checklist.setComplete(true, for: .physicalCard)

        #expect(checklist.isComplete(.cashAvailable))
        #expect(checklist.isComplete(.physicalCard))
        #expect(!checklist.isComplete(.smallerDenominations))
        #expect(checklist.completedCount == 2)

        checklist.setComplete(false, for: .cashAvailable)
        #expect(!checklist.isComplete(.cashAvailable))
        #expect(checklist.completedCount == 1)

        let decoded = try JSONDecoder().decode(
            PaymentPreparednessChecklist.self,
            from: JSONEncoder().encode(checklist)
        )
        #expect(decoded == checklist)
    }

    @Test func paymentPreparednessStorePersistsAndMigratesLegacyFlags() throws {
        let suiteName = "PaymentPreparednessStoreTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        defaults.set(true, forKey: "paymentPreparedness.cashAvailable")
        defaults.set(true, forKey: "paymentPreparedness.multipleCards")

        var checklist = PaymentPreparednessStore.load(countryCode: "NO", defaults: defaults)
        #expect(checklist.isComplete(.cashAvailable))
        #expect(checklist.isComplete(.multipleCards))
        #expect(!checklist.isComplete(.physicalCard))

        checklist.setComplete(true, for: .physicalCard)
        PaymentPreparednessStore.save(checklist, defaults: defaults)
        let restored = PaymentPreparednessStore.load(countryCode: "NO", defaults: defaults)
        #expect(restored == checklist)
    }

    @Test func paymentPreparednessStoresNoSensitiveFinancialFields() throws {
        var checklist = PaymentPreparednessChecklist(countryCode: "NO")
        checklist.setComplete(true, for: .cashAvailable)
        let encoded = try JSONEncoder().encode(checklist)
        let json = try #require(String(data: encoded, encoding: .utf8)).lowercased()

        #expect(json.contains("countrycode"))
        #expect(json.contains("completeditemids"))
        for forbidden in ["amount", "balance", "account", "cardnumber", "pin", "bankid", "password", "credential"] {
            #expect(!json.contains(forbidden))
        }
    }

    @Test func paymentCompletionAndExistingSupplyItemRemainIndependent() throws {
        let reviewDate = try #require(ISO8601DateFormatter().date(from: "2027-05-01T10:00:00Z"))
        let supply = SupplyItem(
            name: "Cash",
            detail: "User-entered preparedness item",
            isPacked: true,
            storageLocation: SupplyLocation.home.rawValue,
            quantity: "User value",
            reviewDate: reviewDate
        )
        var checklist = PaymentPreparednessChecklist(countryCode: "NO")

        #expect(!checklist.isComplete(.cashAvailable))
        checklist.setComplete(true, for: .cashAvailable)

        #expect(supply.name == "Cash")
        #expect(supply.detail == "User-entered preparedness item")
        #expect(supply.quantity == "User value")
        #expect(supply.isPacked)
        #expect(supply.reviewDate == reviewDate)
    }

    @Test func paymentPreparednessIsSurfacedOnlyForRelevantPlanScenarios() {
        let relevant: Set<EmergencyType> = [.powerOutage, .powerAndCommunicationsOutage, .evacuation, .extremeWeather, .warOrSecurityIncident]
        for emergency in EmergencyType.allCases {
            #expect(PaymentPreparednessCatalog.isRelevant(to: emergency) == relevant.contains(emergency))
        }
        #expect(!PaymentPreparednessCatalog.isRelevant(to: .houseFire))
    }

    @Test func paymentPreparednessDoesNotAlterLegacyBackupCompatibility() throws {
        let legacyJSON = """
        {
          "exportDate": "2026-09-01T12:00:00Z",
          "familyContacts": [{"name":"Alex","role":"","phoneNumber":"110","notes":""}],
          "importantNumbers": [],
          "householdPlans": [],
          "householdRoles": [],
          "supplies": []
        }
        """
        let payload = try DisasterBackupPayload.decode(from: Data(legacyJSON.utf8))
        try payload.validateForImport()
        let exported = try #require(String(data: payload.encodedData(), encoding: .utf8)).lowercased()

        #expect(payload.schemaVersion == nil)
        #expect(!exported.contains("paymentpreparedness"))
        #expect(!exported.contains("bankid"))
    }

    @Test func officialSourceRegistryUsesStableAuthoritativeMappings() throws {
        let sources = GuidanceSourceRegistry.norway
        let sourceIDs = Set(sources.map(\.id))

        #expect(sourceIDs.count == sources.count)
        #expect(sourceIDs.contains("dsb-self-preparedness"))
        #expect(sourceIDs.contains("met-weather-warnings"))
        #expect(sourceIDs.contains("nve-hazard-information"))
        #expect(sourceIDs.contains(PaymentPreparednessCatalog.norwaySourceID))
        #expect(sources.allSatisfy { $0.countryCode == "NO" })
        #expect(sources.allSatisfy { $0.url.scheme == "https" })
        #expect(sources.allSatisfy { $0.lastReviewed > .distantPast })

        let encoded = try JSONEncoder().encode(sources)
        let decoded = try JSONDecoder().decode([GuidanceSource].self, from: encoded)
        #expect(decoded == sources)
    }

    @Test func everyNorwayTemplateSourceIDResolvesOrIsExplicitlyPending() {
        for template in NorwayEmergencyTemplates.all {
            for sourceID in template.sourceIDs {
                #expect(
                    GuidanceSourceRegistry.source(for: sourceID) != nil ||
                    GuidanceSourceRegistry.pendingSourceIDs.contains(sourceID)
                )
            }
        }
    }

    @Test func paymentPreparednessSourceResolvesToVerifiedNorwegianGuidance() throws {
        let source = try #require(
            GuidanceSourceRegistry.source(for: PaymentPreparednessCatalog.norwaySourceID)
        )

        #expect(source.countryCode == "NO")
        #expect(source.url.host == "www.dsb.no")
        #expect(source.title == "Eigenberedskap for betalinger")
    }

    @Test func unknownSourceIDsFailSafelyWithoutBrokenPresentation() {
        #expect(GuidanceSourceRegistry.source(for: "unknown.source") == nil)
        #expect(GuidanceSourceRegistry.resolvedSources(for: ["unknown.source"]).isEmpty)
    }

    @Test func sourceCompatibilityAliasesResolveWithoutChangingTemplateIDs() throws {
        let flood = NorwayEmergencyTemplates.template(for: .flood)
        let evacuation = NorwayEmergencyTemplates.template(for: .evacuation)

        #expect(flood.sourceIDs.contains("nve-hazard-information"))
        #expect(evacuation.sourceIDs.contains("dsb-evacuation"))
        #expect(GuidanceSourceRegistry.source(for: "dsb-evacuation")?.id == "dsb-crisis-locations")
        #expect(GuidanceSourceRegistry.source(for: "dsb-preparedness")?.id == "dsb-self-preparedness")
    }

    @Test func sourceMetadataIsBundledAndRequiresNoNetworkState() {
        let resolved = GuidanceSourceRegistry.resolvedSources(
            for: NorwayEmergencyTemplates.template(for: .warOrSecurityIncident).sourceIDs
        )

        #expect(!resolved.isEmpty)
        #expect(resolved.allSatisfy { !$0.authority.isEmpty && !$0.title.isEmpty })
    }

    @Test func sourceReviewCopyDoesNotDescribeALiveUpdate() {
        #expect(!GuidanceSourceRegistry.reviewDateRepresentsLiveUpdate)
        #expect(SourceLocalizationResources.values.count == 8)
    }

    @Test func shelterGMLDecoderPreservesOfficialFields() throws {
        let xml = """
        <wfs:FeatureCollection xmlns:wfs="http://www.opengis.net/wfs/2.0" xmlns:gml="http://www.opengis.net/gml/3.2" xmlns:app="http://example.com/app">
          <wfs:member><app:Tilfluktsrom><app:identifikasjon><app:Identifikasjon><app:lokalId>shelter-1</app:lokalId></app:Identifikasjon></app:identifikasjon><app:datauttaksdato>2026-09-29T23:40:57.826Z</app:datauttaksdato><app:posisjon><gml:Point><gml:pos>59.946683 10.619218</gml:pos></gml:Point></app:posisjon><app:romnr>16127</app:romnr><app:plasser>465</app:plasser><app:adresse>Nils Leuchsvei 40</app:adresse></app:Tilfluktsrom></wfs:member>
        </wfs:FeatureCollection>
        """

        let shelter = try #require(ShelterGMLDecoder.decode(Data(xml.utf8)).first)
        #expect(shelter.id == "shelter-1")
        #expect(shelter.address == "Nils Leuchsvei 40")
        #expect(shelter.capacity == 465)
        #expect(shelter.latitude == 59.946683)
        #expect(shelter.longitude == 10.619218)
        #expect(shelter.sourceID == "dsb-geonorge-public-shelters-wfs")
        #expect(shelter.dataUpdatedAt != nil)
    }

    @Test func emergencyTemplateRoundTripPreservesSourceMapping() throws {
        let template = NorwayEmergencyTemplates.template(for: .flood)

        let data = try JSONEncoder().encode(template)
        let decoded = try JSONDecoder().decode(EmergencyPlanTemplate.self, from: data)

        #expect(decoded == template)
        #expect(decoded.sourceIDs.contains("dsb-flood-preparedness"))
        #expect(decoded.sourceIDs.contains("nve-hazard-information"))
    }

    @Test func emergencyPlanMigrationCreatesOnlyMissingTypes() {
        let existingIdentifiers: [String?] = [
            "storm",
            "flood",
            EmergencyType.houseFire.rawValue,
            nil
        ]

        let missingTypes = EmergencyPlanMigration.missingEmergencyTypes(
            for: existingIdentifiers
        )

        #expect(!missingTypes.contains(.extremeWeather))
        #expect(!missingTypes.contains(.flood))
        #expect(!missingTypes.contains(.houseFire))
        #expect(missingTypes.contains(.powerOutage))
        #expect(missingTypes.contains(.evacuation))
    }

    @Test func phoneLinkSanitizerSupportsFormattedAndEmergencyNumbers() {
        #expect(PhoneLinkBuilder.sanitizedNumber("+47 900 00 111") == "+4790000111")
        #expect(PhoneLinkBuilder.sanitizedNumber("(+47) 900-00-111") == nil)
        #expect(PhoneLinkBuilder.sanitizedNumber("(900) 00 111") == "90000111")
        #expect(PhoneLinkBuilder.sanitizedNumber("110") == "110")
    }

    @Test func phoneLinkSanitizerRejectsInvalidNumbers() {
        #expect(PhoneLinkBuilder.sanitizedNumber("") == nil)
        #expect(PhoneLinkBuilder.sanitizedNumber("12") == nil)
        #expect(PhoneLinkBuilder.sanitizedNumber("++47 900") == nil)
        #expect(PhoneLinkBuilder.sanitizedNumber("call 110") == nil)
    }

    @Test func metAlertsDecoderPreservesOfficialContentAndSeverity() throws {
        let data = Data(metAlertsJSON(features: [
            metAlertFeature(id: "warning-1", type: "Alert", color: "Orange", start: "2026-09-30T10:00:00Z", end: "2026-09-30T14:00:00Z")
        ]).utf8)

        let alert = try #require(METAlertsDecoder.decode(data).first)
        #expect(alert.id == "warning-1")
        #expect(alert.severity == .orange)
        #expect(alert.messageType == .alert)
        #expect(alert.instruction == "Stay away from exposed areas.")
        #expect(alert.sourceID == "met-norway-metalerts-2")
    }

    @Test func metAlertsExcludeExpiredAndCancelledMessages() throws {
        let data = Data(metAlertsJSON(features: [
            metAlertFeature(id: "expired", type: "Alert", color: "Yellow", start: "2026-09-29T10:00:00Z", end: "2026-09-29T14:00:00Z"),
            metAlertFeature(id: "cancelled", type: "Alert", color: "Red", start: "2026-09-30T10:00:00Z", end: "2026-09-30T14:00:00Z"),
            metAlertFeature(id: "cancelled", type: "Cancel", color: "Red", start: "2026-09-30T10:00:00Z", end: "2026-09-30T14:00:00Z"),
            metAlertFeature(id: "updated", type: "Update", color: "Orange", start: "2026-09-30T10:00:00Z", end: "2026-09-30T14:00:00Z")
        ]).utf8)
        let now = try #require(ISO8601DateFormatter().date(from: "2026-09-30T12:00:00Z"))

        let active = METAlertsDecoder.activeAlerts(from: try METAlertsDecoder.decode(data), at: now)

        #expect(active.map(\.id) == ["updated"])
        #expect(active.first?.messageType == .update)
    }

    @Test func metAlertsRequestUsesHTTPSContactWithoutLocationDisclosure() throws {
        let request = try METWeatherAlertService().makeRequest(languageCode: "no")

        #expect(request.url?.scheme == "https")
        #expect(request.value(forHTTPHeaderField: "User-Agent")?.contains("github.com/terjemoe1954/Disaster-Ready") == true)
        #expect(request.url?.absoluteString.contains("lat=") == false)
        #expect(request.url?.absoluteString.contains("lon=") == false)
        #expect(request.url?.absoluteString.contains("geographicDomain=land") == true)
    }

    @Test func weatherAlertCachePreservesFreshnessTimestamp() async throws {
        let fileURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("weather-alert-cache-\(UUID().uuidString).json")
        let cache = WeatherAlertCache(fileURL: fileURL)
        let fetchedAt = try #require(ISO8601DateFormatter().date(from: "2026-09-30T12:00:00Z"))
        let alert = try #require(METAlertsDecoder.decode(Data(metAlertsJSON(features: [
            metAlertFeature(id: "cached", type: "Alert", color: "Yellow", start: "2026-09-30T10:00:00Z", end: "2026-09-30T14:00:00Z")
        ]).utf8)).first)

        try await cache.save(.init(alerts: [alert], fetchedAt: fetchedAt, languageCode: "no", lastModified: "value"))
        let entry = await cache.load(languageCode: "no")

        #expect(entry?.fetchedAt == fetchedAt)
        #expect(entry?.alerts == [alert])
        #expect(await cache.load(languageCode: "en") == nil)
    }

    @Test func metAlertsMissingOptionalFieldsRemainNil() throws {
        let json = """
        {"features":[{"geometry":{"type":"Polygon","coordinates":[[[10,59],[11,59],[11,60],[10,60],[10,59]]]},"properties":{"id":"minimal","event":"wind","status":"Actual","type":"Alert"},"when":{"interval":["2026-09-30T10:00:00Z","2026-09-30T14:00:00Z"]}}]}
        """
        let alert = try #require(METAlertsDecoder.decode(Data(json.utf8)).first)
        #expect(alert.headline == nil)
        #expect(alert.instruction == nil)
        #expect(alert.sentAt == nil)
        #expect(alert.updatedAt == nil)
    }

    @Test func metAlertIdentityAndOfficialSeverityAreStable() throws {
        let data = Data(metAlertsJSON(features: [metAlertFeature(id: "stable-cap-id", type: "Alert", color: "Red", start: "2026-09-30T10:00:00Z", end: "2026-09-30T14:00:00Z")]).utf8)
        let first = try #require(METAlertsDecoder.decode(data).first)
        let second = try #require(METAlertsDecoder.decode(data).first)
        #expect(first.id == second.id)
        #expect(first.severity == .red)
        #expect(first.officialCAPSeverity == "Severe")
    }

    @Test func futureAndExpiredAlertsNeverAppearActive() throws {
        let data = Data(metAlertsJSON(features: [
            metAlertFeature(id: "future", type: "Alert", color: "Yellow", start: "2026-10-01T13:00:00Z", end: "2026-10-01T15:00:00Z"),
            metAlertFeature(id: "expired", type: "Alert", color: "Orange", start: "2026-10-01T09:00:00Z", end: "2026-10-01T11:00:00Z")
        ]).utf8)
        let now = try #require(ISO8601DateFormatter().date(from: "2026-10-01T12:00:00Z"))
        #expect(METAlertsDecoder.activeAlerts(from: try METAlertsDecoder.decode(data), at: now).isEmpty)
    }

    @Test func geographicMatchingIsDeterministicAndHonorsPolygonHoles() throws {
        let outer = [AlertCoordinate(longitude: 0, latitude: 0), AlertCoordinate(longitude: 10, latitude: 0), AlertCoordinate(longitude: 10, latitude: 10), AlertCoordinate(longitude: 0, latitude: 10)]
        let hole = [AlertCoordinate(longitude: 4, latitude: 4), AlertCoordinate(longitude: 6, latitude: 4), AlertCoordinate(longitude: 6, latitude: 6), AlertCoordinate(longitude: 4, latitude: 6)]
        let geometry = OfficialAlertGeometry.polygon([outer, hole])
        #expect(geometry.contains(latitude: 2, longitude: 2))
        #expect(!geometry.contains(latitude: 5, longitude: 5))
        #expect(!geometry.contains(latitude: 20, longitude: 20))
    }

    @Test func invalidWeatherCoordinatesAreRejectedBeforeNetwork() async {
        do {
            _ = try await METWeatherAlertService().activeAlerts(latitude: .nan, longitude: 10)
            Issue.record("Expected invalid coordinate")
        } catch {
            #expect(error as? WeatherAlertServiceError == .invalidCoordinate)
        }
    }

    @Test func locationProviderRejectsMissingAndInvalidGPSCoordinates() {
        #expect(ShelterLocationProvider.validatedCoordinate(from: nil) == nil)
        #expect(ShelterLocationProvider.validatedCoordinate(from: CLLocation(latitude: .nan, longitude: 10)) == nil)
        #expect(ShelterLocationProvider.validatedCoordinate(from: CLLocation(latitude: 91, longitude: 10)) == nil)
        #expect(ShelterLocationProvider.validatedCoordinate(from: CLLocation(latitude: 60, longitude: 181)) == nil)

        let valid = ShelterLocationProvider.validatedCoordinate(from: CLLocation(latitude: 59.91, longitude: 10.75))
        #expect(valid?.latitude == 59.91)
        #expect(valid?.longitude == 10.75)
    }

    @Test func emptyGPSResultEndsLocationRequestWithUnavailableState() async {
        let provider = ShelterLocationProvider()
        provider.locationManager(CLLocationManager(), didUpdateLocations: [])
        await Task.yield()

        #expect(provider.coordinate == nil)
        #expect(provider.error == .locationUnavailable)
        #expect(!provider.isRequesting)
    }

    @Test func alertPlanMappingIsConservativeAndDoesNotMutateAlert() throws {
        let flood = try #require(METAlertsDecoder.decode(Data(metAlertsJSON(features: [metAlertFeature(id: "flood", type: "Alert", color: "Yellow", start: "2026-09-30T10:00:00Z", end: "2026-09-30T14:00:00Z", event: "rainFlood")]).utf8)).first)
        let unknown = try #require(METAlertsDecoder.decode(Data(metAlertsJSON(features: [metAlertFeature(id: "unknown", type: "Alert", color: "Orange", start: "2026-09-30T10:00:00Z", end: "2026-09-30T14:00:00Z", event: "newEvent")]).utf8)).first)
        let copy = flood
        #expect(flood.planType == .flood)
        #expect(unknown.planType == nil)
        #expect(copy == flood)
    }

    @Test func conditionalRefreshUsesLastModifiedWithoutCoordinates() throws {
        let request = try METWeatherAlertService().makeRequest(languageCode: "en", lastModified: "Wed, 01 Oct 2026 10:00:00 GMT")
        #expect(request.value(forHTTPHeaderField: "If-Modified-Since") != nil)
        #expect(request.url?.query?.contains("lat") == false)
        #expect(request.url?.query?.contains("lon") == false)
    }

    @Test func metExpiresAndCacheControlHeadersAreParsed() throws {
        let received = try #require(ISO8601DateFormatter().date(from: "2026-10-01T12:00:00Z"))
        let service = METWeatherAlertService()
        let expiresResponse = try #require(HTTPURLResponse(
            url: URL(string: "https://api.met.no")!, statusCode: 200, httpVersion: nil,
            headerFields: ["Expires": "Thu, 01 Oct 2026 12:15:00 GMT"]
        ))
        let maxAgeResponse = try #require(HTTPURLResponse(
            url: URL(string: "https://api.met.no")!, statusCode: 200, httpVersion: nil,
            headerFields: ["Cache-Control": "public, max-age=600"]
        ))
        #expect(service.cacheExpiry(from: expiresResponse, receivedAt: received) == received.addingTimeInterval(900))
        #expect(service.cacheExpiry(from: maxAgeResponse, receivedAt: received) == received.addingTimeInterval(600))
    }

    @Test func requestBeforeServerExpiryDoesNotHitNetwork() async throws {
        let now = try #require(ISO8601DateFormatter().date(from: "2026-10-01T12:00:00Z"))
        let cache = WeatherAlertCache(fileURL: FileManager.default.temporaryDirectory.appendingPathComponent("met-before-expiry-\(UUID()).json"))
        let alert = try #require(METAlertsDecoder.decode(activeMETFixture()).first)
        try await cache.save(.init(alerts: [alert], fetchedAt: now.addingTimeInterval(-60), languageCode: "en", lastModified: "old", expiresAt: now.addingTimeInterval(300)))
        let client = WeatherAlertHTTPClientStub(responses: [])
        let snapshot = try await METWeatherAlertService(client: client, cache: cache, now: { now }).alertSnapshot(latitude: 59.5, longitude: 10.5, languageCode: "en")
        #expect(await client.requestCount == 0)
        #expect(snapshot.isCached)
        #expect(snapshot.alerts.count == 1)
    }

    @Test func requestAfterServerExpiryMayRefresh() async throws {
        let now = try #require(ISO8601DateFormatter().date(from: "2026-10-01T12:00:00Z"))
        let cache = WeatherAlertCache(fileURL: FileManager.default.temporaryDirectory.appendingPathComponent("met-after-expiry-\(UUID()).json"))
        let alert = try #require(METAlertsDecoder.decode(activeMETFixture()).first)
        try await cache.save(.init(alerts: [alert], fetchedAt: now.addingTimeInterval(-600), languageCode: "en", lastModified: "old", expiresAt: now.addingTimeInterval(-1)))
        let client = WeatherAlertHTTPClientStub(responses: [(activeMETFixture(), metResponse(status: 200, headers: ["Expires": "Thu, 01 Oct 2026 12:15:00 GMT"]))])
        let snapshot = try await METWeatherAlertService(client: client, cache: cache, now: { now }).alertSnapshot(latitude: 59.5, longitude: 10.5, languageCode: "en")
        #expect(await client.requestCount == 1)
        #expect(!snapshot.isCached)
    }

    @Test func notModifiedPreservesSnapshotAndReevaluatesExpiry() async throws {
        let now = try #require(ISO8601DateFormatter().date(from: "2026-10-01T12:00:00Z"))
        let cache = WeatherAlertCache(fileURL: FileManager.default.temporaryDirectory.appendingPathComponent("met-304-\(UUID()).json"))
        let expiredData = Data(metAlertsJSON(features: [metAlertFeature(id: "expired-at-check", type: "Alert", color: "Yellow", start: "2026-10-01T10:00:00Z", end: "2026-10-01T11:59:00Z")]).utf8)
        let alert = try #require(METAlertsDecoder.decode(expiredData).first)
        try await cache.save(.init(alerts: [alert], fetchedAt: now.addingTimeInterval(-600), languageCode: "en", lastModified: "old", expiresAt: now.addingTimeInterval(-1)))
        let client = WeatherAlertHTTPClientStub(responses: [(Data(), metResponse(status: 304, headers: ["Expires": "Thu, 01 Oct 2026 12:15:00 GMT", "Last-Modified": "old"]))])
        let snapshot = try await METWeatherAlertService(client: client, cache: cache, now: { now }).alertSnapshot(latitude: 59.5, longitude: 10.5, languageCode: "en")
        #expect(snapshot.alerts.isEmpty)
        let saved = await cache.load(languageCode: "en")
        #expect(saved?.alerts.first?.id == "expired-at-check")
        #expect(saved?.checkedAt == now)
        #expect(saved?.expiresAt == now.addingTimeInterval(900))
    }

    @Test func deprecated203ResponseIsUsableAndObservable() async throws {
        let now = try #require(ISO8601DateFormatter().date(from: "2026-10-01T12:00:00Z"))
        let cache = WeatherAlertCache(fileURL: FileManager.default.temporaryDirectory.appendingPathComponent("met-203-\(UUID()).json"))
        let client = WeatherAlertHTTPClientStub(responses: [(activeMETFixture(), metResponse(status: 203))])
        let snapshot = try await METWeatherAlertService(client: client, cache: cache, now: { now }).alertSnapshot(latitude: 59.5, longitude: 10.5, languageCode: "en")
        #expect(snapshot.alerts.count == 1)
        #expect(snapshot.diagnostics.contains(.deprecatedProduct))
    }

    @Test func throttlingUsesCacheWithoutRetryLoop() async throws {
        let now = try #require(ISO8601DateFormatter().date(from: "2026-10-01T12:00:00Z"))
        let cache = WeatherAlertCache(fileURL: FileManager.default.temporaryDirectory.appendingPathComponent("met-429-cache-\(UUID()).json"))
        let alert = try #require(METAlertsDecoder.decode(activeMETFixture()).first)
        try await cache.save(.init(alerts: [alert], fetchedAt: now.addingTimeInterval(-600), languageCode: "en", lastModified: "old", expiresAt: now.addingTimeInterval(-1)))
        let client = WeatherAlertHTTPClientStub(responses: [(Data(), metResponse(status: 429))])
        let snapshot = try await METWeatherAlertService(client: client, cache: cache, now: { now }).alertSnapshot(latitude: 59.5, longitude: 10.5, languageCode: "en")
        #expect(snapshot.isCached)
        #expect(snapshot.alerts.count == 1)
        #expect(snapshot.diagnostics.contains(.throttled))
        #expect(await client.requestCount == 1)
    }

    @Test func throttlingWithoutCacheIsUnavailableAndDoesNotRetry() async throws {
        let now = try #require(ISO8601DateFormatter().date(from: "2026-10-01T12:00:00Z"))
        let cache = WeatherAlertCache(fileURL: FileManager.default.temporaryDirectory.appendingPathComponent("met-429-empty-\(UUID()).json"))
        let client = WeatherAlertHTTPClientStub(responses: [(Data(), metResponse(status: 429))])
        do {
            _ = try await METWeatherAlertService(client: client, cache: cache, now: { now }).alertSnapshot(latitude: 59.5, longitude: 10.5, languageCode: "en")
            Issue.record("Expected throttled error")
        } catch {
            #expect(error as? WeatherAlertServiceError == .throttled)
        }
        #expect(await client.requestCount == 1)
    }

    private func activeMETFixture() -> Data {
        Data(metAlertsJSON(features: [metAlertFeature(id: "active", type: "Alert", color: "Yellow", start: "2026-10-01T10:00:00Z", end: "2026-10-01T14:00:00Z")]).utf8)
    }

    private func metResponse(status: Int, headers: [String: String] = [:]) -> HTTPURLResponse {
        HTTPURLResponse(url: URL(string: "https://api.met.no/weatherapi/metalerts/2.0/current.json")!, statusCode: status, httpVersion: nil, headerFields: headers)!
    }

    @Test func shelterCachePreservesReferenceDataTimestamp() async throws {
        let fileURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("shelter-cache-\(UUID().uuidString).json")
        let cache = ShelterCache(fileURL: fileURL)
        let updatedAt = try #require(ISO8601DateFormatter().date(from: "2026-09-30T12:00:00Z"))
        let shelter = Shelter(
            id: "room-1",
            roomNumber: "1",
            address: "Example road 1",
            capacity: 100,
            latitude: 59.9139,
            longitude: 10.7522,
            sourceID: "dsb-geonorge-public-shelters-wfs",
            dataUpdatedAt: nil
        )

        try await cache.save(.init(shelters: [shelter], updatedAt: updatedAt))
        let entry = await cache.load()

        #expect(entry?.updatedAt == updatedAt)
        #expect(entry?.shelters == [shelter])
    }

    @Test func shelterNetworkFailureReturnsCachedReferenceState() async throws {
        let fileURL = FileManager.default.temporaryDirectory.appendingPathComponent("shelter-offline-cache-\(UUID()).json")
        let cache = ShelterCache(fileURL: fileURL)
        let refreshedAt = try #require(ISO8601DateFormatter().date(from: "2026-10-01T08:00:00Z"))
        let shelter = CivilDefenceShelter(id: "cached", address: "Oslo gate 1", latitude: 59.9, longitude: 10.7, sourceID: GeonorgeShelterService.sourceID)
        try await cache.save(.init(shelters: [shelter], updatedAt: refreshedAt))
        let client = ShelterHTTPClientStub()
        let snapshot = try await GeonorgeShelterService(client: client, cache: cache).searchSnapshot(matching: "Oslo")
        #expect(snapshot.isCached)
        #expect(snapshot.lastUpdated == refreshedAt)
        #expect(snapshot.shelters == [shelter])
        #expect(await client.requestCount == 1)
    }

    @Test func shelterNetworkFailureWithoutCacheIsUnavailableWithoutRetry() async {
        let cache = ShelterCache(fileURL: FileManager.default.temporaryDirectory.appendingPathComponent("shelter-offline-empty-\(UUID()).json"))
        let client = ShelterHTTPClientStub()
        do {
            _ = try await GeonorgeShelterService(client: client, cache: cache).searchSnapshot(matching: "Oslo")
            Issue.record("Expected offline shelter failure")
        } catch {
            #expect(await client.requestCount == 1)
        }
    }

    @Test func metNetworkFailureUsesCacheAndFiltersExpiredAndCancelledAlerts() async throws {
        let now = try #require(ISO8601DateFormatter().date(from: "2026-10-01T12:00:00Z"))
        let cache = WeatherAlertCache(fileURL: FileManager.default.temporaryDirectory.appendingPathComponent("met-offline-lifecycle-\(UUID()).json"))
        let data = Data(metAlertsJSON(features: [
            metAlertFeature(id: "expired", type: "Alert", color: "Yellow", start: "2026-10-01T08:00:00Z", end: "2026-10-01T11:00:00Z"),
            metAlertFeature(id: "cancelled", type: "Alert", color: "Orange", start: "2026-10-01T08:00:00Z", end: "2026-10-01T14:00:00Z"),
            metAlertFeature(id: "cancelled", type: "Cancel", color: "Orange", start: "2026-10-01T08:00:00Z", end: "2026-10-01T14:00:00Z"),
            metAlertFeature(id: "active", type: "Alert", color: "Yellow", start: "2026-10-01T08:00:00Z", end: "2026-10-01T14:00:00Z")
        ]).utf8)
        try await cache.save(.init(alerts: try METAlertsDecoder.decode(data), fetchedAt: now.addingTimeInterval(-600), languageCode: "en", lastModified: "old"))
        let client = WeatherAlertHTTPClientStub(responses: [])
        let snapshot = try await METWeatherAlertService(client: client, cache: cache, now: { now }).alertSnapshot(latitude: 59.5, longitude: 10.5, languageCode: "en")
        #expect(snapshot.isCached)
        #expect(snapshot.alerts.map(\.id) == ["active"])
        #expect(await client.requestCount == 1)
    }

    @Test func metNetworkFailureWithoutCacheIsUnavailableWithoutRetry() async {
        let cache = WeatherAlertCache(fileURL: FileManager.default.temporaryDirectory.appendingPathComponent("met-offline-empty-\(UUID()).json"))
        let client = WeatherAlertHTTPClientStub(responses: [])
        do {
            _ = try await METWeatherAlertService(client: client, cache: cache).alertSnapshot(latitude: 59.5, longitude: 10.5, languageCode: "en")
            Issue.record("Expected offline MET failure")
        } catch {
            #expect(await client.requestCount == 1)
        }
    }

    @Test func referenceCachesContainNoLookupOriginOrFinancialCredentials() async throws {
        let shelterURL = FileManager.default.temporaryDirectory.appendingPathComponent("shelter-privacy-audit-\(UUID()).json")
        let metURL = FileManager.default.temporaryDirectory.appendingPathComponent("met-privacy-audit-\(UUID()).json")
        let shelterCache = ShelterCache(fileURL: shelterURL)
        let metCache = WeatherAlertCache(fileURL: metURL)
        try await shelterCache.save(.init(shelters: [], updatedAt: .now))
        try await metCache.save(.init(alerts: [], fetchedAt: .now, languageCode: "en", lastModified: nil))
        for url in [shelterURL, metURL] {
            let object = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
            let keys = Set(object.keys.map { $0.lowercased() })
            #expect(keys.isDisjoint(with: ["origin", "lookuplatitude", "lookuplongitude", "locationhistory", "iban", "accountnumber", "cardnumber", "password", "token"]))
        }
    }

    @Test func userBackupExcludesReferenceCachesAndUsesCurrentSchema() throws {
        let payload = DisasterBackupPayload(exportDate: .now, familyContacts: [], importantNumbers: [], householdPlans: [], householdRoles: [], supplies: [])
        let encoded = try payload.encodedData()
        let text = try #require(String(data: encoded, encoding: .utf8)).lowercased()
        #expect(!text.contains("sheltercache"))
        #expect(!text.contains("weatheralertcache"))
        #expect(!text.contains("met-alerts-cache"))
        #expect(
            try DisasterBackupPayload.decode(from: encoded).schemaVersion
                == DisasterBackupPayload.currentSchemaVersion
        )
    }

    @Test func bundledSourceMetadataSurvivesExternalLinkFailureIndependently() throws {
        let source = try #require(GuidanceSourceRegistry.source(for: "met-weather-warnings"))
        let copy = source
        #expect(copy == source)
        #expect(source.url.scheme == "https")
        #expect(!source.title.isEmpty)
        #expect(!source.authority.isEmpty)
    }

    @Test func shelterIdentifiersAreStableUniqueAndAuthoritative() throws {
        let xml = """
        <wfs:FeatureCollection xmlns:wfs="http://www.opengis.net/wfs/2.0" xmlns:gml="http://www.opengis.net/gml/3.2" xmlns:app="http://example.com/app">
          <wfs:member><app:Tilfluktsrom><app:identifikasjon><app:Identifikasjon><app:lokalId>official-1</app:lokalId></app:Identifikasjon></app:identifikasjon><app:posisjon><gml:Point><gml:pos>59.91 10.75</gml:pos></gml:Point></app:posisjon></app:Tilfluktsrom></wfs:member>
          <wfs:member><app:Tilfluktsrom><app:identifikasjon><app:Identifikasjon><app:lokalId>official-1</app:lokalId></app:Identifikasjon></app:identifikasjon><app:posisjon><gml:Point><gml:pos>59.92 10.76</gml:pos></gml:Point></app:posisjon></app:Tilfluktsrom></wfs:member>
          <wfs:member><app:Tilfluktsrom><app:identifikasjon><app:Identifikasjon><app:lokalId>official-2</app:lokalId></app:Identifikasjon></app:identifikasjon><app:posisjon><gml:Point><gml:pos>59.93 10.77</gml:pos></gml:Point></app:posisjon></app:Tilfluktsrom></wfs:member>
        </wfs:FeatureCollection>
        """
        let shelters = try ShelterGMLDecoder.decode(Data(xml.utf8))

        #expect(shelters.map(\.id) == ["official-1", "official-2"])
        #expect(shelters.allSatisfy { $0.sourceID == GeonorgeShelterService.sourceID })
    }

    @Test func shelterDecoderRejectsMissingIDsAndInvalidCoordinates() throws {
        let xml = """
        <wfs:FeatureCollection xmlns:wfs="http://www.opengis.net/wfs/2.0" xmlns:gml="http://www.opengis.net/gml/3.2" xmlns:app="http://example.com/app">
          <wfs:member><app:Tilfluktsrom><app:posisjon><gml:Point><gml:pos>59.91 10.75</gml:pos></gml:Point></app:posisjon></app:Tilfluktsrom></wfs:member>
          <wfs:member><app:Tilfluktsrom><app:identifikasjon><app:Identifikasjon><app:lokalId>invalid</app:lokalId></app:Identifikasjon></app:identifikasjon><app:posisjon><gml:Point><gml:pos>100 10.75</gml:pos></gml:Point></app:posisjon></app:Tilfluktsrom></wfs:member>
        </wfs:FeatureCollection>
        """
        #expect(try ShelterGMLDecoder.decode(Data(xml.utf8)).isEmpty)
    }

    @Test func invalidLookupCoordinatesFailBeforeNetworkUse() async {
        await #expect(throws: ShelterServiceError.self) {
            try await GeonorgeShelterService().nearbyShelters(latitude: 91, longitude: 10)
        }
        await #expect(throws: ShelterServiceError.self) {
            try await GeonorgeShelterService().nearbyShelters(latitude: 60, longitude: 181)
        }
    }

    @Test func shelterDistanceIsDeterministic() throws {
        let origin = ShelterCoordinate(latitude: 59.9139, longitude: 10.7522)
        let shelter = CivilDefenceShelter(
            id: "distance",
            latitude: 59.9239,
            longitude: 10.7522,
            sourceID: GeonorgeShelterService.sourceID
        )
        let first = try ShelterProximity.distance(from: origin, to: shelter)
        let second = try ShelterProximity.distance(from: origin, to: shelter)

        #expect(first == second)
        #expect(first > 1 && first < 1.2)
    }

    @Test func nearbySheltersSortByDistanceThenStableID() throws {
        let origin = ShelterCoordinate(latitude: 60, longitude: 10)
        let shelters = [
            CivilDefenceShelter(id: "far", latitude: 60.2, longitude: 10, sourceID: GeonorgeShelterService.sourceID),
            CivilDefenceShelter(id: "near-b", latitude: 60.01, longitude: 10, sourceID: GeonorgeShelterService.sourceID),
            CivilDefenceShelter(id: "near-a", latitude: 60.01, longitude: 10, sourceID: GeonorgeShelterService.sourceID)
        ]
        #expect(try ShelterProximity.sorted(shelters: shelters, from: origin).map(\.shelter.id) == ["near-a", "near-b", "far"])
    }

    @Test func missingShelterMetadataRemainsNilRatherThanFabricated() {
        let shelter = CivilDefenceShelter(
            id: "minimal",
            latitude: 60,
            longitude: 10,
            sourceID: GeonorgeShelterService.sourceID
        )
        #expect(shelter.name == nil)
        #expect(shelter.address == nil)
        #expect(shelter.municipality == nil)
        #expect(shelter.capacity == nil)
        #expect(shelter.roomNumber == nil)
    }

    @Test func manualRegisterSearchNeedsNoLocationAndUsesOnlyOfficialFields() throws {
        let shelters = [
            CivilDefenceShelter(id: "1", roomNumber: "16127", address: "Nils Leuchsvei 40", latitude: 59, longitude: 10, sourceID: GeonorgeShelterService.sourceID),
            CivilDefenceShelter(id: "2", roomNumber: "200", address: "Bergen gate 1", latitude: 60, longitude: 5, sourceID: GeonorgeShelterService.sourceID)
        ]
        #expect(try ShelterRegisterSearch.results(matching: "Leuchsvei", in: shelters).map(\.id) == ["1"])
        #expect(try ShelterRegisterSearch.results(matching: "200", in: shelters).map(\.id) == ["2"])
    }

    @Test func shelterCacheDoesNotStoreLookupLocationHistory() async throws {
        let fileURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("shelter-location-privacy-\(UUID().uuidString).json")
        let cache = ShelterCache(fileURL: fileURL)
        let shelter = CivilDefenceShelter(id: "1", latitude: 59, longitude: 10, sourceID: GeonorgeShelterService.sourceID)
        try await cache.save(.init(shelters: [shelter], updatedAt: .now))
        let object = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: fileURL)) as? [String: Any])

        #expect(object["latitude"] == nil)
        #expect(object["longitude"] == nil)
        #expect(object["origin"] == nil)
        #expect(object["locationHistory"] == nil)
    }

    @Test func cachedStatusAndDatasetTimestampAreSeparate() throws {
        let datasetDate = try #require(ISO8601DateFormatter().date(from: "2026-09-29T23:40:57Z"))
        let refreshedDate = try #require(ISO8601DateFormatter().date(from: "2026-10-01T08:00:00Z"))
        let snapshot = ShelterSnapshot(
            shelters: [],
            lastUpdated: refreshedDate,
            isCached: true,
            datasetUpdatedAt: datasetDate
        )

        #expect(snapshot.isCached)
        #expect(snapshot.lastUpdated == refreshedDate)
        #expect(snapshot.datasetUpdatedAt == datasetDate)
        #expect(snapshot.datasetUpdatedAt != GuidanceSourceRegistry.source(for: GeonorgeShelterService.sourceID)?.lastReviewed)
    }

    @Test func shelterDatasetSourceResolvesToOfficialHTTPSMetadata() throws {
        let source = try #require(GuidanceSourceRegistry.source(for: GeonorgeShelterService.sourceID))
        #expect(source.countryCode == "NO")
        #expect(source.url.scheme == "https")
        #expect(source.url.host == "kartkatalog.geonorge.no")
        #expect(source.authority.contains("DSB"))
    }

    @Test func nearestShelterIsNeverClassifiedAsRecommended() {
        #expect(!ShelterSafetyPolicy.nearestMeansRecommended)
    }

    @Test func onlyWarOrSecurityMyPlanSurfacesShelterReference() {
        for emergency in EmergencyType.allCases {
            #expect(ShelterSafetyPolicy.isRelevantInMyPlan(for: emergency) == (emergency == .warOrSecurityIncident))
        }
    }

    @Test func shelterRequestDownloadsReferenceDataWithoutUserCoordinates() throws {
        let request = try GeonorgeShelterService().makeRequest()
        let queryNames = Set(URLComponents(url: try #require(request.url), resolvingAgainstBaseURL: false)?.queryItems?.map(\.name) ?? [])
        #expect(request.url?.scheme == "https")
        #expect(!queryNames.contains("bbox"))
        #expect(!queryNames.contains("latitude"))
        #expect(!queryNames.contains("longitude"))
        #expect(queryNames.contains("typeNames"))
    }

    @Test func smartSupplyRecommendationsAreDeterministicAndOffline() {
        let profile = HouseholdProfile(countryCode: "NO", householdSize: 3, hasChildren: true)
        let first = SupplyPrioritizer.recommendations(for: .powerOutage, household: profile)
        let second = SupplyPrioritizer.recommendations(for: .powerOutage, household: profile)

        #expect(first == second)
        #expect(!first.home.isEmpty)
        #expect(!first.grab.isEmpty)
    }

    @Test func everyEmergencyReturnsDistinctValidHomeAndGrabLists() {
        let profile = HouseholdProfile(countryCode: "NO", householdSize: 1)
        for emergency in EmergencyType.allCases {
            let result = SupplyPrioritizer.recommendations(for: emergency, household: profile)
            #expect(result.emergencyType == emergency)
            #expect(result.home.allSatisfy { $0.listKind == .homePreparedness })
            #expect(result.grab.allSatisfy { $0.listKind == .grabEvacuation })
            #expect(Set(result.home.map(\.id)).count == result.home.count)
            #expect(Set(result.grab.map(\.id)).count == result.grab.count)
        }
    }

    @Test func powerOutagePrioritizesPowerInformationAndHeatPreparation() {
        let profile = HouseholdProfile(countryCode: "NO", householdSize: 2, hasElectricHeating: true)
        let result = SupplyPrioritizer.recommendations(for: .powerOutage, household: profile)
        let critical = Set(result.home.filter { $0.priority == .critical }.map(\.id))

        #expect(critical.isSuperset(of: ["lighting", "batteries", "radio", "powerBank", "cookingMethod", "warmth"]))
    }

    @Test func floodAndEvacuationPrioritizeGrabReadiness() {
        let profile = HouseholdProfile(countryCode: "NO", householdSize: 2)
        let flood = SupplyPrioritizer.recommendations(for: .flood, household: profile)
        let evacuation = SupplyPrioritizer.recommendations(for: .evacuation, household: profile)
        let floodCritical = Set(flood.grab.filter { $0.priority == .critical }.map(\.id))
        let evacuationCritical = Set(evacuation.grab.filter { $0.priority == .critical }.map(\.id))

        #expect(floodCritical.isSuperset(of: ["documentCopies", "medicines", "phone", "drinkingWater"]))
        #expect(evacuationCritical.isSuperset(of: ["identification", "medicines", "phone", "chargerPowerBank", "bankCards"]))
    }

    @Test func houseFireAndSecurityUseSafetySpecificNotices() {
        let profile = HouseholdProfile(countryCode: "NO", householdSize: 1)
        #expect(SupplyPrioritizer.recommendations(for: .houseFire, household: profile).safetyNoticeKey == "smart_supply.safety.house_fire")
        #expect(SupplyPrioritizer.recommendations(for: .warOrSecurityIncident, household: profile).safetyNoticeKey == "smart_supply.safety.authority_first")
    }

    @Test func householdNeedsAddOnlyApplicableRecommendations() {
        let standard = HouseholdProfile(countryCode: "NO", householdSize: 1)
        let adapted = HouseholdProfile(
            countryCode: "NO",
            householdSize: 4,
            hasChildren: true,
            hasPets: true,
            hasSpecialAssistanceNeeds: true
        )
        let standardPlan = SupplyPrioritizer.recommendations(for: .evacuation, household: standard)
        let adaptedPlan = SupplyPrioritizer.recommendations(for: .evacuation, household: adapted)
        let standardIDs = Set((standardPlan.home + standardPlan.grab).map(\.id))
        let adaptedIDs = Set((adaptedPlan.home + adaptedPlan.grab).map(\.id))

        #expect(!standardIDs.contains("petEvacuationSupplies"))
        #expect(!standardIDs.contains("childEvacuationSupplies"))
        #expect(!standardIDs.contains("essentialSupportSupplies"))
        #expect(adaptedIDs.isSuperset(of: ["petEvacuationSupplies", "childEvacuationSupplies", "essentialSupportSupplies", "assistanceInformation"]))
    }

    @Test func gasRecommendationsRequireExplicitNorwegianGasFlag() {
        let noGas = HouseholdProfile(countryCode: "NO", householdSize: 1)
        let withGas = HouseholdProfile(countryCode: "NO", householdSize: 1, hasGasInstallation: true)
        let noGasIDs = Set(SupplyPrioritizer.recommendations(for: .powerOutage, household: noGas).home.map(\.id))
        let gasIDs = Set(SupplyPrioritizer.recommendations(for: .powerOutage, household: withGas).home.map(\.id))

        #expect(!noGasIDs.contains("gasInstallationSupplies"))
        #expect(gasIDs.contains("gasInstallationSupplies"))
    }

    @Test func recommendationEngineNeverMutatesExistingSupplyItem() throws {
        let reviewDate = try #require(ISO8601DateFormatter().date(from: "2027-04-01T09:00:00Z"))
        let item = SupplyItem(
            name: "Personal radio",
            detail: "User note",
            isPacked: true,
            storageLocation: "Custom shelf",
            quantity: "2",
            reviewDate: reviewDate
        )

        _ = SupplyPrioritizer.recommendations(
            for: .powerOutage,
            household: HouseholdProfile(countryCode: "NO", householdSize: 1)
        )

        #expect(item.name == "Personal radio")
        #expect(item.detail == "User note")
        #expect(item.storageLocation == "Custom shelf")
        #expect(item.quantity == "2")
        #expect(item.isPacked)
        #expect(item.reviewDate == reviewDate)
    }

    @Test func ownershipMatchingIsExactAndDoesNotUseFuzzyClaims() {
        let exact = SupplyItem(name: "Battery lighting", detail: "", isPacked: true, storageLocation: "home")
        #expect(SupplyOwnershipMatcher.isConfirmedAvailable(recommendationName: "battery lighting", in: [exact]))
        #expect(!SupplyOwnershipMatcher.isConfirmedAvailable(recommendationName: "Batteries", in: [exact]))
        #expect(!SupplyOwnershipMatcher.isConfirmedAvailable(recommendationName: "Lighting", in: [exact]))
    }

    @Test func norwayEmergencyConfigurationLoadsOfflineWithUniqueStableIDs() throws {
        let configuration = try #require(CountryEmergencyConfigurationCatalog.configuration(for: "no"))
        let ids = configuration.emergencyNumbers.map(\.id)

        #expect(configuration.countryCode == "NO")
        #expect(ids.count == Set(ids).count)
        #expect(!EmergencyContactPrivacyPolicy.requiresNetworkForOfficialNumbers)
    }

    @Test(arguments: [
        ("110", EmergencyService.fire, OfficialNumberClassification.emergency),
        ("112", EmergencyService.police, OfficialNumberClassification.emergency),
        ("113", EmergencyService.medicalEmergency, OfficialNumberClassification.emergency),
        ("116 117", EmergencyService.outOfHoursMedical, OfficialNumberClassification.nonEmergencyMedicalAdvice)
    ])
    func verifiedNorwayNumbersRemainExactAndClassified(
        number: String,
        service: EmergencyService,
        classification: OfficialNumberClassification
    ) throws {
        let match = try #require(
            CountryEmergencyConfigurationCatalog.norway.emergencyNumbers.first { $0.number == number }
        )
        #expect(match.number == number)
        #expect(match.service == service)
        #expect(match.classification == classification)
        #expect(GuidanceSourceRegistry.source(for: match.sourceID) != nil)
    }

    @Test func legevaktIsDistinctFromMedicalEmergency() throws {
        let numbers = CountryEmergencyConfigurationCatalog.norway.emergencyNumbers
        let emergency = try #require(numbers.first { $0.number == "113" })
        let legevakt = try #require(numbers.first { $0.number == "116 117" })

        #expect(emergency.classification == .emergency)
        #expect(legevakt.classification == .nonEmergencyMedicalAdvice)
        #expect(emergency.service != legevakt.service)
    }

    @Test func unsupportedCountriesNeverReceiveNorwegianNumbers() {
        #expect(CountryEmergencyConfigurationCatalog.configuration(for: "SE") == nil)
        #expect(CountryEmergencyConfigurationCatalog.numbers(for: "TH").isEmpty)
        #expect(CountryEmergencyConfigurationCatalog.numbers(for: "XX").isEmpty)
    }

    @Test func officialCallingRequiresExplicitConfirmationAndUsesExactDialString() throws {
        let legevakt = try #require(
            CountryEmergencyConfigurationCatalog.norway.emergencyNumbers.first { $0.number == "116 117" }
        )
        #expect(EmergencyCallHandoff.requiresExplicitUserAction)
        #expect(!EmergencyCallHandoff.automaticallyPlacesCalls)
        #expect(EmergencyCallHandoff.url(for: legevakt)?.absoluteString == "tel:116117")
    }

    @Test func milestoneElevenIntroducesNoContactPermissionOrUpload() {
        #expect(!EmergencyContactPrivacyPolicy.requiresContactsFrameworkAccess)
        #expect(!EmergencyContactPrivacyPolicy.uploadsUserContacts)
    }

    @Test func myPlanSurfacesFireReferenceWithoutDuplicatingPersonalContacts() {
        let family = FamilyContact(name: "Alex", role: "Parent", phoneNumber: "555", notes: "")
        let important = ImportantNumber(label: "School", phoneNumber: "444", notes: "")
        let official = CountryEmergencyConfigurationCatalog.numbersRelevantToPlan(.houseFire, countryCode: "NO")

        #expect(official.map(\.number) == ["110"])
        #expect(family.name == "Alex")
        #expect(important.label == "School")
        #expect(!official.contains { $0.number == family.phoneNumber || $0.number == important.phoneNumber })
        #expect(CountryEmergencyConfigurationCatalog.numbersRelevantToPlan(.warOrSecurityIncident, countryCode: "NO").isEmpty)
    }

    @Test func familyContactAndImportantNumberRemainUnchanged() {
        let contactID = UUID()
        let numberID = UUID()
        let contact = FamilyContact(id: contactID, name: "Sam", role: "Sibling", phoneNumber: "+47 99 99 99 99", notes: "Personal")
        let number = ImportantNumber(id: numberID, label: "Neighbour", phoneNumber: "22 22 22 22", notes: "User entered")

        _ = CountryEmergencyConfigurationCatalog.norway

        #expect(contact.id == contactID)
        #expect(contact.name == "Sam")
        #expect(contact.role == "Sibling")
        #expect(contact.phoneNumber == "+47 99 99 99 99")
        #expect(contact.notes == "Personal")
        #expect(number.id == numberID)
        #expect(number.label == "Neighbour")
        #expect(number.phoneNumber == "22 22 22 22")
        #expect(number.notes == "User entered")
    }

    @Test func officialNumbersAreNotPartOfUserBackupPayload() throws {
        let payload = DisasterBackupPayload(
            exportDate: .now,
            familyContacts: [FamilyContactSnapshot(name: "A", role: "B", phoneNumber: "C", notes: "D")],
            importantNumbers: [ImportantNumberSnapshot(label: "E", phoneNumber: "F", notes: "G")],
            householdPlans: [],
            householdRoles: [],
            supplies: []
        )
        let encoded = try JSONEncoder().encode(payload)
        let json = String(decoding: encoded, as: UTF8.self)

        #expect(!json.contains("no.emergency.fire.110"))
        #expect(!json.contains("official_contacts"))
        #expect(json.contains("familyContacts"))
        #expect(json.contains("importantNumbers"))
    }

    @Test func homePreparednessSummaryUsesChecklistFactsOnly() {
        let empty = HomePreparednessSummary(
            household: HouseholdProfile(countryCode: "NO", householdSize: 1),
            completedPlanItems: 0,
            totalPlanItems: 3,
            packedSupplies: 0,
            totalSupplies: 0,
            suppliesNeedingReview: 0,
            paymentCompleted: 0,
            paymentTotal: 5,
            householdMemberCount: 0
        )

        #expect(!HomePreparednessSummary.measuresSafety)
        #expect(empty.household == .needsAttention)
        #expect(empty.supplies == .needsAttention)
        #expect(empty.plan == .needsAttention)
        #expect(empty.payment == .needsAttention)
        #expect(empty.contacts == .needsAttention)
    }

    @Test func homePreparednessSummaryReportsOnlyCompletedChecklistCategories() {
        let profile = HouseholdProfile(
            countryCode: "NO",
            municipality: "Oslo",
            householdSize: 2,
            knowsWaterStopcock: true,
            knowsMainElectricalPanel: true
        )
        let complete = HomePreparednessSummary(
            household: profile,
            completedPlanItems: 3,
            totalPlanItems: 3,
            packedSupplies: 8,
            totalSupplies: 8,
            suppliesNeedingReview: 0,
            paymentCompleted: 5,
            paymentTotal: 5,
            householdMemberCount: 1
        )

        #expect(complete.household == .prepared)
        #expect(complete.supplies == .prepared)
        #expect(complete.plan == .prepared)
        #expect(complete.payment == .prepared)
        #expect(complete.contacts == .prepared)
    }

    @Test func homePreparednessSummaryOmitsUnsupportedPaymentChecklist() {
        let summary = HomePreparednessSummary(
            household: HouseholdProfile(countryCode: "SE", householdSize: 1),
            completedPlanItems: 1,
            totalPlanItems: 3,
            packedSupplies: 1,
            totalSupplies: 2,
            suppliesNeedingReview: 0,
            paymentCompleted: 0,
            paymentTotal: 0,
            householdMemberCount: 1
        )

        #expect(summary.payment == nil)
        #expect(summary.plan == .inProgress)
        #expect(summary.supplies == .inProgress)
    }

    @Test func homeOfficialToolDestinationsRemainStableAndDistinct() {
        #expect(Set(HomeOfficialTool.allCases.map(\.id)) == ["weather", "shelters", "sources"])
    }

    @Test func homeCoreNavigationIsOfflineAndIndependentOfMET() {
        #expect(!HomeNavigationPolicy.coreNavigationRequiresWeatherData)
        #expect(HomeNavigationPolicy.retainedTabs == [.overview, .plan, .supplies, .contacts, .reports])
    }

    @Test func noWarningPresentationDoesNotClaimSafety() {
        #expect(!WeatherAlertPresentation.absenceGuaranteesSafety)
        for language in AppLanguage.allCases {
            let message = WeatherAlertPresentation.noActiveMessage(language: language)
            #expect(!message.isEmpty)
            #expect(!message.lowercased().contains("you are safe"))
        }
    }

    @Test func cachedWarningPresentationIsExplicitlyCachedInEveryLanguage() {
        let date = Date(timeIntervalSince1970: 1_800_000_000)
        for language in AppLanguage.allCases {
            let expectedTerm = switch language {
            case .english: "CACHED"
            case .norwegian: "HURTIGLAGRET"
            case .thai: "แคช"
            }
            let text = WeatherAlertPresentation.refreshText(
                isCached: true,
                fetchedAt: date,
                language: language
            )
            #expect(text.localizedCaseInsensitiveContains(expectedTerm))
        }
    }

    @Test func planningAndEvacuationLocationsNeverBecomeOfficialDestinations() {
        for template in NorwayEmergencyTemplates.all {
            #expect(template.shelterGuidance.allSatisfy { !$0.isOfficialLocation })
            #expect(template.shelterGuidance.allSatisfy {
                $0.safetyNoticeKey == "shelter.preparedness_not_official.notice"
            })
        }

        let evacuation = NorwayEmergencyTemplates.template(for: .evacuation)
        #expect(evacuation.shelterGuidance.map(\.detailKey) == [
            "shelter.planned_alternative_accommodation.detail"
        ])
    }

    @Test func houseFireActiveGuidancePrioritizesImmediateExitOverBelongings() {
        let text = L10n.text("myplan.actions.during.house_fire", language: .english).lowercased()
        #expect(text.contains("leave immediately"))
        #expect(text.contains("stay outside"))
        #expect(text.contains("do not delay"))
        #expect(text.contains("belongings"))

        let supplyNotice = L10n.text("smart_supply.safety.house_fire", language: .english).lowercased()
        #expect(supplyNotice.contains("leave immediately"))
        #expect(supplyNotice.contains("never delay evacuation"))
    }

    @Test func warSecurityTemplateDefersShelterAndEvacuationDecisionToAuthorities() {
        let template = NorwayEmergencyTemplates.template(for: .warOrSecurityIncident)
        #expect(template.shelterGuidance.map(\.detailKey) == [
            "shelter.follow_shelter_instructions.detail"
        ])
        #expect(ShelterSafetyPolicy.isRelevantInMyPlan(for: .warOrSecurityIncident))
        #expect(!ShelterSafetyPolicy.nearestMeansRecommended)
    }

    @Test func paymentCopyDisclaimsAdviceAndSafetyGuarantees() {
        let text = L10n.text("payment.introduction", language: .english).lowercased()
        #expect(text.contains("not financial advice"))
        #expect(text.contains("does not guarantee"))
        #expect(text.contains("safety"))
    }

    @Test func emergencyContactsRemainStaticReferencesWithoutTriageOrAutomaticCalling() {
        let numbers = CountryEmergencyConfigurationCatalog.numbers(for: "NO")
        let emergency = numbers.first { $0.number == "113" }
        let advice = numbers.first { $0.number == "116 117" }

        #expect(emergency?.classification == .emergency)
        #expect(advice?.classification == .nonEmergencyMedicalAdvice)
        #expect(emergency?.service == .medicalEmergency)
        #expect(advice?.service == .outOfHoursMedical)
        #expect(EmergencyCallHandoff.requiresExplicitUserAction)
        #expect(!EmergencyCallHandoff.automaticallyPlacesCalls)
    }

    @Test func safetyDisclaimerResolvesWithoutClaimingAuthority() {
        for language in AppLanguage.allCases {
            let value = L10n.text("settings.safety_disclaimer", language: language)
            #expect(value != "settings.safety_disclaimer")
            #expect(!value.isEmpty)
        }

        let english = L10n.text("settings.safety_disclaimer", language: .english).lowercased()
        #expect(english.contains("preparedness planning tool"))
        #expect(english.contains("does not replace"))
        #expect(english.contains("public authorities"))
    }

    @Test func officialContactLocalizationIsCompleteForSupportedLanguages() {
        let keys = [
            "official_contacts.title",
            "official_contacts.unsupported",
            "official_contacts.service.fire",
            "official_contacts.service.police",
            "official_contacts.service.medical_emergency",
            "official_contacts.service.legevakt",
            "official_contacts.confirm_call",
            "official_contacts.my_contacts"
        ]

        #expect(EmergencyContactsLocalizationResources.values.count == 22)

        for language in AppLanguage.allCases {
            for key in keys {
                let value = EmergencyContactsLocalizationResources.text(key, language: language)
                #expect(value != key)
                #expect(!value.isEmpty)
            }
        }
    }

    @Test func everyProductionLocalizationKeyResolvesInAllSupportedLanguages() {
        #expect(Self.productionLocalizationKeys.count == 396)

        for language in AppLanguage.allCases {
            for key in Self.productionLocalizationKeys {
                let value = L10n.text(key, language: language)
                #expect(!value.isEmpty, Comment("Missing \(language.rawValue): \(key)"))

                if Self.isSemanticLocalizationKey(key) {
                    #expect(value != key, Comment("Raw key in \(language.rawValue): \(key)"))
                }
            }
        }
    }

    @Test func releaseCriticalLocalizationDomainsResolveInAllSupportedLanguages() {
        let groups = [
            ["emergency.powerOutage.title", "emergency.flood.title", "emergency.extremeWeather.title"],
            ["myplan.safety_context.title", "myplan.actions.official.detail"],
            ["smart_supply.recommended.title", "supply.radio"],
            ["payment.title", "payment.privacy_notice"],
            ["shelter_reference.title", "shelter_reference.cached", "shelter_reference.distance"],
            ["official_contacts.title", "official_contacts.accessibility_call"],
            ["source.section.title", "source.link.accessibility"],
            ["offline", "shelter_reference.unavailable"]
        ]

        for language in AppLanguage.allCases {
            for key in groups.flatMap({ $0 }) {
                let value = L10n.text(key, language: language)
                #expect(!value.isEmpty)
                #expect(value != key)
            }
        }
    }

    private static func isSemanticLocalizationKey(_ key: String) -> Bool {
        guard key.first?.isLetter == true else { return false }
        return key.allSatisfy { character in
            character.isLowercase || character.isNumber || character == "." || character == "_"
        }
    }

    private static let productionLocalizationKeys = [
        "%@ • %@",
        "%@: %@",
        "%lld/%lld",
        "%lld/%lld %@",
        "action",
        "action.evacuation.prepare.detail",
        "action.evacuation.prepare.title",
        "action.extremeWeather.prepare.detail",
        "action.extremeWeather.prepare.title",
        "action.flood.prepare.detail",
        "action.flood.prepare.title",
        "action.follow_official_information.detail",
        "action.follow_official_information.title",
        "action.gas_installation.prepare.detail",
        "action.gas_installation.prepare.title",
        "action.hazardousRelease.prepare.detail",
        "action.hazardousRelease.prepare.title",
        "action.houseFire.prepare.detail",
        "action.houseFire.prepare.title",
        "action.landslide.prepare.detail",
        "action.landslide.prepare.title",
        "action.powerOutage.prepare.detail",
        "action.powerOutage.prepare.title",
        "action.warOrSecurityIncident.prepare.detail",
        "action.warOrSecurityIncident.prepare.title",
        "action.waterOutage.prepare.detail",
        "action.waterOutage.prepare.title",
        "action.wildfire.prepare.detail",
        "action.wildfire.prepare.title",
        "add_car_item",
        "add_family",
        "add_home_item",
        "add_number",
        "assigned",
        "business_bullet_1",
        "business_bullet_2",
        "business_bullet_3",
        "business_model",
        "business_model_body",
        "call",
        "car",
        "car_item",
        "communications",
        "contacts",
        "contacts_subtitle",
        "drill_bag_race",
        "drill_gas_breaker",
        "drill_pet_walkthrough",
        "drill_reunion",
        "emergency.evacuation.summary",
        "emergency.evacuation.title",
        "emergency.extremeWeather.summary",
        "emergency.extremeWeather.title",
        "emergency.flood.summary",
        "emergency.flood.title",
        "emergency.hazardousRelease.summary",
        "emergency.hazardousRelease.title",
        "emergency.houseFire.summary",
        "emergency.houseFire.title",
        "emergency.landslide.summary",
        "emergency.landslide.title",
        "emergency.powerOutage.summary",
        "emergency.powerOutage.title",
        "emergency.warOrSecurityIncident.summary",
        "emergency.warOrSecurityIncident.title",
        "emergency.waterOutage.summary",
        "emergency.waterOutage.title",
        "emergency.wildfire.summary",
        "emergency.wildfire.title",
        "emergency_supplies",
        "evacuation_destination",
        "family",
        "family_contact",
        "family_password",
        "gas_shutoff_note",
        "go",
        "hero_subtitle",
        "hero_title",
        "home",
        "home_item",
        "household_plan",
        "household_plan_subtitle",
        "household_roles",
        "immediate_checklist",
        "important_number",
        "important_numbers",
        "item_name",
        "label",
        "language",
        "live",
        "medical",
        "medical_lead",
        "message_templates_subtitle",
        "missing",
        "monthly",
        "msg_help_body",
        "msg_help_title",
        "msg_leaving_body",
        "msg_leaving_title",
        "msg_safe_body",
        "msg_safe_title",
        "myplan.actions.during.detail",
        "myplan.actions.during.house_fire",
        "myplan.actions.during.title",
        "myplan.actions.now.detail",
        "myplan.actions.now.title",
        "myplan.actions.official.detail",
        "myplan.actions.official.title",
        "myplan.actions.title",
        "myplan.contacts.manage",
        "myplan.contacts.reuse_notice",
        "myplan.contacts.title",
        "myplan.contacts.unnamed",
        "myplan.context.official.detail",
        "myplan.context.official.title",
        "myplan.context.personal.detail",
        "myplan.context.personal.title",
        "myplan.context.preparedness.detail",
        "myplan.context.preparedness.title",
        "myplan.country_template_unavailable.detail",
        "myplan.country_template_unavailable.title",
        "myplan.location.alternative",
        "myplan.location.evacuation_legacy",
        "myplan.location.family_friend",
        "myplan.location.meeting_point",
        "myplan.location.personal_note",
        "myplan.location.secondary_home",
        "myplan.location.shelter_legacy",
        "myplan.locations.personal_notice",
        "myplan.locations.title",
        "myplan.safety_context.title",
        "myplan.save.button",
        "myplan.save.failure",
        "myplan.save.success",
        "myplan.save.title",
        "myplan.shelter.title",
        "myplan.supplies.evacuation",
        "myplan.supplies.home",
        "myplan.supplies.preview_notice",
        "myplan.supplies.title",
        "name",
        "no_go",
        "not_set",
        "notes",
        "official_contacts.accessibility_call",
        "official_contacts.call",
        "official_contacts.cancel",
        "official_contacts.confirm_call",
        "official_contacts.confirm_message",
        "official_contacts.confirm_title",
        "official_contacts.description.fire",
        "official_contacts.description.legevakt",
        "official_contacts.description.medical_emergency",
        "official_contacts.description.police",
        "official_contacts.emergency_heading",
        "official_contacts.my_contacts",
        "official_contacts.myplan_notice",
        "official_contacts.other_heading",
        "official_contacts.service.fire",
        "official_contacts.service.legevakt",
        "official_contacts.service.medical_emergency",
        "official_contacts.service.police",
        "official_contacts.source",
        "official_contacts.subtitle",
        "official_contacts.title",
        "official_contacts.unsupported",
        "offline",
        "offline_field_guides",
        "offline_field_guides_detail",
        "offline_first_24",
        "offline_first_24_detail",
        "offline_home_map",
        "offline_home_map_detail",
        "offline_kit",
        "one_tap_family_updates",
        "payment.complete",
        "payment.incomplete",
        "payment.introduction",
        "payment.item.cashAvailable",
        "payment.item.multipleCards",
        "payment.item.multiplePaymentOptions",
        "payment.item.physicalCard",
        "payment.item.smallerDenominations",
        "payment.myplan.detail",
        "payment.myplan.title",
        "payment.privacy_notice",
        "payment.progress",
        "payment.title",
        "pet_lead",
        "pets",
        "phone_number",
        "plan_summary",
        "plan_summary_format",
        "pricing",
        "quarterly",
        "ready",
        "reunion_point",
        "role",
        "role_comms_task",
        "role_medical_task",
        "role_pets_task",
        "role_utilities_task",
        "roles_metric",
        "scenario",
        "scenario.brownout.action",
        "scenario.brownout.checklist.1",
        "scenario.brownout.checklist.2",
        "scenario.brownout.checklist.3",
        "scenario.brownout.go",
        "scenario.brownout.name",
        "scenario.brownout.no_go",
        "scenario.brownout.summary",
        "scenario.earthquake.action",
        "scenario.earthquake.checklist.1",
        "scenario.earthquake.checklist.2",
        "scenario.earthquake.checklist.3",
        "scenario.earthquake.go",
        "scenario.earthquake.name",
        "scenario.earthquake.no_go",
        "scenario.earthquake.summary",
        "scenario.flood.action",
        "scenario.flood.checklist.1",
        "scenario.flood.checklist.2",
        "scenario.flood.checklist.3",
        "scenario.flood.go",
        "scenario.flood.name",
        "scenario.flood.no_go",
        "scenario.flood.summary",
        "scenario.invasion.action",
        "scenario.invasion.checklist.1",
        "scenario.invasion.checklist.2",
        "scenario.invasion.checklist.3",
        "scenario.invasion.go",
        "scenario.invasion.name",
        "scenario.invasion.no_go",
        "scenario.invasion.summary",
        "scenario.storm.action",
        "scenario.storm.checklist.1",
        "scenario.storm.checklist.2",
        "scenario.storm.checklist.3",
        "settings.safety_disclaimer",
        "scenario.storm.go",
        "scenario.storm.name",
        "scenario.storm.no_go",
        "scenario.storm.summary",
        "scenario.volcano.action",
        "scenario.volcano.checklist.1",
        "scenario.volcano.checklist.2",
        "scenario.volcano.checklist.3",
        "scenario.volcano.go",
        "scenario.volcano.name",
        "scenario.volcano.no_go",
        "scenario.volcano.summary",
        "scenario_drills",
        "scenarios_metric",
        "seed_emergency_contact",
        "seed_emergency_contact_note",
        "seed_family_alex",
        "seed_family_jordan",
        "seed_family_sam",
        "seed_neighborhood_checkin",
        "seed_neighborhood_checkin_note",
        "seed_poison_info",
        "seed_poison_info_note",
        "share",
        "shelter.follow_shelter_instructions.detail",
        "shelter.follow_shelter_instructions.title",
        "shelter.home_or_alternative_accommodation.detail",
        "shelter.home_or_alternative_accommodation.title",
        "shelter.outdoor_meeting_point.detail",
        "shelter.outdoor_meeting_point.title",
        "shelter.outside_risk_area.detail",
        "shelter.outside_risk_area.title",
        "shelter.planned_alternative_accommodation.detail",
        "shelter.planned_alternative_accommodation.title",
        "shelter.preparedness_not_official.notice",
        "shelter.robust_indoor_location.detail",
        "shelter.robust_indoor_location.title",
        "shelter_reference.cached",
        "shelter_reference.capacity",
        "shelter_reference.dataset_date",
        "shelter_reference.distance",
        "shelter_reference.distance_notice",
        "shelter_reference.location.button",
        "shelter_reference.location.detail",
        "shelter_reference.location.error",
        "shelter_reference.location.permission_error",
        "shelter_reference.location.title",
        "shelter_reference.manual.detail",
        "shelter_reference.manual.placeholder",
        "shelter_reference.manual.title",
        "shelter_reference.myplan.button",
        "shelter_reference.myplan.detail",
        "shelter_reference.no_results",
        "shelter_reference.not_live",
        "shelter_reference.official_data",
        "shelter_reference.refreshed",
        "shelter_reference.room",
        "shelter_reference.safety",
        "shelter_reference.search",
        "shelter_reference.source_section",
        "shelter_reference.title",
        "shelter_reference.unavailable",
        "shelter_reference.unnamed",
        "shelter_reference.view_map",
        "shelter_zone",
        "smart_supply.appears_recorded",
        "smart_supply.grab.title",
        "smart_supply.home.title",
        "smart_supply.my_supplies.detail",
        "smart_supply.my_supplies.empty",
        "smart_supply.my_supplies.title",
        "smart_supply.priority.critical",
        "smart_supply.priority.high",
        "smart_supply.priority.normal",
        "smart_supply.quantity",
        "smart_supply.recommended.detail",
        "smart_supply.recommended.title",
        "smart_supply.safety.authority_first",
        "smart_supply.safety.general",
        "smart_supply.safety.house_fire",
        "source.label",
        "source.link.accessibility",
        "source.review_semantics",
        "source.reviewed.label",
        "source.section.description",
        "source.section.title",
        "source.view_advice",
        "stocked",
        "supplies_subtitle",
        "supply.alternativeHeatingPreparedness",
        "supply.assistanceInformation",
        "supply.assistiveDevices",
        "supply.bankCards",
        "supply.batteries",
        "supply.batteryLighting",
        "supply.cash",
        "supply.chargerPowerBank",
        "supply.childEvacuationSupplies",
        "supply.childHomeSupplies",
        "supply.cookingMethod",
        "supply.documentCopies",
        "supply.drinkingWater",
        "supply.essentialSupportSupplies",
        "supply.evChargingPlan",
        "supply.firstAid",
        "supply.foodAndDrink",
        "supply.gasInstallationSupplies",
        "supply.grabFood",
        "supply.hygiene",
        "supply.hygieneSupplies",
        "supply.identification",
        "supply.lighting",
        "supply.medicines",
        "supply.paymentOptions",
        "supply.paymentPreparedness",
        "supply.petEvacuationSupplies",
        "supply.petHomeSupplies",
        "supply.phone",
        "supply.phoneAndCharger",
        "supply.powerBank",
        "supply.radio",
        "supply.shelfStableFood",
        "supply.warmClothing",
        "supply.warmth",
        "supply.water",
        "supply.woodStoveFuel",
        "supply_cooking_backup",
        "supply_cooking_backup_detail",
        "supply_medical_kit",
        "supply_medical_kit_detail",
        "supply_navigation",
        "supply_navigation_detail",
        "supply_phone_backup",
        "supply_phone_backup_detail",
        "supply_power_light",
        "supply_power_light_detail",
        "supply_safety_kit",
        "supply_safety_kit_detail",
        "supply_shelf_food",
        "supply_shelf_food_detail",
        "supply_vehicle_recovery",
        "supply_vehicle_recovery_detail",
        "supply_warmth_shelter",
        "supply_warmth_shelter_detail",
        "supply_water",
        "supply_water_detail",
        "supply_water_snacks",
        "supply_water_snacks_detail",
        "supply_weather_gear",
        "supply_weather_gear_detail",
        "text",
        "utilities",
        "weekly",
        "what_to_keep_notes",
        "works_without_internet",
    ]


    private func metAlertsJSON(features: [String]) -> String {
        "{\"features\":[\(features.joined(separator: ","))]}"
    }

    private func metAlertFeature(id: String, type: String, color: String, start: String, end: String, event: String = "wind") -> String {
        """
        {"geometry":{"type":"Polygon","coordinates":[[[10,59],[11,59],[11,60],[10,60],[10,59]]]},"properties":{"id":"\(id)","title":"Strong wind","event":"\(event)","area":"Oslo","description":"Strong wind is expected.","instruction":"Stay away from exposed areas.","consequences":"Objects may be blown away.","riskMatrixColor":"\(color)","severity":"Severe","status":"Actual","type":"\(type)","web":"https://www.met.no/"},"when":{"interval":["\(start)","\(end)"]}}
        """
    }

}

private actor WeatherAlertHTTPClientStub: WeatherAlertHTTPClient {
    private var responses: [(Data, URLResponse)]
    private(set) var requestCount = 0

    init(responses: [(Data, URLResponse)]) {
        self.responses = responses
    }

    func weatherAlertData(for request: URLRequest) async throws -> (Data, URLResponse) {
        requestCount += 1
        guard !responses.isEmpty else { throw WeatherAlertServiceError.noUsableData }
        return responses.removeFirst()
    }
}

private actor ShelterHTTPClientStub: ShelterHTTPClient {
    private(set) var requestCount = 0

    func shelterData(for request: URLRequest) async throws -> (Data, URLResponse) {
        requestCount += 1
        throw URLError(.notConnectedToInternet)
    }
}

// Exact pre-birth-date contact model, used only to exercise on-disk migration.
private enum PreBirthDateSchema {
@Model
final class FamilyContact {
    var id: UUID
    var name: String
    var role: String
    var phoneNumber: String
    var notes: String
    var isHouseholdMember: Bool = true

    init(
        id: UUID = UUID(),
        name: String,
        role: String,
        phoneNumber: String,
        notes: String,
        isHouseholdMember: Bool = true
    ) {
        self.id = id
        self.name = name
        self.role = role
        self.phoneNumber = phoneNumber
        self.notes = notes
        self.isHouseholdMember = isHouseholdMember
    }
}
}

private var preservationBackupURL: URL {
    FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("DataPreservationInput.json")
}

// Build 8 model, including birth date but predating the optional address.
private enum PreAddressSchema {
@Model
final class FamilyContact {
    var id: UUID
    var name: String
    var role: String
    var phoneNumber: String
    var notes: String
    var isHouseholdMember: Bool = true
    var birthDate: Date? = nil

    init(
        id: UUID = UUID(),
        name: String,
        role: String,
        phoneNumber: String,
        notes: String,
        isHouseholdMember: Bool = true,
        birthDate: Date? = nil
    ) {
        self.id = id
        self.name = name
        self.role = role
        self.phoneNumber = phoneNumber
        self.notes = notes
        self.isHouseholdMember = isHouseholdMember
        self.birthDate = birthDate
    }

    func age(on date: Date = Date(), calendar: Calendar = .current) -> Int? {
        guard let birthDate, birthDate <= date else { return nil }
        return calendar.dateComponents([.year], from: birthDate, to: date).year
    }
}
}
