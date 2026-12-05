import SwiftUI

struct V6RecognitionLoadingView<Photo: View>: View {
    let photo: Photo
    let onExit: () -> Void

    var body: some View {
        GeometryReader { geometry in
            ViewThatFits(in: .vertical) {
                content(minHeight: geometry.size.height)
                ScrollView { content(minHeight: 0) }
            }
        }
    }

    private func content(minHeight: CGFloat) -> some View {
        VStack(spacing: 0) {
            Label("每一次发现，都值得认真看看", systemImage: "leaf")
                .font(.caption.weight(.semibold)).foregroundStyle(V6ProfileStyle.teal)
                .padding(.top, 32)
            Spacer(minLength: 36)
            ZStack(alignment: .bottomTrailing) {
                RoundedRectangle(cornerRadius: 34).fill(V6ProfileStyle.mint)
                    .rotationEffect(.degrees(-4)).padding(4)
                photo.padding(12)
                    .background(.white, in: RoundedRectangle(cornerRadius: 30))
                    .overlay { RoundedRectangle(cornerRadius: 30).stroke(V6ProfileStyle.line, lineWidth: 1) }
                Image("V6ExploreGuideCompanion").resizable().scaledToFit()
                    .frame(width: 112, height: 116)
                    .offset(x: 12, y: 35).accessibilityHidden(true)
            }
            .frame(maxWidth: 310).frame(height: 244)
            .padding(.horizontal, 28).padding(.bottom, 55)
            Text("正在认识这株植物").font(.title2.bold())
                .foregroundStyle(V6ProfileStyle.ink)
            Text("看看照片中的叶片、花果和整体外观")
                .font(.subheadline).foregroundStyle(V6ProfileStyle.muted)
                .multilineTextAlignment(.center).padding(.top, 10)
            HStack(spacing: 10) {
                ProgressView().tint(V6ProfileStyle.teal)
                Text("正在整理照片线索…").font(.subheadline.weight(.medium))
            }
            .foregroundStyle(V6ProfileStyle.teal).padding(.horizontal, 20).padding(.vertical, 13)
            .background(V6ProfileStyle.mint, in: Capsule()).padding(.top, 24)
            Spacer(minLength: 32)
            Text("识别后，一起确认它的植物分身。")
                .font(.caption).foregroundStyle(V6ProfileStyle.muted).padding(.bottom, 14)
            Button(action: onExit) {
                Text("退出探索").font(.subheadline.weight(.semibold))
                    .foregroundStyle(V6ProfileStyle.ink)
                    .frame(minWidth: 140, minHeight: 46)
                    .background(.white.opacity(0.75), in: Capsule())
                    .overlay { Capsule().stroke(V6ProfileStyle.line, lineWidth: 1) }
            }.buttonStyle(.plain).padding(.bottom, 24)
        }
        .frame(maxWidth: .infinity).frame(minHeight: minHeight)
    }
}
