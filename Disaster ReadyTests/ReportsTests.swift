import Foundation
import PDFKit
import Testing
import UIKit

@testable import Disaster_Ready

@MainActor
struct ReportsTests {
    private let profile = HouseholdProfile(countryCode: "NO", householdSize: 2)
    private func content(
        _ kind: PreparednessReportKind, personal: Bool = false, contacts: [FamilyContact] = [],
        supplies: [SupplyItem] = [], household: HouseholdProfile? = nil
    ) -> PreparednessReportContent {
        PreparednessReportBuilder.content(
            kind: kind, emergency: .extremeWeather, household: household ?? profile, plan: nil, contacts: contacts,
            roles: [], supplies: supplies, documents: [], includePersonal: personal, language: .norwegian)
    }
    private func text(_ report: PreparednessReportContent) -> String {
        report.sections.flatMap { [$0.title] + $0.lines }.joined(separator: "\n")
    }
    private func pdf(_ title: String = "Testkopi") throws -> Data {
        try PreparednessReportPDF.render(
            .init(
                title: title, scenario: "Kun testdata",
                sections: [.init(title: "Dokument", lines: ["Dette er en fiktiv dokumentkopi."])], footer: "Test"))
    }
    private func library() throws -> (ProtectedDocumentLibrary, URL) {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        return (ProtectedDocumentLibrary(directory: directory, key: Data(repeating: 7, count: 32)), directory)
    }
    @Test func personalInformationRequiresExplicitChoiceAndContactListsStaySeparate() {
        let inside = FamilyContact(
            name: "InternTestPerson", role: "Familie", phoneNumber: "11122233", notes: "Privat merknad",
            isHouseholdMember: true)
        let outside = FamilyContact(
            name: "EksternTestPerson", role: "Venn", phoneNumber: "44455566", notes: "Privat ekstern",
            isHouseholdMember: false, address: "Testveien 9")
        let contacts = [inside, outside]
        for kind in [PreparednessReportKind.household, .internalContacts, .externalContacts] {
            let redacted = text(content(kind, contacts: contacts))
            #expect(!redacted.contains("TestPerson"))
            #expect(!redacted.contains("11122233"))
            #expect(!redacted.contains("Testveien"))
        }
        let internalText = text(content(.internalContacts, personal: true, contacts: contacts))
        #expect(internalText.contains(inside.name))
        #expect(!internalText.contains(outside.name))
        let externalText = text(content(.externalContacts, personal: true, contacts: contacts))
        #expect(externalText.contains(outside.name))
        #expect(externalText.contains("Testveien 9"))
        #expect(!externalText.contains(inside.name))
        #expect(inside.name == "InternTestPerson")
    }
    @Test func suppliesAreNotReadyUntilCheckedAndEssentialItemsComeFirst() {
        let recommendation = SupplyPrioritizer.recommendations(for: .extremeWeather, household: profile).home[0]
        let name = recommendation.localizedName(in: .norwegian)
        let supply = SupplyItem(
            name: name, detail: "", isPacked: false, storageLocation: SupplyLocation.home.rawValue, quantity: "9")
        let report = content(.homeSupplies, supplies: [supply])
        #expect(report.sections.first?.emphasis == .essential)
        #expect(text(report).contains(name + " - ikke bekreftet"))
        supply.isPacked = true
        #expect(text(content(.homeSupplies, supplies: [supply])).contains(name + " - huket av som klart"))
    }
    @Test func assistancePointIsOptionalAndDirectionsUseOnlyRecordedAddress() throws {
        let legacy = try JSONDecoder().decode(
            HouseholdProfile.self, from: Data("{\"countryCode\":\"NO\",\"householdSize\":2}".utf8))
        #expect(legacy.publicAssistancePoint == nil)
        var point = PublicAssistancePoint()
        point.name = "Fiktivt mottak"
        point.address = "Testgate 1, Oslo"
        point.source = "Testkilde"
        point.foodReported = true
        var household = profile
        household.publicAssistancePoint = point
        let restored = try JSONDecoder().decode(HouseholdProfile.self, from: JSONEncoder().encode(household))
        #expect(restored == household)
        let url = try #require(point.mapsURL)
        let query = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems)
        #expect(query == [URLQueryItem(name: "daddr", value: point.address)])
        let full = text(content(.places, personal: true, household: household))
        #expect(full.contains("ingen") || full.contains("ikke en sanntidsstatus"))
        #expect(full.contains(point.name))
        #expect(full.contains("Vann: Ikke registrert"))
        #expect(!text(content(.places, household: household)).contains(point.name))
    }
    @Test func encryptedCopiesSurviveReopeningAndWrongKeyCannotOverwriteThem() throws {
        let (store, directory) = try library()
        defer { try? FileManager.default.removeItem(at: directory) }
        let data = try pdf()
        let record = try store.add(pdfData: data, title: "Hemmeligtittel")
        let encrypted = try Data(
            contentsOf: directory.appendingPathComponent(record.id.uuidString).appendingPathExtension("drcopy"))
        #expect(encrypted.range(of: Data("Hemmeligtittel".utf8)) == nil)
        #expect(encrypted.range(of: Data("%PDF".utf8)) == nil)
        let reopened = ProtectedDocumentLibrary(directory: directory, key: Data(repeating: 7, count: 32))
        try reopened.reload()
        #expect(reopened.records == [record])
        #expect(try reopened.pdfData(for: record.id) == data)
        let wrong = ProtectedDocumentLibrary(directory: directory, key: Data(repeating: 8, count: 32))
        #expect(throws: (any Error).self) { try wrong.add(pdfData: data, title: "Ny") }
        #expect(try store.pdfData(for: record.id) == data)
    }
    @Test func additiveRestorePreservesExistingAndRollsBackOnlyAddedCopies() throws {
        let (store, directory) = try library()
        defer { try? FileManager.default.removeItem(at: directory) }
        let original = try pdf()
        let record = try store.add(pdfData: original, title: "Original")
        let same = DocumentCopySnapshot(record: record, pdfData: original)
        #expect(try store.merge([same]).isEmpty)
        var conflict = same
        conflict.pdfData = try pdf("Annen kopi")
        let added = try store.merge([conflict])
        #expect(added.count == 1)
        #expect(store.records.count == 2)
        #expect(try store.pdfData(for: record.id) == original)
        store.rollbackAddedCopies(added)
        #expect(store.records == [record])
        #expect(try store.merge([]).isEmpty)
        #expect(store.records == [record])
        #expect(throws: (any Error).self) { try store.add(pdfData: Data("ikke PDF".utf8), title: "Ugyldig") }
        #expect(store.records == [record])
    }
    @Test func fileImportPreservesOriginalPDFAndConvertsAnImageToPrintablePDF() throws {
        let source = try pdf("Original fra fil")
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            .appendingPathExtension("pdf")
        defer { try? FileManager.default.removeItem(at: file) }
        try source.write(to: file)
        #expect(try DocumentPDFConverter.importData(Data(contentsOf: file)) == source)
        #expect(try Data(contentsOf: file) == source)
        let image = UIGraphicsImageRenderer(size: CGSize(width: 800, height: 1100)).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 800, height: 1100))
            ("TESTDOKUMENT" as NSString).draw(
                at: CGPoint(x: 80, y: 80),
                withAttributes: [.font: UIFont.systemFont(ofSize: 40), .foregroundColor: UIColor.black])
        }
        let input = try #require(image.pngData())
        let converted = try DocumentPDFConverter.importData(input)
        #expect(PDFDocument(data: converted)?.pageCount == 1)
        #expect(PDFDocument(data: converted)?.allowsPrinting == true)
        #expect(input == image.pngData())
    }

    @Test func backupSupportsLegacyAndExplicitDocumentCopies() throws {
        var payload = DisasterBackupPayload.empty
        payload.householdMemberCount = 2
        let without = try DisasterBackupPayload.decode(from: payload.encodedData())
        #expect(without.documentCopies == nil)
        try without.validateForImport()
        let data = try pdf()
        let snapshot = DocumentCopySnapshot(
            record: .init(id: UUID(), title: "Test", createdAt: Date(timeIntervalSince1970: 1000), pageCount: 1),
            pdfData: data)
        payload.documentCopies = [snapshot]
        try payload.validateForImport()
        #expect(try DisasterBackupPayload.decode(from: payload.encodedData()).documentCopies == [snapshot])
        payload.documentCopies = [snapshot, snapshot]
        #expect(throws: (any Error).self) { try payload.validateForImport() }
    }
    @Test func pdfPaginationAndExplicitAttachmentSelection() throws {
        let long = PreparednessReportContent(
            title: "Lang rapport – norsk og ไทย", scenario: "Test",
            sections: (0..<9).map { index in
                .init(
                    title: "Del \(index)",
                    lines: Array(
                        repeating:
                            "Norsk tekst med æ ø å. ข้อมูลสำหรับครอบครัว เตรียมความพร้อมอย่างปลอดภัย. Langt innhold som må brytes over flere linjer uten å bli klippet.",
                        count: 8))
            }, footer: "SLUTT PÅ RAPPORT")
        let data = try PreparednessReportPDF.render(long)
        let document = try #require(PDFDocument(data: data))
        #expect(document.pageCount > 3)
        #expect(document.string?.contains("SLUTT PÅ RAPPORT") == true)
        let attached = try PreparednessReportPDF.render(long, copies: [pdf()])
        #expect(PDFDocument(data: attached)?.pageCount == document.pageCount + 1)
        let output = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent(
            "Reports-QA")
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        try data.write(to: output.appendingPathComponent("long-report.pdf"))
        for kind in PreparednessReportKind.allCases {
            try PreparednessReportPDF.render(content(kind)).write(
                to: output.appendingPathComponent(kind.rawValue + ".pdf"))
        }
    }
}
