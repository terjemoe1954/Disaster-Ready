//  ****
//  BackupSupport.swift
//  Disaster Ready
//  

import Foundation
import SwiftUI
import UniformTypeIdentifiers

struct DisasterBackupPayload: Codable, Equatable {
    static let currentSchemaVersion = 8

    var schemaVersion: Int? = currentSchemaVersion
    var householdMemberCount: Int? = nil
    var householdProfile: HouseholdProfile? = nil
    var exportDate: Date
    var familyContacts: [FamilyContactSnapshot]
    var importantNumbers: [ImportantNumberSnapshot]
    var householdPlans: [HouseholdPlanSnapshot]
    var householdRoles: [HouseholdRoleSnapshot]
    var supplies: [SupplyItemSnapshot]
    var drillCompletionDates: [String: Date]? = nil
    var paymentPreparedness: PaymentPreparednessChecklist? = nil
    var documentCopies: [DocumentCopySnapshot]? = nil
    var shoppingListSelection: [String]? = nil
    var preferences: BackupPreferences? = nil
    var householdSafetySnapshot: HouseholdSafetySnapshot? = nil

    static let empty = DisasterBackupPayload(
        exportDate: .distantPast,
        familyContacts: [],
        importantNumbers: [],
        householdPlans: [],
        householdRoles: [],
        supplies: [],
        drillCompletionDates: [:],
        paymentPreparedness: nil
    )

    func encodedData() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(self)
    }

    static func decode(from data: Data) throws -> DisasterBackupPayload {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(DisasterBackupPayload.self, from: data)
    }

    @MainActor
    func validateForImport() throws {
        for ids in [familyContacts.compactMap(\.id), importantNumbers.compactMap(\.id), householdPlans.compactMap(\.id), householdRoles.compactMap(\.id), supplies.compactMap(\.id)] {
            guard Set(ids).count == ids.count else { throw CocoaError(.fileReadCorruptFile) }
        }
        for contact in familyContacts {
            if let photo = contact.photoData {
                guard photo.count <= PhotoImportSupport.maxPortraitBytes else { throw DocumentLibraryError.tooLarge }
                _ = try PhotoImportSupport.image(photo, maxPixelSize: 1024)
            }
        }
        if let preferences {
            guard AppLanguage(rawValue: preferences.preferredLanguageCode) != nil,
                  ["system", "light", "dark"].contains(preferences.preferredAppearance) else { throw CocoaError(.fileReadCorruptFile) }
        }
        if let documentCopies {
            guard documentCopies.count <= ProtectedDocumentLibrary.maxDocuments,
                  Set(documentCopies.map { $0.record.id }).count == documentCopies.count,
                  documentCopies.reduce(0, { $0 + $1.pdfData.count }) <= ProtectedDocumentLibrary.maxTotalBytes else { throw DocumentLibraryError.libraryLimit }
            for copy in documentCopies { try ProtectedDocumentLibrary.validate(copy) }
        }
        let importedVersion = schemaVersion ?? 1
        guard importedVersion > 0, importedVersion <= Self.currentSchemaVersion else {
            throw DisasterBackupValidationError.unsupportedSchemaVersion(importedVersion)
        }

        if let householdMemberCount, !(1...12).contains(householdMemberCount) {
            throw DisasterBackupValidationError.invalidHouseholdMemberCount
        }

        if let householdProfile, !(1...12).contains(householdProfile.householdSize) {
            throw DisasterBackupValidationError.invalidHouseholdMemberCount
        }

        if let householdMemberCount,
           let householdProfile,
           householdMemberCount != householdProfile.householdSize {
            throw DisasterBackupValidationError.invalidHouseholdMemberCount
        }

        let containsData = !(documentCopies?.isEmpty ?? true)
            || householdMemberCount != nil
            || householdProfile != nil
            || !familyContacts.isEmpty
            || !importantNumbers.isEmpty
            || !householdPlans.isEmpty
            || !householdRoles.isEmpty
            || !supplies.isEmpty
            || !(drillCompletionDates?.isEmpty ?? true)
            || (paymentPreparedness?.completedCount ?? 0) > 0
            || !(shoppingListSelection?.isEmpty ?? true)
        guard containsData else {
            throw DisasterBackupValidationError.emptyBackup
        }

        let validLocations = Set([SupplyLocation.home.rawValue, SupplyLocation.car.rawValue])
        guard supplies.allSatisfy({ validLocations.contains($0.storageLocation) }) else {
            throw DisasterBackupValidationError.invalidSupplyLocation
        }
    }
}

enum DisasterBackupValidationError: Error, Equatable {
    case emptyBackup
    case invalidSupplyLocation
    case unsupportedSchemaVersion(Int)
    case invalidHouseholdMemberCount
}

struct FamilyContactSnapshot: Codable, Equatable {
    var name: String
    var role: String
    var phoneNumber: String
    var notes: String
    var isHouseholdMember: Bool? = nil
    var birthDate: Date? = nil
    var address: String? = nil
    var photoData: Data? = nil
    var id: UUID? = nil

}

struct ImportantNumberSnapshot: Codable, Equatable {
    var label: String
    var phoneNumber: String
    var notes: String
    var id: UUID? = nil

}

struct HouseholdPlanSnapshot: Codable, Equatable {
    var scenarioIdentifier: String?
    var reunionPoint: String
    var evacuationDestination: String
    var shelterZone: String
    var gasShutoffNote: String
    var medicalLead: String
    var petLead: String
    var familyPassword: String
    var alternativeAccommodation: String? = nil
    var familyFriendLocation: String? = nil
    var secondaryHome: String? = nil
    var safePlaceNote: String? = nil
    var waterStopcockNote: String? = nil
    var mainElectricalPanelNote: String? = nil
    var lastReviewedAt: Date? = nil

    var id: UUID? = nil

}

struct HouseholdRoleSnapshot: Codable, Equatable {
    var title: String
    var person: String
    var task: String
    var systemImage: String
    var id: UUID? = nil

}

struct SupplyItemSnapshot: Codable, Equatable {
    var name: String
    var detail: String
    var isPacked: Bool
    var storageLocation: String
    var quantity: String?
    var reviewDate: Date?

    var id: UUID? = nil

}

struct DisasterBackupDocument: Sendable {
    var payload: DisasterBackupPayload

    init(payload: DisasterBackupPayload) {
        self.payload = payload
    }
}

extension DisasterBackupDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else {
            throw CocoaError(.fileReadCorruptFile)
        }

        payload = try DisasterBackupPayload.decode(from: data)
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        return FileWrapper(regularFileWithContents: try payload.encodedData())
    }
}
