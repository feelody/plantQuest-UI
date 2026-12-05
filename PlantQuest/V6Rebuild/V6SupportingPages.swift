import PlantQuestContracts
import PlantQuestIntegration
import SwiftUI
import UIKit

enum V6PageStyle {
    static let paper = Color(red: 1, green: 249 / 255, blue: 237 / 255)
    static let ink = Color(red: 16 / 255, green: 61 / 255, blue: 75 / 255)
    static let muted = Color(red: 76 / 255, green: 108 / 255, blue: 114 / 255)
    static let mint = Color(red: 221 / 255, green: 245 / 255, blue: 241 / 255)
    static let green = Color(red: 88 / 255, green: 182 / 255, blue: 107 / 255)
}

/// All back titles share one grid, including photo pages and floating garden headers.
struct V6PageHeader: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.v6NavigationBack) private var navigateBack
    @ScaledMetric(relativeTo: .title3) private var titleSize = 21.0
    let title: String
    var kicker: String?
    var onBack: (() -> Void)?
    var light = false
    var subtitle: String?
    var horizontalInset: CGFloat = 16
    var prefersNativePop: Bool?
    var accessory: AnyView?
    var verticalInset: CGFloat = 8
    var backButtonOnTrailing = false

    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            if !backButtonOnTrailing { backButton }
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.system(size: titleSize, weight: .bold))
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                if let support = subtitle ?? kicker {
                    Text(support).font(.caption)
                        .foregroundStyle(light ? .white.opacity(0.85) : V6PageStyle.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let accessory { accessory }
            if backButtonOnTrailing { backButton }
        }
        .foregroundStyle(light ? .white : V6PageStyle.ink)
        .frame(minHeight: 52)
        .padding(.horizontal, horizontalInset)
        .padding(.top, verticalInset).padding(.bottom, 4)
        .v6SwipeBack(prefersNativePop: prefersNativePop ?? (onBack == nil), action: back)
    }

    private var backButton: some View {
        Button(action: back) {
            Image(systemName: backButtonOnTrailing ? "chevron.right" : "chevron.left")
                .font(.system(size: 20, weight: .semibold))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(V6FullAreaButtonStyle())
        .accessibilityLabel("返回")
    }

    private func back() {
        V6SoundEffects.shared.play(.page)
        if let action = onBack ?? navigateBack { action() } else { dismiss() }
    }
}

private struct V6PageRow: View {
    let title: String
    let subtitle: String
    let symbol: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 13) {
                Image(systemName: symbol)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(V6PageStyle.green)
                    .frame(width: 35, height: 35)
                    .background(V6PageStyle.mint, in: Circle())
                VStack(alignment: .leading, spacing: 5) {
                    Text(title).font(.system(size: 15, weight: .bold))
                    Text(subtitle).font(.system(size: 11)).foregroundStyle(V6PageStyle.muted)
                }
                Spacer()
                Image(systemName: "chevron.right").font(.caption.bold())
            }
            .foregroundStyle(V6PageStyle.ink)
            .padding(16)
            .background(.white, in: RoundedRectangle(cornerRadius: 18))
        }
        .buttonStyle(V6FullAreaButtonStyle())
    }
}

struct V6PageButton: View {
    let title: String
    var color: Color = V6PageStyle.ink
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 54)
                .background(color, in: RoundedRectangle(cornerRadius: 18))
                .contentShape(RoundedRectangle(cornerRadius: 18))
        }
        .buttonStyle(V6PressFeedbackStyle())
    }
}

private struct V6IntroHero: View {
    let title: String
    let subtitle: String

    var body: some View {
        ZStack(alignment: .topTrailing) {
            RoundedRectangle(cornerRadius: 24).fill(Color(red: 225 / 255, green: 250 / 255, blue: 248 / 255))
            Circle().fill(Color(red: 1, green: 0.79, blue: 0.28))
                .frame(width: 56, height: 56).padding(20)
            VStack(alignment: .leading, spacing: 36) {
                Text(title).font(.system(size: 20, weight: .bold))
                Text(subtitle).font(.system(size: 13)).foregroundStyle(V6PageStyle.muted)
                Spacer()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(20).padding(.top, 36)
        }
        .foregroundStyle(V6PageStyle.ink)
        .frame(height: 225)
    }
}

private struct V6IntroSection: View {
    let kicker: String
    let title: String
    let detail: String

    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            Text(kicker)
                .font(.system(size: 11, weight: .bold)).foregroundStyle(V6PageStyle.green)
            Text(title).font(.system(size: 23, weight: .bold))
            Text(detail).font(.system(size: 14)).foregroundStyle(V6PageStyle.muted)
        }
        .foregroundStyle(V6PageStyle.ink)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct V6AccountView: View {
    @Environment(\.v6NavigationBack) private var navigateBack
    @EnvironmentObject private var store: V6ExperienceStore
    @Environment(\.dismiss) private var dismiss
    let onFriends: () -> Void
    let onSignOut: () -> Void
    let onCity: () -> Void
    let onCleared: () -> Void
    @State private var showsClearConfirmation = false
    @State private var clearingError: String?
    @State private var showsCompetitionTools = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            V6PageHeader(title: "账号与隐私", kicker: "账号与可见范围")
            ScrollView {
                VStack(alignment: .leading, spacing: 23) {
                    V6IntroHero(title: "欢迎回来，\(store.current.displayName)",
                                subtitle: store.isDemo ? "我的花园" : store.mode.title)
                    V6IntroSection(kicker: store.isCompetition ? "比赛演示" : store.isDemo ? "演示体验" : "已登录 · \(store.signedInAccount ?? "")",
                                   title: "公开范围由你决定",
                                   detail: "真实照片、植物位置和个人档案默认不公开。")
                        .padding(.top, 7)
                    V6PageRow(title: "回到我的花园", subtitle: "返回自己的花园",
                              symbol: "leaf", action: { if let navigateBack { navigateBack() } else { dismiss() } })
                    V6PageRow(title: "调整城市", subtitle: "更新季节提醒，不公开位置",
                              symbol: "location", action: onCity)
                    V6PageButton(title: "查看好友", action: onFriends)
                        .padding(.top, 10)

                    if store.isCompetition {
                        V6PageButton(title: "流光加速与重置") { showsCompetitionTools = true }
                    }
                    V6PageButton(title: store.isDemo ? "返回入口 · 切换演示" : "返回入口 · 切换模式", action: onCleared)
                    if store.mode == .formal {
                        V6PageButton(title: "退出登录", action: onSignOut)
                        Text("退出登录会保留本机的花园与观察记录。")
                            .font(.caption).foregroundStyle(V6PageStyle.ink.opacity(0.7))
                        Button(role: .destructive) { showsClearConfirmation = true } label: {
                            Label("清除本机正式花园内容", systemImage: "trash")
                                .frame(maxWidth: .infinity, minHeight: 52)
                        }
                        .buttonStyle(.bordered)
                        .padding(.top, 10)
                    } else {
                        Button(role:.destructive) { showsClearConfirmation = true } label: {
                            Label("清空并重新开始",systemImage:"arrow.counterclockwise")
                                .frame(maxWidth:.infinity,minHeight:52)
                        }.buttonStyle(.bordered).padding(.top,10)
                        Text(store.isCompetition ? "清除自由探索进度与照片，从初始花园开始。" : "清除本次演示的修改与照片，恢复初始演示。")
                            .font(.caption).foregroundStyle(V6ProfileStyle.muted)
                    }
                }
                .foregroundStyle(V6PageStyle.ink).padding(24)
            }
        }
        .background(V6PageStyle.paper.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .confirmationDialog(store.mode == .formal ? "清除正式花园的所有内容？此操作无法撤销。" : "清空当前体验并重新开始？仅影响当前模式。",
                            isPresented: $showsClearConfirmation) {
            Button("清除所有内容", role: .destructive) {
                do {
                    if store.mode == .formal { try store.clearFormalProgress() }
                    else { try store.resetCurrentExperienceProgress() }
                    onCleared()
                } catch {
                    clearingError = "内容未能全部清除：\(error.localizedDescription)"
                }
            }
            Button("取消", role: .cancel) { }
        }
        .alert("清除失败", isPresented: Binding(get: { clearingError != nil },
                                              set: { if !$0 { clearingError = nil } })) {
            Button("知道了", role: .cancel) { clearingError = nil }
        } message: {
            Text(clearingError ?? "")
        }
        .sheet(isPresented: $showsCompetitionTools) {
            V6CompetitionToolsView().presentationDetents([.medium, .large])
        }
    }
}

struct V6CityView: View {
    @Environment(\.v6NavigationBack) private var navigateBack
    var onContinue: (() -> Void)?
    var onBack: (() -> Void)?
    @EnvironmentObject private var store: V6ExperienceStore
    @Environment(\.dismiss) private var dismiss
    @State private var city = "杭州市"
    @State private var customCity = ""
    @State private var showsCustomCity = false

    static let suggestedCities = [
        "北京市", "天津市", "上海市", "重庆市", "石家庄市", "太原市", "呼和浩特市",
        "沈阳市", "长春市", "哈尔滨市", "南京市", "杭州市", "合肥市", "福州市",
        "南昌市", "济南市", "郑州市", "武汉市", "长沙市", "广州市", "南宁市",
        "海口市", "成都市", "贵阳市", "昆明市", "拉萨市", "西安市", "兰州市",
        "西宁市", "银川市", "乌鲁木齐市", "深圳市", "苏州市", "宁波市", "青岛市",
        "厦门市", "大连市", "东莞市", "佛山市", "无锡市"
    ]

    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    V6PageHeader(title: "选择你所在的城市", kicker: "01 初次来到花园", onBack: onBack)
                    VStack(alignment: .leading, spacing: 24) {
                        V6IntroHero(title: "从身边开始认识植物", subtitle: "城市只用于季节提醒")
                        V6IntroSection(kicker: "先做一件小事", title: "你住在哪座城市？",
                                       detail: "真实植物的位置仅自己可见。")
                            .padding(.top, 7)
                        cityDropdown
                        Spacer(minLength: 32)
                        V6PageButton(title: "继续") {
                            guard store.setProfile(name: store.current.displayName, city: city) else { return }
                            if let action = onContinue ?? navigateBack { action() } else { dismiss() }
                        }
                    }
                    .padding(.horizontal, 24).padding(.top, 22).padding(.bottom, 28)
                }
                .frame(minHeight: geometry.size.height, alignment: .top)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .background(V6PageStyle.paper.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .onAppear { if !store.current.city.isEmpty { city = store.current.city } }
    }

    private var cityDropdown: some View {
        Menu {
            Picker("所在城市", selection: $city) {
                ForEach(Self.suggestedCities, id: \.self) { option in
                    Text(option).tag(option)
                }
                if !Self.suggestedCities.contains(city) { Text(city).tag(city) }
            }
            .pickerStyle(.inline)
            Button("其他城市…") {
                customCity = city
                showsCustomCity = true
            }
        } label: {
            HStack(spacing: 13) {
                Image(systemName: "location")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(V6PageStyle.green)
                    .frame(width: 35, height: 35)
                    .background(V6PageStyle.mint, in: Circle())
                VStack(alignment: .leading, spacing: 5) {
                    Text(city).font(.system(size: 15, weight: .bold))
                    Text("安排本地季节提醒").font(.system(size: 11))
                        .foregroundStyle(V6PageStyle.muted)
                }
                Spacer()
                Image(systemName: "chevron.down").font(.caption.bold())
            }
            .foregroundStyle(V6PageStyle.ink)
            .padding(16)
            .background(.white, in: RoundedRectangle(cornerRadius: 18))
        }
        .accessibilityLabel("选择城市")
        .accessibilityValue(city)
        .accessibilityIdentifier("city-dropdown")
        .alert("输入所在城市", isPresented: $showsCustomCity) {
            TextField("城市名称", text: $customCity)
            Button("取消", role: .cancel) { }
            Button("确定") { city = customCity.trimmingCharacters(in: .whitespacesAndNewlines) }
                .disabled(customCity.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
    }
}

struct V6FriendsGateView: View {
    let onLogin: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            V6PageHeader(title: "登录后查看好友")
            Text("请回到入口登录，再进入好友的小院。")
                .padding(.horizontal, 24)
            Spacer()
            V6PageButton(title: "返回登录入口", action: onLogin).padding(24)
        }
        .background(V6PageStyle.paper.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
    }
}

struct V6FriendsView: View {
    @EnvironmentObject private var store: V6ExperienceStore
    let onGarden: () -> Void
    let onInvite: () -> Void
    let onSettings: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            V6PageHeader(title: "好友的小院")
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    HStack {
                        Text("一起去看看正在生长的故事").font(.caption.bold()).foregroundStyle(V6PageStyle.green)
                        Spacer()
                        Text("1 位好友").font(.caption.bold())
                            .padding(.horizontal, 14).padding(.vertical, 8)
                            .background(V6ProfileStyle.yellow, in: Capsule())
                    }
                    Button(action: onGarden) {
                        VStack(spacing: 10) {
                            Text("去小雨的小院").font(.headline)
                            Text("她的银杏又长大了").font(.caption).foregroundStyle(V6PageStyle.muted)
                            HStack {
                                V6AvatarView(selection: .preset(.daisy)).frame(width: 78, height: 78)
                                Spacer()
                                Image(systemName: "arrow.right").foregroundStyle(V6PageStyle.green)
                                Spacer()
                                V6AvatarView(selection: .preset(.sprout)).frame(width: 78, height: 78)
                            }.padding(.horizontal, 12)
                        }
                        .padding(18).frame(maxWidth: .infinity, minHeight: 182)
                        .background(V6PageStyle.mint, in: RoundedRectangle(cornerRadius: 24))
                    }.buttonStyle(V6PressFeedbackStyle())
                    Text("新鲜事 · 1").font(.caption.bold()).foregroundStyle(V6ProfileStyle.coral)
                    Text("小雨更新了银杏日记").font(.title3.bold())
                    Button(action: onGarden) {
                        VStack(spacing: 18) {
                            HStack(spacing: 14) {
                                V6AvatarView(selection: .preset(.daisy)).frame(width: 64, height: 64)
                                VStack(alignment: .leading, spacing: 5) {
                                    Text("小雨的小院").font(.headline)
                                    Text("银杏刚长出新叶 · 今天更新").font(.caption)
                                        .foregroundStyle(V6PageStyle.muted)
                                }
                                Spacer()
                            }
                            Text("进去看看  →").font(.subheadline.bold()).foregroundStyle(.white)
                                .frame(maxWidth: .infinity, minHeight: 44)
                                .background(V6ProfileStyle.coral, in: Capsule())
                        }.padding(18).background(.white, in: RoundedRectangle(cornerRadius: 23))
                    }.buttonStyle(V6PressFeedbackStyle())
                    friendAction("邀请一位朋友", detail: "送出一封小院邀请",
                                 symbol: "envelope.badge.fill", color: V6ProfileStyle.yellow, action: onInvite)
                    friendAction("谁能看到我的花园",
                                 detail: store.current.isGardenPublic ? "已对好友开放" : "目前仅自己可见",
                                 symbol: "door.left.hand.closed", color: V6PageStyle.mint, action: onSettings)
                }
                .foregroundStyle(V6PageStyle.ink).padding(.horizontal, 20).padding(.top, 14)
            }
        }
        .background(V6PageStyle.paper.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
    }

    private func friendAction(_ title: String, detail: String, symbol: String,
                              color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 17) {
                Image(systemName: symbol).font(.title2).frame(width: 42)
                VStack(alignment: .leading, spacing: 5) {
                    Text(title).font(.headline)
                    Text(detail).font(.caption).foregroundStyle(V6PageStyle.muted)
                }
                Spacer()
                Image(systemName: "chevron.right")
            }.padding(19).frame(maxWidth: .infinity, minHeight: 82)
                .background(color, in: RoundedRectangle(cornerRadius: 21))
        }.buttonStyle(V6PressFeedbackStyle())
    }
}

struct V6FriendInviteView: View {
    @EnvironmentObject private var store: V6ExperienceStore
    @State private var copied = false
    private let code = "PQ · XIAOHE · 08"

    var body: some View {
        VStack(spacing: 0) {
            V6PageHeader(title: "送一封邀请")
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    Text("把小院的门牌送给朋友")
                        .font(.caption.bold()).foregroundStyle(V6PageStyle.green)
                    VStack(spacing: 20) {
                        HStack {
                            Text("来自\(store.current.displayedGardenName)").font(.caption.bold())
                            Spacer()
                            Image(systemName: "sparkle").foregroundStyle(.white)
                                .frame(width: 52, height: 52)
                                .background(V6ProfileStyle.coral, in: RoundedRectangle(cornerRadius: 10))
                        }
                        Image(systemName: "envelope.open.fill")
                            .font(.system(size: 90, weight: .light)).foregroundStyle(V6PageStyle.ink)
                        Text("欢迎大家来到我的花园").font(.headline)
                        Text("打开邀请，就可以邀请好友来我的花园串门。")
                            .font(.caption).foregroundStyle(V6PageStyle.muted)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity).padding(24)
                    .background(.white, in: RoundedRectangle(cornerRadius: 24))
                    .overlay(RoundedRectangle(cornerRadius: 24).stroke(V6ProfileStyle.yellow, lineWidth: 1))
                    Text("专属邀请口令").font(.caption.bold()).foregroundStyle(V6PageStyle.green)
                    VStack(spacing: 8) {
                        Text(code).font(.title3.bold()).monospaced()
                        Text("朋友使用口令后，会出现在好友列表里")
                            .font(.caption).foregroundStyle(V6PageStyle.muted)
                    }.frame(maxWidth: .infinity, minHeight: 90)
                        .background(V6PageStyle.mint, in: RoundedRectangle(cornerRadius: 20))
                }.padding(24)
            }
            Button {
                UIPasteboard.general.string = code
                copied = true
            } label: {
                Text(copied ? "已复制邀请口令" : "复制邀请口令  →")
                    .font(.headline).foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: 54)
                    .background(V6ProfileStyle.coral, in: Capsule())
            }.buttonStyle(V6PressFeedbackStyle()).padding(.horizontal, 24)
            Text("也可以面对面展示给朋友扫码")
                .font(.caption).foregroundStyle(V6PageStyle.muted)
                .padding(.top, 14).padding(.bottom, 24)
        }
        .foregroundStyle(V6PageStyle.ink)
        .background(V6PageStyle.paper.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
    }
}

struct V6PublicGardenView: View {
    @EnvironmentObject private var store: V6ExperienceStore
    @State private var opensToFriends = true
    let onPreview: (Bool) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            V6PageHeader(title: "花园的门开给谁")
            Text("由你决定谁能来参观")
                .font(.caption.bold()).foregroundStyle(V6PageStyle.green)
                .padding(.horizontal, 24).padding(.top, 6)
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 29).fill(V6PageStyle.mint)
                        Image("V6PublicSun").resizable().scaledToFit()
                            .frame(width: 91, height: 91).offset(x: 105, y: -63)
                        Image("V6PublicGateClosed").resizable().scaledToFit()
                            .frame(width: 159, height: 159).offset(y: -34)
                        VStack(spacing: 10) {
                            Text("真实照片留在档案里").font(.headline)
                            Text("朋友看到的是你的虚拟小院布置")
                                .font(.caption).foregroundStyle(V6PageStyle.muted)
                        }.offset(y: 89)
                    }
                    .frame(height: 275)
                    Text("可见范围").font(.title3.bold())
                    visibilityOption(title: "仅自己", subtitle: "保留私密的小院",
                                     symbol: "house", selected: !opensToFriends) {
                        opensToFriends = false
                    }
                    visibilityOption(title: "向好友开放", subtitle: "好友可以来访、点赞和留言",
                                     symbol: "person.2.fill", selected: opensToFriends) {
                        opensToFriends = true
                    }
                }
                .padding(.horizontal, 22).padding(.top, 20).padding(.bottom, 20)
            }
            V6PageButton(title: opensToFriends ? "预览好友看到的小院  →" : "预览私密小院  →") {
                onPreview(opensToFriends)
            }
            .padding(.horizontal, 24).padding(.bottom, 28)
        }
        .foregroundStyle(V6PageStyle.ink)
        .background(V6PageStyle.paper.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .onAppear { opensToFriends = store.current.isGardenPublic || opensToFriends }
    }

    private func visibilityOption(title: String, subtitle: String, symbol: String,
                                  selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 16) {
                Image(systemName: symbol).font(.title3.weight(.semibold))
                    .foregroundStyle(selected ? V6ProfileStyle.coral : V6PageStyle.ink)
                    .frame(width: 50, height: 50)
                    .background(selected ? .white : V6PageStyle.mint, in: Circle())
                VStack(alignment: .leading, spacing: 6) {
                    Text(title).font(.headline)
                    Text(subtitle).font(.caption).foregroundStyle(V6PageStyle.muted)
                }
                Spacer()
                if selected {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(V6ProfileStyle.coral)
                }
            }
            .padding(16).frame(maxWidth: .infinity, minHeight: 90)
            .background(selected ? V6ProfileStyle.yellow : .white,
                        in: RoundedRectangle(cornerRadius: 20))
            .overlay(RoundedRectangle(cornerRadius: 20)
                .stroke(selected ? V6ProfileStyle.coral : V6PageStyle.mint, lineWidth: selected ? 2 : 1))
        }
        .buttonStyle(V6PressFeedbackStyle())
    }
}

struct V6PublicPreviewView: View {
    @EnvironmentObject private var store: V6ExperienceStore
    let willOpen: Bool
    let onConfirm: () -> Void

    var body: some View {
        ZStack(alignment: .top) {
            V6GardenScenePreview(objects: store.current.objects,
                dug: store.current.dugCells.subtracting(
                    store.current.objects.filter { $0.sceneArtwork != nil }.flatMap(\.occupiedCells)),
                paved: store.current.pavedCells ?? [], usesPageFivePaths: store.isDemo)
                .ignoresSafeArea()
                .allowsHitTesting(false)
            V6GardenPreviewHeader(title: "别人看到的小院", subtitle: "公开内容预览")
                .padding(.horizontal, 15)
            VStack {
                Spacer()
                V6PageButton(title: willOpen ? "确认向好友开放  →" : "保持仅自己可见",
                             color: V6ProfileStyle.coral) {
                    onConfirm()
                }
                .padding(.horizontal, 30).padding(.bottom, 34)
            }
        }
        .background(V6PageStyle.paper.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
    }
}

struct V6PublicEnabledView: View {
    let onPreview: () -> Void
    let onFriends: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            V6PageHeader(title: "小院的门已经打开").padding(.horizontal, -24)
            Text("好友现在可以来参观")
                .font(.caption.bold()).foregroundStyle(V6PageStyle.green)
                .padding(.horizontal, 24).padding(.top, 6)
            Spacer(minLength: 16)
            ZStack {
                Image("V6PublicHalo").resizable().scaledToFit().frame(width: 295, height: 295)
                Image("V6PublicInnerHalo").resizable().scaledToFit().frame(width: 229, height: 229)
                Image("V6PublicGateOpen").resizable().scaledToFit().frame(width: 155, height: 155)
            }
            .frame(maxWidth: .infinity)
            VStack(spacing: 16) {
                Text("欢迎朋友来串门！").font(.title2.bold())
                Text("他们能看到虚拟小院，不会看到真实照片。")
                    .font(.caption).foregroundStyle(V6PageStyle.muted)
            }
            .frame(maxWidth: .infinity).padding(.top, 18)
            Spacer(minLength: 16)
            Button(action: onPreview) {
                HStack {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("看看朋友眼中的小院").font(.headline)
                        Text("确认展示效果").font(.caption).foregroundStyle(V6PageStyle.muted)
                    }
                    Spacer()
                    Image(systemName: "arrow.up.right").font(.title3.bold())
                }
                .padding(20).frame(maxWidth: .infinity, minHeight: 76)
                .background(V6PageStyle.mint, in: RoundedRectangle(cornerRadius: 21))
            }.buttonStyle(V6PressFeedbackStyle())
            V6PageButton(title: "回到好友列表", action: onFriends)
                .padding(.top, 20)
        }
        .foregroundStyle(V6PageStyle.ink)
        .padding(.horizontal, 24).padding(.bottom, 28)
        .background(V6PageStyle.paper.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
    }
}

struct V6FriendGardenView: View {
    @EnvironmentObject private var store: V6ExperienceStore
    @State private var isReporting = false
    let onBack: () -> Void

    private var friendObjects: [V6GardenObject] {
        var ginkgo = V6GardenObject(kind: .ginkgo, anchor: .init(column: 6, row: 6))
        ginkgo.growth = 25
        ginkgo.sceneArtwork = "V6FriendSeedling"
        var flowerbox = V6GardenObject(kind: .flowerbox, anchor: .init(column: 1, row: 3))
        flowerbox.sceneArtwork = "V6FriendFlowerbox"
        return [flowerbox, ginkgo]
    }

    var body: some View {
        ZStack(alignment: .top) {
            HStack(alignment: .top, spacing: 12) {
                V6GardenPreviewHeader(title: "小雨的花园", subtitle: "公开花园 · 可欣赏", onBack: onBack)
                Button { isReporting = true } label: {
                    Image(systemName: "ellipsis").font(.title3.bold())
                        .frame(width: 44, height: 44)
                        .background(V6PageStyle.paper.opacity(0.93), in: Circle())
                        .contentShape(Circle())
                }
                .accessibilityLabel("内容反馈")
                .buttonStyle(V6PressFeedbackStyle())
                .padding(.top, 12)
            }
            .padding(.horizontal, 15)
            VStack {
                Spacer()
                HStack(alignment: .bottom) {
                    Text("看看小雨的植物变化")
                        .font(.caption).foregroundStyle(.white)
                        .padding(.horizontal, 16).frame(height: 47)
                        .background(V6PageStyle.ink.opacity(0.85), in: Capsule())
                    Spacer()
                    Button { store.toggleFriendGardenLike() } label: {
                        Image(systemName: store.current.likedFriendGarden ? "heart.fill" : "heart")
                            .font(.system(size: 30, weight: .light))
                            .foregroundStyle(V6ProfileStyle.coral)
                            .frame(width: 64, height: 64)
                            .background(V6PageStyle.paper.opacity(0.96), in: Circle())
                    }
                    .buttonStyle(V6PressFeedbackStyle())
                    .accessibilityLabel(store.current.likedFriendGarden ? "取消点赞" : "点赞")
                }
                .padding(.horizontal, 30).padding(.bottom, 38)
            }
        }
        .foregroundStyle(V6PageStyle.ink)
        .background {
            V6GardenScenePreview(objects: friendObjects).ignoresSafeArea().allowsHitTesting(false)
        }
        .toolbar(.hidden, for: .navigationBar)
        .confirmationDialog("内容反馈", isPresented: $isReporting) {
            Button("图片或文字不合适") { store.reportFriendGarden("图片或文字不合适") }
            Button("其他问题") { store.reportFriendGarden("其他问题") }
        }
        .alert("已收到反馈", isPresented: Binding(
            get: { store.current.friendGardenReport != nil },
            set: { if !$0 { store.clearFriendGardenReport() } }
        )) {
            Button("知道了") { store.clearFriendGardenReport() }
        } message: {
            Text("谢谢你帮助我们保持友好的花园。")
        }
    }
}

private struct V6GardenPreviewHeader: View {
    let title: String
    let subtitle: String
    var onBack: (() -> Void)?

    var body: some View {
        // The surrounding scene uses a 15pt margin: 15 + 1 = the common 16pt grid.
        V6PageHeader(title: title, onBack: onBack, subtitle: subtitle,
                     horizontalInset: 1, prefersNativePop: true)
            .padding(.trailing, 15)
            .background(V6PageStyle.paper.opacity(0.94), in: RoundedRectangle(cornerRadius: 25))
    }
}
