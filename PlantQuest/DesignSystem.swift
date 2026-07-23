import SwiftUI

enum PQColor {
    static let forest = Color(red: 0.18, green: 0.33, blue: 0.17)
    static let moss = Color(red: 0.38, green: 0.51, blue: 0.27)
    static let sprout = Color(red: 0.69, green: 0.78, blue: 0.42)
    static let sunlight = Color(red: 0.93, green: 0.72, blue: 0.28)
    static let terracotta = Color(red: 0.74, green: 0.38, blue: 0.22)
    static let commissionOrange = Color(red: 0.87, green: 0.42, blue: 0.16)
    static let fieldPaper = Color(red: 0.95, green: 0.92, blue: 0.86)
    static let paperBoard = Color(red: 0.77, green: 0.67, blue: 0.51)
    static let paper = Color(red: 0.96, green: 0.90, blue: 0.72)
    static let paperDeep = Color(red: 0.89, green: 0.82, blue: 0.61)
    static let parchment = Color(red: 0.98, green: 0.93, blue: 0.80)
    static let sproutSurface = Color(red: 0.87, green: 0.93, blue: 0.70)
    static let skySurface = Color(red: 0.82, green: 0.91, blue: 0.86)
    static let ink = Color(red: 0.10, green: 0.17, blue: 0.10)
    static let mutedInk = Color(red: 0.34, green: 0.39, blue: 0.31)
}

enum PQSpacing {
    static let xs: CGFloat = 6
    static let sm: CGFloat = 10
    static let md: CGFloat = 16
    static let lg: CGFloat = 24
    static let xl: CGFloat = 32
}

enum PQMotion {
    static let press = Animation.easeOut(duration: 0.14)
    static let selection = Animation.spring(
        response: 0.38,
        dampingFraction: 0.88,
        blendDuration: 0.08
    )
    static let page = Animation.spring(
        response: 0.52,
        dampingFraction: 0.90,
        blendDuration: 0.12
    )
    static let reveal = Animation.smooth(duration: 0.30)
    static let emphasis = Animation.spring(
        response: 0.46,
        dampingFraction: 0.78,
        blendDuration: 0.10
    )

    static func respectingReduceMotion(
        _ reduceMotion: Bool,
        preferred: Animation
    ) -> Animation {
        reduceMotion ? .easeOut(duration: 0.16) : preferred
    }
}

struct PaperBackground: View {
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    PQColor.parchment,
                    PQColor.sproutSurface.opacity(contrast == .increased ? 0.92 : 0.76),
                    PQColor.paper.opacity(contrast == .increased ? 1 : 0.88)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            Canvas { context, size in
                let dot = Path(ellipseIn: CGRect(x: 0, y: 0, width: 1.2, height: 1.2))
                for x in stride(from: 10.0, through: size.width, by: 22.0) {
                    for y in stride(from: 12.0, through: size.height, by: 25.0) {
                        context.fill(
                            dot.offsetBy(dx: x, dy: y),
                            with: .color(PQColor.forest.opacity(0.035))
                        )
                    }
                }
            }
        }
        .ignoresSafeArea()
    }
}

struct PaperCardModifier: ViewModifier {
    @Environment(\.colorSchemeContrast) private var contrast

    var padding: CGFloat = PQSpacing.md

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(PQColor.parchment.opacity(0.92), in: RoundedRectangle(cornerRadius: 24))
            .overlay {
                RoundedRectangle(cornerRadius: 24)
                    .stroke(
                        PQColor.forest.opacity(contrast == .increased ? 0.34 : 0.09),
                        lineWidth: contrast == .increased ? 1.6 : 1
                    )
            }
            .shadow(
                color: PQColor.ink.opacity(contrast == .increased ? 0.12 : 0.07),
                radius: contrast == .increased ? 9 : 18,
                y: contrast == .increased ? 4 : 9
            )
    }
}

extension View {
    func paperCard(padding: CGFloat = PQSpacing.md) -> some View {
        modifier(PaperCardModifier(padding: padding))
    }
}

struct PrimaryActionButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .frame(minHeight: 54)
            .background(
                configuration.isPressed ? PQColor.moss : PQColor.forest,
                in: RoundedRectangle(cornerRadius: 18)
            )
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
            .animation(PQMotion.press, value: configuration.isPressed)
    }
}

struct CommissionButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .frame(minHeight: 60)
            .background(
                configuration.isPressed
                    ? PQColor.terracotta
                    : PQColor.commissionOrange,
                in: RoundedRectangle(cornerRadius: 8)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 8)
                    .stroke(Color.white.opacity(0.26), lineWidth: 1)
                    .padding(4)
            }
            .shadow(
                color: PQColor.commissionOrange.opacity(configuration.isPressed ? 0.12 : 0.28),
                radius: configuration.isPressed ? 4 : 11,
                y: configuration.isPressed ? 2 : 7
            )
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
            .animation(PQMotion.press, value: configuration.isPressed)
    }
}

struct PlantQuestBrandLockup: View {
    var width: CGFloat = 210

    private var height: CGFloat {
        width * 0.32
    }

    var body: some View {
        HStack(spacing: width * 0.035) {
            Image("PlantQuestLogoMark")
                .resizable()
                .scaledToFit()
                .frame(width: height, height: height)

            VStack(alignment: .leading, spacing: 0) {
                Text("探植记")
                    .font(.system(size: width * 0.135, weight: .black, design: .serif))
                    .foregroundStyle(PQColor.forest)
                    .lineLimit(1)
                Text("PlantQuest")
                    .font(.system(size: width * 0.063, weight: .semibold, design: .serif))
                    .tracking(width * 0.004)
                    .foregroundStyle(PQColor.moss)
            }
        }
        .frame(width: width, height: height)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("探植记 PlantQuest")
    }
}

struct SectionEyebrow: View {
    let text: String

    var body: some View {
        Text(text.uppercased())
            .font(.caption.weight(.bold))
            .tracking(1.4)
            .foregroundStyle(PQColor.moss)
    }
}

struct BotanicalMark: View {
    var size: CGFloat = 140
    var color: Color = PQColor.sprout

    var body: some View {
        Image(systemName: "leaf.fill")
            .font(.system(size: size, weight: .light))
            .foregroundStyle(color.opacity(0.22))
            .rotationEffect(.degrees(-24))
            .accessibilityHidden(true)
    }
}

struct ProgressPips: View {
    let current: Int
    let total: Int

    var body: some View {
        HStack(spacing: 7) {
            ForEach(0..<total, id: \.self) { index in
                Capsule()
                    .fill(index <= current ? PQColor.forest : PQColor.forest.opacity(0.14))
                    .frame(maxWidth: index == current ? 30 : 10)
                    .frame(height: 7)
                    .animation(PQMotion.selection, value: current)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("调查进度 \(current + 1) / \(total)")
    }
}
