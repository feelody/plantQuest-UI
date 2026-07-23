import Combine
import Foundation

final class AppState: ObservableObject {
    private enum Key {
        static let completedQuestIDs = "completedQuestIDs"
        static let collectedEvidenceCount = "collectedEvidenceCount"
        static let evidencePhotoPaths = "evidencePhotoPaths"
    }

    private let defaults: UserDefaults

    @Published private(set) var completedQuestIDs: Set<String>
    @Published private(set) var collectedEvidenceCount: Int
    @Published private(set) var evidencePhotoPaths: [String: String]

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        completedQuestIDs = Set(defaults.stringArray(forKey: Key.completedQuestIDs) ?? [])
        collectedEvidenceCount = defaults.integer(forKey: Key.collectedEvidenceCount)
        evidencePhotoPaths = defaults.dictionary(forKey: Key.evidencePhotoPaths) as? [String: String] ?? [:]
    }

    var completedQuestCount: Int {
        completedQuestIDs.count
    }

    func hasCompleted(_ questID: String) -> Bool {
        completedQuestIDs.contains(questID)
    }

    func recordCompletion(
        of questID: String,
        evidenceCount: Int,
        photoPaths: [String: String] = [:]
    ) {
        let isNewCompletion = completedQuestIDs.insert(questID).inserted
        if isNewCompletion {
            collectedEvidenceCount += evidenceCount
        }
        evidencePhotoPaths.merge(photoPaths) { _, new in new }
        persist()
    }

    private func persist() {
        defaults.set(Array(completedQuestIDs).sorted(), forKey: Key.completedQuestIDs)
        defaults.set(collectedEvidenceCount, forKey: Key.collectedEvidenceCount)
        defaults.set(evidencePhotoPaths, forKey: Key.evidencePhotoPaths)
    }
}
