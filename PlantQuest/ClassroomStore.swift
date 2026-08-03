import Combine
import Foundation

enum ClassroomAssignmentStatus: String, Codable, Equatable {
    case active
    case closed
}

struct Classroom: Codable, Equatable, Identifiable {
    let id: UUID
    var name: String
    var code: String
    let teacherName: String
    let createdAt: Date

    init(
        id: UUID = UUID(),
        name: String,
        code: String,
        teacherName: String,
        createdAt: Date = .now
    ) {
        self.id = id
        self.name = name
        self.code = code
        self.teacherName = teacherName
        self.createdAt = createdAt
    }
}

struct ClassroomMembership: Codable, Equatable, Identifiable {
    let id: UUID
    let classroomID: UUID
    let studentProfileID: UUID
    let studentAlias: String
    let joinedAt: Date

    init(
        id: UUID = UUID(),
        classroomID: UUID,
        studentProfileID: UUID,
        studentAlias: String,
        joinedAt: Date = .now
    ) {
        self.id = id
        self.classroomID = classroomID
        self.studentProfileID = studentProfileID
        self.studentAlias = studentAlias
        self.joinedAt = joinedAt
    }
}

struct ClassroomAssignment: Codable, Equatable, Identifiable {
    let id: UUID
    var classroomID: UUID?
    let questID: String
    let code: String
    let teacherName: String
    let createdAt: Date
    var status: ClassroomAssignmentStatus

    init(
        id: UUID = UUID(),
        classroomID: UUID? = nil,
        questID: String,
        code: String,
        teacherName: String,
        createdAt: Date = .now,
        status: ClassroomAssignmentStatus = .active
    ) {
        self.id = id
        self.classroomID = classroomID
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
    case joined(Classroom)
    case alreadyJoined(Classroom)
    case invalidCode
}

private struct ClassroomSnapshot: Codable {
    var classrooms: [Classroom] = []
    var memberships: [ClassroomMembership] = []
    var assignments: [ClassroomAssignment] = []
    var enrollments: [ClassroomEnrollment] = []
    var submissions: [ClassroomSubmission] = []

    private enum CodingKeys: String, CodingKey {
        case classrooms
        case memberships
        case assignments
        case enrollments
        case submissions
    }

    init(
        classrooms: [Classroom] = [],
        memberships: [ClassroomMembership] = [],
        assignments: [ClassroomAssignment] = [],
        enrollments: [ClassroomEnrollment] = [],
        submissions: [ClassroomSubmission] = []
    ) {
        self.classrooms = classrooms
        self.memberships = memberships
        self.assignments = assignments
        self.enrollments = enrollments
        self.submissions = submissions
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        classrooms = try container.decodeIfPresent([Classroom].self, forKey: .classrooms) ?? []
        memberships = try container.decodeIfPresent(
            [ClassroomMembership].self,
            forKey: .memberships
        ) ?? []
        assignments = try container.decodeIfPresent(
            [ClassroomAssignment].self,
            forKey: .assignments
        ) ?? []
        enrollments = try container.decodeIfPresent(
            [ClassroomEnrollment].self,
            forKey: .enrollments
        ) ?? []
        submissions = try container.decodeIfPresent(
            [ClassroomSubmission].self,
            forKey: .submissions
        ) ?? []
    }
}

@MainActor
final class ClassroomStore: ObservableObject {
    private enum StorageKey {
        static let snapshot = "plantQuest.classroom.snapshot.v1"
    }

    private let defaults: UserDefaults

    @Published private(set) var classrooms: [Classroom]
    @Published private(set) var memberships: [ClassroomMembership]
    @Published private(set) var assignments: [ClassroomAssignment]
    @Published private(set) var enrollments: [ClassroomEnrollment]
    @Published private(set) var submissions: [ClassroomSubmission]

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let restored = defaults.data(forKey: StorageKey.snapshot)
            .flatMap { try? JSONDecoder().decode(ClassroomSnapshot.self, from: $0) }
            ?? ClassroomSnapshot()
        classrooms = restored.classrooms
        memberships = restored.memberships
        assignments = restored.assignments
        enrollments = restored.enrollments
        submissions = restored.submissions
        migrateLegacyEnrollmentsIfNeeded()
    }

    @discardableResult
    func createClassroom(
        name: String,
        teacherName: String,
        code requestedCode: String? = nil
    ) -> Classroom {
        let normalizedName = String(
            name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(20)
        )
        let classroom = Classroom(
            name: normalizedName.isEmpty ? "自然观察班" : normalizedName,
            code: availableClassroomCode(requestedCode),
            teacherName: teacherName
        )
        classrooms.append(classroom)
        persist()
        return classroom
    }

    func primaryClassroom(for teacherName: String) -> Classroom? {
        classrooms
            .filter { $0.teacherName == teacherName }
            .sorted { $0.createdAt < $1.createdAt }
            .first
    }

    @discardableResult
    func ensurePrimaryClassroom(for teacherName: String) -> Classroom {
        primaryClassroom(for: teacherName)
            ?? createClassroom(name: "自然观察班", teacherName: teacherName)
    }

    func classroom(code: String) -> Classroom? {
        let normalized = Self.normalizedCode(code)
        return classrooms.first { $0.code == normalized }
    }

    func classroom(id: UUID) -> Classroom? {
        classrooms.first { $0.id == id }
    }

    func classrooms(for studentProfileID: UUID) -> [Classroom] {
        let joinedIDs = Set(
            memberships
                .filter { $0.studentProfileID == studentProfileID }
                .map(\.classroomID)
        )
        return classrooms
            .filter { joinedIDs.contains($0.id) }
            .sorted { $0.createdAt < $1.createdAt }
    }

    func joinClassroom(
        code: String,
        student: InvestigatorProfile
    ) -> ClassroomJoinResult {
        let normalized = Self.normalizedCode(code)
        guard normalized.count == 6, let classroom = classroom(code: normalized) else {
            return .invalidCode
        }
        if memberships.contains(where: {
            $0.classroomID == classroom.id && $0.studentProfileID == student.id
        }) {
            return .alreadyJoined(classroom)
        }
        memberships.append(
            ClassroomMembership(
                classroomID: classroom.id,
                studentProfileID: student.id,
                studentAlias: student.nickname
            )
        )
        persist()
        return .joined(classroom)
    }

    func leaveClassroom(
        classroomID: UUID,
        studentProfileID: UUID
    ) {
        let previousCount = memberships.count
        memberships.removeAll {
            $0.classroomID == classroomID
                && $0.studentProfileID == studentProfileID
        }
        guard memberships.count != previousCount else { return }
        persist()
    }

    @discardableResult
    func publish(
        questID: String,
        teacherName: String,
        classroomID: UUID? = nil
    ) -> ClassroomAssignment {
        let targetClassroom = classroomID.flatMap { requestedID in
            classrooms.first { $0.id == requestedID }
        } ?? ensurePrimaryClassroom(for: teacherName)
        if let existing = activeAssignment(
            questID: questID,
            classroomID: targetClassroom.id
        ) {
            return existing
        }
        let assignment = ClassroomAssignment(
            classroomID: targetClassroom.id,
            questID: questID,
            code: availableLegacyAssignmentCode(),
            teacherName: teacherName
        )
        assignments.append(assignment)
        persist()
        return assignment
    }

    func activeAssignment(
        questID: String,
        classroomID: UUID
    ) -> ClassroomAssignment? {
        assignments.first {
            $0.questID == questID
                && $0.classroomID == classroomID
                && $0.status == .active
        }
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

    func assignments(for studentProfileID: UUID) -> [ClassroomAssignment] {
        let joinedClassroomIDs = Set(
            memberships
                .filter { $0.studentProfileID == studentProfileID }
                .map(\.classroomID)
        )
        return assignments
            .filter { assignment in
                guard let classroomID = assignment.classroomID else { return false }
                return joinedClassroomIDs.contains(classroomID)
            }
            .sorted { $0.createdAt > $1.createdAt }
    }

    func participantCount(for assignmentID: UUID) -> Int {
        if
            let classroomID = assignment(id: assignmentID)?.classroomID
        {
            return Set(
                memberships
                    .filter { $0.classroomID == classroomID }
                    .map(\.studentProfileID)
            ).count
        }
        return Set(
            enrollments
                .filter { $0.assignmentID == assignmentID }
                .map(\.studentProfileID)
        ).count
    }

    func participantCount(forClassroom classroomID: UUID) -> Int {
        Set(
            memberships
                .filter { $0.classroomID == classroomID }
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
            canSubmit(assignment: assignment, studentProfileID: student.id)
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
        classrooms = []
        memberships = []
        assignments = []
        enrollments = []
        submissions = []
        defaults.removeObject(forKey: StorageKey.snapshot)
    }

    @discardableResult
    func seedDemoClassroom(
        teacherName: String,
        currentStudent: InvestigatorProfile? = nil
    ) -> Classroom {
        let quest = SampleContent.flagshipQuest
        let visibleClassroom = ensurePrimaryClassroom(for: teacherName)
        guard let classroomIndex = classrooms.firstIndex(
            where: { $0.id == visibleClassroom.id }
        ) else {
            return visibleClassroom
        }

        classrooms[classroomIndex].name = "校园自然观察班"
        if classroom(code: "381726") == nil || visibleClassroom.code == "381726" {
            classrooms[classroomIndex].code = "381726"
        }
        let classroom = classrooms[classroomIndex]

        let assignment: ClassroomAssignment
        if let assignmentIndex = assignments.firstIndex(where: {
            $0.classroomID == classroom.id && $0.questID == quest.id
        }) {
            assignments[assignmentIndex].status = .active
            assignment = assignments[assignmentIndex]
        } else {
            assignment = ClassroomAssignment(
                classroomID: classroom.id,
                questID: quest.id,
                code: availableLegacyAssignmentCode(),
                teacherName: teacherName
            )
            assignments.append(assignment)
        }

        let demoStudents = [
            InvestigatorProfile(nickname: "小满", avatar: .flower),
            InvestigatorProfile(nickname: "松果", avatar: .mountain),
            InvestigatorProfile(nickname: "青禾", avatar: .bird)
        ]
        let participants = currentStudent.map { [$0] + demoStudents } ?? demoStudents
        for student in participants where !memberships.contains(where: {
            $0.classroomID == classroom.id
                && (
                    $0.studentProfileID == student.id
                        || $0.studentAlias == student.nickname
                )
        }) {
            memberships.append(
                ClassroomMembership(
                    classroomID: classroom.id,
                    studentProfileID: student.id,
                    studentAlias: student.nickname
                )
            )
        }

        for (index, student) in demoStudents.enumerated() where !submissions.contains(where: {
            $0.assignmentID == assignment.id && $0.studentAlias == student.nickname
        }) {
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
        return classroom
    }

    private func availableClassroomCode(_ requestedCode: String?) -> String {
        if let requestedCode {
            let normalized = Self.normalizedCode(requestedCode)
            if normalized.count == 6, classroom(code: normalized) == nil {
                return normalized
            }
        }

        for _ in 0..<30 {
            let candidate = String(format: "%06d", Int.random(in: 0...999_999))
            if classroom(code: candidate) == nil {
                return candidate
            }
        }
        return String(UUID().uuidString.filter(\.isNumber).prefix(6)).paddingToSixDigits()
    }

    private func availableLegacyAssignmentCode() -> String {
        for _ in 0..<30 {
            let candidate = String(format: "%06d", Int.random(in: 0...999_999))
            if !assignments.contains(where: { $0.code == candidate }) {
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
            classrooms: classrooms,
            memberships: memberships,
            assignments: assignments,
            enrollments: enrollments,
            submissions: submissions
        )
        if let data = try? JSONEncoder().encode(snapshot) {
            defaults.set(data, forKey: StorageKey.snapshot)
        }
    }

    private func canSubmit(
        assignment: ClassroomAssignment,
        studentProfileID: UUID
    ) -> Bool {
        if let classroomID = assignment.classroomID {
            return memberships.contains {
                $0.classroomID == classroomID
                    && $0.studentProfileID == studentProfileID
            }
        }
        return enrollments.contains {
            $0.assignmentID == assignment.id
                && $0.studentProfileID == studentProfileID
        }
    }

    private func migrateLegacyEnrollmentsIfNeeded() {
        guard classrooms.isEmpty, !assignments.isEmpty else { return }

        let teacherNames = Set(assignments.map(\.teacherName))
        for teacherName in teacherNames {
            let teacherAssignments = assignments.filter { $0.teacherName == teacherName }
            let preferredCode = teacherAssignments
                .first(where: { $0.code == "381726" })?.code
            let classroom = Classroom(
                name: preferredCode == nil ? "已迁移的自然观察班" : "校园自然观察班",
                code: preferredCode ?? availableClassroomCode(nil),
                teacherName: teacherName,
                createdAt: teacherAssignments.map(\.createdAt).min() ?? .now
            )
            classrooms.append(classroom)

            let assignmentIDs = Set(teacherAssignments.map(\.id))
            for index in assignments.indices where assignmentIDs.contains(assignments[index].id) {
                assignments[index].classroomID = classroom.id
            }

            let teacherEnrollments = enrollments.filter {
                assignmentIDs.contains($0.assignmentID)
            }
            for enrollment in teacherEnrollments where !memberships.contains(where: {
                $0.classroomID == classroom.id
                    && $0.studentProfileID == enrollment.studentProfileID
            }) {
                memberships.append(
                    ClassroomMembership(
                        classroomID: classroom.id,
                        studentProfileID: enrollment.studentProfileID,
                        studentAlias: enrollment.studentAlias,
                        joinedAt: enrollment.joinedAt
                    )
                )
            }
        }
        persist()
    }
}

private extension String {
    func paddingToSixDigits() -> String {
        let digits = filter(\.isNumber)
        return String((digits + "000000").prefix(6))
    }
}
