import SwiftUI

struct ReportsDashboardView: View {
    let emergency: EmergencyType
    @Binding var household: HouseholdProfile
    let plan: HouseholdPlan?
    let contacts: [FamilyContact]
    let roles: [HouseholdRole]
    let importantNumbers: [ImportantNumber]
    let supplies: [SupplyItem]
    var plans: [HouseholdPlan] = []
    let language: AppLanguage
    @State private var kind: PreparednessReportKind = .familyPlan
    @State private var includePersonal = false
    @State private var includeCopies = false
    @State private var selectedCopies = Set<UUID>()
    @State private var library = ProtectedDocumentLibrary.shared
    @State private var showingDocuments = false
    @State private var editingPoint = false
    @State private var preview: ReportPreviewData?
    @State private var failed = false
    private func t(_ en: String, _ nb: String, _ th: String) -> String { ReportText.pick(language, en, nb, th) }
    var body: some View {
        Form {
            Section {
                Text(
                    t(
                        "Choose a report, check the preview, then print or save a PDF.",
                        "Velg en rapport, se gjennom forhåndsvisningen og skriv ut eller lagre PDF.",
                        "เลือกรายงาน ตรวจดูตัวอย่าง แล้วพิมพ์หรือบันทึก PDF"))
                Picker(t("Report", "Rapport", "รายงาน"), selection: $kind) {
                    ForEach(PreparednessReportKind.allCases) { item in Text(item.title(language)).tag(item) }
                }.accessibilityIdentifier("reportsKindPicker")
                if kind.containsPersonalInformation {
                    Toggle(
                        t("Include personal details and person photos", "Ta med personopplysninger og personbilder", "รวมข้อมูลส่วนบุคคลและรูปบุคคล"),
                        isOn: $includePersonal
                    ).accessibilityIdentifier("reportPersonalDetails")
                        .tint(Color(red: 0.03, green: 0.30, blue: 0.65))
                    Text(
                        t(
                            "Names, person photos, addresses, contact notes and individual needs may be sensitive. Keep the PDF and printout private.",
                            "Navn, personbilder, adresser, kontaktnotater og individuelle behov kan være følsomme. Oppbevar PDF og utskrift privat.",
                            "ชื่อ รูปบุคคล ที่อยู่ บันทึก และความต้องการเฉพาะอาจเป็นข้อมูลอ่อนไหว เก็บ PDF และเอกสารพิมพ์เป็นส่วนตัว")
                    ).font(.footnote).foregroundStyle(.secondary)
                }
                if kind == .documents {
                    Toggle(
                        t("Include selected document copies", "Ta med valgte dokumentkopier", "รวมสำเนาเอกสารที่เลือก"),
                        isOn: $includeCopies
                    ).accessibilityIdentifier("includeDocumentImages")
                    if includeCopies {
                        ForEach(library.records) { record in
                            Toggle(
                                record.title,
                                isOn: Binding(
                                    get: { selectedCopies.contains(record.id) },
                                    set: {
                                        if $0 {
                                            selectedCopies.insert(record.id)
                                        } else {
                                            selectedCopies.remove(record.id)
                                        }
                                    }))
                        }
                        if library.records.isEmpty {
                            Text(
                                t(
                                    "No document copies saved yet.", "Ingen dokumentkopier er lagret ennå.",
                                    "ยังไม่มีสำเนาเอกสาร"))
                        }
                    }
                }
                Button {
                    do {
                        let content = PreparednessReportBuilder.content(
                            kind: kind, emergency: emergency, household: household, plan: plan, contacts: contacts,
                            roles: roles, supplies: supplies, importantNumbers: importantNumbers,
                            documents: library.records, plans: plans, includePersonal: includePersonal, language: language)
                        let copies =
                            kind == .documents && includeCopies
                            ? try library.records.filter { selectedCopies.contains($0.id) }.map {
                                try library.pdfData(for: $0.id)
                            } : []
                        preview = .init(
                            data: try PreparednessReportPDF.render(content, copies: copies), title: kind.title(language)
                        )
                    } catch { failed = true }
                } label: {
                    Label(
                        t("Preview report", "Forhåndsvis rapport", "ดูตัวอย่างรายงาน"),
                        systemImage: "doc.text.magnifyingglass")
                }
                .accessibilityIdentifier("reportPreviewButton")
            }
            if kind == .places {
                Section(t("Public assistance point", "Offentlig mottak", "จุดช่วยเหลือสาธารณะ")) {
                    if let point = household.publicAssistancePoint {
                        Text(point.name.isEmpty ? t("Not named", "Navn ikke registrert", "ยังไม่ระบุชื่อ") : point.name)
                        Text(point.address).foregroundStyle(.secondary)
                        if let url = point.mapsURL {
                            Link(destination: url) {
                                Label(
                                    t("Directions in Maps", "Veibeskrivelse i Kart", "เส้นทางในแผนที่"), systemImage: "map"
                                )
                            }
                        }
                    }
                    Button(
                        t("Record or edit a reception point", "Registrer eller endre mottak", "บันทึกหรือแก้ไขจุดช่วยเหลือ")
                    ) { editingPoint = true }
                    Text(
                        t(
                            "Use information from the municipality or emergency authorities. A saved place is not confirmation that it is safe or open. Maps requires available map data; record directions for offline use too.",
                            "Bruk opplysninger fra kommunen eller nødetatene. Et lagret sted bekrefter ikke at det er trygt eller åpent. Kart trenger tilgjengelige kartdata; noter også veibeskrivelse uten nett.",
                            "ใช้ข้อมูลจากเทศบาลหรือหน่วยงานฉุกเฉิน สถานที่ที่บันทึกไว้ไม่ได้ยืนยันว่าปลอดภัยหรือเปิด แผนที่ต้องมีข้อมูล จดเส้นทางสำหรับใช้ออฟไลน์ด้วย"
                        )
                    ).font(.footnote).foregroundStyle(.secondary)
                }
            }
            Section {
                Button {
                    showingDocuments = true
                } label: {
                    Label(t("Document copies", "Dokumentkopier", "สำเนาเอกสาร"), systemImage: "doc.viewfinder")
                }.accessibilityIdentifier("documentLibraryButton")
                Text(
                    t(
                        "Store copies of important documents from a file, photo or camera scan. Copies are encrypted locally. Original documents remain unchanged.",
                        "Legg inn kopier av viktige dokumenter fra fil, bilde eller kameraskanning. Kopiene lagres kryptert lokalt. Originaldokumentene beholdes uendret.",
                        "เพิ่มสำเนาเอกสารจากไฟล์ รูปภาพ หรือสแกนด้วยกล้อง สำเนาเข้ารหัสในเครื่อง เอกสารต้นฉบับไม่เปลี่ยนแปลง")
                ).font(.footnote).foregroundStyle(.secondary)
            }
        }
        .onChange(of: kind) { _, _ in
            includePersonal = false
            includeCopies = false
            selectedCopies.removeAll()
        }
        .task { do { try library.reload() } catch { failed = true } }
        .sheet(item: $preview) { ReportPDFPreview(data: $0.data, title: $0.title, language: language) }
        .sheet(isPresented: $showingDocuments) { DocumentLibraryView(library: library, language: language) }
        .sheet(isPresented: $editingPoint) { PublicAssistanceEditor(household: $household, language: language) }
        .alert(
            t("Could not read or create the report", "Kunne ikke lese eller lage rapporten", "อ่านหรือสร้างรายงานไม่ได้"),
            isPresented: $failed
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(
                t(
                    "Your stored data has not been removed. Try again, or check available storage.",
                    "Lagrede data er ikke fjernet. Prøv igjen, eller kontroller ledig lagringsplass.",
                    "ข้อมูลที่บันทึกไว้ไม่ได้ถูกลบ ลองอีกครั้งหรือตรวจสอบพื้นที่ว่าง"))
        }
    }
}

struct ReportPreviewData: Identifiable {
    let id = UUID()
    let data: Data
    let title: String
}

private struct PublicAssistanceEditor: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var household: HouseholdProfile
    let language: AppLanguage
    @State private var draft = PublicAssistancePoint()
    @State private var directions = ""
    @State private var checked = false
    @State private var date = Date()
    private func t(_ en: String, _ nb: String, _ th: String) -> String { ReportText.pick(language, en, nb, th) }
    var body: some View {
        NavigationStack {
            Form {
                Section(
                    t(
                        "Information from municipality / authorities", "Opplysninger fra kommunen / myndighetene",
                        "ข้อมูลจากเทศบาล / ทางการ")
                ) {
                    TextField(t("Name", "Navn", "ชื่อ"), text: $draft.name)
                    TextField(t("Address", "Adresse", "ที่อยู่"), text: $draft.address, axis: .vertical)
                    TextField(t("Phone", "Telefon", "โทรศัพท์"), text: $draft.phone).keyboardType(.phonePad)
                    TextField(
                        t("Source / link", "Kilde / lenke", "แหล่งข้อมูล / ลิงก์"), text: $draft.source, axis: .vertical)
                    Toggle(
                        t("I have checked this information", "Jeg har kontrollert opplysningene", "ฉันตรวจสอบข้อมูลแล้ว"),
                        isOn: $checked)
                    if checked {
                        DatePicker(
                            t("Checked on", "Kontrollert dato", "ตรวจสอบเมื่อ"), selection: $date, in: ...Date(),
                            displayedComponents: .date)
                    }
                }
                Section(
                    t(
                        "Reported services - not a guarantee", "Opplyste tjenester - ingen garanti",
                        "บริการที่รายงาน - ไม่ใช่การรับประกัน")
                ) {
                    Toggle(
                        t("Food reported available", "Mat opplyst tilgjengelig", "มีรายงานว่ามีอาหาร"),
                        isOn: $draft.foodReported)
                    Toggle(
                        t("Water reported available", "Vann opplyst tilgjengelig", "มีรายงานว่ามีน้ำ"),
                        isOn: $draft.waterReported)
                    Toggle(
                        t("Shelter reported available", "Ly / overnatting opplyst tilgjengelig", "มีรายงานว่ามีที่พัก"),
                        isOn: $draft.shelterReported)
                }
                Section(
                    t("Directions available offline", "Veibeskrivelse tilgjengelig uten nett", "เส้นทางสำหรับใช้ออฟไลน์")
                ) {
                    TextField(
                        t(
                            "Route, landmarks and alternatives", "Rute, kjennetegn og alternativer",
                            "เส้นทาง จุดสังเกต และทางเลือก"), text: $directions, axis: .vertical
                    ).lineLimit(4...10)
                }
            }
            .navigationTitle(t("Public assistance point", "Offentlig mottak", "จุดช่วยเหลือสาธารณะ"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(t("Cancel", "Avbryt", "ยกเลิก")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(t("Save", "Lagre", "บันทึก")) {
                        draft.checkedAt = checked ? date : nil
                        household.publicAssistancePoint = draft
                        household.offlineDirections = directions
                        dismiss()
                    }
                }
            }
            .onAppear {
                draft = household.publicAssistancePoint ?? PublicAssistancePoint()
                directions = household.offlineDirections ?? ""
                checked = draft.checkedAt != nil
                date = draft.checkedAt ?? Date()
            }
        }
    }
}
