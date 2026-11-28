import SwiftUI

@MainActor
enum CombinedFamilyPlan {
    static func content(plans: [HouseholdPlan], household: HouseholdProfile, contacts: [FamilyContact], roles: [HouseholdRole], numbers: [ImportantNumber], includePersonal: Bool, includeFamilyCodes: Bool = false, language: AppLanguage) -> PreparednessReportContent {
        func t(_ en: String, _ nb: String, _ th: String) -> String { ReportText.pick(language, en, nb, th) }
        let unset = t("Not agreed yet", "Ikke avtalt ennå", "ยังไม่ได้ตกลง")
        func dateText(_ date: Date) -> String { date.formatted(Date.FormatStyle(date: .abbreviated, time: .omitted).locale(AppLanguage.locale(for: language))) }
        func value(_ raw: String?) -> String { guard let raw, !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return unset }; return raw }
        var sections: [PreparednessReportSection] = []
        let context = t("All scenarios in one household plan", "Alle scenarioer i én familieplan", "ทุกสถานการณ์ในแผนครอบครัวเดียว")
        let basic = PreparednessReportBuilder.content(kind: .household, emergency: .extremeWeather, household: household, plan: nil, contacts: contacts, roles: roles, supplies: [], documents: [], includePersonal: includePersonal, language: language)
        sections += basic.sections
        let internalContacts = PreparednessReportBuilder.content(kind: .internalContacts, emergency: .extremeWeather, household: household, plan: nil, contacts: contacts, roles: [], supplies: [], documents: [], includePersonal: includePersonal, language: language)
        let externalContacts = PreparednessReportBuilder.content(kind: .externalContacts, emergency: .extremeWeather, household: household, plan: nil, contacts: contacts, roles: [], supplies: [], importantNumbers: numbers, documents: [], includePersonal: includePersonal, language: language)
        // Household section already includes members and their contact details.
        if !contacts.contains(where: \.isHouseholdMember) { sections += internalContacts.sections }
        sections += externalContacts.sections
        if includePersonal {
            sections.append(.init(title: t("Shared contact and directions", "Felles kontakt og veibeskrivelse", "ผู้ติดต่อและเส้นทางร่วม"), lines: [
                "\(t("Preparedness buddy", "Beredskapsvenn", "เพื่อนช่วยเตรียมพร้อม")): \(value(household.preparednessBuddy))",
                "\(t("Municipal information point", "Kommunalt informasjonspunkt", "จุดข้อมูลเทศบาล")): \(value(household.municipalInformationPoint))",
                "\(t("Directions saved offline", "Veibeskrivelse uten nett", "เส้นทางออฟไลน์")): \(value(household.offlineDirections))"
            ]))
            if let point = household.publicAssistancePoint {
                sections.append(.init(title: t("Recorded public reception point", "Registrert offentlig mottak", "จุดช่วยเหลือที่บันทึกไว้"), lines: [value(point.name), value(point.address), value(point.phone), "\(t("Source", "Kilde", "แหล่งข้อมูล")): \(value(point.source))", "\(t("Checked on", "Kontrollert dato", "ตรวจสอบเมื่อ")): \(point.checkedAt.map(dateText) ?? unset)"]))
            }
        }
        func hasDetails(_ plan: HouseholdPlan) -> Bool {
            [plan.reunionPoint, plan.evacuationDestination, plan.shelterZone, plan.gasShutoffNote, plan.medicalLead, plan.petLead, plan.alternativeAccommodation ?? "", plan.familyFriendLocation ?? "", plan.secondaryHome ?? "", plan.safePlaceNote ?? "", plan.waterStopcockNote ?? "", plan.mainElectricalPanelNote ?? ""].contains { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        }
        let configured = plans.filter(hasDetails)
        let configuredTypes = Set(configured.compactMap { $0.scenarioIdentifier.flatMap(EmergencyType.init(rawValue:)) })
        let unspecified = EmergencyType.allCases.filter { !configuredTypes.contains($0) }
        if includePersonal {
            for plan in configured.sorted(by: { ($0.scenarioIdentifier ?? "") < ($1.scenarioIdentifier ?? "") }) {
                let scenario = plan.scenarioIdentifier.flatMap { EmergencyType(rawValue: $0)?.localizedName(in: language) }
                    ?? plan.scenarioIdentifier.flatMap { PreparednessScenario(rawValue: $0)?.localizedName(in: language) }
                    ?? EmergencyType.migrated(fromLegacyIdentifier: plan.scenarioIdentifier)?.localizedName(in: language)
                    ?? t("Other saved plan", "Annen lagret plan", "แผนอื่นที่บันทึกไว้")
                var lines = [
                    "\(t("Meeting place", "Møtested", "จุดนัดพบ")): \(value(plan.reunionPoint))",
                    "\(t("Evacuation destination", "Evakueringssted", "จุดหมายอพยพ")): \(value(plan.evacuationDestination))",
                    "\(t("Shelter / indoor place", "Oppholdssted / innendørs sted", "ที่พัก / สถานที่ในร่ม")): \(value(plan.shelterZone))"
                ]
                let extras: [(String, String?)] = [
                    (t("Alternative accommodation", "Alternativ overnatting", "ที่พักสำรอง"), plan.alternativeAccommodation),
                    (t("Family or friends", "Familie eller venner", "ครอบครัวหรือเพื่อน"), plan.familyFriendLocation),
                    (t("Secondary home", "Fritidsbolig", "บ้านสำรอง"), plan.secondaryHome),
                    (t("Place notes", "Notat om stedet", "บันทึกสถานที่"), plan.safePlaceNote),
                    (t("Medical responsibility", "Medisinsk ansvar", "ผู้รับผิดชอบด้านยา"), plan.medicalLead),
                    (t("Pet responsibility", "Ansvar for kjæledyr", "ผู้รับผิดชอบสัตว์เลี้ยง"), plan.petLead),
                    (t("Gas shutoff", "Stenging av gass", "ปิดแก๊ส"), plan.gasShutoffNote),
                    (t("Water stopcock", "Vannstoppekran", "วาล์วปิดน้ำ"), plan.waterStopcockNote),
                    (t("Electrical panel", "Sikringsskap", "ตู้ไฟฟ้า"), plan.mainElectricalPanelNote)
                ]
                for (label, raw) in extras { if let raw, !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { lines.append(label + ": " + raw) } }
                if includeFamilyCodes, !plan.familyPassword.isEmpty { lines.append(t("Family code", "Familiekode", "รหัสครอบครัว") + ": " + plan.familyPassword) }
                if let date = plan.lastReviewedAt { lines.append(t("Last reviewed", "Sist gjennomgått", "ทบทวนล่าสุด") + ": " + dateText(date)) }
                let legacy = plan.scenarioIdentifier.map { EmergencyType(rawValue: $0) == nil } ?? true
                sections.append(.init(title: scenario + (legacy ? t(" (earlier plan)", " (tidligere plan)", " (แผนเดิม)") : ""), lines: lines, keepTogether: true))
            }
        } else {
            sections.append(.init(title: t("Scenario meeting places", "Møtesteder per scenario", "จุดนัดพบตามสถานการณ์"), lines: [t("Enable personal details to include your meeting places, destinations and responsibilities in the shared PDF.", "Slå på personopplysninger for å ta med egne møtesteder, reisemål og ansvar i den delte PDF-en.", "เปิดข้อมูลส่วนบุคคลเพื่อรวมจุดนัดพบ จุดหมาย และหน้าที่ใน PDF ที่แชร์")]))
        }
        if !unspecified.isEmpty {
            sections.append(.init(title: t("Other scenarios - agree if relevant", "Øvrige scenarioer - avtal hvis aktuelt", "สถานการณ์อื่น - ตกลงเมื่อเกี่ยวข้อง"), lines: unspecified.map { $0.localizedName(in: language) }))
        }
        sections.append(.init(title: t("Keep the household informed", "Hold husstanden oppdatert", "แจ้งครัวเรือนให้ทราบ"), lines: [t("Agree on the same meeting places and alternatives. Give everyone the latest plan and a complete backup when details change. A PDF is a dated copy; reception points and routes must be confirmed against current official instructions.", "Avtal de samme møtestedene og alternativene. Gi alle siste plan og en komplett sikkerhetskopi når opplysninger endres. En PDF er en datert kopi; mottak og ruter må bekreftes mot gjeldende myndighetsinformasjon.", "ตกลงจุดนัดพบและทางเลือกเดียวกัน ให้ทุกคนได้รับแผนล่าสุดและข้อมูลสำรองฉบับสมบูรณ์เมื่อมีการเปลี่ยนแปลง PDF เป็นสำเนาตามวันที่ ต้องยืนยันจุดช่วยเหลือและเส้นทางกับคำแนะนำปัจจุบันของทางการ")]))
        return .init(title: t("Family preparedness plan", "Familiens beredskapsplan", "แผนเตรียมพร้อมของครอบครัว"), scenario: context + " · " + dateText(Date()), sections: sections.filter { !$0.lines.isEmpty }, footer: basic.footer)
    }
}

struct CombinedFamilyPlanSheet: View {
    @Environment(\.dismiss) private var dismiss
    let plans: [HouseholdPlan]
    let household: HouseholdProfile
    let contacts: [FamilyContact]
    let roles: [HouseholdRole]
    let numbers: [ImportantNumber]
    let language: AppLanguage
    @State private var includePersonal = false
    @State private var includeCodes = false
    @State private var preview: ReportPreviewData?
    @State private var failed = false
    private func t(_ en: String, _ nb: String, _ th: String) -> String { ReportText.pick(language, en, nb, th) }
    var body: some View {
        NavigationStack {
            List {
                let sections = CombinedFamilyPlan.content(plans: plans, household: household, contacts: contacts, roles: roles, numbers: numbers, includePersonal: true, language: language).sections
                Section {
                    Text(t("One list for the household: people, responsibilities, meeting places and alternatives for all saved scenarios.", "Én liste for husstanden: personer, ansvar, møtesteder og alternativer for alle lagrede scenarioer.", "รายการเดียวสำหรับครัวเรือน รวมผู้คน หน้าที่ จุดนัดพบ และทางเลือกทุกสถานการณ์ที่บันทึกไว้"))
                    Toggle(t("Include personal details and photos in PDF", "Ta med personopplysninger og bilder i PDF", "รวมข้อมูลส่วนบุคคลและรูปใน PDF"), isOn: $includePersonal).accessibilityIdentifier("combinedPlanPersonalDetails").tint(Color(red: 0.03, green: 0.30, blue: 0.65))
                    if includePersonal { Toggle(t("Include family codes", "Ta med familiekoder", "รวมรหัสครอบครัว"), isOn: $includeCodes) }
                    Text(t("The PDF may contain private information. Share it only with the intended household members.", "PDF-en kan inneholde private opplysninger. Del bare med de i husstanden som skal ha dem.", "PDF อาจมีข้อมูลส่วนตัว แชร์เฉพาะสมาชิกครัวเรือนที่ตั้งใจ")).font(.footnote).foregroundStyle(.secondary)
                    Button {
                        do {
                            let content = CombinedFamilyPlan.content(plans: plans, household: household, contacts: contacts, roles: roles, numbers: numbers, includePersonal: includePersonal, includeFamilyCodes: includePersonal && includeCodes, language: language)
                            preview = .init(data: try PreparednessReportPDF.render(content), title: content.title)
                        } catch { failed = true }
                    } label: { Label(t("Preview combined family plan", "Forhåndsvis samlet familieplan", "ดูตัวอย่างแผนครอบครัวรวม"), systemImage: "doc.text.magnifyingglass") }
                    .accessibilityIdentifier("combinedPlanPreview")
                }
                ForEach(sections.indices, id: \.self) { index in
                    let section = sections[index]
                    Section(section.title) { ForEach(Array(section.lines.enumerated()), id: \.offset) { _, line in Text(line) } }
                }
            }
            .navigationTitle(t("Family preparedness plan", "Familiens beredskapsplan", "แผนเตรียมพร้อมของครอบครัว")).navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(t("Done", "Ferdig", "เสร็จ")) { dismiss() } } }
            .sheet(item: $preview) { ReportPDFPreview(data: $0.data, title: $0.title, language: language) }
            .alert(t("Could not create PDF", "Kunne ikke lage PDF", "สร้าง PDF ไม่ได้"), isPresented: $failed) { Button("OK", role: .cancel) {} }
        }
    }
}
