import SwiftUI

extension V6FirstGardenGuideStep {
    var dialogueLines: [String] {
        switch self {
        case .explore:
            ["你好呀，我是种子伙伴！", "一起认识身边的第一株植物吧。", "拍下整株和叶子，把发现带回花园。"]
        case .dig:
            ["银杏种子到家啦！", "先点出连续的 3×3 耕地，共 9 格。", "每格 2 积分，准备好就能播种啦。"]
        case .plant:
            ["耕地准备好了！", "打开背包，点选银杏种子，再点这片 3×3 耕地。", "也可以向上拖动种子，直接种进耕地。"]
        case .water:
            ["种子已经住进土里啦！", "第 1 步，点一下「浇水」工具。", "第 2 步，再点花园里刚种下的银杏，就能给它浇水。"]
        case .decorate:
            ["银杏喝到水啦！", "背包分为种子、家具和收获，东西都会放在这里。", "送你一张花园圆凳，打开家具栏试着摆一摆吧。"]
        case .moveFurniture:
            ["圆凳摆好了！", "选好移动工具，按住圆凳拖到你喜欢的空地后松手。", "绿色可以放下，红色时换个位置，花园由你自由布置。"]
        }
    }

    var actionTitle: String {
        switch self {
        case .explore: "开始探索"
        case .dig: "选择开垦工具"
        case .plant: "打开种子背包"
        case .water: "选择浇水工具"
        case .decorate: "打开家具背包"
        case .moveFurniture: "试着移动圆凳"
        }
    }
}

/// Page 2, 1084:10710. The same dialogue presentation follows the saved
/// onboarding steps; taking an action returns control to the actual garden.
struct V6FirstGardenGuideView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var dialogueVisible = false
    let step: V6FirstGardenGuideStep
    let onAction: () -> Void
    let onLater: () -> Void

    private var dialogueLines: [String] { step.dialogueLines }

    @ScaledMetric(relativeTo: .body) private var dialogueSize: CGFloat = 14
    @ScaledMetric(relativeTo: .body) private var lineHeight: CGFloat = 25
    @ScaledMetric(relativeTo: .caption) private var captionSize: CGFloat = 12

    private let actionColor = Color(red: 237 / 255, green: 124 / 255, blue: 106 / 255)

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                V6GardenBackdrop()
                    .frame(width: geometry.size.width, height: geometry.size.height)
                    .clipped()
                    .blur(radius: 5)
                    .accessibilityHidden(true)
                Color.black.opacity(0.16)
                    .accessibilityHidden(true)

                VStack {
                    HStack {
                        Spacer()
                        Button(action: onLater) {
                            Text("稍后再说")
                                .font(.system(size: captionSize))
                                .foregroundStyle(.white)
                                .frame(minWidth: 72, minHeight: 44)
                                .contentShape(Rectangle())
                        }
                            .buttonStyle(V6PressFeedbackStyle())
                            .accessibilityLabel("稍后继续种子伙伴的引导")
                    }
                    .padding(.horizontal, 14)
                    .padding(.top, max(43, geometry.safeAreaInsets.top))
                    Spacer(minLength: 96)
                    dialogue
                        .opacity(dialogueVisible ? 1 : 0)
                        .offset(y: reduceMotion || dialogueVisible ? 0 : 12)
                        .padding(.horizontal, 14)
                        .padding(.bottom, max(44, max(geometry.safeAreaInsets.bottom + 11,
                                                     geometry.size.height * 45 / 852)))
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            .clipped()
        }
        .ignoresSafeArea()
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape, onLater)
        .task {
            do { try await Task.sleep(for: .milliseconds(reduceMotion ? 0 : 80)) } catch { return }
            withAnimation(V6Motion.guidance(reduceMotion: reduceMotion)) { dialogueVisible = true }
        }
    }

    private var dialogue: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(dialogueLines, id: \.self) { line in
                    Text(line)
                        .font(.system(size: dialogueSize))
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, minHeight: lineHeight, alignment: .leading)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("种子伙伴说：" + dialogueLines.joined(separator: " "))

            HStack {
                Spacer(minLength: 0)
                Button(action: onAction) {
                    HStack(spacing: 8) {
                        Text(step.actionTitle).font(.system(size: dialogueSize, weight: .medium))
                        Text("›").font(.system(size: 18, weight: .medium)).accessibilityHidden(true)
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 18)
                    .frame(minHeight: 44)
                    .background(actionColor, in: Capsule())
                    .contentShape(Capsule())
                }
                .buttonStyle(V6PressFeedbackStyle())
            }
        }
        .foregroundStyle(V6ProfileStyle.ink)
        .padding(.horizontal, 22)
        .padding(.top, 30)
        .padding(.bottom, 16)
        .background(V6ProfileStyle.paper, in: RoundedRectangle(cornerRadius: 20))
        .overlay { RoundedRectangle(cornerRadius: 20).stroke(V6ProfileStyle.ink, lineWidth: 1.25) }
        .shadow(color: V6ProfileStyle.ink.opacity(0.12), radius: 4, y: 3)
        .overlay(alignment: .topLeading) {
            Text("种子伙伴")
                .font(.system(size: captionSize, weight: .medium))
                .foregroundStyle(V6ProfileStyle.ink)
                .padding(.horizontal, 20).padding(.vertical, 3)
                .frame(minHeight: 28)
                .background(V6ProfileStyle.paper, in: Capsule())
                .overlay { Capsule().stroke(V6ProfileStyle.ink, lineWidth: 1.25) }
                .padding(.leading, 17)
                .offset(y: -12)
                .accessibilityHidden(true)
        }
        .overlay(alignment: .topTrailing) {
            V6CurrentCompanion()
                .frame(width: 64, height: 96)
                .padding(.trailing, 4)
                .offset(y: -93)
                .accessibilityHidden(true)
        }
    }
}
