import PhotosUI
import SwiftUI
import UniformTypeIdentifiers
import VisionKit

struct DocumentLibraryView: View {
    @Environment(\.dismiss) private var dismiss
    let library: ProtectedDocumentLibrary
    let language: AppLanguage
    @State private var importing = false
    @State private var scanning = false
    @State private var takingPhoto = false
    @State private var captured: Result<[UIImage]?, Error>?
    @State private var selectedPhoto: PhotosPickerItem?
    @State private var pending: ReportPreviewData?
    @State private var preview: ReportPreviewData?
    @State private var deleting: DocumentCopyRecord?
    @State private var failed = false
    @State private var loading = false
    private func t(_ en: String, _ nb: String, _ th: String) -> String { ReportText.pick(language, en, nb, th) }
    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button {
                        importing = true
                    } label: {
                        Label(
                            t(
                                "Import file (PDF or image)", "Legg til fra fil (PDF eller bilde)",
                                "เพิ่มจากไฟล์ PDF หรือรูปภาพ"), systemImage: "folder")
                    }.accessibilityIdentifier("addDocumentFile")
                    PhotosPicker(selection: $selectedPhoto, matching: .images, preferredItemEncoding: .compatible) {
                        Label(t("Choose photo", "Velg bilde", "เลือกรูปภาพ"), systemImage: "photo")
                    }.accessibilityIdentifier("addDocumentPhotos")
                    if VNDocumentCameraViewController.isSupported {
                        Button {
                            scanning = true
                        } label: {
                            Label(t("Scan document", "Skann dokument", "สแกนเอกสาร"), systemImage: "doc.viewfinder")
                        }
                    } else if UIImagePickerController.isSourceTypeAvailable(.camera) {
                        Button {
                            takingPhoto = true
                        } label: {
                            Label(t("Take photo", "Ta bilde", "ถ่ายภาพ"), systemImage: "camera")
                        }
                    }
                    if loading { ProgressView() }
                    Text(
                        t(
                            "Encrypted local copies. Maximum 40 documents, 30 pages per document and 48 MB total. Camera scanning appears on supported devices. A complete backup includes every copy and can be imported on another device.",
                            "Krypterte lokale kopier. Maks 40 dokumenter, 30 sider per dokument og 48 MB totalt. Kameraskanning vises på støttede enheter. En komplett sikkerhetskopi tar med alle kopiene og kan importeres på en annen enhet.",
                            "สำเนาเข้ารหัสในเครื่อง สูงสุด 40 เอกสาร เอกสารละ 30 หน้า รวม 48 MB การสแกนแสดงบนอุปกรณ์ที่รองรับ ข้อมูลสำรองฉบับสมบูรณ์รวมทุกสำเนาและนำเข้าในอุปกรณ์อื่นได้"
                        )
                    ).font(.footnote).foregroundStyle(.secondary)
                }
                Section(t("Saved copies", "Lagrede kopier", "สำเนาที่บันทึก")) {
                    ForEach(library.records) { record in
                        Button {
                            do { preview = .init(data: try library.pdfData(for: record.id), title: record.title) } catch
                            { failed = true }
                        } label: {
                            VStack(alignment: .leading) {
                                Text(record.title)
                                Text("\(record.pageCount) " + t("pages", "sider", "หน้า")).font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .swipeActions {
                            Button(role: .destructive) {
                                deleting = record
                            } label: {
                                Label(t("Delete", "Slett", "ลบ"), systemImage: "trash")
                            }
                        }
                    }
                    if library.records.isEmpty {
                        Text(t("No copies saved yet", "Ingen kopier lagret ennå", "ยังไม่มีสำเนา"))
                    }
                }
            }
            .navigationTitle(t("Document copies", "Dokumentkopier", "สำเนาเอกสาร")).navigationBarTitleDisplayMode(
                .inline
            )
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button(t("Done", "Ferdig", "เสร็จ")) { dismiss() } }
            }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.pdf, .image]) { result in
                do {
                    let url = try result.get()
                    let accessed = url.startAccessingSecurityScopedResource()
                    defer { if accessed { url.stopAccessingSecurityScopedResource() } }
                    let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
                    guard size <= PhotoImportSupport.maxInputBytes else { throw DocumentLibraryError.tooLarge }
                    pending = .init(
                        data: try DocumentPDFConverter.importData(Data(contentsOf: url)),
                        title: String(url.deletingPathExtension().lastPathComponent.prefix(120)))
                } catch { if (error as NSError).code != NSUserCancelledError { failed = true } }
            }
            .onChange(of: selectedPhoto) { _, item in
                guard let item else { return }
                loading = true
                Task { @MainActor in
                    defer {
                        loading = false
                        selectedPhoto = nil
                    }
                    do {
                        guard let data = try await item.loadTransferable(type: Data.self) else {
                            throw DocumentLibraryError.invalidDocument
                        }
                        pending = .init(
                            data: try DocumentPDFConverter.importData(data),
                            title: t("Document copy", "Dokumentkopi", "สำเนาเอกสาร"))
                    } catch { failed = true }
                }
            }
            .sheet(isPresented: $scanning, onDismiss: finishCapture) {
                DocumentCameraCapture { result in
                    captured = result
                    scanning = false
                }
            }
            .sheet(isPresented: $takingPhoto, onDismiss: finishCapture) {
                DocumentPhotoCapture { result in
                    captured = result
                    takingPhoto = false
                }
            }
            .sheet(item: $pending) { item in
                DocumentImportReview(data: item.data, initialTitle: item.title, library: library, language: language)
            }
            .sheet(item: $preview) { ReportPDFPreview(data: $0.data, title: $0.title, language: language) }
            .confirmationDialog(
                t("Delete this document copy?", "Slette denne dokumentkopien?", "ลบสำเนาเอกสารนี้หรือไม่"),
                isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                titleVisibility: .visible
            ) {
                Button(t("Delete copy", "Slett kopi", "ลบสำเนา"), role: .destructive) {
                    if let deleting { do { try library.remove(deleting.id) } catch { failed = true } }
                    deleting = nil
                }
            } message: {
                Text(t("The original file is not changed.", "Originalfilen blir ikke endret.", "ไฟล์ต้นฉบับไม่เปลี่ยนแปลง"))
            }
            .alert(
                t(
                    "Could not read or save the document", "Kunne ikke lese eller lagre dokumentet",
                    "อ่านหรือบันทึกเอกสารไม่ได้"), isPresented: $failed
            ) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(
                    t(
                        "Use an unlocked, printable PDF under 12 MB or a photo under 64 MB. Photos are resized automatically. Check available storage or download the original photo from iCloud and try again. Existing copies are unchanged.",
                        "Bruk en ulåst PDF under 12 MB eller et bilde under 64 MB. Bilder tilpasses automatisk. Kontroller ledig lagringsplass, eller last ned originalbildet fra iCloud og prøv igjen. Eksisterende kopier er uendret.",
                        "ใช้ PDF ที่ปลดล็อกและพิมพ์ได้ไม่เกิน 12 MB หรือรูปภาพไม่เกิน 64 MB ระบบปรับขนาดรูปอัตโนมัติ ตรวจสอบพื้นที่ว่างหรือดาวน์โหลดต้นฉบับจาก iCloud แล้วลองอีกครั้ง สำเนาเดิมไม่เปลี่ยนแปลง"))
            }
        }
    }
    private func finishCapture() {
        if let captured { receive(captured) }
        captured = nil
    }
    private func receive(_ result: Result<[UIImage]?, Error>) {
        do {
            if let images = try result.get() {
                pending = .init(
                    data: try DocumentPDFConverter.images(images),
                    title: t("Document copy", "Dokumentkopi", "สำเนาเอกสาร"))
            }
        } catch { failed = true }
    }
}

private struct DocumentImportReview: View {
    @Environment(\.dismiss) private var dismiss
    let data: Data
    let initialTitle: String
    let library: ProtectedDocumentLibrary
    let language: AppLanguage
    @State private var title = ""
    @State private var failed = false
    var body: some View {
        NavigationStack {
            VStack {
                TextField(ReportText.pick(language, "Document name", "Dokumentnavn", "ชื่อเอกสาร"), text: $title)
                    .textFieldStyle(.roundedBorder).padding().accessibilityIdentifier("documentTitle")
                ReportPDFView(data: data)
            }
            .navigationTitle(ReportText.pick(language, "Check copy", "Kontroller kopi", "ตรวจสอบสำเนา"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(ReportText.pick(language, "Cancel", "Avbryt", "ยกเลิก")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(ReportText.pick(language, "Save copy", "Lagre kopi", "บันทึกสำเนา")) {
                        do {
                            _ = try library.add(
                                pdfData: data, title: title.trimmingCharacters(in: .whitespacesAndNewlines))
                            dismiss()
                        } catch { failed = true }
                    }.disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || title.count > 120)
                        .accessibilityIdentifier("saveDocumentCopy")
                }
            }
            .onAppear { title = initialTitle }
            .alert(
                ReportText.pick(
                    language, "Could not save copy. Check document limits and available storage.",
                    "Kunne ikke lagre kopien. Kontroller dokumentgrensene og ledig lagringsplass.",
                    "บันทึกสำเนาไม่ได้ ตรวจสอบขีดจำกัดเอกสารและพื้นที่ว่าง"), isPresented: $failed
            ) { Button("OK", role: .cancel) {} }
        }
    }
}

private struct DocumentCameraCapture: UIViewControllerRepresentable {
    let completion: (Result<[UIImage]?, Error>) -> Void
    func makeCoordinator() -> Coordinator { Coordinator(completion) }
    func makeUIViewController(context: Context) -> VNDocumentCameraViewController {
        let controller = VNDocumentCameraViewController()
        controller.delegate = context.coordinator
        return controller
    }
    func updateUIViewController(_ controller: VNDocumentCameraViewController, context: Context) {}
    final class Coordinator: NSObject, VNDocumentCameraViewControllerDelegate {
        let completion: (Result<[UIImage]?, Error>) -> Void
        init(_ completion: @escaping (Result<[UIImage]?, Error>) -> Void) { self.completion = completion }
        func documentCameraViewController(
            _ controller: VNDocumentCameraViewController, didFinishWith scan: VNDocumentCameraScan
        ) {
            guard scan.pageCount <= 30 else {
                completion(.failure(DocumentLibraryError.tooLarge))
                return
            }
            completion(.success((0..<scan.pageCount).map(scan.imageOfPage(at:))))
        }
        func documentCameraViewControllerDidCancel(_ controller: VNDocumentCameraViewController) {
            completion(.success(nil))
        }
        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFailWithError error: Error) {
            completion(.failure(error))
        }
    }
}
private struct DocumentPhotoCapture: UIViewControllerRepresentable {
    let completion: (Result<[UIImage]?, Error>) -> Void
    func makeCoordinator() -> Coordinator { Coordinator(completion) }
    func makeUIViewController(context: Context) -> UIImagePickerController {
        let controller = UIImagePickerController()
        controller.sourceType = .camera
        controller.delegate = context.coordinator
        return controller
    }
    func updateUIViewController(_ controller: UIImagePickerController, context: Context) {}
    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let completion: (Result<[UIImage]?, Error>) -> Void
        init(_ completion: @escaping (Result<[UIImage]?, Error>) -> Void) { self.completion = completion }
        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { completion(.success(nil)) }
        func imagePickerController(
            _ picker: UIImagePickerController,
            didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
        ) {
            if let image = info[.originalImage] as? UIImage {
                completion(.success([image]))
            } else {
                completion(.failure(DocumentLibraryError.invalidDocument))
            }
        }
    }
}
