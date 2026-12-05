import PlantQuestContracts
import PlantQuestIntegration
import SwiftUI

struct V6PlantCareCard: View {
    @EnvironmentObject private var store: V6ExperienceStore
    let plant: V6GardenObject
    let result: V6CareResult?
    let onWater: () -> Void
    let onHarvest: () -> Void
    let onDismiss: () -> Void

    @State private var now = Date.now
    private var state: V6PlantCareState {
        if store.isDemo { return plant.growth >= 100 ? .mature : .growing }
        return store.careState(for: plant, at: store.gardenDate(at: now))
    }
    private var title: String {
        if let result {
            if store.isDemo && result.growth >= 100 { return "\(plant.kind.title)已经长成" }
            return result.fertilized ? "小苗补充了养分" : "小苗喝到水了"
        }
        switch state {
        case .paused: return "小苗在等你"
        case .cooldown: return "让它吸收一下"
        case .mature: return "\(plant.kind.title)已经长成"
        case .growing: return "\(plant.kind.title)正在生长"
        }
    }
    private var detail: String {
        if store.isDemo && plant.kind == .ginkgo {
            if plant.growth >= 100 { return "已长成 · 秋天的来信在信箱里" }
            return "正在慢慢长大，继续陪伴它吧。"
        }
        if let result {
            return store.isDemo ? "生长 +\(result.growth - result.previousGrowth)"
                : "生长 +\(result.growth - result.previousGrowth) · \(careTiming)"
        }
        switch state {
        case .paused: return "多日未照料，成长暂时停下。"
        case .cooldown: return careTiming
        case .mature: return "留意它的变化，去看看真实植物。"
        case .growing: return "成长需要时间，也需要你的照料。"
        }
    }

    private var careTiming: String {
        let gardenNow = store.gardenDate(at: now)
        if let next = plant.nextCareAt(at: gardenNow), next > gardenNow {
            return V6ProgressionPolicy.careWaitDescription(until: next, now: gardenNow)
        }
        return "现在可以再次照料"
    }

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 7) {
                Text(title).font(.system(size: 15, weight: .bold))
                    .accessibilityLabel("种子伙伴说：\(title)")
                Text(detail).font(.system(size: 12)).foregroundStyle(V6ProfileStyle.muted)
                if !store.isDemo {
                    ProgressView(value: Double(plant.growth), total: 100)
                        .tint(Color(red: 0.35, green: 0.70, blue: 0.41))
                        .accessibilityLabel("成长").accessibilityValue("\(plant.growth)%")
                }
                if state == .paused && result == nil {
                    Button(action: onWater) {
                        Text("浇水后继续成长  →")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(V6ProfileStyle.teal, in: RoundedRectangle(cornerRadius: 14))
                            .contentShape(Rectangle())
                    }
                }
                if result == nil, let hint = store.harvestHint(plant.id) {
                    Text(hint).font(.system(size: 12)).foregroundStyle(V6ProfileStyle.muted)
                }
                if store.canHarvest(plant.id) && result == nil {
                    Button(action: onHarvest) {
                        Text("收获种实")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(V6ProfileStyle.teal, in: RoundedRectangle(cornerRadius: 14))
                            .contentShape(Rectangle())
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Button(action: onDismiss) {
                Image(systemName: "xmark").font(.system(size: 15, weight: .semibold))
                    .frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .accessibilityLabel("关闭种子伙伴的提示")
        }
        .buttonStyle(V6PressFeedbackStyle())
        .foregroundStyle(V6ProfileStyle.ink)
        .padding(.leading, 16).padding(.trailing, 8).padding(.vertical, 12)
        .background(V6ProfileStyle.paper, in: RoundedRectangle(cornerRadius: 24))
        .accessibilityIdentifier("garden-companion-care-speech")
        .accessibilityElement(children: .contain)
        .accessibilityAction(named: "关闭成长提示", onDismiss)
        .task {
            while !Task.isCancelled {
                now = .now
                do { try await Task.sleep(for: .seconds(15)) } catch { return }
            }
        }
    }
}

struct V6BirdUnlockCard: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var revealed = false
    var badge = "LV.\(V6ProgressionPolicy.birdShopUnlockLevel) 解锁"
    let onPlace: () -> Void
    var onLater: (() -> Void)? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(badge).font(.system(size: 11, weight: .bold)).foregroundStyle(.white)
                .padding(.horizontal, 12).padding(.vertical, 7)
                .background(V6ProfileStyle.coral, in: Capsule())
            Image("GardenFurnitureBirdStation").resizable().scaledToFit()
                .frame(width: 202, height: 206)
                .frame(width: 225, height: 225)
                .background(V6ProfileStyle.yellow, in: Circle())
                .frame(maxWidth: .infinity)
                .scaleEffect(reduceMotion || revealed ? 1 : 0.95)
                .opacity(revealed ? 1 : 0)
                .animation(V6Motion.reward(reduceMotion: reduceMotion), value: revealed)
                .overlay(alignment: .topTrailing) {
                    Image("GardenFurnitureBirdMessenger").resizable().scaledToFit()
                        .frame(width: 70, height: 62).accessibilityHidden(true)
                }
            Text("小鸟商店解锁了").font(.system(size: 24, weight: .bold))
            Text("先把鸟架摆进花园，再轻点鸟架进入商店。种子和家具都可以在这里兑换。")
                .font(.system(size: 12)).foregroundStyle(V6ProfileStyle.muted)
            Button(action: onPlace) {
                Text("下一步：摆放鸟架")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: 54)
                    .background(V6ProfileStyle.teal, in: RoundedRectangle(cornerRadius: 16))
                    .contentShape(Rectangle())
            }
            if let onLater { Button("稍后再摆，鸟架收进背包", action: onLater).frame(minHeight: 44) }
        }
        .foregroundStyle(V6ProfileStyle.ink).padding(24).frame(maxWidth: 335)
        .background(V6ProfileStyle.paper.opacity(0.98), in: RoundedRectangle(cornerRadius: 25))
        .overlay { RoundedRectangle(cornerRadius: 25).stroke(V6ProfileStyle.line, lineWidth: 1) }
        .buttonStyle(V6PressFeedbackStyle())
        .onAppear { revealed = true; V6SoundEffects.shared.play(.reward) }
    }
}

/// Page 2 713:10380. The first real watering reveals badge 09 using the
/// album's existing flip animation and returns to the same garden underneath.
struct V6WelcomeBadgeAwardView: View {
    @EnvironmentObject private var store: V6ExperienceStore
    let onDismiss: () -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(0.48).ignoresSafeArea()
            VStack(spacing: 16) {
                ZStack {
                    Circle().fill(V6ProfileStyle.yellow.opacity(0.55)).frame(width: 183, height: 183)
                    if let badge = PlantQuestIntegrationModule
                        .badgeCollectionItems(unlockedAtByID: store.displayedBadgeDates)
                        .first(where: { $0.badgeID.rawValue == "album-33" }) {
                        BadgeFlipMedal(item: badge, reveal: true).scaleEffect(0.78).frame(width: 180, height: 180)
                    }
                }
                Text("获得欢迎徽章").font(.system(size: 23, weight: .bold))
                Text("欢迎加入探植记").font(.system(size: 17, weight: .semibold))
                Text("第一次认识银杏，\n从今天开始，留心身边的植物吧。")
                    .font(.system(size: 13)).foregroundStyle(V6ProfileStyle.muted)
                    .multilineTextAlignment(.center).lineSpacing(4)
                V6PageButton(title: "收下徽章", action: onDismiss).padding(.top, 8)
            }.foregroundStyle(V6ProfileStyle.ink)
                .padding(24).frame(maxWidth: 337)
                .background(V6ProfileStyle.paper, in: RoundedRectangle(cornerRadius: 27))
                .overlay { RoundedRectangle(cornerRadius: 27).stroke(V6ProfileStyle.line) }
                .padding(24)
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
            .accessibilityAddTraits(.isModal)
            .accessibilityAction(.escape, onDismiss)
            .onAppear { V6SoundEffects.shared.play(.reward) }
    }
}

struct V6CareBadgeAwardView: View {
    @EnvironmentObject private var store: V6ExperienceStore
    let onDismiss: () -> Void

    var body: some View {
        ZStack {
            V6ProfileStyle.paper.opacity(0.56).ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture(perform: onDismiss)
            VStack(spacing: 0) {
                ZStack {
                    Circle().fill(V6ProfileStyle.yellow)
                        .frame(width: 183, height: 183)
                    if let badge = PlantQuestIntegrationModule
                        .badgeCollectionItems(unlockedAtByID: store.displayedBadgeDates)
                        .first(where: { $0.badgeID.rawValue == "album-09" }) {
                        BadgeFlipMedal(item: badge, reveal: true)
                            .scaleEffect(0.78)
                            .frame(width: 180, height: 180)
                    }
                }
                Text("新徽章到手")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 125, height: 28)
                    .background(V6ProfileStyle.coral, in: Capsule())
                Text("悉心照料者")
                    .font(.system(size: 22, weight: .bold))
                    .padding(.top, 15)
                Text("第一次为花园植物浇水")
                    .font(.system(size: 12))
                    .foregroundStyle(V6ProfileStyle.muted)
                    .padding(.top, 10)
                Spacer(minLength: 26)
                V6PageButton(title: "收下徽章", action: onDismiss)
            }
            .foregroundStyle(V6ProfileStyle.ink)
            .padding(.horizontal, 22)
            .padding(.vertical, 31)
            .frame(width: 313, height: 436)
            .background(V6ProfileStyle.paper, in: RoundedRectangle(cornerRadius: 23))
            .overlay { RoundedRectangle(cornerRadius: 23).stroke(V6ProfileStyle.line) }
            .offset(y: 22)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape, onDismiss)
        .onAppear { V6SoundEffects.shared.play(.reward) }
    }
}
