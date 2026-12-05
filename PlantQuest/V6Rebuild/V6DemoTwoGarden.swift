import Foundation
import SwiftUI

struct V6GardenEnvironmentEvent: Codable {
    let id: UUID
    let plantID: UUID
    let issueLetterID: UUID
    let recoveryLetterID: UUID
    var didInspect = false
    var adjustedAt: Date?
    var didCollectReward = false
    var recoveryStartedAt: Date?
    var recoveredAt: Date?

    init(plantID: UUID, id: UUID = UUID(), issueLetterID: UUID = UUID(), recoveryLetterID: UUID = UUID()) {
        self.id = id; self.plantID = plantID
        self.issueLetterID = issueLetterID; self.recoveryLetterID = recoveryLetterID
    }
}

struct V6EnvironmentLetter: Identifiable {
    let id: UUID
    let isRecovery: Bool
    var taskID: UUID? = nil
    var definition: V6TaskDefinition? = nil
    var title: String { isRecovery ? definition?.letter.recoveryTitle ?? "恢复来信" : definition?.letter.title ?? "植物来信" }
}

/// Page 11 river has a fixed reference rectangle (0, 325, 166, 345).
/// Collision and damp-soil clues use the same 393×852 coordinate system as
/// the rendered asset and the shared 48×24 placement grid.
enum V6DemoTwoGardenPolicy {
    static let referenceSize = CGSize(width: 393, height: 852)
    static let riverRect = CGRect(x: 0, y: 325, width: 166, height: 345)
    static let recoveryDuration: TimeInterval = 15
    static var knowledge: String { V6ContentCatalog.shared.task("sunflower-wet-soil")?.knowledge ?? "" }

    private static func riverCenterX(at y: CGFloat) -> CGFloat {
        let knots: [(CGFloat, CGFloat)] = [(350, 8), (410, 43), (450, 62),
                                          (510, 42), (550, 60), (610, 102)]
        for index in 1..<knots.count where y <= knots[index].0 {
            let before = knots[index - 1], after = knots[index]
            let amount = max(0, (y - before.0) / (after.0 - before.0))
            return before.1 + (after.1 - before.1) * amount
        }
        return knots.last!.1
    }

    /// Water edges traced in the transparent Page 11 asset's local coordinates.
    /// Include the stones within the channel, but not grass or transparent padding.
    private static let riverWaterPath: Path = {
        let edges: [(y: CGFloat, left: CGFloat, right: CGFloat)] = [
            (24, 0, 1), (30, 0, 14), (40, 0, 30), (50, 12, 36),
            (60, 17, 49), (70, 18, 59), (80, 27, 61), (90, 34, 69),
            (100, 44, 78), (110, 52, 86), (120, 52, 92), (130, 53, 94),
            (140, 47, 89), (150, 39, 83), (160, 34, 75), (170, 34, 70),
            (180, 32, 71), (190, 44, 81), (200, 54, 95), (210, 68, 104),
            (220, 74, 118), (230, 84, 125), (240, 85, 126), (250, 90, 113),
            (260, 89, 105), (270, 88, 103), (280, 79, 105), (290, 71, 120),
            (300, 64, 116), (310, 66, 111), (320, 65, 101), (330, 69, 75)
        ]
        let outline = edges.map { CGPoint(x: riverRect.minX + $0.left, y: riverRect.minY + $0.y) }
            + edges.reversed().map { CGPoint(x: riverRect.minX + $0.right, y: riverRect.minY + $0.y) }
        return Path { path in
            path.addLines(outline)
            path.closeSubpath()
        }
    }()

    static let riverCells: Set<V6GardenCell> = Set(V6GardenLayout.orderedCells.compactMap { cell -> V6GardenCell? in
        let point = V6GardenProjection.point(for: cell, in: referenceSize)
        let tile = Path { path in
            path.addLines([
                CGPoint(x: point.x, y: point.y - 12),
                CGPoint(x: point.x + 24, y: point.y),
                CGPoint(x: point.x, y: point.y + 12),
                CGPoint(x: point.x - 24, y: point.y)
            ])
            path.closeSubpath()
        }
        // Check the entire 48×24 tile, including overlap at its edges.
        return riverWaterPath.intersection(tile).cgPath.isEmpty ? nil : cell
    })

    static func isSuitable(_ cell: V6GardenCell) -> Bool {
        let point = V6GardenProjection.point(for: cell, in: referenceSize)
        return !riverCells.contains(cell)
            && (point.y < 330 || point.y > 650 || point.x - riverCenterX(at: point.y) > 110)
    }
}

extension V6ExperienceSnapshot {
    static var demoTwo: Self {
        var snapshot = Self()
        snapshot.points = 9_999
        snapshot.level = 5
        snapshot.experience = V6ProgressionPolicy.minimumExperience(for: 5)
        snapshot.city = "上海市"
        snapshot.gardenName = "我的演示花园"
        snapshot.didAcknowledgeBirdUnlock = true
        var sunflower = V6GardenObject(kind: .sunflower, anchor: .init(column: 6, row: 8))
        sunflower.growth = 100
        sunflower.preciseGrowth = 100
        sunflower.sceneArtwork = "V6DemoTwoSunflowerWilted"
        let station = V6GardenObject(kind: .birdStation, anchor: .init(column: 4, row: 2))
        snapshot.objects = [sunflower, station]
        snapshot.dugCells = sunflower.occupiedCells
        snapshot.environmentEvent = .init(plantID: sunflower.id)
        snapshot.blockedWaterCells = V6DemoTwoGardenPolicy.riverCells
        return snapshot
    }
}

struct V6DemoSelectionView: View {
    @Environment(\.dismiss) private var dismiss
    let onSelect: (V6ExperienceMode) -> Void

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text("选择一段花园旅程").font(.title2.bold())
                    choice(.demo, title: "演示 1 · 认识植物", detail: "拍照认识银杏，播种照料，收到季节来信。", symbol: "camera")
                    choice(.demoTwo, title: "演示 2 · 商店与花园", detail: "兑换物品，布置花园，帮向日葵找到合适的位置。", symbol: "leaf")
                    Text("两套演示的进度独立，重启后恢复初始布置。")
                        .font(.footnote).foregroundStyle(V6ProfileStyle.muted)
                }
                .padding(24).foregroundStyle(V6ProfileStyle.ink)
            }
            .background(V6ProfileStyle.paper.ignoresSafeArea())
            .navigationTitle("演示花园").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("关闭") { dismiss() } } }
        }
    }

    private func choice(_ mode: V6ExperienceMode, title: String, detail: String, symbol: String) -> some View {
        Button { dismiss(); onSelect(mode) } label: {
            HStack(spacing: 14) {
                Image(systemName: symbol).font(.title2).frame(width: 38)
                VStack(alignment: .leading, spacing: 8) {
                    Text(title).font(.headline)
                    Text(detail).font(.subheadline).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
            }
            .padding(20).frame(maxWidth: .infinity, minHeight: 125, alignment: .leading)
            .background(V6ProfileStyle.mint, in: RoundedRectangle(cornerRadius: 22))
            .contentShape(RoundedRectangle(cornerRadius: 22))
        }.buttonStyle(V6PressFeedbackStyle())
            .accessibilityIdentifier("demo-choice-\(mode.rawValue)")
    }
}

/// Page 11 envelope → centered letter. The read flag is attached to a stable
/// letter ID, so closing the paper never destroys either message.
struct V6EnvironmentInboxView: View {
    @EnvironmentObject private var store: V6ExperienceStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let onClose: () -> Void
    let onInspect: () -> Void
    var initialLetterID: UUID? = nil
    @State private var openingLetter: V6EnvironmentLetter?
    @State private var openedLetter: V6EnvironmentLetter?
    @State private var error: String?
    @State private var browsingSavedLetters = false

    var body: some View {
        ZStack {
            Color(red: 20 / 255, green: 48 / 255, blue: 51 / 255)
                .opacity(openingLetter != nil || openedLetter != nil || browsingSavedLetters || unreadLetter == nil ? 0.36 : 0)
                .ignoresSafeArea().contentShape(Rectangle())
                .onTapGesture(perform: goBack)
            if let letter = openingLetter {
                V6LetterOpeningView { finishOpening(letter) }.transition(.opacity)
            } else if let letter = openedLetter {
                letterPaper(letter).transition(.opacity)
            } else if let letter = unreadLetter, !browsingSavedLetters {
                risingEnvelope(letter)
            } else {
                VStack(spacing: 18) {
                    HStack {
                        Text("花园信箱").font(.title2.bold())
                        Spacer()
                        Button(action: onClose) { Image(systemName: "xmark").frame(width: 44, height: 44).contentShape(Rectangle()) }
                            .accessibilityLabel("返回花园")
                    }
                    ForEach(store.environmentLetters) { letter in
                        Button {
                            open(letter)
                        } label: {
                            HStack(spacing: 16) {
                                Image("V6DemoTwoEnvelope").resizable().scaledToFit().frame(width: 70, height: 53)
                                VStack(alignment: .leading, spacing: 6) {
                                    Text("植物来信").font(.headline)
                                    Text(letter.title).font(.subheadline)
                                    Text((store.current.readLetterIDs ?? []).contains(letter.id) ? "已读 · 可再次打开" : "未读")
                                        .font(.caption).foregroundStyle(V6ProfileStyle.muted)
                                }
                                Spacer(minLength: 0)
                            }.padding(16).background(V6ProfileStyle.mint, in: RoundedRectangle(cornerRadius: 18))
                                .contentShape(RoundedRectangle(cornerRadius: 18))
                        }
                    }
                    if let error { Text(error).font(.caption).foregroundStyle(.red) }
                }
                .padding(24).frame(maxWidth: 341)
                .background(V6ProfileStyle.paper, in: RoundedRectangle(cornerRadius: 28))
                .padding(26)
            }
        }
        .foregroundStyle(V6ProfileStyle.ink).buttonStyle(V6PressFeedbackStyle())
        .accessibilityAddTraits(.isModal).accessibilityAction(.escape, onClose)
        .v6SwipeBack(prefersNativePop: false, action: goBack)
        .v6BackSwipeSurface(resetOn: openingLetter?.id ?? openedLetter?.id)
        .task(id: initialLetterID) {
            if let letter = store.environmentLetters.first(where: { $0.id == initialLetterID }) {
                open(letter)
            }
        }
    }

    private func letterPaper(_ letter: V6EnvironmentLetter) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                animatedEnvelope(width: 70, height: 53)
                    .frame(maxWidth: .infinity).padding(.top, 6)
                Text(letter.title).font(.system(size: 20, weight: .bold))
                Rectangle().fill(V6ProfileStyle.teal.opacity(0.45)).frame(height: 1)
                Text((letter.isRecovery ? letter.definition?.letter.recoveryBody : letter.definition?.letter.body ?? "")?.replacingOccurrences(of: "{name}", with: store.current.displayName) ?? "")
                    .font(.system(size: 15)).lineSpacing(5).fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text("—— \(letter.definition?.letter.signature ?? "花园里的植物")")
                    .font(.system(size: 13)).foregroundStyle(V6ProfileStyle.teal).padding(.top, 8)
                Button {
                    if letter.isRecovery { onClose() }
                    else { store.selectEnvironmentTask(letter.taskID); onInspect() }
                } label: {
                    Text(letter.isRecovery ? "收好这封信" : letter.definition?.letter.action ?? "去看看植物")
                        .font(.system(size: 16, weight: .bold)).foregroundStyle(V6ProfileStyle.paper)
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .background(Color(red: 31 / 255, green: 89 / 255, blue: 97 / 255), in: RoundedRectangle(cornerRadius: 16))
                        .contentShape(RoundedRectangle(cornerRadius: 16))
                }.padding(.top, 12)
                Button(action: { browsingSavedLetters = true; openedLetter = nil }) {
                    Text("返回信箱")
                        .font(.caption)
                        .frame(maxWidth: .infinity, minHeight: 30)
                        .contentShape(Rectangle())
                }
            }
            .padding(28).frame(maxWidth: 341)
            .background(V6ProfileStyle.paper, in: RoundedRectangle(cornerRadius: 28))
            .padding(26)
        }.scrollIndicators(.hidden).defaultScrollAnchor(.center, for: .alignment).frame(maxHeight: 580)
    }

    private var unreadLetter: V6EnvironmentLetter? {
        store.environmentLetters.first { !(store.current.readLetterIDs ?? []).contains($0.id) }
    }

    private func open(_ letter: V6EnvironmentLetter) {
        guard openingLetter == nil else { return }
        error = nil
        withAnimation(V6Motion.guidance(reduceMotion: reduceMotion)) { openingLetter = letter }
    }

    private func finishOpening(_ letter: V6EnvironmentLetter) {
        guard openingLetter?.id == letter.id else { return }
        do {
            try store.readEnvironmentLetter(letter.id)
            openedLetter = letter
        } catch { self.error = error.localizedDescription }
        openingLetter = nil
    }

    private func goBack() {
        if openingLetter != nil { openingLetter = nil }
        else if openedLetter != nil { openedLetter = nil }
        else { onClose() }
    }

    /// Page 11 1004:5105: keep the garden visible behind the mailbox animation.
    private func risingEnvelope(_ letter: V6EnvironmentLetter) -> some View {
        GeometryReader { geometry in
            let scale = V6GardenProjection.scale(in: geometry.size)
            let offsetX = (geometry.size.width - 393 * scale) / 2
            let offsetY = (geometry.size.height - 852 * scale) / 2
            Image("V6DemoTwoMailboxDoor").resizable().scaledToFit()
                .frame(width: 42 * scale, height: 38 * scale)
                .keyframeAnimator(initialValue: DoorMotion(opacity: reduceMotion ? 1 : 0.4, scale: reduceMotion ? 1 : 0.52), repeating: !reduceMotion) { image, value in
                    image.opacity(value.opacity).scaleEffect(y: value.scale, anchor: .bottom)
                } keyframes: { _ in
                    KeyframeTrack(\.opacity) {
                        CubicKeyframe(1, duration: 0.25)
                        LinearKeyframe(1, duration: 1.75)
                    }
                    KeyframeTrack(\.scale) {
                        CubicKeyframe(1, duration: 0.25)
                        LinearKeyframe(1, duration: 1.75)
                    }
                }
                .position(x: offsetX + 140 * scale, y: offsetY + 234 * scale)
                .allowsHitTesting(false)
            Button { open(letter) } label: {
                animatedEnvelope(width: 64 * scale, height: 48 * scale)
                    .frame(width: 107 * scale, height: 117 * scale)
                    .contentShape(Rectangle())
            }
            .position(x: offsetX + 153 * scale, y: offsetY + 181 * scale)
            .accessibilityLabel("打开植物来信")
            Button { open(letter) } label: {
                Text("信箱里有一封植物的信").font(.system(size: 14, weight: .bold))
                    .frame(width: 264 * scale, height: 46 * scale)
                    .background(V6ProfileStyle.paper, in: Capsule()).contentShape(Capsule())
            }.position(x: offsetX + 198 * scale, y: offsetY + 290 * scale)
            Button(action: { browsingSavedLetters = true }) {
                Text("查看收好的信")
                    .font(.caption.bold())
                    .padding(10)
                    .background(V6ProfileStyle.paper, in: Capsule())
                    .contentShape(Rectangle())
            }
                .position(x: offsetX + 198 * scale, y: offsetY + 339 * scale)
            Button(action: onClose) {
                Image(systemName: "xmark").frame(width: 44, height: 44)
                    .background(V6ProfileStyle.paper, in: Circle()).contentShape(Circle())
            }.position(x: geometry.size.width - 40, y: offsetY + 158 * scale)
                .accessibilityLabel("返回花园")
            if let error {
                Text(error).font(.caption).foregroundStyle(.red)
                    .position(x: geometry.size.width / 2, y: offsetY + 380 * scale)
            }
        }
    }

    private func animatedEnvelope(width: CGFloat, height: CGFloat) -> some View {
        Image("V6DemoTwoEnvelope").resizable().scaledToFit().frame(width: width, height: height)
            // Figma opacity .2→1 in .22s, y 34→0 in .42s, then hold to 2s.
            .keyframeAnimator(initialValue: EnvelopeMotion(opacity: reduceMotion ? 1 : 0.2, y: reduceMotion ? 0 : 34), repeating: !reduceMotion) { image, value in
                image.opacity(value.opacity).offset(y: value.y)
            } keyframes: { _ in
                KeyframeTrack(\.opacity) {
                    CubicKeyframe(1, duration: 0.22)
                    LinearKeyframe(1, duration: 1.78)
                }
                KeyframeTrack(\.y) {
                    CubicKeyframe(0, duration: 0.42)
                    LinearKeyframe(0, duration: 1.58)
                }
            }
    }

    private struct DoorMotion { var opacity = 0.4; var scale = 0.52 }
    private struct EnvelopeMotion { var opacity = 0.2; var y = 34.0 }
}

struct V6EnvironmentTaskPanel: View {
    let text: String
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil
    let onDismiss: () -> Void

    var body: some View {
        HStack(alignment: .bottom, spacing: 10) {
            V6CurrentCompanion().frame(width: 57, height: 75)
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text("种子伙伴").font(.system(size: 11, weight: .bold))
                    Spacer(minLength: 0)
                    Button(action: onDismiss) {
                        Image(systemName: "xmark").font(.caption).frame(width: 30, height: 30).contentShape(Rectangle())
                    }.accessibilityLabel("收起伙伴提示")
                }
                Text(text).font(.system(size: 14)).lineSpacing(4).fixedSize(horizontal: false, vertical: true)
                if let actionTitle, let action {
                    Button(action: action) {
                        Text(actionTitle)
                            .font(.subheadline.bold())
                            .frame(minHeight: 36)
                            .contentShape(Rectangle())
                    }
                }
            }
            .padding(14).frame(maxWidth: 245, alignment: .leading)
            .background(V6ProfileStyle.paper, in: RoundedRectangle(cornerRadius: 20))
        }
        .foregroundStyle(V6ProfileStyle.ink).buttonStyle(V6PressFeedbackStyle())
        .padding(.horizontal, 18)
    }
}
