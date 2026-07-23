import SwiftUI

struct QuickStartView: View {
    let onComplete: () -> Void

    @AppStorage("soundEnabled") private var soundEnabled = true
    @AppStorage("hapticsEnabled") private var hapticsEnabled = true
    @AppStorage("demoModeEnabled") private var demoModeEnabled = true
    @State private var showPreferences = false

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.96, green: 0.97, blue: 0.82),
                    Color(red: 0.80, green: 0.93, blue: 0.63),
                    Color(red: 0.35, green: 0.66, blue: 0.36)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            Circle()
                .fill(Color.white.opacity(0.20))
                .frame(width: 340, height: 340)
                .blur(radius: 2)
                .offset(x: 150, y: -300)

            ScrollView {
                VStack(spacing: PQSpacing.lg) {
                    hero
                    promiseCard
                    preferenceCard

                    Button {
                        HapticFeedback.investigationCompleted()
                        onComplete()
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("快速开始")
                                    .font(.title3.bold())
                                Text("使用推荐设置进入自然调查局")
                                    .font(.caption)
                                    .opacity(0.78)
                            }
                            Spacer()
                            Image(systemName: "arrow.right.circle.fill")
                                .font(.title)
                        }
                        .padding(.horizontal, 20)
                    }
                    .buttonStyle(PrimaryActionButtonStyle())
                    .accessibilityLabel("快速开始")
                    .accessibilityHint("完成首次配置并进入首页")

                    Label("无需账号 · 不填写真实姓名 · 数据保存在本机", systemImage: "hand.raised.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(PQColor.forest)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: 620)
                .frame(maxWidth: .infinity)
                .padding(PQSpacing.lg)
                .padding(.top, 22)
                .padding(.bottom, PQSpacing.xl)
            }
        }
    }

    private var hero: some View {
        VStack(spacing: PQSpacing.md) {
            ZStack {
                Circle()
                    .fill(PQColor.forest.opacity(0.23))
                    .frame(width: 176, height: 176)
                    .offset(y: 11)

                Circle()
                    .fill(
                        LinearGradient(
                            colors: [Color(red: 0.26, green: 0.72, blue: 0.32), PQColor.forest],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 172, height: 172)
                    .overlay {
                        Circle()
                            .stroke(Color.white.opacity(0.65), lineWidth: 6)
                            .padding(11)
                    }
                    .shadow(color: PQColor.forest.opacity(0.32), radius: 20, y: 14)

                Image(systemName: "magnifyingglass")
                    .font(.system(size: 76, weight: .medium))
                    .foregroundStyle(.white)
                    .offset(x: -5, y: -3)

                Image(systemName: "leaf.fill")
                    .font(.system(size: 43, weight: .bold))
                    .foregroundStyle(PQColor.sunlight)
                    .offset(x: 57, y: -55)
                    .rotationEffect(.degrees(-18))
                    .shadow(color: .black.opacity(0.18), radius: 3, y: 3)
            }

            VStack(spacing: 6) {
                Text("加入自然调查局")
                    .font(.system(size: 38, weight: .bold, design: .serif))
                    .foregroundStyle(PQColor.ink)
                Text("从一片叶子开始，学会亲自找到答案")
                    .font(.headline)
                    .foregroundStyle(PQColor.forest)
                    .multilineTextAlignment(.center)
            }

            HStack(spacing: 8) {
                Text("LV.1")
                    .font(.caption.bold().monospacedDigit())
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(PQColor.terracotta, in: Capsule())
                Text("见习观察员")
                    .font(.subheadline.bold())
                    .foregroundStyle(PQColor.ink)
            }
        }
    }

    private var promiseCard: some View {
        HStack(spacing: PQSpacing.sm) {
            QuickStartPromise(symbol: "eye.fill", title: "观察", color: Color(red: 0.08, green: 0.66, blue: 0.86))
            QuickStartPromise(symbol: "camera.macro", title: "取证", color: Color(red: 1.00, green: 0.43, blue: 0.18))
            QuickStartPromise(symbol: "lightbulb.fill", title: "推理", color: Color(red: 0.55, green: 0.30, blue: 0.92))
            QuickStartPromise(symbol: "book.closed.fill", title: "记录", color: Color(red: 0.08, green: 0.70, blue: 0.34))
        }
        .padding(PQSpacing.md)
                .background(PQColor.parchment.opacity(0.80), in: RoundedRectangle(cornerRadius: 25))
        .shadow(color: PQColor.ink.opacity(0.10), radius: 16, y: 9)
    }

    private var preferenceCard: some View {
        VStack(spacing: 0) {
            Button {
                withAnimation(.snappy) {
                    showPreferences.toggle()
                }
            } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("开始前的偏好")
                            .font(.headline)
                            .foregroundStyle(PQColor.ink)
                        Text("推荐设置已开启，也可以先调整")
                            .font(.caption)
                            .foregroundStyle(PQColor.mutedInk)
                    }
                    Spacer()
                    Image(systemName: showPreferences ? "chevron.up.circle.fill" : "slider.horizontal.3")
                        .font(.title2)
                        .foregroundStyle(PQColor.forest)
                }
                .padding(PQSpacing.md)
            }
            .buttonStyle(.plain)

            if showPreferences {
                Divider()
                    .padding(.horizontal, PQSpacing.md)

                VStack(spacing: PQSpacing.md) {
                    QuickStartToggle(
                        title: "声音",
                        symbol: "speaker.wave.2.fill",
                        color: Color(red: 1.00, green: 0.43, blue: 0.18),
                        isOn: $soundEnabled
                    )
                    QuickStartToggle(
                        title: "触觉",
                        symbol: "hand.tap.fill",
                        color: Color(red: 0.55, green: 0.30, blue: 0.92),
                        isOn: $hapticsEnabled
                    )
                    QuickStartToggle(
                        title: "稳定演示",
                        symbol: "play.rectangle.fill",
                        color: Color(red: 0.08, green: 0.66, blue: 0.86),
                        isOn: $demoModeEnabled
                    )
                }
                .padding(PQSpacing.md)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .background(PQColor.parchment.opacity(0.90), in: RoundedRectangle(cornerRadius: 25))
        .shadow(color: PQColor.ink.opacity(0.09), radius: 15, y: 8)
    }
}

private struct QuickStartPromise: View {
    let symbol: String
    let title: String
    let color: Color

    var body: some View {
        VStack(spacing: 7) {
            Image(systemName: symbol)
                .font(.title3)
                .foregroundStyle(.white)
                .frame(width: 44, height: 44)
                .background(
                    LinearGradient(
                        colors: [color.opacity(0.72), color],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    in: RoundedRectangle(cornerRadius: 14)
                )
                .shadow(color: color.opacity(0.3), radius: 5, y: 4)
            Text(title)
                .font(.caption.bold())
                .foregroundStyle(PQColor.ink)
        }
        .frame(maxWidth: .infinity)
    }
}

private struct QuickStartToggle: View {
    let title: String
    let symbol: String
    let color: Color
    @Binding var isOn: Bool

    var body: some View {
        Toggle(isOn: $isOn) {
            Label {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(PQColor.ink)
            } icon: {
                Image(systemName: symbol)
                    .foregroundStyle(color)
                    .frame(width: 28)
            }
        }
        .tint(PQColor.forest)
    }
}
