import SwiftUI

struct V6LetterArrivalBanner: View {
    let count: Int
    let onOpen: () -> Void
    let onDismiss: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Button(action: onOpen) {
                HStack(spacing: 12) {
                    Image(systemName: "envelope.badge.fill")
                        .font(.title2).foregroundStyle(V6ProfileStyle.coral)
                    VStack(alignment: .leading, spacing: 5) {
                        Text("植物朋友来信啦！").font(.headline)
                        Text("\(count) 封新来信 · 轻点查看")
                            .font(.subheadline).foregroundStyle(V6ProfileStyle.muted)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.caption.bold())
                }
                .frame(maxWidth: .infinity, minHeight: 64, alignment: .leading)
                .contentShape(Rectangle())
            }
            .accessibilityLabel("植物朋友来信啦，\(count)封未读，查看来信")
            Button(action: onDismiss) {
                Image(systemName: "xmark").font(.subheadline.weight(.semibold))
                    .frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .accessibilityLabel("稍后阅读来信")
        }
        .buttonStyle(V6FullAreaButtonStyle())
        .foregroundStyle(V6ProfileStyle.ink)
        .padding(.leading, 16).padding(.trailing, 6).padding(.vertical, 6)
        .background(V6ProfileStyle.paper, in: RoundedRectangle(cornerRadius: 22))
        .overlay { RoundedRectangle(cornerRadius: 22).stroke(V6ProfileStyle.coral.opacity(0.5), lineWidth: 1.5) }
        .shadow(color: .black.opacity(0.12), radius: 12, y: 4)
        .accessibilityIdentifier("garden-new-letter-banner")
    }
}

struct V6LetterArrivalCard: View {
    let count: Int
    let onOpen: () -> Void
    let onDismiss: () -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(0.42).ignoresSafeArea().accessibilityHidden(true)
            V6AdaptiveModalContent {
                VStack(spacing: 14) {
                    Image("V6ProfileFriendEnvelope")
                        .resizable().scaledToFit().frame(width: 120, height: 90)
                        .accessibilityHidden(true)
                    Text("植物朋友来信啦！").font(.title2.bold()).accessibilityAddTraits(.isHeader)
                    Text(count == 1 ? "有一封信等你打开。" : "有 \(count) 封信等你打开。")
                        .font(.subheadline).foregroundStyle(V6ProfileStyle.muted)
                    V6PageButton(title: "打开来信", action: onOpen)
                        .accessibilityIdentifier("garden-open-new-letter")
                    Button("稍后再看", action: onDismiss)
                        .font(.subheadline.bold()).frame(minHeight: 44)
                }
                .multilineTextAlignment(.center)
                .padding(24).frame(maxWidth: 340)
                .background(V6ProfileStyle.paper, in: RoundedRectangle(cornerRadius: 28))
                .padding(24)
            }
            .scrollIndicators(.hidden).defaultScrollAnchor(.center, for: .alignment)
        }
        .foregroundStyle(V6ProfileStyle.ink)
        .buttonStyle(V6PressFeedbackStyle())
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape, onDismiss)
        .accessibilityIdentifier("garden-new-letter-card")
    }
}
