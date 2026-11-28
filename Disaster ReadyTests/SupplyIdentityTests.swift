import Foundation
import Testing

@testable import Disaster_Ready

@MainActor
struct SupplyIdentityTests {
    @Test func preciseLegacyAndTranslatedNamesShareIdentity() {
        for language in AppLanguage.allCases {
            #expect(
                SupplyIdentity.matches(
                    L10n.text("supply_water", language: language), L10n.text("supply.water", language: .norwegian)))
            #expect(
                SupplyIdentity.matches(
                    L10n.text("supply_shelf_food", language: language),
                    L10n.text("supply.shelfStableFood", language: .norwegian)))
        }
        #expect(SupplyIdentity.matches("  VANN \n", "Drikkevann"))
        #expect(!SupplyIdentity.matches("Vann og snacks", "Drikkevann"))
        #expect(!SupplyIdentity.matches("Medisinsk utstyr", "Nødvendige medisiner"))
        #expect(!SupplyIdentity.matches("Strøm og lys", "Batterier"))
        #expect(!SupplyIdentity.matches("", ""))
    }
    @Test func availabilityStillRequiresCheckboxAndNeverChangesRecords() {
        let item = SupplyItem(
            name: "Vann", detail: "Bod", isPacked: false, storageLocation: SupplyLocation.home.rawValue,
            quantity: "40 liter")
        #expect(!SupplyOwnershipMatcher.isConfirmedAvailable(recommendationName: "Drikkevann", in: [item]))
        item.isPacked = true
        #expect(SupplyOwnershipMatcher.isConfirmedAvailable(recommendationName: "Drikkevann", in: [item]))
        #expect(item.name == "Vann" && item.detail == "Bod" && item.quantity == "40 liter")
    }
    @Test func groupingPreservesIDsQuantitiesNotesAndLocations() {
        let first = SupplyItem(
            name: "Vann", detail: "Bod", isPacked: true, storageLocation: SupplyLocation.home.rawValue,
            quantity: "40 liter")
        let second = SupplyItem(
            name: "Drikkevann", detail: "Kjøkken", isPacked: false, storageLocation: SupplyLocation.home.rawValue,
            quantity: "5 liter")
        let car = SupplyItem(
            name: "Drikkevann", detail: "Bil", isPacked: false, storageLocation: SupplyLocation.car.rawValue,
            quantity: "2 liter")
        let groups = SupplyIdentity.groups([first, second, car])
        #expect(groups.count == 2)
        #expect(groups[0].items.map(\.id) == [first.id, second.id])
        #expect(groups[1].items.map(\.id) == [car.id])
        #expect(first.quantity == "40 liter" && first.detail == "Bod" && first.isPacked)
        #expect(second.quantity == "5 liter" && second.detail == "Kjøkken" && !second.isPacked)
    }
    @Test func homeWaterDoesNotConfirmEvacuationWater() {
        let plan = SupplyPrioritizer.recommendations(for: .evacuation, household: HouseholdProfile(countryCode: "NO", householdSize: 2))
        let water = plan.grab.first { $0.id == "drinkingWater" }!
        let home = SupplyItem(name: "Vann", detail: "Bod", isPacked: true, storageLocation: SupplyLocation.home.rawValue)
        #expect(!SupplyOwnershipMatcher.isConfirmedAvailable(recommendation: water, in: [home], language: .norwegian))
        let bag = SupplyItem(name: "Vann", detail: "Ta-med", isPacked: true, storageLocation: SupplyLocation.car.rawValue)
        #expect(SupplyOwnershipMatcher.isConfirmedAvailable(recommendation: water, in: [home, bag], language: .norwegian))
    }

    @Test func editingAnItemNameKeepsItsViewIdentity() {
        let item = SupplyItem(name: "Egen vare", detail: "Behold", isPacked: false, storageLocation: SupplyLocation.home.rawValue)
        let before = SupplyIdentity.groups([item])[0].id
        item.name = "Egen vare med nytt navn"
        #expect(SupplyIdentity.groups([item])[0].id == before)
    }

    @Test func reportsListLegacyWaterOnceAndKeepAllQuantities() throws {
        let supplies = [
            SupplyItem(
                name: "Vann", detail: "", isPacked: true, storageLocation: SupplyLocation.home.rawValue,
                quantity: "40 liter"),
            SupplyItem(
                name: "Drikkevann", detail: "", isPacked: false, storageLocation: SupplyLocation.home.rawValue,
                quantity: "5 liter"),
        ]
        let report = PreparednessReportBuilder.content(
            kind: .homeSupplies, emergency: .extremeWeather,
            household: HouseholdProfile(countryCode: "NO", householdSize: 2), plan: nil, contacts: [], roles: [],
            supplies: supplies, documents: [], includePersonal: false, language: .norwegian)
        let lines = report.sections.flatMap(\.lines)
        #expect(lines.filter { $0.hasPrefix("Drikkevann -") }.count == 1)
        #expect(!lines.contains { $0.hasPrefix("Vann -") })
        #expect(lines.joined().contains("40 liter") && lines.joined().contains("5 liter"))
        let directory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Reports-QA")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try PreparednessReportPDF.render(report).write(to: directory.appendingPathComponent("dedup-water.pdf"))
    }
}
