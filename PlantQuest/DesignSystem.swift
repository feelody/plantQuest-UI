import SwiftUI
import UIKit

enum PQColor {
    /// The redesign uses a calm, botanical canvas instead of a white or
    /// paper-textured background. These surfaces stay readable in dark mode
    /// and give the high-contrast forest actions room to stand out.
    static let canvas = Color(
        light: (0.96, 0.97, 0.91),
        dark: (0.075, 0.10, 0.07)
    )
    static let elevated = Color(
        light: (0.99, 0.99, 0.96),
        dark: (0.12, 0.15, 0.105)
    )
    static let sageSurface = Color(
        light: (0.88, 0.92, 0.79),
        dark: (0.17, 0.23, 0.13)
    )
    static let leafAccent = Color(
        light: (0.64, 0.78, 0.36),
        dark: (0.68, 0.80, 0.43)
    )
    static let deepCanopy = Color(
        light: (0.06, 0.15, 0.095),
        dark: (0.90, 0.94, 0.82)
    )
    static let forest = Color(
        light: (0.14, 0.30, 0.20),
        dark: (0.67, 0.80, 0.51)
    )
    static let moss = Color(
        light: (0.31, 0.48, 0.26),
        dark: (0.75, 0.83, 0.59)
    )
    static let sprout = Color(
        light: (0.61, 0.77, 0.35),
        dark: (0.58, 0.68, 0.34)
    )
    static let sunlight = Color(red: 0.93, green: 0.72, blue: 0.28)
    static let sky = Color(
        light: (0.22, 0.53, 0.58),
        dark: (0.48, 0.76, 0.78)
    )
    static let iris = Color(
        light: (0.43, 0.36, 0.65),
        dark: (0.68, 0.62, 0.88)
    )
    static let terracotta = Color(
        light: (0.74, 0.38, 0.22),
        dark: (0.94, 0.57, 0.39)
    )
    static let commissionOrange = Color(red: 0.79, green: 0.31, blue: 0.13)
    static let fieldPaper = Color(
        light: (0.96, 0.95, 0.90),
        dark: (0.12, 0.15, 0.10)
    )
    static let paperBoard = Color(
        light: (0.77, 0.67, 0.51),
        dark: (0.25, 0.23, 0.17)
    )
    static let paper = Color(
        light: (0.95, 0.92, 0.81),
        dark: (0.25, 0.24, 0.16)
    )
    static let paperDeep = Color(
        light: (0.90, 0.85, 0.71),
        dark: (0.33, 0.30, 0.20)
    )
    static let parchment = Color(
        light: (1.00, 0.98, 0.92),
        dark: (0.18, 0.18, 0.14)
    )
    static let sproutSurface = Color(
        light: (0.92, 0.95, 0.85),
        dark: (0.13, 0.19, 0.10)
    )
    static let skySurface = Color(
        light: (0.90, 0.95, 0.93),
        dark: (0.12, 0.19, 0.17)
    )
    static let ink = Color(
        light: (0.09, 0.21, 0.12),
        dark: (0.94, 0.92, 0.82)
    )
    static let mutedInk = Color(
        light: (0.33, 0.38, 0.35),
        dark: (0.73, 0.74, 0.65)
    )

    static let forestSolid = Color(red: 0.14, green: 0.30, blue: 0.20)
    static let mossSolid = Color(red: 0.31, green: 0.48, blue: 0.26)
}

/// A plant image that never collapses into an empty asset slot. The first
/// campus catalog only ships verified photos for featured investigations;
/// the remaining reference cards use a clearly illustrated fallback instead
/// of pretending that a generic photograph belongs to that species.
struct PlantArtwork: View {
    let plant: PlantProfile

    private var fallbackColors: [Color] {
        let palettes: [[Color]] = [
            [Color(red: 0.22, green: 0.48, blue: 0.28), Color(red: 0.68, green: 0.79, blue: 0.39)],
            [Color(red: 0.13, green: 0.40, blue: 0.43), Color(red: 0.57, green: 0.74, blue: 0.63)],
            [Color(red: 0.41, green: 0.32, blue: 0.20), Color(red: 0.82, green: 0.63, blue: 0.31)],
            [Color(red: 0.32, green: 0.27, blue: 0.48), Color(red: 0.63, green: 0.57, blue: 0.74)]
        ]
        let seed = plant.id.unicodeScalars.reduce(0) { $0 + Int($1.value) }
        return palettes[seed % palettes.count]
    }

    var body: some View {
        Group {
            if let image = UIImage(named: plant.imageName) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                ZStack {
                    LinearGradient(
                        colors: fallbackColors,
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )

                    Circle()
                        .fill(.white.opacity(0.12))
                        .frame(width: 150, height: 150)
                        .offset(x: 54, y: -44)

                    Image(systemName: plant.symbol)
                        .font(.system(size: 70, weight: .light))
                        .foregroundStyle(.white.opacity(0.88))
                        .rotationEffect(.degrees(-12))
                        .shadow(color: .black.opacity(0.14), radius: 12, y: 8)
                }
            }
        }
        .clipped()
        .accessibilityHidden(true)
    }
}

private extension Color {
    init(
        light: (red: CGFloat, green: CGFloat, blue: CGFloat),
        dark: (red: CGFloat, green: CGFloat, blue: CGFloat)
    ) {
        self.init(
            uiColor: UIColor { traits in
                let components = traits.userInterfaceStyle == .dark ? dark : light
                return UIColor(
                    red: components.red,
                    green: components.green,
                    blue: components.blue,
                    alpha: 1
                )
            }
        )
    }
}

enum PQSpacing {
    static let xs: CGFloat = 6
    static let sm: CGFloat = 10
    static let md: CGFloat = 16
    static let lg: CGFloat = 24
    static let xl: CGFloat = 32
}

enum PQLayout {
    /// The width used by the main content column on iPhone and iPad.
    static let contentMaxWidth: CGFloat = 720
    static let screenPadding: CGFloat = 18
    static let cardRadius: CGFloat = 22
    static let controlHeight: CGFloat = 52
}

enum PQMotion {
    static let press = Animation.smooth(duration: 0.15)
    static let selection = Animation.smooth(duration: 0.24)
    /// Short movement for ordinary navigation and interactive content changes.
    static let navigation = Animation.easeInOut(duration: 0.28)
    static let page = Animation.smooth(duration: 0.50)
    static let reveal = Animation.smooth(duration: 0.39)
    static let emphasis = Animation.smooth(duration: 0.46)
    static let entrance = Animation.smooth(duration: 0.58)
    static let interactive = Animation.spring(
        response: 0.52,
        dampingFraction: 0.88,
        blendDuration: 0.16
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
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        ZStack(alignment: .topTrailing) {
            if reduceTransparency {
                PQColor.canvas
            } else {
                LinearGradient(
                    colors: [
                        PQColor.canvas,
                        PQColor.sageSurface.opacity(contrast == .increased ? 0.90 : 0.66),
                        PQColor.canvas
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )

                Circle()
                    .fill(PQColor.leafAccent.opacity(0.08))
                    .frame(width: 280, height: 280)
                    .offset(x: 112, y: -124)

                BotanicalMark(
                    size: 210,
                    color: PQColor.leafAccent
                )
                .offset(x: 74, y: -54)
            }
        }
        .ignoresSafeArea()
    }
}

/// Applies the paper grain without letting the light bitmap replace the
/// semantic surface color in dark mode.
struct PaperTextureSurface: View {
    let baseColor: Color

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        ZStack {
            baseColor

            if !reduceTransparency {
                Image("PaperTexture")
                    .resizable(resizingMode: .tile)
                    .blendMode(.multiply)
                    .opacity(colorScheme == .dark ? 0.34 : 0.72)
            }
        }
        .compositingGroup()
    }
}

struct PaperCardModifier: ViewModifier {
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var padding: CGFloat = PQSpacing.md

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(
                PQColor.elevated.opacity(reduceTransparency ? 1 : 0.97),
                in: RoundedRectangle(cornerRadius: PQLayout.cardRadius, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: PQLayout.cardRadius, style: .continuous)
                    .stroke(
                        PQColor.forest.opacity(contrast == .increased ? 0.36 : 0.12),
                        lineWidth: contrast == .increased ? 1.6 : 1
                    )
            }
            .shadow(
                color: PQColor.forest.opacity(contrast == .increased ? 0.14 : 0.055),
                radius: contrast == .increased ? 5 : 8,
                y: contrast == .increased ? 3 : 4
            )
    }
}

extension View {
    func paperCard(padding: CGFloat = PQSpacing.md) -> some View {
        modifier(PaperCardModifier(padding: padding))
    }
}

struct PrimaryActionButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .frame(minHeight: PQLayout.controlHeight)
            .background(
                configuration.isPressed ? PQColor.mossSolid : PQColor.forestSolid,
                in: RoundedRectangle(cornerRadius: 18, style: .continuous)
            )
            .overlay {
                if contrast == .increased {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .stroke(.white.opacity(0.72), lineWidth: 1.5)
                        .padding(3)
                }
            }
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.985 : 1)
            .brightness(configuration.isPressed && reduceMotion ? -0.08 : 0)
            .animation(reduceMotion ? nil : PQMotion.press, value: configuration.isPressed)
    }
}

struct CommissionButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .frame(minHeight: 60)
            .background(
                configuration.isPressed
                    ? PQColor.mossSolid
                    : PQColor.forestSolid,
                in: RoundedRectangle(cornerRadius: 18)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 18)
                    .stroke(
                        Color.white.opacity(contrast == .increased ? 0.78 : 0.26),
                        lineWidth: contrast == .increased ? 1.5 : 1
                    )
                    .padding(4)
            }
            .shadow(
                color: PQColor.forestSolid.opacity(configuration.isPressed ? 0.08 : 0.18),
                radius: configuration.isPressed ? 3 : 7,
                y: configuration.isPressed ? 1 : 4
            )
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.985 : 1)
            .brightness(configuration.isPressed && reduceMotion ? -0.08 : 0)
            .animation(reduceMotion ? nil : PQMotion.press, value: configuration.isPressed)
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

struct PlantQuestLogoSymbol: View {
    var size: CGFloat = 92
    var showsHalo = false

    var body: some View {
        ZStack {
            if showsHalo {
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [
                                PQColor.sunlight.opacity(0.24),
                                PQColor.sprout.opacity(0.10),
                                .clear
                            ],
                            center: .center,
                            startRadius: 8,
                            endRadius: size * 0.72
                        )
                    )
                    .frame(width: size * 1.52, height: size * 1.52)
            }

            Image("PlantQuestLogoMark")
                .resizable()
                .scaledToFit()
                .frame(width: size, height: size)
        }
        .frame(width: size * (showsHalo ? 1.52 : 1), height: size * (showsHalo ? 1.52 : 1))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("探植记，自然调查与发现")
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

struct PlantQuestPageIntro: View {
    let title: String
    let subtitle: String
    let symbol: String
    var accent: Color = PQColor.forest
    var kicker: String?

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 12) {
                    icon
                    copy
                }
            } else {
                HStack(alignment: .top, spacing: 15) {
                    icon
                    copy
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var icon: some View {
        Image(systemName: symbol)
            .font(.system(size: 23, weight: .bold))
            .foregroundStyle(.white)
            .frame(width: 54, height: 54)
            .background(
                LinearGradient(
                    colors: [accent, accent.opacity(0.72)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                in: RoundedRectangle(cornerRadius: 17)
            )
    }

    private var copy: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let kicker {
                Text(kicker)
                    .font(.caption.bold())
                    .foregroundStyle(accent)
            }
            Text(title)
                .font(.system(.title, design: .rounded, weight: .bold))
                .foregroundStyle(PQColor.ink)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
                .layoutPriority(1)
                .accessibilityAddTraits(.isHeader)
            Text(subtitle)
                .font(.subheadline)
                .foregroundStyle(PQColor.mutedInk)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct PlantQuestSectionHeading: View {
    let title: String
    var subtitle: String?
    var trailingText: String?

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 8) {
                    headingCopy
                    trailingBadge
                }
            } else {
                HStack(alignment: .firstTextBaseline) {
                    headingCopy
                    Spacer()
                    trailingBadge
                }
            }
        }
    }

    private var headingCopy: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.title3.bold())
                .foregroundStyle(PQColor.ink)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
                .layoutPriority(1)
            if let subtitle {
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(PQColor.mutedInk)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    @ViewBuilder
    private var trailingBadge: some View {
        if let trailingText {
            Text(trailingText)
                .font(.caption.bold().monospacedDigit())
                .foregroundStyle(PQColor.forest)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(PQColor.sprout.opacity(0.14), in: Capsule())
                .fixedSize()
        }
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

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        HStack(spacing: 7) {
            ForEach(0..<total, id: \.self) { index in
                Capsule()
                    .fill(
                        index <= current
                            ? PQColor.forest
                            : PQColor.forest.opacity(contrast == .increased ? 0.34 : 0.14)
                    )
                    .frame(maxWidth: index == current ? 30 : 10)
                    .frame(height: 7)
                    .animation(reduceMotion ? nil : PQMotion.selection, value: current)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("调查进度 \(current + 1) / \(total)")
    }
}

struct InquiryProcessStrip: View {
    let currentStep: Int
    var labels: [String] = ["观察", "描述", "比较", "解释"]

    var body: some View {
        ZStack(alignment: .top) {
            Capsule()
                .fill(PQColor.forest.opacity(0.11))
                .frame(height: 3)
                .padding(.horizontal, 34)
                .padding(.top, 12)

            HStack(alignment: .top, spacing: 4) {
                ForEach(Array(labels.enumerated()), id: \.offset) { index, label in
                    step(index: index, label: label)
                        .frame(maxWidth: .infinity)
                }
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 10)
        .background(PQColor.sprout.opacity(0.08), in: RoundedRectangle(cornerRadius: 15))
        .overlay {
            RoundedRectangle(cornerRadius: 15)
                .stroke(PQColor.forest.opacity(0.09), lineWidth: 1)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            "探究过程：" + labels.enumerated().map { index, label in
                index == currentStep ? "当前是\(label)" : label
            }.joined(separator: "，")
        )
    }

    private func step(index: Int, label: String) -> some View {
        let isCurrent = index == currentStep
        let isCompleted = index < currentStep

        return VStack(spacing: 6) {
            ZStack {
                Circle()
                    .fill(
                        isCurrent
                            ? PQColor.sunlight
                            : isCompleted
                                ? PQColor.forest
                                : PQColor.parchment
                    )
                    .frame(width: 27, height: 27)
                    .overlay {
                        Circle()
                            .stroke(PQColor.forest.opacity(isCurrent || isCompleted ? 0 : 0.18))
                    }

                if isCompleted {
                    Image(systemName: "checkmark")
                        .font(.caption2.bold())
                        .foregroundStyle(.white)
                } else {
                    Text("\(index + 1)")
                        .font(.caption2.bold())
                        .foregroundStyle(isCurrent ? PQColor.forest : PQColor.mutedInk)
                }
            }

            Text(label)
                .font(.caption2.weight(isCurrent ? .bold : .semibold))
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.82)
        }
        .foregroundStyle(isCurrent || isCompleted ? PQColor.forest : PQColor.mutedInk)
    }
}
