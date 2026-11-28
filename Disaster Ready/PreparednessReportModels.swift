import Foundation

struct PublicAssistancePoint: Codable, Equatable, Sendable {
    var name = ""
    var address = ""
    var phone = ""
    var source = ""
    var checkedAt: Date?
    var foodReported = false
    var waterReported = false
    var shelterReported = false

    var mapsURL: URL? {
        guard !address.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        var components = URLComponents(string: "https://maps.apple.com/")!
        components.queryItems = [URLQueryItem(name: "daddr", value: address)]
        return components.url
    }
}

enum ReportText {
    static func pick(_ language: AppLanguage, _ english: String, _ norwegian: String, _ thai: String) -> String {
        L10n.pick(language: language, english: english, norwegian: norwegian, thai: thai)
    }
}

enum PreparednessReportKind: String, CaseIterable, Identifiable {
    case familyPlan, household, internalContacts, externalContacts, homeSupplies, evacuationSupplies, places, documents
    var id: String { rawValue }
    var containsPersonalInformation: Bool {
        [.familyPlan, .household, .internalContacts, .externalContacts, .places].contains(self)
    }
    func title(_ language: AppLanguage) -> String {
        switch self {
        case .familyPlan: ReportText.pick(language, "Family plan - all scenarios", "Familieplan - alle scenarioer", "แผนครอบครัว - ทุกสถานการณ์")
        case .household: ReportText.pick(language, "Household and roles", "Husstand og roller", "ครัวเรือนและหน้าที่")
        case .internalContacts: ReportText.pick(language, "Internal contacts", "Interne kontakter", "ผู้ติดต่อในครัวเรือน")
        case .externalContacts: ReportText.pick(language, "External contacts", "Eksterne kontakter", "ผู้ติดต่อนอกครัวเรือน")
        case .homeSupplies:
            ReportText.pick(language, "Supplies to keep available", "Utstyr å ha tilgjengelig", "อุปกรณ์ที่ควรเตรียมไว้")
        case .evacuationSupplies:
            ReportText.pick(language, "Light evacuation list", "Lett pakkeliste ved evakuering", "รายการของเบาสำหรับอพยพ")
        case .places:
            ReportText.pick(language, "Places, advice and warnings", "Steder, råd og advarsler", "สถานที่ คำแนะนำ และคำเตือน")
        case .documents:
            ReportText.pick(
                language, "Document overview and copies", "Dokumentoversikt og kopier", "รายการเอกสารและสำเนา")
        }
    }
}

struct PreparednessReportSection {
    enum Emphasis { case normal, essential, optional, warning }
    var title: String
    var lines: [String]
    var emphasis: Emphasis = .normal
    var keepTogether = false
    var portraits: [Int: Data] = [:]
}

struct PreparednessReportContent {
    var title: String
    var scenario: String
    var sections: [PreparednessReportSection]
    var footer: String
}

@MainActor
enum PreparednessReportBuilder {
    static func content(
        kind: PreparednessReportKind, emergency: EmergencyType, household: HouseholdProfile, plan: HouseholdPlan?,
        contacts: [FamilyContact], roles: [HouseholdRole], supplies: [SupplyItem],
        importantNumbers: [ImportantNumber] = [], documents: [DocumentCopyRecord], plans: [HouseholdPlan] = [], includePersonal: Bool,
        language: AppLanguage
    ) -> PreparednessReportContent {
        func t(_ en: String, _ nb: String, _ th: String) -> String { ReportText.pick(language, en, nb, th) }
        var sections: [PreparednessReportSection] = []
        let omitted = t(
            "Personal entries omitted. Enable personal details in the report options to include them.",
            "Egne opplysninger er utelatt. Slå på personopplysninger i rapportvalget for å ta dem med.",
            "ไม่รวมข้อมูลส่วนบุคคล เปิดตัวเลือกเพื่อรวมข้อมูล")
        let unset = t("Not recorded", "Ikke registrert", "ยังไม่บันทึก")
        func value(_ input: String?) -> String {
            input?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false ? input! : unset
        }
        func contactLines(_ values: [FamilyContact]) -> [String] {
            values.map { contact in
                var lines = [
                    value(contact.name), "\(t("Role", "Rolle", "บทบาท")): \(value(contact.role))",
                    "\(t("Phone", "Telefon", "โทรศัพท์")): \(value(contact.phoneNumber))",
                ]
                if contact.isHouseholdMember, let age = contact.age() {
                    lines.append("\(t("Age", "Alder", "อายุ")): \(age)")
                }
                if let address = contact.address, !address.isEmpty {
                    lines.append("\(t("Address", "Adresse", "ที่อยู่")): \(address)")
                }
                if !contact.notes.isEmpty { lines.append(contact.notes) }
                return lines.joined(separator: "\n")
            }
        }
        func portraits(_ values: [FamilyContact]) -> [Int: Data] {
            guard includePersonal else { return [:] }
            return Dictionary(uniqueKeysWithValues: values.enumerated().compactMap { index, person in
                guard person.isHouseholdMember, let photo = person.photoData else { return nil }
                return (index, photo)
            })
        }
        switch kind {
        case .familyPlan:
            return CombinedFamilyPlan.content(plans: plans, household: household, contacts: contacts, roles: roles, numbers: importantNumbers, includePersonal: includePersonal, language: language)
        case .household:
            sections.append(
                .init(
                    title: kind.title(language),
                    lines: [
                        "\(t("People in the household", "Personer i husstanden", "จำนวนคนในครัวเรือน")): \(household.householdSize)"
                    ]))
            sections.append(
                .init(
                    title: t("Members", "Medlemmer", "สมาชิก"),
                    lines: includePersonal ? contactLines(contacts.filter(\.isHouseholdMember)) : [omitted],
                    portraits: portraits(contacts.filter(\.isHouseholdMember))))
            if includePersonal {
                if !roles.isEmpty {
                sections.append(
                    .init(
                        title: t("Agreed roles", "Avtalte roller", "หน้าที่ที่ตกลงไว้"),
                        lines: roles.map { "\($0.title): \($0.person)\n\($0.task)" }))
                }
                if let needs = household.individualNeedsNote, !needs.isEmpty {
                    sections.append(
                        .init(title: t("Individual needs", "Individuelle behov", "ความต้องการเฉพาะ"), lines: [needs]))
                }
            }
        case .internalContacts, .externalContacts:
            let values = contacts.filter { $0.isHouseholdMember == (kind == .internalContacts) }
            sections.append(
                .init(title: kind.title(language), lines: includePersonal ? contactLines(values) : [omitted], portraits: portraits(values)))
            if kind == .externalContacts, includePersonal, !importantNumbers.isEmpty {
                sections.append(
                    .init(
                        title: t("Other important numbers", "Andre viktige numre", "หมายเลขสำคัญอื่น"),
                        lines: importantNumbers.map { "\($0.label): \($0.phoneNumber)\n\($0.notes)" }))
            }
        case .homeSupplies, .evacuationSupplies:
            let smart = SupplyPrioritizer.recommendations(for: emergency, household: household)
            let recommendations = kind == .homeSupplies ? smart.home : smart.grab
            let inventory = supplies.filter {
                $0.storageLocation
                    == (kind == .homeSupplies ? SupplyLocation.home.rawValue : SupplyLocation.car.rawValue)
            }
            for essential in [true, false] {
                let items = recommendations.filter { ($0.priority != .normal) == essential }
                guard !items.isEmpty else { continue }
                sections.append(
                    .init(
                        title: essential
                            ? t("MUST HAVE - prioritize first", "MÅ HA - prioriter først", "ต้องมี - เตรียมก่อน")
                            : t(
                                "SHOULD HAVE - build gradually", "BØR HA - bygg videre når det passer",
                                "ควรมี - ค่อย ๆ เพิ่ม"),
                        lines: items.map { item in
                            let name = item.localizedName(in: language)
                            let found = inventory.first {
                                SupplyOwnershipMatcher.isConfirmedAvailable(recommendationName: name, in: [$0])
                            }
                            var line =
                                "\(name) - \(found != nil ? t("marked ready", "huket av som klart", "ทำเครื่องหมายว่าพร้อมแล้ว") : t("not confirmed", "ikke bekreftet", "ยังไม่ยืนยัน"))"
                            let entries = inventory.filter { SupplyIdentity.matches($0.name, name) }
                            for (index, entry) in entries.enumerated() where !entry.quantity.isEmpty {
                                let label = entries.count > 1 ? "\(t("Entry", "Registrering", "รายการ")) \(index + 1)" : t("Quantity", "Mengde", "ปริมาณ")
                                line += "\n\(label): \(entry.quantity)"
                                if entries.count > 1 { line += " - " + (entry.isPacked ? t("marked ready", "huket av som klart", "ทำเครื่องหมายว่าพร้อมแล้ว") : t("not confirmed", "ikke bekreftet", "ยังไม่ยืนยัน")) }
                            }
                            return line
                        }, emphasis: essential ? .essential : .optional))
            }
            let recommendedNames = Set(recommendations.map { SupplyIdentity.key(for: $0.localizedName(in: language)) })
            let own = inventory.filter { !recommendedNames.contains(SupplyIdentity.key(for: $0.name)) }
            if !own.isEmpty {
                sections.append(
                    .init(
                        title: t(
                            "Other recorded items - priority not assigned",
                            "Andre registrerte ting - prioritet ikke angitt", "สิ่งของอื่นที่บันทึกไว้ - ยังไม่จัดลำดับ"),
                        lines: SupplyIdentity.groups(own).map { group in
                            let entries = group.items.map { entry in
                                "\(entry.isPacked ? t("marked ready", "huket av som klart", "ทำเครื่องหมายว่าพร้อมแล้ว") : t("not confirmed", "ikke bekreftet", "ยังไม่ยืนยัน"))\n\(entry.quantity)"
                            }
                            return (group.items.first?.name ?? "") + "\n" + entries.joined(separator: "\n")
                        }))
            }
            sections.append(
                .init(
                    title: t("Remember", "Husk", "ข้อควรจำ"),
                    lines: [
                        kind == .evacuationSupplies
                            ? t(
                                "Prepare ahead. In immediate danger, never delay leaving to collect supplies. Take only what your household can carry safely.",
                                "Forbered på forhånd. Ved akutt fare skal dere aldri utsette å komme dere unna for å samle utstyr. Ta bare med det husstanden kan bære trygt.",
                                "เตรียมไว้ล่วงหน้า เมื่อมีอันตรายเร่งด่วนอย่าชะลอการออกไปเพื่อเก็บอุปกรณ์ นำเฉพาะสิ่งที่ถือได้อย่างปลอดภัย")
                            : t(
                                "Check quantities, expiry dates and individual needs. Build gradually within your space and budget.",
                                "Kontroller mengder, holdbarhet og individuelle behov. Bygg opp etter plass og økonomi.",
                                "ตรวจสอบปริมาณ วันหมดอายุ และความต้องการเฉพาะ ค่อย ๆ เตรียมตามพื้นที่และงบประมาณ")
                    ], emphasis: .warning))
        case .places:
            sections.append(
                .init(
                    title: t(
                        "Own places - not authority-verified", "Egne steder - ikke myndighetsbekreftet",
                        "สถานที่ของคุณ - ทางการยังไม่ยืนยัน"),
                    lines: includePersonal
                        ? [
                            "\(t("Meeting place", "Møteplass", "จุดนัดพบ")): \(value(plan?.reunionPoint))",
                            "\(t("Evacuation destination", "Evakueringssted", "จุดอพยพ")): \(value(plan?.evacuationDestination))",
                            "\(t("Alternative accommodation", "Alternativ overnatting", "ที่พักสำรอง")): \(value(plan?.alternativeAccommodation))",
                            "\(t("Family or friends", "Familie eller venner", "ครอบครัวหรือเพื่อน")): \(value(plan?.familyFriendLocation))",
                            "\(t("Noted shelter", "Notert oppholdssted", "ที่พักที่บันทึกไว้")): \(value(plan?.shelterZone))",
                        ] : [omitted]))
            if includePersonal, let point = household.publicAssistancePoint {
                let yes = t("reported available", "opplyst tilgjengelig", "มีรายงานว่าพร้อม")
                sections.append(
                    .init(
                        title: t("Noted public assistance point", "Notert offentlig mottak", "จุดช่วยเหลือสาธารณะที่บันทึกไว้"),
                        lines: [
                            value(point.name), value(point.address),
                            "\(t("Phone", "Telefon", "โทรศัพท์")): \(value(point.phone))",
                            "\(t("Source", "Kilde", "แหล่งข้อมูล")): \(value(point.source))",
                            "\(t("User checked", "Brukerens kontroll", "ผู้ใช้ตรวจสอบเมื่อ")): \(point.checkedAt.map { $0.formatted(date: .abbreviated, time: .omitted) } ?? unset)",
                            "\(t("Food", "Mat", "อาหาร")): \(point.foodReported ? yes : unset)",
                            "\(t("Water", "Vann", "น้ำ")): \(point.waterReported ? yes : unset)",
                            "\(t("Shelter", "Ly / overnatting", "ที่พัก")): \(point.shelterReported ? yes : unset)",
                        ]))
            }
            if includePersonal {
                sections.append(
                    .init(
                        title: t(
                            "Directions saved for offline use", "Notert veibeskrivelse uten nett",
                            "เส้นทางที่บันทึกไว้ใช้ออฟไลน์"), lines: [value(household.offlineDirections)]))
            }
            sections.append(
                .init(
                    title: t("Verify before travelling", "Bekreft før dere reiser", "ยืนยันก่อนเดินทาง"),
                    lines: [
                        t(
                            "These entries are not a live opening status or a guarantee of safety, food, water or accommodation. Confirm the current reception centre and services with the municipality or emergency authorities. A civil-defence shelter is not automatically a reception centre. Roads may be closed or unsafe.",
                            "Opplysningene er ikke en sanntidsstatus eller garanti for trygghet, mat, vann eller overnatting. Bekreft aktuelt mottak og tjenester hos kommunen eller nødetatene. Et tilfluktsrom er ikke automatisk et mottakssenter. Veier kan være stengt eller farlige.",
                            "ข้อมูลนี้ไม่ใช่สถานะเปิดแบบสดหรือการรับประกันความปลอดภัย อาหาร น้ำ หรือที่พัก โปรดยืนยันกับเทศบาลหรือหน่วยงานฉุกเฉิน ที่หลบภัยไม่ใช่ศูนย์รับผู้อพยพโดยอัตโนมัติ ถนนอาจปิดหรือไม่ปลอดภัย"
                        )
                    ], emphasis: .warning))
            if let template = EmergencyTemplateCatalog.provider(for: household.countryCode)?.template(
                for: emergency, household: household)
            {
                sections.append(
                    .init(
                        title: t("Advice for the selected event", "Råd for valgt hendelse", "คำแนะนำสำหรับเหตุการณ์ที่เลือก"),
                        lines: template.actions.map {
                            L10n.text($0.titleKey, language: language) + "\n"
                                + L10n.text($0.detailKey, language: language)
                        }))
                sections.append(
                    .init(
                        title: t("Shelter guidance and warnings", "Oppholdsråd og advarsler", "คำแนะนำที่พักและคำเตือน"),
                        lines: template.shelterGuidance.map {
                            L10n.text($0.titleKey, language: language) + "\n"
                                + L10n.text($0.detailKey, language: language) + "\n"
                                + L10n.text($0.safetyNoticeKey, language: language)
                        }, emphasis: .warning))
            }
            if household.countryCode == "NO" {
                sections.append(
                    .init(
                        title: t("Official source", "Offisiell kilde", "แหล่งข้อมูลทางการ"),
                        lines: ["DSB: https://www.dsb.no/sikkerhverdag/egenberedskap/oppholdssteder-i-kriser/"]))
            }
        case .documents:
            sections.append(
                .init(
                    title: kind.title(language),
                    lines: documents.map { "\($0.title) - \($0.pageCount) \(t("pages", "sider", "หน้า"))" }))
            sections.append(
                .init(
                    title: t("Copies", "Kopier", "สำเนา"),
                    lines: [
                        t(
                            "Document images are included only when explicitly selected in the report options. Keep the PDF or printout private.",
                            "Dokumentbilder tas bare med når de velges uttrykkelig i rapportvalget. Oppbevar PDF eller utskrift privat.",
                            "รวมภาพเอกสารเฉพาะที่เลือกไว้อย่างชัดเจน โปรดเก็บ PDF หรือเอกสารพิมพ์เป็นส่วนตัว")
                    ]))
        }
        return .init(
            title: kind.title(language), scenario: emergency.localizedName(in: language), sections: sections,
            footer: t(
                "Disaster Ready - personal planning notes. Follow current official instructions.",
                "Disaster Ready - personlige planleggingsnotater. Følg gjeldende råd fra myndighetene.",
                "Disaster Ready - บันทึกการเตรียมพร้อมส่วนบุคคล ทำตามคำแนะนำปัจจุบันของทางการ"))
    }
}
