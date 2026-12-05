import Foundation

/// File references are relative to the current container; old absolute references
/// remain readable until their corresponding file can be migrated safely.
nonisolated struct V6PhotoFiles: Sendable {
    let photos: URL
    var root: URL { photos.deletingLastPathComponent() }
    var drafts: URL {
        photos.lastPathComponent == "Photos" ? root.appendingPathComponent("PhotoDrafts", isDirectory: true)
            : photos.appendingPathExtension("drafts")
    }

    func resolve(_ reference: String) -> URL? {
        guard !reference.isEmpty else { return nil }
        if reference.hasPrefix("/") {
            let old = URL(fileURLWithPath: reference)
            if FileManager.default.fileExists(atPath: old.path) { return old }
            let restored = photos.appendingPathComponent(old.lastPathComponent)
            return FileManager.default.fileExists(atPath: restored.path) ? restored : old
        }
        let parts = reference.split(separator: "/", omittingEmptySubsequences: false)
        guard parts.allSatisfy({ !$0.isEmpty && $0 != "." && $0 != ".." }),
              parts.first == "Photos" || parts.first == "PhotoDrafts" else { return nil }
        if parts.first == "Photos" { return photos.appendingPathComponent(parts.dropFirst().joined(separator: "/")) }
        return drafts.appendingPathComponent(parts.dropFirst().joined(separator: "/")).standardizedFileURL
    }

    func migratedReference(_ reference: String) -> String {
        guard reference.hasPrefix("/"), let url = resolve(reference),
              url.deletingLastPathComponent().standardizedFileURL == photos.standardizedFileURL,
              FileManager.default.fileExists(atPath: url.path) else { return reference }
        return "Photos/\(url.lastPathComponent)"
    }

    func writeDraft(_ data: Data, sessionID: UUID) throws -> String {
        try Task.checkCancellation()
        let directory = drafts.appendingPathComponent(sessionID.uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent("\(UUID().uuidString).jpg")
        do {
            try data.write(to: url, options: .atomic)
            try Task.checkCancellation()
            return "PhotoDrafts/\(sessionID.uuidString)/\(url.lastPathComponent)"
        } catch {
            try? FileManager.default.removeItem(at: url)
            throw error
        }
    }

    /// Copy first, then commit the snapshot. On failure, only this transaction's
    /// new files are removed; source drafts remain available for retry.
    func prepare(_ references: [String]) throws -> Promotion {
        var promotion = Promotion(references: [], created: [])
        do {
            for reference in references {
                try Task.checkCancellation()
                guard let source = resolve(reference), FileManager.default.fileExists(atPath: source.path) else {
                    throw CocoaError(.fileNoSuchFile)
                }
                if source.deletingLastPathComponent().standardizedFileURL == photos.standardizedFileURL {
                    promotion.references.append("Photos/\(source.lastPathComponent)")
                } else {
                    try FileManager.default.createDirectory(at: photos, withIntermediateDirectories: true)
                    let target = photos.appendingPathComponent("\(UUID().uuidString).jpg")
                    promotion.created.append(target)
                    try FileManager.default.copyItem(at: source, to: target)
                    try FileManager.default.setAttributes([.modificationDate: Date.now], ofItemAtPath: target.path)
                    promotion.references.append("Photos/\(target.lastPathComponent)")
                }
            }
            try Task.checkCancellation()
            return promotion
        } catch {
            promotion.rollback()
            throw error
        }
    }

    func discardSession(_ id: UUID) throws {
        let url = drafts.appendingPathComponent(id.uuidString, isDirectory: true)
        if FileManager.default.fileExists(atPath: url.path) { try FileManager.default.removeItem(at: url) }
    }

    func discardDraft(_ reference: String) throws {
        guard let url = resolve(reference), url.standardizedFileURL.path.hasPrefix(drafts.standardizedFileURL.path + "/") else { return }
        if FileManager.default.fileExists(atPath: url.path) { try FileManager.default.removeItem(at: url) }
    }

    /// Startup recovery has a grace period and never sweeps a directory outside
    /// this repository. Caller must provide references from valid save/backup data.
    func cleanOrphans(references: [String], olderThan cutoff: Date) throws {
        let protected = Set(references.compactMap(resolve).map { $0.standardizedFileURL.path })
        for directory in [photos, drafts] {
            guard let enumerator = FileManager.default.enumerator(at: directory,
                includingPropertiesForKeys: [.isRegularFileKey, .contentModificationDateKey], options: [.skipsHiddenFiles]) else { continue }
            for case let url as URL in enumerator {
                let values = try url.resourceValues(forKeys: [.isRegularFileKey, .contentModificationDateKey])
                guard values.isRegularFile == true, url.pathExtension.lowercased() == "jpg",
                      !protected.contains(url.standardizedFileURL.path),
                      let date = values.contentModificationDate, date < cutoff else { continue }
                try FileManager.default.removeItem(at: url)
            }
        }
    }

    struct Promotion: Sendable {
        var references: [String]
        var created: [URL]
        func rollback() { for url in created { try? FileManager.default.removeItem(at: url) } }
    }
}
