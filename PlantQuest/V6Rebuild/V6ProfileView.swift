import PlantQuestContracts
import PlantQuestIntegration
import SwiftUI

enum V6ProfileStyle {
    static let ink = Color(red: 16 / 255, green: 61 / 255, blue: 75 / 255)
    static let muted = Color(red: 87 / 255, green: 118 / 255, blue: 122 / 255)
    static let paper = Color(red: 1, green: 249 / 255, blue: 237 / 255)
    static let mint = Color(red: 221 / 255, green: 245 / 255, blue: 241 / 255)
    static let coral = Color(red: 1, green: 107 / 255, blue: 80 / 255)
    static let yellow = Color(red: 1, green: 240 / 255, blue: 200 / 255)
    static let teal = Color(red: 0, green: 109 / 255, blue: 110 / 255)
    static let line = Color(red: 215 / 255, green: 230 / 255, blue: 221 / 255)
}

/// Canonical My screen: Page 2 609:4709. Totals are always derived from
/// the active mode's records; the sample values on the board are not progress.
struct V6ProfileView: View {
    @EnvironmentObject private var store: V6ExperienceStore
    @Environment(\.v6BackSwipeEnabled) private var backSwipeEnabled
    @State private var showsAvatarPicker = false
    @State private var showsCrownPicker = false
    @State private var showsExperience = false
    var isVisible = true
    let onClose: () -> Void
    let onExplore: () -> Void
    let onBook: () -> Void
    let onBadges: () -> Void
    let onMemoryTree: () -> Void
    let onArchive: () -> Void
    let onFriends: () -> Void
    let onAccount: () -> Void

    private var earnedBadges: [BadgeCollectionItemSnapshot] {
        PlantQuestIntegrationModule.badgeCollectionItems(unlockedAtByID: store.displayedBadgeDates)
            .filter { $0.category == .album && $0.isUnlocked }.sorted { $0.badgeID < $1.badgeID }
    }
    private var plants: Int { Set(store.current.archives.compactMap(\.species)).count }
    private var revisitCount: Int { store.current.archives.reduce(0) { $0 + $1.photos.filter { $0.isRevisit == true }.count } }
    private var journals: Int { store.current.archives.reduce(0) { $0 + $1.photos.count } }
    private var clue: String {
        if let archive = store.current.archives.first(where: \.isBoundToRealPlant) {
            "再访\(archive.nickname) 1 次"
        } else { "认识第一株真实植物" }
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) {
                header
                passport
                discovery.padding(.top, 3)
                badgeCollection.padding(.top, 6)
                destinations
                V6SoundSettingsCard()
            }
            .frame(maxWidth: 500).padding(.horizontal, 18).padding(.bottom, 24)
            .frame(maxWidth: .infinity)
        }
        .foregroundStyle(V6ProfileStyle.ink)
        .background(V6ProfileStyle.paper.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .buttonStyle(V6PressFeedbackStyle())
        .fullScreenCover(isPresented: $showsAvatarPicker) { V6AvatarPickerView() }
        .fullScreenCover(isPresented: $showsCrownPicker) { V6CompanionPickerView() }
        .alert("等级与经验", isPresented: $showsExperience) {
            Button("知道了", role: .cancel) { }
        } message: {
            Text("当前 Lv.\(store.current.level) · \(store.current.totalExperience) 经验\n"
                 + "下一级需要 \(V6ProgressionPolicy.minimumExperience(for: store.current.level + 1)) 经验。\n"
                 + "探索、首次成长阶段、徽章与回访获得经验；普通照料不加经验，消费积分不会降低等级。")
        }
    }

    private var header: some View {
        V6PageHeader(title: "我的", onBack: onClose, prefersNativePop: false,
                     accessory: AnyView(HStack(spacing: 4) {
            Button(action: onAccount) {
                Image(systemName: "gearshape").font(.system(size: 17))
                    .frame(width: 44, height: 44).contentShape(Rectangle())
            }.accessibilityLabel("账号与隐私")
        }), backButtonOnTrailing: true)
        .padding(.horizontal, -18)
        .environment(\.v6BackSwipeEnabled, isVisible && backSwipeEnabled)
    }

    private var passport: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Button { showsAvatarPicker = true } label: {
                    V6AvatarView().frame(width: 84, height: 84)
                        .overlay { Circle().stroke(V6ProfileStyle.line, lineWidth: 1) }
                        .overlay(alignment: .bottomTrailing) {
                            Image(systemName: "pencil").font(.system(size: 10, weight: .bold))
                                .foregroundStyle(.white).frame(width: 24, height: 24)
                                .background(V6ProfileStyle.coral, in: Circle())
                        }
                }.accessibilityLabel("更换个人头像")
                VStack(alignment: .leading, spacing: 6) {
                    Text(store.current.displayName).font(.system(size: 21, weight: .bold))
                    Text("喜欢追着叶子跑").font(.system(size: 11)).foregroundStyle(V6ProfileStyle.muted)
                    HStack(spacing: 10) {
                        Button { showsExperience = true } label: {
                            Text(String(format: "LV %02d", store.current.level)).font(.system(size: 10, weight: .bold))
                                .padding(.horizontal, 15).padding(.vertical, 5)
                                .background(V6ProfileStyle.yellow, in: Capsule())
                                .frame(minHeight: 44)
                        }.accessibilityLabel("等级 \(store.current.level)，查看经验")
                        Text("\(store.companionCrown.title)冠饰").font(.system(size: 11))
                            .foregroundStyle(V6ProfileStyle.teal)
                    }
                }
                Spacer(minLength: 0)
                Button { showsCrownPicker = true } label: {
                    V6CurrentCompanion().padding(5)
                        .frame(width: 48, height: 48)
                        .frame(width: 48, height: 48)
                        .background(V6ProfileStyle.line.opacity(0.65), in: Circle())
                }.accessibilityLabel("当前\(store.companionCrown.title)种子伙伴，选择冠饰")
            }
            .padding(.horizontal, 14).padding(.vertical, 11)
            .frame(maxWidth: .infinity).background(V6ProfileStyle.mint)
            V6DashedDivider().stroke(V6ProfileStyle.line, style: StrokeStyle(lineWidth: 1, dash: [8, 7]))
                .frame(height: 1).padding(.horizontal, 18).padding(.top, 5)
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 7) {
                    Text("本周线索").font(.system(size: 11, weight: .bold)).foregroundStyle(V6ProfileStyle.teal)
                    Text(clue).font(.system(size: 16, weight: .bold)).lineLimit(2)
                    Text(revisitCount > 0 ? "已有 \(revisitCount) 次相遇" : "留下你和植物的第一次相遇")
                        .font(.system(size: 10)).foregroundStyle(V6ProfileStyle.muted)
                    GeometryReader { geometry in
                        Capsule().fill(V6ProfileStyle.mint)
                            .overlay(alignment: .leading) {
                                Capsule().fill(Color(red: 0.43, green: 0.70, blue: 0.46))
                                    .frame(width: geometry.size.width * min(1, Double(revisitCount) / 3))
                            }
                    }.frame(height: 5).padding(.top, 8)
                }
                Button(action: onExplore) {
                    VStack(spacing: 5) {
                        Text("去探索").font(.system(size: 13, weight: .bold))
                        Image(systemName: "arrow.up.right").font(.caption.bold()).foregroundStyle(.yellow)
                    }.foregroundStyle(.white).frame(width: 77, height: 54)
                        .background(V6ProfileStyle.teal, in: RoundedRectangle(cornerRadius: 17))
                }
            }.padding(18)
        }
        .background(.white).clipShape(RoundedRectangle(cornerRadius: 24))
        .overlay { RoundedRectangle(cornerRadius: 24).stroke(V6ProfileStyle.line, lineWidth: 1) }
    }

    private var discovery: some View {
        VStack(spacing: 12) {
            HStack {
                Text("发现足迹").font(.system(size: 18, weight: .bold))
                Spacer()
                Text("一点一滴，长成花园").font(.system(size: 10)).foregroundStyle(V6ProfileStyle.muted)
            }
            HStack(spacing: 0) {
                statistic(plants, "植物", color: .green, action: onArchive)
                Rectangle().fill(V6ProfileStyle.line).frame(width: 1, height: 38)
                statistic(revisitCount, "回访", color: V6ProfileStyle.coral, action: onArchive)
                Rectangle().fill(V6ProfileStyle.line).frame(width: 1, height: 38)
                statistic(journals, "日志", color: .orange, action: onMemoryTree)
            }.frame(height: 67).background(.white, in: RoundedRectangle(cornerRadius: 20))
                .overlay { RoundedRectangle(cornerRadius: 20).stroke(V6ProfileStyle.line, lineWidth: 1) }
        }
    }

    private func statistic(_ count: Int, _ title: String, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Circle().fill(color).frame(width: 8, height: 8)
                Text(String(format: "%02d", count)).font(.system(size: 18, weight: .bold))
                Text(title).font(.system(size: 10)).foregroundStyle(V6ProfileStyle.muted)
            }.frame(maxWidth: .infinity, minHeight: 44)
        }.accessibilityLabel("\(title)，\(count)")
    }

    private var badgeCollection: some View {
        Button(action: onBadges) {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Image(systemName: "sparkle").foregroundStyle(.orange)
                    Text("徽章收藏").font(.system(size: 16, weight: .bold))
                    Spacer()
                    Text("\(earnedBadges.count) / 33").font(.system(size: 10, weight: .bold))
                        .foregroundStyle(V6ProfileStyle.teal)
                }
                V6BadgeWallPreview(placements: store.displayedBadgeWall, items: earnedBadges)
                HStack {
                    Circle().fill(V6ProfileStyle.coral).frame(width: 7, height: 7)
                    Text("轻点查看与布置徽章墙")
                        .font(.system(size: 11)).foregroundStyle(V6ProfileStyle.muted)
                    Spacer()
                    Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(V6ProfileStyle.teal)
                }
            }.padding(16).background(.white, in: RoundedRectangle(cornerRadius: 24))
                .overlay { RoundedRectangle(cornerRadius: 24).stroke(V6ProfileStyle.line, lineWidth: 1) }
        }
        .accessibilityLabel("徽章收藏，已获得\(earnedBadges.count)枚，查看徽章墙")
    }

    private var destinations: some View {
        HStack(alignment: .bottom, spacing: 12) {
            Button(action: onBook) {
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 23).fill(V6ProfileStyle.mint)
                    HStack(alignment: .top, spacing: 14) {
                        Capsule().fill(V6ProfileStyle.teal).frame(width: 6)
                        VStack(alignment: .leading, spacing: 10) {
                            Image("V6ProfileBookIcon").resizable().scaledToFit().frame(width: 37, height: 37)
                            Text("\(String(format: "%02d", plants)) 种植物").font(.system(size: 10, weight: .bold))
                            Text("植物图鉴").font(.system(size: 16, weight: .bold))
                            Text("翻开我的收藏").font(.system(size: 10)).foregroundStyle(V6ProfileStyle.muted)
                        }
                        Spacer(minLength: 0)
                    }.padding(14)
                    Image("GardenPlantGinkgoMature").resizable().scaledToFit().frame(width: 56, height: 65)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing).padding(14)
                }.frame(height: 156)
            }.frame(maxWidth: .infinity)
            Button(action: onFriends) {
                VStack(alignment: .leading, spacing: 13) {
                    Text("好友动态").font(.system(size: 10, weight: .bold)).foregroundStyle(V6ProfileStyle.coral)
                    Text("好友的小院").font(.system(size: 16, weight: .bold))
                    HStack {
                        Text("去串个门").font(.system(size: 10)).foregroundStyle(V6ProfileStyle.muted)
                        Spacer(minLength: 0)
                        Image("V6ProfileFriendEnvelope").resizable().scaledToFit().frame(width: 56, height: 45)
                    }
                }.padding(16).frame(maxWidth: .infinity, alignment: .leading).frame(height: 137)
                    .background(V6ProfileStyle.yellow, in: RoundedRectangle(cornerRadius: 23))
            }.frame(maxWidth: .infinity)
        }
    }
}

private struct V6DashedDivider: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in path.move(to: .zero); path.addLine(to: CGPoint(x: rect.width, y: 0)) }
    }
}
