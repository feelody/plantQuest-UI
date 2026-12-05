import SwiftUI

struct V6GardenWrapUpView: View {
    let hasRealPlant: Bool
    let onContinue: () -> Void
    let onGarden: () -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(0.46).ignoresSafeArea().accessibilityHidden(true)
            V6AdaptiveModalContent {
                VStack(spacing: 18) {
                    Label("基础教学完成", systemImage: "checkmark.seal.fill")
                        .font(.caption.bold()).foregroundStyle(V6ProfileStyle.teal)
                    V6CurrentCompanion(pose: .camera).frame(height: 130)
                    Text("准备好，开启你的自由探索吧！")
                        .font(.title2.bold()).multilineTextAlignment(.center).accessibilityAddTraits(.isHeader)
                    Text("圆凳搬好啦！你已经学会种植、浇水，也能用背包装点自己的花园了。")
                        .font(.subheadline).foregroundStyle(V6ProfileStyle.muted).multilineTextAlignment(.center)
                    Text(hasRealPlant ? "接下来，自己选一株感兴趣的植物，拍下它的新发现吧。" :
                        "接下来，去身边发现第一株真实植物，拍下它，建立属于它的分身吧。")
                        .font(.subheadline).multilineTextAlignment(.center).padding(16)
                        .background(V6ProfileStyle.mint, in: RoundedRectangle(cornerRadius: 18))
                    V6PageButton(title: "开启自由探索", action: onContinue)
                        .accessibilityIdentifier("tutorial-start-free-exploration")
                    Button("先逛逛花园", action: onGarden).font(.subheadline.bold()).frame(minHeight: 44)
                        .buttonStyle(V6PressFeedbackStyle())
                }
                .padding(24).frame(maxWidth: 350)
                .background(V6ProfileStyle.paper, in: RoundedRectangle(cornerRadius: 28))
                .padding(24)
            }.scrollIndicators(.hidden).defaultScrollAnchor(.center, for: .alignment)
        }
        .foregroundStyle(V6ProfileStyle.ink).accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape, onGarden)
    }
}
