import Foundation
import PDFKit
import Testing
import UIKit
@testable import Disaster_Ready

@MainActor
struct ReportPortraitTests {
    private func picture() throws -> Data {
        let image = UIGraphicsImageRenderer(size: CGSize(width: 240, height: 320)).image { context in
            UIColor.white.setFill(); context.fill(CGRect(x: 0, y: 0, width: 240, height: 320))
            UIColor(red: 0.1, green: 0.3, blue: 0.65, alpha: 1).setFill()
            UIBezierPath(ovalIn: CGRect(x: 70, y: 35, width: 100, height: 100)).fill()
            UIBezierPath(roundedRect: CGRect(x: 35, y: 160, width: 170, height: 130), cornerRadius: 50).fill()
        }
        return try PhotoImportSupport.portrait(try #require(image.pngData()))
    }
    private func report(_ contacts: [FamilyContact], kind: PreparednessReportKind = .household, personal: Bool = true, language: AppLanguage = .norwegian) -> PreparednessReportContent {
        PreparednessReportBuilder.content(kind: kind, emergency: .extremeWeather, household: .defaultProfile(locale: Locale(identifier: "nb_NO"), householdSize: 3), plan: nil, contacts: contacts, roles: [], supplies: [], documents: [], includePersonal: personal, language: language)
    }
    @Test func portraitsStayWithTheirMemberAndAreOmittedWhenPersonalDetailsAreOff() throws {
        let a = FamilyContact(name: "Fiktiv person A", role: "Familie", phoneNumber: "11122233", notes: "Fiktive opplysninger", photoData: try picture())
        let external = FamilyContact(name: "Fiktiv ekstern", role: "Venn", phoneNumber: "44455566", notes: "", isHouseholdMember: false, photoData: try picture())
        let b = FamilyContact(name: "Fiktiv person uten bilde", role: "Familie", phoneNumber: "77788899", notes: "")
        for kind in [PreparednessReportKind.household, .internalContacts, .familyPlan] {
            let visible = report([external, b, a], kind: kind)
            let photoSection = try #require(visible.sections.first { !$0.portraits.isEmpty })
            #expect(photoSection.portraits.count == 1)
            #expect(photoSection.lines[1].contains(a.name))
            #expect(photoSection.portraits[1] == a.photoData)
            let hidden = report([external, b, a], kind: kind, personal: false)
            #expect(hidden.sections.allSatisfy { $0.portraits.isEmpty })
            #expect(!hidden.sections.flatMap(\.lines).joined().contains(a.name))
        }
        #expect(report([external], kind: .externalContacts).sections.allSatisfy { $0.portraits.isEmpty })
        let directory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("Reports-QA")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let second = FamilyContact(name: "Fiktiv person B", role: "Familie", phoneNumber: "12345678", notes: "Et bilde følger denne personen.", address: "Fiktiv gate 12, et langt adressenavn for kontroll av linjeskift", photoData: try picture())
        for language in [AppLanguage.english, .norwegian, .thai] {
            let data = try PreparednessReportPDF.render(report([a, second, b], language: language))
            let pdf = try #require(PDFDocument(data: data))
            #expect(pdf.string?.contains(a.name) == true)
            try data.write(to: directory.appendingPathComponent("household-portraits-" + language.rawValue + ".pdf"))
        }
        let hidden = try PreparednessReportPDF.render(report([a, second, b], personal: false))
        try hidden.write(to: directory.appendingPathComponent("household-portraits-redacted.pdf"))
        a.notes = String(repeating: "Lang merknad med flere opplysninger som skal fortsette over sideskift. ", count: 90)
        let long = try PreparednessReportPDF.render(report([a, second, b]))
        #expect(try #require(PDFDocument(data: long)).pageCount > 1)
        try long.write(to: directory.appendingPathComponent("household-portraits-long.pdf"))
    }
}
