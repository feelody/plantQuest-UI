import Combine
import Foundation
import SwiftUI

struct InvestigatorProfile: Codable, Equatable, Identifiable {
    enum Avatar: String, Codable, CaseIterable, Identifiable {
        case leaf
        case binoculars
        case ladybug
        case mountain
        case sparkle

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
            }
        }
    }

    let id: UUID
    var nickname: String
    var school: String
    var avatar: Avatar
    var isGuest: Bool
    let createdAt: Date

    init(
        id: UUID = UUID(),
        nickname: String,
        school: String = "",
        avatar: Avatar = .leaf,
        isGuest: Bool = false,
        createdAt: Date = .now
    ) {
        self.id = id
        self.nickname = nickname
        self.school = school
        self.avatar = avatar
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
    }

    private let defaults: UserDefaults

    @Published private(set) var profile: InvestigatorProfile?
    @Published private(set) var isSignedIn: Bool

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let restoredProfile = defaults.data(forKey: StorageKey.profile)
            .flatMap { try? JSONDecoder().decode(InvestigatorProfile.self, from: $0) }
        profile = restoredProfile
        isSignedIn = restoredProfile != nil
            && defaults.bool(forKey: StorageKey.isSignedIn)
    }

    @discardableResult
    func createProfile(
        nickname: String,
        school: String,
        avatar: InvestigatorProfile.Avatar
    ) -> Bool {
        let normalizedNickname = Self.normalized(nickname, limit: 12)
        guard !normalizedNickname.isEmpty else { return false }

        profile = InvestigatorProfile(
            nickname: normalizedNickname,
            school: Self.normalized(school, limit: 24),
            avatar: avatar
        )
        isSignedIn = true
        persist()
        return true
    }

    func continueAsGuest() {
        profile = .guest
        isSignedIn = true
        persist()
    }

    func resumeExistingProfile() {
        guard profile != nil else { return }
        isSignedIn = true
        persist()
    }

    @discardableResult
    func updateProfile(
        nickname: String,
        school: String,
        avatar: InvestigatorProfile.Avatar
    ) -> Bool {
        let normalizedNickname = Self.normalized(nickname, limit: 12)
        guard !normalizedNickname.isEmpty, var current = profile else {
            return false
        }

        current.nickname = normalizedNickname
        current.school = Self.normalized(school, limit: 24)
        current.avatar = avatar
        current.isGuest = false
        profile = current
        persist()
        return true
    }

    func signOut() {
        isSignedIn = false
        persist()
    }

    func deleteLocalProfile() {
        profile = nil
        isSignedIn = false
        defaults.removeObject(forKey: StorageKey.profile)
        defaults.removeObject(forKey: StorageKey.isSignedIn)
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
        .accessibilityLabel("\(profile.nickname)的\(profile.avatar.title)头像")
    }
}
