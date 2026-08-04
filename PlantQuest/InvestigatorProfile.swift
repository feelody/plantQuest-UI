import Combine
import Foundation
import SwiftUI
import UIKit

enum AppUserRole: String, Codable, CaseIterable, Identifiable {
    case student
    case teacher

    var id: String { rawValue }

    var title: String {
        switch self {
        case .student: "学生"
        case .teacher: "教师"
        }
    }
}

struct TeacherProfile: Codable, Equatable, Identifiable {
    let id: UUID
    var displayName: String
    var school: String
    var subject: String
    let createdAt: Date

    init(
        id: UUID = UUID(),
        displayName: String,
        school: String = "",
        subject: String = "科学与自然教育",
        createdAt: Date = .now
    ) {
        self.id = id
        self.displayName = displayName
        self.school = school
        self.subject = subject
        self.createdAt = createdAt
    }

    var schoolDisplayName: String {
        school.isEmpty ? "未填写学校" : school
    }
}

struct InvestigatorProfile: Codable, Equatable, Identifiable {
    enum Avatar: String, Codable, CaseIterable, Identifiable {
        case leaf
        case binoculars
        case ladybug
        case mountain
        case sparkle
        case flower
        case bird
        case tree
        case ant
        case paw

        var id: String { rawValue }

        var symbol: String {
            switch self {
            case .leaf:
                "leaf.fill"
            case .binoculars:
                "binoculars.fill"
            case .ladybug:
                "ladybug.fill"
            case .mountain:
                "mountain.2.fill"
            case .sparkle:
                "sparkles"
            case .flower:
                "camera.macro"
            case .bird:
                "bird.fill"
            case .tree:
                "tree.fill"
            case .ant:
                "ant.fill"
            case .paw:
                "pawprint.fill"
            }
        }

        var title: String {
            switch self {
            case .leaf:
                "新叶"
            case .binoculars:
                "远望"
            case .ladybug:
                "瓢虫"
            case .mountain:
                "山野"
            case .sparkle:
                "灵光"
            case .flower:
                "花信"
            case .bird:
                "飞羽"
            case .tree:
                "森木"
            case .ant:
                "小蚁"
            case .paw:
                "足迹"
            }
        }

        var accent: Color {
            switch self {
            case .leaf:
                PQColor.moss
            case .binoculars:
                PQColor.sky
            case .ladybug:
                PQColor.terracotta
            case .mountain:
                PQColor.iris
            case .sparkle:
                PQColor.sunlight
            case .flower:
                Color(red: 0.84, green: 0.38, blue: 0.48)
            case .bird:
                PQColor.sky
            case .tree:
                PQColor.forest
            case .ant:
                PQColor.commissionOrange
            case .paw:
                PQColor.iris
            }
        }
    }

    let id: UUID
    var nickname: String
    var school: String
    var avatar: Avatar
    var customAvatarData: Data?
    var isGuest: Bool
    let createdAt: Date

    init(
        id: UUID = UUID(),
        nickname: String,
        school: String = "",
        avatar: Avatar = .leaf,
        customAvatarData: Data? = nil,
        isGuest: Bool = false,
        createdAt: Date = .now
    ) {
        self.id = id
        self.nickname = nickname
        self.school = school
        self.avatar = avatar
        self.customAvatarData = customAvatarData
        self.isGuest = isGuest
        self.createdAt = createdAt
    }

    static var guest: InvestigatorProfile {
        InvestigatorProfile(
            nickname: "小小观察员",
            avatar: .leaf,
            isGuest: true
        )
    }

    var schoolDisplayName: String {
        school.isEmpty ? "校园自然调查局" : school
    }
}

@MainActor
final class InvestigatorProfileStore: ObservableObject {
    private enum StorageKey {
        static let profile = "investigatorProfile.v1"
        static let isSignedIn = "investigatorProfile.isSignedIn"
        static let currentRole = "appIdentity.currentRole.v1"
        static let teacherProfile = "teacherProfile.v1"
    }

    private let defaults: UserDefaults

    @Published private(set) var profile: InvestigatorProfile?
    @Published private(set) var teacherProfile: TeacherProfile?
    @Published private(set) var currentRole: AppUserRole?
    @Published private(set) var isSignedIn: Bool

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let restoredProfile = defaults.data(forKey: StorageKey.profile)
            .flatMap { try? JSONDecoder().decode(InvestigatorProfile.self, from: $0) }
        let restoredTeacherProfile = defaults.data(forKey: StorageKey.teacherProfile)
            .flatMap { try? JSONDecoder().decode(TeacherProfile.self, from: $0) }
        let restoredRole = defaults.string(forKey: StorageKey.currentRole)
            .flatMap(AppUserRole.init(rawValue:))
        let legacyWasSignedIn = restoredProfile != nil
            && defaults.bool(forKey: StorageKey.isSignedIn)

        profile = restoredProfile
        teacherProfile = restoredTeacherProfile

        if
            restoredRole == .teacher,
            restoredTeacherProfile != nil,
            defaults.bool(forKey: StorageKey.isSignedIn)
        {
            currentRole = .teacher
            isSignedIn = true
        } else if
            restoredRole == .student,
            restoredProfile != nil,
            defaults.bool(forKey: StorageKey.isSignedIn)
        {
            currentRole = .student
            isSignedIn = true
        } else if legacyWasSignedIn {
            // Existing installations predate roles; preserve their signed-in
            // state and treat the existing investigator as a student.
            currentRole = .student
            isSignedIn = true
            persist()
        } else {
            currentRole = nil
            isSignedIn = false
        }
    }

    var hasStudentProfile: Bool { profile != nil }
    var hasTeacherProfile: Bool { teacherProfile != nil }

    @discardableResult
    func createProfile(
        nickname: String,
        school: String,
        avatar: InvestigatorProfile.Avatar,
        customAvatarData: Data? = nil
    ) -> Bool {
        let normalizedNickname = Self.normalized(nickname, limit: 12)
        guard !normalizedNickname.isEmpty else { return false }

        profile = InvestigatorProfile(
            nickname: normalizedNickname,
            school: Self.normalized(school, limit: 24),
            avatar: avatar,
            customAvatarData: customAvatarData
        )
        currentRole = .student
        isSignedIn = true
        persist()
        return true
    }

    func continueAsGuest() {
        profile = .guest
        currentRole = .student
        isSignedIn = true
        persist()
    }

    func resumeExistingProfile() {
        guard profile != nil else { return }
        currentRole = .student
        isSignedIn = true
        persist()
    }

    @discardableResult
    func updateProfile(
        nickname: String,
        school: String,
        avatar: InvestigatorProfile.Avatar,
        customAvatarData: Data? = nil
    ) -> Bool {
        let normalizedNickname = Self.normalized(nickname, limit: 12)
        guard !normalizedNickname.isEmpty, var current = profile else {
            return false
        }

        current.nickname = normalizedNickname
        current.school = Self.normalized(school, limit: 24)
        current.avatar = avatar
        current.customAvatarData = customAvatarData
        current.isGuest = false
        profile = current
        persist()
        return true
    }

    func signOut() {
        currentRole = nil
        isSignedIn = false
        persist()
    }

    @discardableResult
    func createTeacherProfile(
        displayName: String,
        school: String,
        subject: String
    ) -> Bool {
        let normalizedName = Self.normalized(displayName, limit: 12)
        guard !normalizedName.isEmpty else { return false }

        teacherProfile = TeacherProfile(
            displayName: normalizedName,
            school: Self.normalized(school, limit: 30),
            subject: Self.normalized(subject, limit: 24).isEmpty
                ? "科学与自然教育"
                : Self.normalized(subject, limit: 24)
        )
        currentRole = .teacher
        isSignedIn = true
        persist()
        return true
    }

    func resumeTeacherProfile() {
        guard teacherProfile != nil else { return }
        currentRole = .teacher
        isSignedIn = true
        persist()
    }

    @discardableResult
    func switchRole(to role: AppUserRole) -> Bool {
        // Role switching belongs to an authenticated session. After signing
        // out, the identity gateway must show the saved-account picker so the
        // user explicitly chooses whether to resume or create a profile.
        guard isSignedIn else { return false }
        let canSwitch = role == .student ? profile != nil : teacherProfile != nil
        guard canSwitch else { return false }
        currentRole = role
        isSignedIn = true
        persist()
        return true
    }

    func deleteLocalProfile() {
        profile = nil
        if currentRole == .student {
            currentRole = nil
            isSignedIn = false
        }
        defaults.removeObject(forKey: StorageKey.profile)
        persist()
    }

    func deleteTeacherProfile() {
        teacherProfile = nil
        if currentRole == .teacher {
            currentRole = nil
            isSignedIn = false
        }
        defaults.removeObject(forKey: StorageKey.teacherProfile)
        persist()
    }

    private func persist() {
        if
            let profile,
            let data = try? JSONEncoder().encode(profile)
        {
            defaults.set(data, forKey: StorageKey.profile)
        } else {
            defaults.removeObject(forKey: StorageKey.profile)
        }
        if
            let teacherProfile,
            let data = try? JSONEncoder().encode(teacherProfile)
        {
            defaults.set(data, forKey: StorageKey.teacherProfile)
        } else {
            defaults.removeObject(forKey: StorageKey.teacherProfile)
        }
        if let currentRole {
            defaults.set(currentRole.rawValue, forKey: StorageKey.currentRole)
        } else {
            defaults.removeObject(forKey: StorageKey.currentRole)
        }
        defaults.set(isSignedIn, forKey: StorageKey.isSignedIn)
    }

    private static func normalized(_ text: String, limit: Int) -> String {
        String(
            text
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .prefix(limit)
        )
    }
}

struct InvestigatorAvatarView: View {
    let profile: InvestigatorProfile
    var size: CGFloat = 72
    var showsLevel: Int?

    var body: some View {
        ZStack {
            if
                let customAvatarData = profile.customAvatarData,
                let image = UIImage(data: customAvatarData)
            {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: size, height: size)
                    .clipShape(Circle())
                    .overlay {
                        Circle()
                            .stroke(.white.opacity(0.72), lineWidth: max(2, size * 0.035))
                    }
            } else {
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [
                                profile.avatar.accent.opacity(0.96),
                                profile.avatar.accent.opacity(0.68)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )

                Circle()
                    .stroke(.white.opacity(0.58), lineWidth: max(2, size * 0.035))
                    .padding(size * 0.10)

                Image(systemName: profile.avatar.symbol)
                    .font(.system(size: size * 0.34, weight: .bold))
                    .foregroundStyle(.white)
            }

            if let showsLevel {
                Text("\(showsLevel)")
                    .font(.system(size: size * 0.16, weight: .black, design: .rounded))
                    .foregroundStyle(PQColor.ink)
                    .frame(width: size * 0.34, height: size * 0.34)
                    .background(PQColor.sunlight, in: Circle())
                    .overlay {
                        Circle()
                            .stroke(PQColor.fieldPaper, lineWidth: 2)
                    }
                    .offset(x: size * 0.36, y: size * 0.36)
            }
        }
        .frame(width: size, height: size)
        .shadow(color: profile.avatar.accent.opacity(0.22), radius: size * 0.13, y: size * 0.07)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            profile.customAvatarData == nil
                ? "\(profile.nickname)的\(profile.avatar.title)头像"
                : "\(profile.nickname)的自定义头像"
        )
    }
}

enum InvestigatorAvatarImageProcessor {
    static func avatarData(from sourceData: Data) -> Data? {
        guard
            sourceData.count <= 20_000_000,
            let source = UIImage(data: sourceData)
        else {
            return nil
        }

        let normalizedRenderer = UIGraphicsImageRenderer(size: source.size)
        let normalized = normalizedRenderer.image { _ in
            source.draw(in: CGRect(origin: .zero, size: source.size))
        }

        let side = min(normalized.size.width, normalized.size.height)
        guard side > 0 else { return nil }

        let cropRect = CGRect(
            x: (normalized.size.width - side) / 2,
            y: (normalized.size.height - side) / 2,
            width: side,
            height: side
        )
        guard let cropped = normalized.cgImage?.cropping(
            to: cropRect.applying(
                CGAffineTransform(
                    scaleX: normalized.scale,
                    y: normalized.scale
                )
            )
        ) else {
            return nil
        }

        let renderer = UIGraphicsImageRenderer(
            size: CGSize(width: 512, height: 512)
        )
        let resized = renderer.image { _ in
            UIImage(cgImage: cropped, scale: normalized.scale, orientation: .up)
                .draw(in: CGRect(x: 0, y: 0, width: 512, height: 512))
        }
        guard let data = resized.jpegData(compressionQuality: 0.82) else {
            return nil
        }
        return data.count <= 1_000_000 ? data : nil
    }
}
