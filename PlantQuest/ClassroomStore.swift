import Combine
import Foundation

enum ClassroomAssignmentStatus: String, Codable, Equatable {
    case active
    case closed
}

struct ClassroomAssignment: Codable, Equatable, Identifiable {
    let id: UUID
    let questID: String
    let code: String
    let teacherName: String
    let createdAt: Date
    var status: ClassroomAssignmentStatus

    init(
        id: UUID = UUID(),
        questID: String,
        code: String,
        teacherName: String,
        createdAt: Date = .now,
        status: ClassroomAssignmentStatus = .active
    ) {
        self.id = id
        self.questID = questID
        self.code = code
        self.teacherName = teacherName
        self.createdAt = createdAt
        self.status = status
    }
}

struct ClassroomEnrollment: Codable, Equatable, Identifiable {
    let id: UUID
    let assignmentID: UUID
    let studentProfileID: UUID
    let studentAlias: String
    let joinedAt: Date

    init(
        id: UUID = UUID(),
        assignmentID: UUID,
        studentProfileID: UUID,
        studentAlias: String,
        joinedAt: Date = .now
    ) {
        self.id = id
        self.assignmentID = assignmentID
        self.studentProfileID = studentProfileID
        self.studentAlias = studentAlias
        self.joinedAt = joinedAt
    }
}

enum ClassroomRubricLevel: Int, Codable, CaseIterable, Identifiable {
    case needsSupport = 1
    case developing = 2
    case strong = 3
    case excellent = 4

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .needsSupport: "需要补充"
        case .developing: "基本完整"
        case .strong: "证据充分"
        case .excellent: "推理出色"
        }
    }
}

struct ClassroomReview: Codable, Equatable {
    var observation: ClassroomRubricLevel
    var evidence: ClassroomRubricLevel
    var reasoning: ClassroomRubricLevel
    var comment: String
    let reviewedAt: Date
}

struct ClassroomSubmission: Codable, Equatable, Identifiable {
    let id: UUID
    let assignmentID: UUID
    let questID: String
    let studentProfileID: UUID
    let studentAlias: String
    let session: QuestSession
    let submittedAt: Date
    let version: Int
    var review: ClassroomReview?

    init(
        id: UUID = UUID(),
        assignmentID: UUID,
        questID: String,
        studentProfileID: UUID,
        studentAlias: String,
        session: QuestSession,
        submittedAt: Date = .now,
        version: Int,
        review: ClassroomReview? = nil
    ) {
        self.id = id
        self.assignmentID = assignmentID
        self.questID = questID
        self.studentProfileID = studentProfileID
        self.studentAlias = studentAlias
        self.session = session
        self.submittedAt = submittedAt
        self.version = version
        self.review = review
    }
}

enum ClassroomJoinResult: Equatable {
    case joined(ClassroomAssignment)
    case alreadyJoined(ClassroomAssignment)
    case invalidCode
    case closed
}

private struct ClassroomSnapshot: Codable {
    var assignments: [ClassroomAssignment] = []
    var enrollments: [ClassroomEnrollment] = []
    var submissions: [ClassroomSubmission] = []
}

@MainActor
final class ClassroomStore: ObservableObject {
    private enum StorageKey {
        static let snapshot = "plantQuest.classroom.snapshot.v1"
    }

    private let defaults: UserDefaults

    @Published private(set) var assignments: [ClassroomAssignment]
    @Published private(set) var enrollments: [ClassroomEnrollment]
    @Published private(set) var submissions: [ClassroomSubmission]

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let restored = defaults.data(forKey: StorageKey.snapshot)
            .flatMap { try? JSONDecoder().decode(ClassroomSnapshot.self, from: $0) }
            ?? ClassroomSnapshot()
        assignments = restored.assignments
        enrollments = restored.enrollments
        submissions = restored.submissions
    }

    @discardableResult
    func publish(
        questID: String,
        teacherName: String,
        code requestedCode: String? = nil
    ) -> ClassroomAssignment {
        let code = availableCode(requestedCode)
        let assignment = ClassroomAssignment(
            questID: questID,
            code: code,
            teacherName: teacherName
        )
        assignments.append(assignment)
        persist()
        return assignment
    }

    func setStatus(
        _ status: ClassroomAssignmentStatus,
        for assignmentID: UUID
    ) {
        guard let index = assignments.firstIndex(where: { $0.id == assignmentID }) else {
            return
        }
        assignments[index].status = status
        persist()
    }

    func assignment(id: UUID) -> ClassroomAssignment? {
        assignments.first { $0.id == id }
    }

    func assignment(code: String) -> ClassroomAssignment? {
        let normalized = Self.normalizedCode(code)
        return assignments.first { $0.code == normalized }
    }

    func join(
        code: String,
        student: InvestigatorProfile
    ) -> ClassroomJoinResult {
        guard let assignment = assignment(code: code) else {
            return .invalidCode
        }
        guard assignment.status == .active else {
            return .closed
        }
        if enrollments.contains(where: {
            $0.assignmentID == assignment.id && $0.studentProfileID == student.id
        }) {
            return .alreadyJoined(assignment)
        }

        enrollments.append(
            ClassroomEnrollment(
                assignmentID: assignment.id,
                studentProfileID: student.id,
                studentAlias: student.nickname
            )
        )
        persist()
        return .joined(assignment)
    }

    func assignments(for studentProfileID: UUID) -> [ClassroomAssignment] {
        let joinedIDs = Set(
            enrollments
                .filter { $0.studentProfileID == studentProfileID }
                .map(\.assignmentID)
        )
        return assignments
            .filter { joinedIDs.contains($0.id) }
            .sorted { $0.createdAt > $1.createdAt }
    }

    func participantCount(for assignmentID: UUID) -> Int {
        Set(
            enrollments
                .filter { $0.assignmentID == assignmentID }
                .map(\.studentProfileID)
        ).count
    }

    func submissions(for assignmentID: UUID) -> [ClassroomSubmission] {
        submissions
            .filter { $0.assignmentID == assignmentID }
            .sorted { $0.submittedAt > $1.submittedAt }
    }

    func latestSubmission(
        assignmentID: UUID,
        studentProfileID: UUID
    ) -> ClassroomSubmission? {
        submissions
            .filter {
                $0.assignmentID == assignmentID
                    && $0.studentProfileID == studentProfileID
            }
            .max { $0.version < $1.version }
    }

    @discardableResult
    func submit(
        assignment: ClassroomAssignment,
        student: InvestigatorProfile,
        session: QuestSession
    ) -> ClassroomSubmission? {
        guard
            session.questID == assignment.questID,
            session.stage == .completed,
            enrollments.contains(where: {
                $0.assignmentID == assignment.id
                    && $0.studentProfileID == student.id
            })
        else {
            return nil
        }

        let nextVersion = submissions
            .filter {
                $0.assignmentID == assignment.id
                    && $0.studentProfileID == student.id
            }
            .map(\.version)
            .max()
            .map { $0 + 1 } ?? 1
        let submission = ClassroomSubmission(
            assignmentID: assignment.id,
            questID: assignment.questID,
            studentProfileID: student.id,
            studentAlias: student.nickname,
            session: session,
            version: nextVersion
        )
        submissions.append(submission)
        persist()
        return submission
    }

    func review(
        submissionID: UUID,
        observation: ClassroomRubricLevel,
        evidence: ClassroomRubricLevel,
        reasoning: ClassroomRubricLevel,
        comment: String
    ) {
        guard let index = submissions.firstIndex(where: { $0.id == submissionID }) else {
            return
        }
        submissions[index].review = ClassroomReview(
            observation: observation,
            evidence: evidence,
            reasoning: reasoning,
            comment: String(
                comment.trimmingCharacters(in: .whitespacesAndNewlines).prefix(160)
            ),
            reviewedAt: .now
        )
        persist()
    }

    func deleteAllClassroomData() {
        assignments = []
        enrollments = []
        submissions = []
        defaults.removeObject(forKey: StorageKey.snapshot)
    }

    @discardableResult
    func seedDemoClassroom(
        teacherName: String,
        currentStudent: InvestigatorProfile? = nil
    ) -> ClassroomAssignment {
        if let existing = assignment(code: "381726") {
            return existing
        }

        let quest = SampleContent.flagshipQuest
        let assignment = ClassroomAssignment(
            questID: quest.id,
            code: "381726",
            teacherName: teacherName
        )
        assignments.append(assignment)

        let demoStudents = [
            InvestigatorProfile(nickname: "小满", avatar: .flower),
            InvestigatorProfile(nickname: "松果", avatar: .mountain),
            InvestigatorProfile(nickname: "青禾", avatar: .bird)
        ]
        let participants = currentStudent.map { [$0] + demoStudents } ?? demoStudents
        enrollments.append(contentsOf: participants.map {
            ClassroomEnrollment(
                assignmentID: assignment.id,
                studentProfileID: $0.id,
                studentAlias: $0.nickname
            )
        })

        for (index, student) in demoStudents.enumerated() {
            var session = QuestSession(questID: quest.id)
            session.stage = .completed
            session.collectedEvidenceIDs = Set(quest.evidence.map(\.id))
            session.selectedSuspectID = quest.recommendedSuspectID
            session.startedAt = Date().addingTimeInterval(-Double(1_800 + index * 320))
            session.completedAt = Date().addingTimeInterval(-Double(900 + index * 180))
            var submission = ClassroomSubmission(
                assignmentID: assignment.id,
                questID: quest.id,
                studentProfileID: student.id,
                studentAlias: student.nickname,
                session: session,
                version: 1
            )
            if index < 2 {
                submission.review = ClassroomReview(
                    observation: index == 0 ? .excellent : .strong,
                    evidence: .strong,
                    reasoning: index == 0 ? .excellent : .developing,
                    comment: index == 0
                        ? "叶缘和近地环境记录得很清楚，结论与证据能对应起来。"
                        : "证据收集完整。再说明为什么能排除甲虫，推理会更有说服力。",
                    reviewedAt: .now
                )
            }
            submissions.append(submission)
        }
        persist()
        return assignment
    }

    private func availableCode(_ requestedCode: String?) -> String {
        if let requestedCode {
            let normalized = Self.normalizedCode(requestedCode)
            if normalized.count == 6, assignment(code: normalized) == nil {
                return normalized
            }
        }

        for _ in 0..<30 {
            let candidate = String(format: "%06d", Int.random(in: 0...999_999))
            if assignment(code: candidate) == nil {
                return candidate
            }
        }
        return String(UUID().uuidString.filter(\.isNumber).prefix(6)).paddingToSixDigits()
    }

    private static func normalizedCode(_ value: String) -> String {
        String(value.filter(\.isNumber).prefix(6))
    }

    private func persist() {
        let snapshot = ClassroomSnapshot(
            assignments: assignments,
            enrollments: enrollments,
            submissions: submissions
        )
        if let data = try? JSONEncoder().encode(snapshot) {
            defaults.set(data, forKey: StorageKey.snapshot)
        }
    }
}

private extension String {
    func paddingToSixDigits() -> String {
        let digits = filter(\.isNumber)
        return String((digits + "000000").prefix(6))
    }
}
