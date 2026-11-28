import PhotosUI
import SwiftData
import SwiftUI

struct HouseholdPortraitEditor: View {
    @Environment(\.modelContext) private var context
    @Bindable var contact: FamilyContact
    let language: AppLanguage
    @State private var selectedPhoto: PhotosPickerItem?
    @State private var loading = false
    @State private var failed = false
    private func t(_ en: String, _ nb: String, _ th: String) -> String { ReportText.pick(language, en, nb, th) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 16) {
                if let data = contact.photoData, let image = UIImage(data: data) {
                    Image(uiImage: image).resizable().scaledToFill()
                        .frame(width: 88, height: 88).clipShape(RoundedRectangle(cornerRadius: 12))
                        .accessibilityLabel(t("Photo of household member", "Bilde av husstandsmedlem", "รูปสมาชิกในครัวเรือน"))
                        .accessibilityIdentifier("householdPortrait.\(contact.id)")
                }
                PhotosPicker(selection: $selectedPhoto, matching: .images, preferredItemEncoding: .compatible) {
                    Label(contact.photoData == nil ? t("Add person photo", "Legg til personbilde", "เพิ่มรูปบุคคล") : t("Change person photo", "Bytt personbilde", "เปลี่ยนรูปบุคคล"), systemImage: "person.crop.square")
                }.accessibilityIdentifier("householdPortraitPicker.\(contact.id)")
                if loading { ProgressView() }
            }
            if contact.photoData != nil {
                Button(t("Remove person photo", "Fjern personbilde", "นำรูปบุคคลออก"), role: .destructive) {
                    let old = contact.photoData
                    contact.photoData = nil
                    do { try context.save() } catch { contact.photoData = old; failed = true }
                }.accessibilityIdentifier("removeHouseholdPortrait.\(contact.id)")
            }
            Text(t("Optional. Saved with the contact and included in complete backups.", "Valgfritt. Lagres med kontakten og tas med i komplett sikkerhetskopi.", "ไม่บังคับ บันทึกกับผู้ติดต่อและรวมในข้อมูลสำรองฉบับสมบูรณ์"))
                .font(.caption).foregroundStyle(.secondary)
        }
        .onChange(of: selectedPhoto) { _, item in
            guard let item else { return }
            loading = true
            Task { @MainActor in
                defer { loading = false; selectedPhoto = nil }
                do {
                    guard let data = try await item.loadTransferable(type: Data.self) else { throw DocumentLibraryError.invalidDocument }
                    let portrait = try PhotoImportSupport.portrait(data)
                    let old = contact.photoData
                    contact.photoData = portrait
                    do { try context.save() } catch { contact.photoData = old; throw error }
                } catch { failed = true }
            }
        }
        .alert(t("Could not save person photo", "Kunne ikke lagre personbildet", "บันทึกรูปบุคคลไม่ได้"), isPresented: $failed) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(t("Choose a photo under 64 MB. If it is stored in iCloud, download it and try again. The existing photo is unchanged.", "Velg et bilde under 64 MB. Hvis bildet ligger i iCloud, last det ned og prøv igjen. Det eksisterende bildet er uendret.", "เลือกรูปไม่เกิน 64 MB หากอยู่ใน iCloud ให้ดาวน์โหลดแล้วลองอีกครั้ง รูปเดิมไม่เปลี่ยนแปลง"))
        }
    }
}
