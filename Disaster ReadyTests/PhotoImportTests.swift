import Foundation
import ImageIO
import PDFKit
import Testing
import UIKit
import UniformTypeIdentifiers
@testable import Disaster_Ready

@MainActor
struct PhotoImportTests {
    private func image() -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: 1800, height: 1200)).image { context in
            UIColor.systemBlue.setFill(); context.fill(CGRect(x: 0, y: 0, width: 1800, height: 1200))
            UIColor.white.setFill(); context.fill(CGRect(x: 200, y: 200, width: 400, height: 400))
        }
    }
    @Test func multiImagePhotoUsesFirstFrameInsteadOfRejectingThePhoto() throws {
        let data = NSMutableData()
        let destination = try #require(CGImageDestinationCreateWithData(data as CFMutableData, UTType.gif.identifier as CFString, 2, nil))
        let cg = try #require(image().cgImage)
        CGImageDestinationAddImage(destination, cg, nil); CGImageDestinationAddImage(destination, cg, nil)
        #expect(CGImageDestinationFinalize(destination))
        let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
        #expect(CGImageSourceGetCount(source) == 2)
        #expect(PDFDocument(data: try DocumentPDFConverter.importData(data as Data))?.pageCount == 1)
        #expect(UIImage(data: try PhotoImportSupport.portrait(data as Data)) != nil)
    }
    @Test func largePhotoIsResizedBeforeDocumentLimitAndPortraitIsPortableJPEG() throws {
        var data = try #require(image().jpegData(compressionQuality: 1))
        data.append(Data(repeating: 0, count: 13 * 1024 * 1024))
        #expect(data.count > ProtectedDocumentLibrary.maxDocumentBytes)
        let pdf = try DocumentPDFConverter.importData(data)
        #expect(pdf.count <= ProtectedDocumentLibrary.maxDocumentBytes)
        #expect(PDFDocument(data: pdf)?.pageCount == 1)
        let portrait = try PhotoImportSupport.portrait(data)
        let decoded = try #require(UIImage(data: portrait))
        #expect(max(decoded.size.width, decoded.size.height) <= 1024)
        #expect(portrait.count <= PhotoImportSupport.maxPortraitBytes)
        #expect(portrait.starts(with: [0xff, 0xd8]))
    }
    @Test func oldContactsDecodeWithoutPhotoAndInvalidPhotoDoesNotPassImportValidation() throws {
        let old = Data(#"{"schemaVersion":7,"exportDate":"2026-11-27T07:28:35Z","familyContacts":[{"name":"Fiktiv","role":"","phoneNumber":"","notes":""}],"importantNumbers":[],"householdPlans":[],"householdRoles":[],"supplies":[]}"#.utf8)
        let payload = try DisasterBackupPayload.decode(from: old)
        try payload.validateForImport()
        #expect(payload.familyContacts.first?.makeModel().photoData == nil)
        var invalid = payload
        invalid.familyContacts[0].photoData = Data("not an image".utf8)
        #expect(throws: (any Error).self) { try invalid.validateForImport() }
    }
}
