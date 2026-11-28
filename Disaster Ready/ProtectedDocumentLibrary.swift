import CryptoKit
import Foundation
import ImageIO
import Observation
import PDFKit
import Security
import UIKit

struct DocumentCopyRecord: Identifiable, Codable, Equatable, Sendable {
    var id: UUID
    var title: String
    var createdAt: Date
    var pageCount: Int
}

struct DocumentCopySnapshot: Codable, Equatable, Sendable {
    var record: DocumentCopyRecord
    var pdfData: Data
}

enum DocumentLibraryError: Error {
    case invalidDocument, tooLarge, libraryLimit, keyUnavailable, corruptLibrary
}

@MainActor
@Observable
final class ProtectedDocumentLibrary {
    static let shared = ProtectedDocumentLibrary()
    static let maxDocumentBytes = 12 * 1024 * 1024
    static let maxTotalBytes = 48 * 1024 * 1024
    static let maxDocuments = 40
    private(set) var records: [DocumentCopyRecord] = []
    private let directory: URL
    private let suppliedKey: Data?

    init(directory: URL? = nil, key: Data? = nil) {
        self.directory =
            directory
            ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("ProtectedDocumentCopies", isDirectory: true)
        self.suppliedKey = key
    }

    private func files() throws -> [URL] {
        guard FileManager.default.fileExists(atPath: directory.path) else { return [] }
        return try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.fileSizeKey])
            .filter { $0.pathExtension == "drcopy" }
    }

    private func key(requireExisting: Bool) throws -> SymmetricKey {
        if let suppliedKey {
            guard suppliedKey.count == 32 else { throw DocumentLibraryError.keyUnavailable }
            return SymmetricKey(data: suppliedKey)
        }
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "com.terjemoe.DisasterReady.documentCopies.v1",
            kSecAttrAccount as String: "encryption-key", kSecAttrSynchronizable as String: false,
        ]
        var request = query
        request[kSecReturnData as String] = true
        request[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(request as CFDictionary, &result)
        if status == errSecSuccess, let data = result as? Data, data.count == 32 { return SymmetricKey(data: data) }
        guard status == errSecItemNotFound, !requireExisting else { throw DocumentLibraryError.keyUnavailable }
        let data = SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) }
        var item = query
        item[kSecValueData as String] = data
        item[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        guard SecItemAdd(item as CFDictionary, nil) == errSecSuccess else { throw DocumentLibraryError.keyUnavailable }
        return SymmetricKey(data: data)
    }

    static func validate(_ snapshot: DocumentCopySnapshot) throws {
        guard !snapshot.record.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
            snapshot.record.title.count <= 120
        else { throw DocumentLibraryError.invalidDocument }
        let pages = try validatedPageCount(snapshot.pdfData)
        guard pages == snapshot.record.pageCount else { throw DocumentLibraryError.invalidDocument }
    }

    static func validatedPageCount(_ data: Data) throws -> Int {
        guard data.count <= maxDocumentBytes else { throw DocumentLibraryError.tooLarge }
        guard let pdf = PDFDocument(data: data), !pdf.isLocked, pdf.allowsPrinting, pdf.pageCount > 0,
            pdf.pageCount <= 30
        else { throw DocumentLibraryError.invalidDocument }
        return pdf.pageCount
    }

    func snapshots() throws -> [DocumentCopySnapshot] {
        let urls = try files()
        guard urls.count <= Self.maxDocuments else { throw DocumentLibraryError.libraryLimit }
        if urls.isEmpty { return [] }
        let secret = try key(requireExisting: true)
        var total = 0
        return try urls.map { url in
            guard let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size < Self.maxDocumentBytes * 2
            else { throw DocumentLibraryError.tooLarge }
            let plain = try AES.GCM.open(AES.GCM.SealedBox(combined: Data(contentsOf: url)), using: secret)
            let snapshot = try JSONDecoder().decode(DocumentCopySnapshot.self, from: plain)
            guard url.deletingPathExtension().lastPathComponent == snapshot.record.id.uuidString else {
                throw DocumentLibraryError.corruptLibrary
            }
            try Self.validate(snapshot)
            total += snapshot.pdfData.count
            guard total <= Self.maxTotalBytes else { throw DocumentLibraryError.libraryLimit }
            return snapshot
        }.sorted { $0.record.createdAt < $1.record.createdAt }
    }

    func reload() throws { records = try snapshots().map(\.record) }

    func pdfData(for id: UUID) throws -> Data {
        guard let value = try snapshots().first(where: { $0.record.id == id }) else {
            throw DocumentLibraryError.invalidDocument
        }
        return value.pdfData
    }

    @discardableResult
    func add(pdfData: Data, title: String) throws -> DocumentCopyRecord {
        let record = DocumentCopyRecord(
            id: UUID(), title: title.trimmingCharacters(in: .whitespacesAndNewlines), createdAt: Date(),
            pageCount: try Self.validatedPageCount(pdfData))
        _ = try merge([DocumentCopySnapshot(record: record, pdfData: pdfData)])
        return record
    }

    /// Additive restore: never removes or overwrites an existing private copy.
    @discardableResult
    func merge(_ incoming: [DocumentCopySnapshot]) throws -> [UUID] {
        guard !incoming.isEmpty else { return [] }
        let existing = try snapshots()
        var byID = Dictionary(uniqueKeysWithValues: existing.map { ($0.record.id, $0) })
        var additions: [DocumentCopySnapshot] = []
        var total = existing.reduce(0) { $0 + $1.pdfData.count }
        for var snapshot in incoming {
            try Self.validate(snapshot)
            if let old = byID[snapshot.record.id] {
                if old.pdfData == snapshot.pdfData { continue }
                snapshot.record.id = UUID()
            }
            total += snapshot.pdfData.count
            guard total <= Self.maxTotalBytes, byID.count < Self.maxDocuments else {
                throw DocumentLibraryError.libraryLimit
            }
            byID[snapshot.record.id] = snapshot
            additions.append(snapshot)
        }
        guard !additions.isEmpty else { return [] }
        let secret = try key(requireExisting: !existing.isEmpty)
        try FileManager.default.createDirectory(
            at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        var written: [UUID] = []
        do {
            for snapshot in additions {
                let plain = try JSONEncoder().encode(snapshot)
                guard let sealed = try AES.GCM.seal(plain, using: secret).combined else {
                    throw DocumentLibraryError.corruptLibrary
                }
                let url = fileURL(snapshot.record.id)
                guard !FileManager.default.fileExists(atPath: url.path) else {
                    throw DocumentLibraryError.corruptLibrary
                }
                var options: Data.WritingOptions = [.atomic]
                if !ProcessInfo.processInfo.isiOSAppOnMac { options.insert(.completeFileProtection) }
                try sealed.write(to: url, options: options)
                written.append(snapshot.record.id)
                try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
            }
            try reload()
            return written
        } catch {
            for id in written { try? FileManager.default.removeItem(at: fileURL(id)) }
            throw error
        }
    }

    func remove(_ id: UUID) throws {
        try FileManager.default.removeItem(at: fileURL(id))
        try reload()
    }

    func rollbackAddedCopies(_ ids: [UUID]) {
        for id in ids { try? FileManager.default.removeItem(at: fileURL(id)) }
        try? reload()
    }

    private func fileURL(_ id: UUID) -> URL {
        directory.appendingPathComponent(id.uuidString).appendingPathExtension("drcopy")
    }
}

@MainActor
enum DocumentPDFConverter {
    static func importData(_ data: Data) throws -> Data {
        if data.starts(with: Data("%PDF".utf8)) {
            _ = try ProtectedDocumentLibrary.validatedPageCount(data)
            return data
        }
        return try images([PhotoImportSupport.image(data)])
    }

    static func images(_ images: [UIImage]) throws -> Data {
        guard !images.isEmpty, images.count <= 30 else { throw DocumentLibraryError.invalidDocument }
        let page = CGRect(x: 0, y: 0, width: 595.28, height: 841.89)
        let data = UIGraphicsPDFRenderer(bounds: page).pdfData { context in
            for image in images {
                context.beginPage()
                let area = page.insetBy(dx: 24, dy: 24)
                guard image.size.width > 0, image.size.height > 0 else { continue }
                let scale = min(area.width / image.size.width, area.height / image.size.height)
                let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
                image.draw(
                    in: CGRect(
                        x: area.midX - size.width / 2, y: area.midY - size.height / 2, width: size.width,
                        height: size.height))
            }
        }
        _ = try ProtectedDocumentLibrary.validatedPageCount(data)
        return data
    }
}
