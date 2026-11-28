import SwiftUI

struct EventAwareMyPlanView: View {
    @Binding var selectedEmergencyType: EmergencyType
    @Bindable var plan: HouseholdPlan
    let household: HouseholdProfile
    let savedSupplies: [SupplyItem]
    let paymentPreparedness: PaymentPreparednessChecklist
    let familyContacts: [FamilyContact]
    let importantNumbers: [ImportantNumber]
    let language: AppLanguage
    let locationExpansionRequest: Int
    let reviewExpansionRequest: Int
    let openContacts: () -> Void
    let exportPlan: () -> Void
    let savePlan: () -> Bool

    @State private var saveSucceeded: Bool?

    var body: some View {
        VStack(spacing: 16) {
            EmergencyTypePickerSection(
                selection: $selectedEmergencyType,
                language: language
            )

            SafetyContextSection(language: language)
            AssistedEvacuationPlanningSection(language: language)

            PersonalEmergencyPlanOverviewSection(
                plan: plan,
                household: household,
                language: language,
                openFamilyPlan: exportPlan
            )

            if let template {
                MyPlanActionsStep(template: template, language: language)
                MyPlanShelterStep(template: template, language: language)
                if household.countryCode == "NO",
                   ShelterSafetyPolicy.isRelevantInMyPlan(for: selectedEmergencyType) {
                    MyPlanPublicShelterReference(language: language)
                }
                MyPlanLocationsStep(
                    plan: plan,
                    emergencyType: selectedEmergencyType,
                    language: language,
                    expansionRequest: locationExpansionRequest
                )
                .id(PlanScrollTarget.locations)
                MyPlanSmartSuppliesStep(
                    emergencyType: selectedEmergencyType,
                    household: household,
                    savedSupplies: savedSupplies,
                    language: language
                )
                if household.countryCode == "NO",
                   PaymentPreparednessCatalog.isRelevant(to: selectedEmergencyType) {
                    PaymentPreparednessStatusCard(
                        checklist: paymentPreparedness,
                        language: language
                    )
                }
                MyPlanContactsStep(
                    familyContacts: familyContacts,
                    importantNumbers: importantNumbers,
                    officialNumbers: CountryEmergencyConfigurationCatalog.numbersRelevantToPlan(
                        selectedEmergencyType,
                        countryCode: household.countryCode
                    ),
                    language: language,
                    openContacts: openContacts
                )
                TemplateSourceAttributionSection(
                    sourceIDs: template.sourceIDs,
                    language: language
                )
                MyPlanSaveStep(
                    saveSucceeded: saveSucceeded,
                    language: language,
                    expansionRequest: reviewExpansionRequest,
                    exportPlan: exportPlan,
                    save: {
                        saveSucceeded = savePlan()
                    }
                )
                .id(PlanScrollTarget.review)
            } else {
                ContentUnavailableView(
                    L10n.text("myplan.country_template_unavailable.title", language: language),
                    systemImage: "globe",
                    description: Text(L10n.text("myplan.country_template_unavailable.detail", language: language))
                )
                .padding(20)
                .background(DashboardCardBackground())
            }
        }
    }

    private var template: EmergencyPlanTemplate? {
        EmergencyTemplateCatalog
            .provider(for: household.countryCode)?
            .template(for: selectedEmergencyType, household: household)
    }
}

private struct MyPlanPublicShelterReference: View {
    @State private var isPresented = false
    let language: AppLanguage

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L10n.text("shelter_reference.myplan.detail", language: language))
                .font(.footnote)
                .foregroundStyle(.secondary)
            Button {
                isPresented = true
            } label: {
                Label(
                    L10n.text("shelter_reference.myplan.button", language: language),
                    systemImage: "shield.lefthalf.filled"
                )
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            }
            .buttonStyle(.bordered)
            .accessibilityIdentifier("openPublicSheltersFromMyPlanButton")
        }
        .padding(14)
        .background(.orange.opacity(0.10), in: RoundedRectangle(cornerRadius: 12))
        .sheet(isPresented: $isPresented) {
            NavigationStack {
                ScrollView {
                    PublicSheltersSection(language: language)
                        .padding()
                }
                .navigationTitle(L10n.text("shelter_reference.title", language: language))
                .navigationBarTitleDisplayMode(.inline)
            }
        }
    }
}

private struct SafetyContextSection: View {
    @State private var showsDetails = false

    let language: AppLanguage

    var body: some View {
        DisclosureGroup(isExpanded: $showsDetails) {
            VStack(alignment: .leading, spacing: 12) {
                contextRow(
                    icon: "mappin.and.ellipse",
                    titleKey: "myplan.context.personal.title",
                    detailKey: "myplan.context.personal.detail",
                    color: .blue
                )
                contextRow(
                    icon: "book.closed.fill",
                    titleKey: "myplan.context.preparedness.title",
                    detailKey: "myplan.context.preparedness.detail",
                    color: .green
                )
                contextRow(
                    icon: "antenna.radiowaves.left.and.right",
                    titleKey: "myplan.context.official.title",
                    detailKey: "myplan.context.official.detail",
                    color: .orange
                )
            }
            .padding(.top, 12)
        } label: {
            Label(
                L10n.text("myplan.safety_context.title", language: language),
                systemImage: "info.circle.fill"
            )
            .font(.title3.weight(.bold))
            .accessibilityHeading(.h2)
        }
        .padding(20)
        .background(DashboardCardBackground())
    }

    private func contextRow(
        icon: String,
        titleKey: String,
        detailKey: String,
        color: Color
    ) -> some View {
        Label {
            VStack(alignment: .leading, spacing: 2) {
                Text(L10n.text(titleKey, language: language))
                    .font(.headline)
                Text(L10n.text(detailKey, language: language))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        } icon: {
            Image(systemName: icon)
                .foregroundStyle(color)
        }
        .accessibilityElement(children: .combine)
    }
}

private struct MyPlanActionsStep: View {
    let template: EmergencyPlanTemplate
    let language: AppLanguage

    var body: some View {
        MyPlanStepCard(number: 1, titleKey: "myplan.actions.title", icon: "checklist", language: language) {
            Text(L10n.text(template.summaryKey, language: language))
                .foregroundStyle(.secondary)

            actionGroup(
                titleKey: "myplan.actions.now.title",
                detailKey: "myplan.actions.now.detail",
                actions: template.actions.filter { !$0.id.contains("followOfficial") },
                color: .green
            )

            VStack(alignment: .leading, spacing: 6) {
                Text(L10n.text("myplan.actions.during.title", language: language))
                    .font(.headline)
                Text(L10n.text(duringEmergencyDetailKey, language: language))
                    .foregroundStyle(.secondary)
            }
            .padding(12)
            .background(.blue.opacity(0.10), in: RoundedRectangle(cornerRadius: 12))
            .accessibilityElement(children: .combine)

            actionGroup(
                titleKey: "myplan.actions.official.title",
                detailKey: "myplan.actions.official.detail",
                actions: template.actions.filter { $0.id.contains("followOfficial") },
                color: .orange
            )
        }
    }

    private var duringEmergencyDetailKey: String {
        template.type == .houseFire
            ? "myplan.actions.during.house_fire"
            : "myplan.actions.during.detail"
    }

    private func actionGroup(
        titleKey: String,
        detailKey: String,
        actions: [PreparednessAction],
        color: Color
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L10n.text(titleKey, language: language))
                .font(.headline)
            Text(L10n.text(detailKey, language: language))
                .font(.subheadline)
                .foregroundStyle(.secondary)
            ForEach(actions) { action in
                Label {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L10n.text(action.titleKey, language: language))
                            .font(.headline)
                        Text(L10n.text(action.detailKey, language: language))
                            .foregroundStyle(.secondary)
                    }
                } icon: {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(color)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .padding(12)
        .background(color.opacity(0.10), in: RoundedRectangle(cornerRadius: 12))
    }
}

private struct MyPlanShelterStep: View {
    let template: EmergencyPlanTemplate
    let language: AppLanguage

    var body: some View {
        MyPlanStepCard(number: 2, titleKey: "myplan.shelter.title", icon: "building.2.crop.circle", language: language) {
            ForEach(template.shelterGuidance) { guidance in
                VStack(alignment: .leading, spacing: 6) {
                    Label(L10n.text(guidance.titleKey, language: language), systemImage: "signpost.right.fill")
                        .font(.headline)
                    Text(L10n.text(guidance.detailKey, language: language))
                    Text(L10n.text(guidance.safetyNoticeKey, language: language))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .padding(10)
                        .background(.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
                }
                .accessibilityElement(children: .combine)
            }
        }
    }
}

private struct MyPlanLocationsStep: View {
    @Bindable var plan: HouseholdPlan
    let emergencyType: EmergencyType
    let language: AppLanguage
    let expansionRequest: Int

    var body: some View {
        MyPlanStepCard(
            number: 3,
            titleKey: "myplan.locations.title",
            icon: "mappin.and.ellipse",
            language: language,
            expansionRequest: expansionRequest
        ) {
            Text(L10n.text("myplan.locations.personal_notice", language: language))
                .font(.footnote)
                .foregroundStyle(.secondary)

            locationField("myplan.location.meeting_point", text: $plan.reunionPoint, identifier: "householdMeetingPointField")

            if emergencyType == .evacuation {
                locationField("myplan.location.family_friend", text: optionalBinding(for: \HouseholdPlan.familyFriendLocation), identifier: "familyFriendLocationField")
                locationField("myplan.location.secondary_home", text: optionalBinding(for: \HouseholdPlan.secondaryHome), identifier: "secondaryHomeField")
                locationField("myplan.location.alternative", text: optionalBinding(for: \HouseholdPlan.alternativeAccommodation), identifier: "alternativeAccommodationField")
            }

            locationField("myplan.location.evacuation_legacy", text: $plan.evacuationDestination, identifier: "evacuationDestinationField")
            locationField("myplan.location.shelter_legacy", text: $plan.shelterZone, identifier: "shelterZoneField")
        }
    }

    private func optionalBinding(
        for keyPath: ReferenceWritableKeyPath<HouseholdPlan, String?>
    ) -> Binding<String> {
        Binding(
            get: { plan[keyPath: keyPath] ?? "" },
            set: { value in plan[keyPath: keyPath] = value.isEmpty ? nil : value }
        )
    }

    private func locationField(
        _ titleKey: String,
        text: Binding<String>,
        identifier: String,
        axis: Axis = .horizontal
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(L10n.text(titleKey, language: language))
                .font(.headline)
            TextField(
                L10n.text(titleKey, language: language),
                text: text,
                axis: axis
            )
            .textFieldStyle(.roundedBorder)
            .accessibilityIdentifier(identifier)
        }
    }
}

private struct MyPlanSmartSuppliesStep: View {
    let emergencyType: EmergencyType
    let household: HouseholdProfile
    let savedSupplies: [SupplyItem]
    let language: AppLanguage

    var body: some View {
        MyPlanStepCard(number: 4, titleKey: "myplan.supplies.title", icon: "shippingbox.fill", language: language) {
            Text(L10n.text("smart_supply.recommended.detail", language: language))
                .font(.footnote)
                .foregroundStyle(.secondary)

            Label(lightEvacuationNotice, systemImage: "backpack.fill")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.primary)
                .padding(12)
                .background(.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
                .accessibilityElement(children: .combine)

            Label(L10n.text(plan.safetyNoticeKey, language: language), systemImage: "exclamationmark.shield.fill")
                .font(.footnote)
                .foregroundStyle(.orange)
                .accessibilityIdentifier("smartSupplySafetyNotice")

            Text(L10n.text("smart_supply.recommended.title", language: language))
                .font(.title3.weight(.bold))
                .accessibilityHeading(.h3)

            recommendationGroup(titleKey: "smart_supply.home.title", items: plan.home)
            recommendationGroup(titleKey: "smart_supply.grab.title", items: plan.grab)

            Divider()

            Text(L10n.text("smart_supply.my_supplies.title", language: language))
                .font(.title3.weight(.bold))
                .accessibilityHeading(.h3)
            Text(L10n.text("smart_supply.my_supplies.detail", language: language))
                .font(.footnote)
                .foregroundStyle(.secondary)

            if savedSupplies.isEmpty {
                Text(L10n.text("smart_supply.my_supplies.empty", language: language))
                    .foregroundStyle(.secondary)
            } else {
                ForEach(SupplyIdentity.groups(savedSupplies)) { group in
                    if group.items.count == 1, let supply = group.items.first {
                        savedSupplyRow(supply)
                    } else {
                        DisclosureGroup {
                            ForEach(group.items) { supply in savedSupplyRow(supply) }
                        } label: {
                            Text("\(group.items.first?.name ?? "") · \(group.items.count) " + L10n.pick(language: language, english: "entries", norwegian: "registreringer", thai: "รายการ"))
                        }
                    }
                }
            }
        }
        .accessibilityIdentifier("smartSupplyPlanSection")
    }

    private var plan: SmartSupplyPlan {
        SupplyPrioritizer.recommendations(for: emergencyType, household: household)
    }

    private var lightEvacuationNotice: String {
        L10n.pick(
            language: language,
            english: "Home supplies stay at home. For evacuation, take only light essentials the household can carry safely.",
            norwegian: "Hjemmelageret blir hjemme. Ved evakuering tar dere bare med lette nødvendigheter som husstanden kan bære trygt.",
            thai: "เก็บเสบียงหลักไว้ที่บ้าน เมื่ออพยพให้นำไปเฉพาะของจำเป็นน้ำหนักเบาที่ทุกคนถือได้อย่างปลอดภัย"
        )
    }

    private func recommendationGroup(titleKey: String, items: [SupplyRecommendation]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L10n.text(titleKey, language: language))
                .font(.headline)
            ForEach(items) { item in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Image(systemName: "circle.fill")
                        .font(.caption2)
                        .foregroundStyle(priorityColor(item.priority))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.localizedName(in: language))
                            .font(.subheadline)
                        Text(L10n.text(item.priority.localizationKey, language: language))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 8)
                    if SupplyOwnershipMatcher.isConfirmedAvailable(
                        recommendation: item,
                        in: savedSupplies,
                        language: language
                    ) {
                        Text(L10n.pick(language: language, english: "Confirmed available", norwegian: "Bekreftet tilgjengelig", thai: "ยืนยันว่ามีแล้ว"))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.green)
                    }
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    private func savedSupplyRow(_ supply: SupplyItem) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: supply.isPacked ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(supply.isPacked ? .green : .secondary)
            VStack(alignment: .leading, spacing: 2) {
                Text(supply.name)
                    .font(.subheadline)
                Text("\(L10n.text("smart_supply.quantity", language: language)): \(supply.quantity)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func priorityColor(_ priority: SupplyRecommendationPriority) -> Color {
        switch priority {
        case .critical: .red
        case .high: .orange
        case .normal: .secondary
        }
    }
}

private struct MyPlanContactsStep: View {
    let familyContacts: [FamilyContact]
    let importantNumbers: [ImportantNumber]
    let officialNumbers: [OfficialEmergencyNumber]
    let language: AppLanguage
    let openContacts: () -> Void

    var body: some View {
        MyPlanStepCard(number: 5, titleKey: "myplan.contacts.title", icon: "person.2.fill", language: language) {
            Text(L10n.text("myplan.contacts.reuse_notice", language: language))
                .font(.footnote)
                .foregroundStyle(.secondary)

            if !officialNumbers.isEmpty {
                Text(EmergencyContactsLocalizationResources.text("official_contacts.myplan_notice", language: language))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                ForEach(officialNumbers) { number in
                    OfficialEmergencyNumberRow(number: number, language: language)
                }
            }

            ForEach(familyContacts.prefix(3)) { contact in
                Label(contact.name.isEmpty ? L10n.text("myplan.contacts.unnamed", language: language) : contact.name, systemImage: "person.fill")
            }
            ForEach(importantNumbers.prefix(3)) { number in
                Label(number.label.isEmpty ? L10n.text("myplan.contacts.unnamed", language: language) : number.label, systemImage: "phone.fill")
            }

            Button(action: openContacts) {
                Label(L10n.text("myplan.contacts.manage", language: language), systemImage: "arrow.right.circle.fill")
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
            .accessibilityIdentifier("openMyPlanContactsButton")
        }
    }
}

private struct MyPlanSaveStep: View {
    let saveSucceeded: Bool?
    let language: AppLanguage
    let expansionRequest: Int
    let exportPlan: () -> Void
    let save: () -> Void

    var body: some View {
        MyPlanStepCard(
            number: 6,
            titleKey: "myplan.save.title",
            icon: "checkmark.circle.fill",
            language: language,
            expansionRequest: expansionRequest
        ) {
            Button(action: save) {
                Label(L10n.text("myplan.save.button", language: language), systemImage: "square.and.arrow.down.fill")
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderedProminent)
            .tint(Color(red: 0.03, green: 0.30, blue: 0.65))
            .controlSize(.large)
            .accessibilityIdentifier("saveMyPlanButton")

            Button(action: exportPlan) {
                Label(exportTitle, systemImage: "doc.richtext.fill")
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
            .accessibilityIdentifier("exportFamilyPlanPDFButton")

            if let saveSucceeded {
                Text(L10n.text(saveSucceeded ? "myplan.save.success" : "myplan.save.failure", language: language))
                    .font(.footnote)
                    .foregroundStyle(saveSucceeded ? .green : .red)
                    .accessibilityIdentifier("myPlanSaveStatus")
            }
        }
    }

    private var exportTitle: String {
        L10n.pick(
            language: language,
            english: "Share family plan as PDF",
            norwegian: "Del familieplan som PDF",
            thai: "แชร์แผนครอบครัวเป็น PDF"
        )
    }
}

private struct MyPlanStepCard<Content: View>: View {
    @State private var isExpanded: Bool
    let number: Int
    let titleKey: String
    let icon: String
    let language: AppLanguage
    let expansionRequest: Int
    @ViewBuilder let content: Content

    init(
        number: Int,
        titleKey: String,
        icon: String,
        language: AppLanguage,
        expansionRequest: Int = 0,
        @ViewBuilder content: () -> Content
    ) {
        _isExpanded = State(initialValue: number == 1 || expansionRequest > 0)
        self.number = number
        self.titleKey = titleKey
        self.icon = icon
        self.language = language
        self.expansionRequest = expansionRequest
        self.content = content()
    }

    var body: some View {
        DisclosureGroup(isExpanded: $isExpanded) {
            VStack(alignment: .leading, spacing: 14) {
                content
            }
            .padding(.top, 14)
        } label: {
            Label {
                HStack(spacing: 6) {
                    Text(number, format: .number)
                    Text(L10n.text(titleKey, language: language))
                }
                .font(.title3.weight(.bold))
            } icon: {
                Image(systemName: icon)
                    .foregroundStyle(.blue)
            }
            .accessibilityHeading(.h2)
            .accessibilityElement(children: .combine)
        }
        .padding(20)
        .background(DashboardCardBackground())
        .onChange(of: expansionRequest) { oldValue, newValue in
            guard newValue > oldValue else { return }
            isExpanded = true
        }
    }
}

private struct AssistedEvacuationPlanningSection: View {
    let language: AppLanguage

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(L10n.pick(language: language,
                english: "Plan early for people who need help",
                norwegian: "Planlegg tidlig for dem som trenger hjelp",
                thai: "วางแผนล่วงหน้าสำหรับผู้ที่ต้องการความช่วยเหลือ"), systemImage: "person.2.fill")
                .font(.headline)
            Text(L10n.pick(language: language,
                english: "If someone is older, injured or needs assistance, assess evacuation needs and arrange help and transport early. Agree on a warm, accessible place to stay and who can accompany them. Record individual needs in the household profile.",
                norwegian: "Hvis noen er eldre, skadet eller trenger hjelp, bør behovet for evakuering vurderes og hjelp og transport avtales tidlig. Avtal et varmt, tilgjengelig sted å bo og hvem som kan følge dem. Noter individuelle behov i husstandsprofilen.",
                thai: "หากมีผู้สูงอายุ ผู้บาดเจ็บ หรือผู้ที่ต้องการความช่วยเหลือ ควรประเมินความจำเป็นในการอพยพและจัดเตรียมความช่วยเหลือกับการเดินทางไว้ล่วงหน้า ตกลงที่พักที่อบอุ่น เข้าถึงได้ และผู้ที่จะไปด้วย บันทึกความต้องการเฉพาะในข้อมูลครัวเรือน"))
            Text(L10n.pick(language: language,
                english: "Severe cold can make long walks and staying outdoors dangerous. Plan a safe route to suitable shelter. Follow instructions from authorities; contact the municipality about assistance needs. In immediate danger, seek emergency help and do not delay leaving a dangerous place to collect supplies.",
                norwegian: "Sterk kulde kan gjøre lange turer til fots og opphold ute farlig. Planlegg en trygg vei til egnet innkvartering. Følg myndighetenes råd, og kontakt kommunen om hjelpebehov. Ved akutt fare: Søk nødhjelp og ikke utsett å forlate et farlig sted for å samle utstyr.",
                thai: "อากาศหนาวจัดอาจทำให้การเดินไกลและการอยู่กลางแจ้งเป็นอันตราย วางแผนเส้นทางปลอดภัยไปยังที่พักที่เหมาะสม ทำตามคำแนะนำของทางการและติดต่อหน่วยงานท้องถิ่นเรื่องความช่วยเหลือ หากมีอันตรายเร่งด่วน ให้ขอความช่วยเหลือฉุกเฉินและอย่าชะลอการออกจากจุดอันตรายเพื่อเก็บอุปกรณ์"))
                .font(.footnote)
                .foregroundStyle(.secondary)
            Link(L10n.pick(language: language, english: "Source: DSB – Preparing for cold weather (Norwegian)", norwegian: "Kilde: DSB – Slik forbereder du deg på kulda", thai: "แหล่งข้อมูล: DSB – การเตรียมรับอากาศหนาว (ภาษานอร์เวย์)"), destination: URL(string: "https://www.dsb.no/sikkerhverdag/produkter-utstyr-og-fritid/slik-forbereder-du-deg-pa-kulda/")!)
                .font(.caption)
        }
        .padding(16)
        .background(Color.orange.opacity(0.10), in: RoundedRectangle(cornerRadius: 14))
        .accessibilityIdentifier("assistedEvacuationPlanning")
    }
}
