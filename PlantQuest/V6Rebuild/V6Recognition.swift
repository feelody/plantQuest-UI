import Foundation
import UIKit

nonisolated struct V6RecognitionInput: Sendable {
    let photoID: UUID
    var imageData: Data? = nil
    var fileURL: URL? = nil
    let crop: CGRect
}

protocol V6PlantRecognizing: Sendable {
    nonisolated func recognize(photos: [V6RecognitionInput], evidenceRound: Int) async throws -> V6RecognitionOutcome
}

enum V6PhotoStorage {
    private static let writer = V6PhotoWriter()

    static func saveAsync(_ image: UIImage, files: V6PhotoFiles, sessionID: UUID) async throws -> String {
        try await writer.save(image, files: files, sessionID: sessionID)
    }

    static func prepare(_ references: [String], files: V6PhotoFiles) async throws -> V6PhotoFiles.Promotion {
        try await writer.prepare(references, files: files)
    }

    static func discardSession(_ id: UUID, files: V6PhotoFiles) async {
        await writer.discardSession(id, files: files)
    }

    static func discardDraft(_ reference: String, files: V6PhotoFiles) async {
        await writer.discardDraft(reference, files: files)
    }

    static func cleanOrphans(references: [String], files: V6PhotoFiles, olderThan cutoff: Date) async {
        await writer.cleanOrphans(references: references, files: files, olderThan: cutoff)
    }
}

/// Serializes JPEG encoding, draft cleanup and promotion. A closed session cannot
/// be written again, even if its save task was queued before the view disappeared.
private actor V6PhotoWriter {
    private var closedSessions: Set<UUID> = []

    func save(_ image: UIImage, files: V6PhotoFiles, sessionID: UUID) throws -> String {
        guard !closedSessions.contains(sessionID) else { throw CancellationError() }
        try Task.checkCancellation()
        guard let data = image.jpegData(compressionQuality: 0.95) else {
            throw CocoaError(.fileWriteInapplicableStringEncoding)
        }
        return try files.writeDraft(data, sessionID: sessionID)
    }

    func prepare(_ references: [String], files: V6PhotoFiles) throws -> V6PhotoFiles.Promotion {
        try files.prepare(references)
    }

    func discardSession(_ id: UUID, files: V6PhotoFiles) {
        closedSessions.insert(id)
        try? files.discardSession(id)
    }

    func discardDraft(_ reference: String, files: V6PhotoFiles) { try? files.discardDraft(reference) }
    func cleanOrphans(references: [String], files: V6PhotoFiles, olderThan cutoff: Date) {
        try? files.cleanOrphans(references: references, olderThan: cutoff)
    }
}
