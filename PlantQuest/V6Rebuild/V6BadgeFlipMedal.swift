import PlantQuestContracts
import SwiftUI

private struct BadgeFlipFlight: Equatable {
    let id = UUID()
    let from: Double
    let to: Double
    let startedAt: Date
    let duration: TimeInterval

    func angle(at date: Date) -> Double {
        let progress = min(1, max(0, date.timeIntervalSince(startedAt) / duration))
        let eased = progress * progress * (3 - 2 * progress)
        return from + (to - from) * eased
    }
}

/// The angle is sampled from time rather than an implicit animation. A new drag can
/// capture the visible angle even while the previous flip is still settling.
struct BadgeFlipMedal: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let item: BadgeCollectionItemSnapshot
    let reveal: Bool

    @State private var angle: Double = 0
    @State private var flight: BadgeFlipFlight?
    @State private var dragStart: Double?
    @State private var reducedBackVisible = false
    @State private var didAppear = false

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60.0, paused: flight == nil)) { timeline in
            let visibleAngle = flight?.angle(at: timeline.date) ?? angle
            medal(angle: visibleAngle)
                .contentShape(Rectangle())
                .onTapGesture { flip(from: visibleAngle) }
                .gesture(DragGesture(minimumDistance: 7)
                    .onChanged { value in
                        guard item.isUnlocked, !reduceMotion else { return }
                        if dragStart == nil {
                            dragStart = visibleAngle
                            angle = visibleAngle
                            flight = nil
                        }
                        angle = (dragStart ?? visibleAngle) + Double(value.translation.width) * 0.9
                    }
                    .onEnded { value in
                        guard item.isUnlocked else { return }
                        if reduceMotion {
                            flip(from: visibleAngle)
                        } else {
                            let current = (dragStart ?? visibleAngle) + Double(value.translation.width) * 0.9
                            dragStart = nil
                            let projected = current + Double(value.predictedEndTranslation.width - value.translation.width) * 0.35
                            let target = (projected / 180).rounded() * 180
                            startFlight(from: current, to: target, duration: 0.26)
                        }
                    })
        }
        .frame(width: 210, height: 210)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(item.displayName)，\(item.isUnlocked ? "已获得" : "未获得")，\(isBackVisible ? "背面" : "正面")")
        .accessibilityHint(item.isUnlocked ? "轻点或左右拖动翻转徽章" : "尚未获得，不能翻转")
        .accessibilityAddTraits(item.isUnlocked ? .isButton : [])
        .accessibilityAction(named: "翻面") {
            flip(from: flight?.angle(at: .now) ?? angle)
        }
        .onAppear {
            guard !didAppear else { return }
            didAppear = true
            guard item.isUnlocked, !reduceMotion else { return }
            angle = 180
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(70))
                guard dragStart == nil, flight == nil, angle == 180 else { return }
                startFlight(from: 180, to: 360, duration: reveal ? 0.7 : 0.42)
            }
        }
    }

    private var isBackVisible: Bool {
        if reduceMotion { return reducedBackVisible }
        return cos((flight?.angle(at: .now) ?? angle) * .pi / 180) < 0
    }

    @ViewBuilder
    private func medal(angle visibleAngle: Double) -> some View {
        if reduceMotion {
            ZStack {
                frontFace.opacity(reducedBackVisible ? 0 : 1)
                backFace.opacity(reducedBackVisible ? 1 : 0)
            }
        } else {
            let isFront = cos(visibleAngle * .pi / 180) >= 0
            ZStack {
                frontFace.opacity(isFront ? 1 : 0)
                backFace
                    .rotation3DEffect(.degrees(180), axis: (x: 0, y: 1, z: 0))
                    .opacity(isFront ? 0 : 1)
                Capsule()
                    .fill(Color(red: 241 / 255, green: 223 / 255, blue: 158 / 255))
                    .frame(width: 9, height: 169)
                    .opacity(abs(cos(visibleAngle * .pi / 180)) < 0.09 ? 1 : 0)
            }
            .rotation3DEffect(.degrees(visibleAngle), axis: (x: 0, y: 1, z: 0), perspective: 0.65)
        }
    }

    private var frontFace: some View {
        Image(item.artworkKey ?? "V6Badge01")
            .resizable()
            .scaledToFit()
            .frame(width: 194, height: 194)
            .saturation(item.isUnlocked ? 1 : 0)
            .opacity(item.isUnlocked ? 1 : 0.27)
    }

    private var backFace: some View {
        ZStack {
            Color(red: 248 / 255, green: 242 / 255, blue: 229 / 255)
                .mask {
                    Image(item.artworkKey ?? "V6Badge01")
                        .resizable()
                        .scaledToFit()
                }
            VStack(spacing: 8) {
                Text(item.displayName)
                    .font(.system(size: 17, weight: .semibold))
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                if let unlockedAt = item.unlockedAt {
                    Text(unlockedAt, format: .dateTime.year().month().day())
                        .font(.system(size: 12).monospacedDigit())
                }
            }
            .foregroundStyle(Color(red: 33 / 255, green: 75 / 255, blue: 88 / 255))
            .frame(width: 128)
        }
        .frame(width: 194, height: 194)
    }

    private func flip(from current: Double) {
        V6SoundEffects.shared.play(.page)
        guard item.isUnlocked else { return }
        if reduceMotion {
            withAnimation(.easeInOut(duration: 0.2)) { reducedBackVisible.toggle() }
            return
        }
        let target = (current / 180).rounded() * 180 + 180
        startFlight(from: current, to: target, duration: 0.28)
    }

    private func startFlight(from start: Double, to target: Double, duration: TimeInterval) {
        angle = start
        let next = BadgeFlipFlight(from: start, to: target, startedAt: .now, duration: duration)
        flight = next
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(duration))
            guard flight?.id == next.id else { return }
            angle = target
            flight = nil
        }
    }
}
