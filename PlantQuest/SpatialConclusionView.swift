import ARKit
import RealityKit
import SwiftUI

enum SpatialConclusionLayoutPolicy {
    static let maximumContentWidth: CGFloat = 520

    static func contentWidth(
        viewportWidth: CGFloat,
        horizontalPadding: CGFloat = PQSpacing.md
    ) -> CGFloat {
        min(max(viewportWidth - horizontalPadding * 2, 0), maximumContentWidth)
    }
}

struct SpatialConclusionView: View {
    let evidence: [ConclusionEvidence]
    let conclusion: String
    let usesLiveAR: Bool
    let onBack: () -> Void
    let onClose: () -> Void
    let onContinue: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @State private var revealedCount = 0
    @State private var isConclusionVisible = false

    var body: some View {
        GeometryReader { viewport in
            let contentWidth = SpatialConclusionLayoutPolicy.contentWidth(
                viewportWidth: viewport.size.width
            )

            ZStack(alignment: .bottom) {
                Color.black
                    .ignoresSafeArea()

                if usesLiveAR {
                    ARSpatialEvidenceScene(
                        evidenceCount: min(evidence.count, 4),
                        reduceMotion: reduceMotion
                    )
                    .ignoresSafeArea()
                } else {
                    Image("CaseLeafHero")
                        .resizable()
                        .scaledToFill()
                        .frame(
                            width: viewport.size.width,
                            height: viewport.size.height
                        )
                        .clipped()
                        .ignoresSafeArea()
                        .overlay(Color.black.opacity(0.52))
                        .accessibilityHidden(true)
                }

                LinearGradient(
                    colors: [
                        Color.black.opacity(0.62),
                        Color.clear,
                        Color.black.opacity(0.76)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .ignoresSafeArea()
                .allowsHitTesting(false)

                VStack(spacing: 0) {
                    topBar
                        .frame(width: contentWidth)

                    ScrollView {
                        evidenceAssembly
                            .frame(width: contentWidth)
                            .padding(.top, 20)
                            // Keep the last evidence card above the floating action panel.
                            .padding(.bottom, 148)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .scrollBounceBehavior(.basedOnSize)
                    .scrollIndicators(.hidden)
                }
                .frame(
                    width: viewport.size.width,
                    height: viewport.size.height
                )

                LinearGradient(
                    colors: [.clear, Color.black.opacity(0.66)],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: 170)
                .allowsHitTesting(false)

                continuePanel
                    .frame(width: contentWidth)
                    .padding(.bottom, max(viewport.safeAreaInsets.bottom, 12))
            }
            .frame(
                width: viewport.size.width,
                height: viewport.size.height
            )
            .ignoresSafeArea()
        }
        .background(Color.black.ignoresSafeArea())
        .task(id: conclusion) {
            await revealEvidence()
        }
    }

    private var topBar: some View {
        ZStack {
            VStack(spacing: 3) {
                Text("现场结案")
                    .font(.headline)
                Text(usesLiveAR ? "空间证据链" : "预置现场回放")
                    .font(.caption)
                    .opacity(0.72)
            }
            .foregroundStyle(.white)

            HStack {
                Button(action: onBack) {
                    Image(systemName: "chevron.left")
                        .frame(width: 44, height: 44)
                        .background(
                            reduceTransparency
                                ? PQColor.forestSolid
                                : Color.black.opacity(0.34),
                            in: Circle()
                        )
                }
                .foregroundStyle(.white)
                .accessibilityLabel("返回推理")

                Spacer()

                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .frame(width: 44, height: 44)
                        .background(
                            reduceTransparency
                                ? PQColor.forestSolid
                                : Color.black.opacity(0.34),
                            in: Circle()
                        )
                }
                .foregroundStyle(.white)
                .accessibilityLabel("离开结案现场")
            }
        }
        .padding(.horizontal, PQSpacing.md)
        .safeAreaPadding(.top, 8)
    }

    private var evidenceAssembly: some View {
        VStack(spacing: 8) {
            ForEach(Array(evidence.prefix(4).enumerated()), id: \.offset) { index, item in
                VStack(spacing: 7) {
                    HStack(spacing: 11) {
                        Image(
                            systemName: item.isSupporting
                                ? "checkmark.circle.fill"
                                : "questionmark.circle.fill"
                        )
                        .foregroundStyle(
                            item.isSupporting ? PQColor.sprout : PQColor.sunlight
                        )

                        Text(item.text)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                            .lineLimit(2)

                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 15)
                    .frame(maxWidth: .infinity, minHeight: 54)
                    .background(
                        reduceTransparency
                            ? PQColor.forestSolid
                            : Color.black.opacity(0.46),
                        in: RoundedRectangle(cornerRadius: 17)
                    )
                    .overlay {
                        RoundedRectangle(cornerRadius: 17)
                            .stroke(.white.opacity(0.18), lineWidth: 1)
                    }
                    .opacity(index < revealedCount ? 1 : 0)
                    .offset(
                        x: reduceMotion || index < revealedCount
                            ? 0
                            : (index.isMultiple(of: 2) ? -34 : 34)
                    )
                    .scaleEffect(reduceMotion || index < revealedCount ? 1 : 0.92)

                    if index < min(evidence.count, 4) - 1 {
                        Image(systemName: "arrow.down")
                            .font(.caption.bold())
                            .foregroundStyle(PQColor.sunlight)
                            .opacity(index + 1 < revealedCount ? 0.74 : 0)
                    }
                }
            }

            HStack(spacing: 12) {
                Image(systemName: "checkmark.seal.fill")
                    .font(.title)
                    .foregroundStyle(PQColor.sunlight)
                VStack(alignment: .leading, spacing: 2) {
                    Text("当前最合理的解释")
                        .font(.caption2.bold())
                        .opacity(0.74)
                    Text(conclusion)
                        .font(.title3.bold())
                }
                Spacer(minLength: 0)
            }
            .foregroundStyle(.white)
            .padding(16)
            .frame(maxWidth: .infinity)
            .background(PQColor.forestSolid.opacity(0.94), in: RoundedRectangle(cornerRadius: 19))
            .overlay {
                RoundedRectangle(cornerRadius: 19)
                    .stroke(PQColor.sunlight.opacity(0.48), lineWidth: 1)
            }
            .opacity(isConclusionVisible ? 1 : 0)
            .scaleEffect(reduceMotion || isConclusionVisible ? 1 : 0.82)
            .rotationEffect(.degrees(reduceMotion || isConclusionVisible ? 0 : -3))
        }
        .accessibilityElement(children: .contain)
    }

    private var continuePanel: some View {
        VStack(spacing: 8) {
            Button("生成调查档案", action: onContinue)
                .buttonStyle(PrimaryActionButtonStyle())
                .disabled(!isConclusionVisible)
                .opacity(isConclusionVisible ? 1 : 0.48)

            Text("证据会从现场落入你的探植手账")
                .font(.caption)
                .foregroundStyle(.white.opacity(0.72))
        }
        .padding(PQSpacing.md)
        .background {
            if reduceTransparency {
                PQColor.forestSolid
            } else {
                Rectangle().fill(.ultraThinMaterial)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .shadow(color: .black.opacity(0.22), radius: 18, y: 7)
    }

    @MainActor
    private func revealEvidence() async {
        revealedCount = 0
        isConclusionVisible = false

        if reduceMotion {
            revealedCount = min(evidence.count, 4)
            isConclusionVisible = true
            HapticFeedback.evidenceChainAssembled()
            return
        }

        let targetCount = min(evidence.count, 4)
        guard targetCount > 0 else {
            isConclusionVisible = true
            return
        }

        for count in 1...targetCount {
            try? await Task.sleep(for: .milliseconds(210))
            guard !Task.isCancelled else { return }
            withAnimation(PQMotion.page) {
                revealedCount = count
            }
        }

        try? await Task.sleep(for: .milliseconds(180))
        guard !Task.isCancelled else { return }
        withAnimation(PQMotion.emphasis) {
            isConclusionVisible = true
        }
        HapticFeedback.evidenceChainAssembled()
    }
}

private struct ARSpatialEvidenceScene: UIViewRepresentable {
    let evidenceCount: Int
    let reduceMotion: Bool

    func makeCoordinator() -> Coordinator {
        Coordinator(evidenceCount: evidenceCount, reduceMotion: reduceMotion)
    }

    func makeUIView(context: Context) -> ARView {
        let view = ARView(frame: .zero)
        view.automaticallyConfigureSession = false
        view.session.delegate = context.coordinator
        context.coordinator.arView = view

        let configuration = ARWorldTrackingConfiguration()
        configuration.environmentTexturing = .automatic
        view.session.run(configuration)
        return view
    }

    func updateUIView(_ view: ARView, context: Context) {}

    static func dismantleUIView(_ view: ARView, coordinator: Coordinator) {
        view.session.pause()
    }

    final class Coordinator: NSObject, ARSessionDelegate {
        weak var arView: ARView?
        private let evidenceCount: Int
        private let reduceMotion: Bool
        private var hasPlacedAssembly = false

        init(evidenceCount: Int, reduceMotion: Bool) {
            self.evidenceCount = evidenceCount
            self.reduceMotion = reduceMotion
        }

        func session(_ session: ARSession, didUpdate frame: ARFrame) {
            guard !hasPlacedAssembly, case .normal = frame.camera.trackingState else {
                return
            }
            hasPlacedAssembly = true

            let cameraTransform = frame.camera.transform
            let placement = cameraTransform * simd_float4x4(
                translation: SIMD3<Float>(0, -0.02, -0.82)
            )

            DispatchQueue.main.async {
                self.placeAssembly(at: placement)
            }
        }

        private func placeAssembly(at transform: simd_float4x4) {
            guard let arView else { return }
            let anchor = AnchorEntity(world: transform)
            arView.scene.addAnchor(anchor)

            let count = max(min(evidenceCount, 4), 1)
            for index in 0..<count {
                let card = makeCard(index: index)
                card.position = SIMD3(
                    index.isMultiple(of: 2) ? -0.055 : 0.055,
                    0.22 - Float(index) * 0.145,
                    -Float(index) * 0.018
                )
                anchor.addChild(card)
                reveal(card, delay: Double(index) * 0.20)

                if index < count - 1 {
                    let connector = ModelEntity(
                        mesh: .generateBox(size: 0.012),
                        materials: [
                            SimpleMaterial(
                                color: UIColor(
                                    red: 0.93,
                                    green: 0.72,
                                    blue: 0.28,
                                    alpha: 0.82
                                ),
                                isMetallic: false
                            )
                        ]
                    )
                    connector.scale = SIMD3(0.45, 4.1, 0.45)
                    connector.position = SIMD3(
                        0,
                        0.145 - Float(index) * 0.145,
                        -0.01
                    )
                    anchor.addChild(connector)
                }
            }

            let seal = ModelEntity(
                mesh: .generateSphere(radius: 0.055),
                materials: [
                    SimpleMaterial(
                        color: UIColor(
                            red: 0.87,
                            green: 0.42,
                            blue: 0.16,
                            alpha: 0.96
                        ),
                        isMetallic: false
                    )
                ]
            )
            seal.position = SIMD3(0, 0.17 - Float(count) * 0.145, -0.035)
            anchor.addChild(seal)
            reveal(seal, delay: Double(count) * 0.08 + 0.06)
        }

        private func makeCard(index: Int) -> ModelEntity {
            let color: UIColor = index.isMultiple(of: 2)
                ? UIColor(red: 0.18, green: 0.33, blue: 0.17, alpha: 0.92)
                : UIColor(red: 0.38, green: 0.51, blue: 0.27, alpha: 0.92)
            let card = ModelEntity(
                mesh: .generateBox(size: 0.10),
                materials: [SimpleMaterial(color: color, isMetallic: false)]
            )
            card.name = "spatial-evidence-\(index)"
            card.scale = SIMD3(4.8, 1.02, 0.10)
            return card
        }

        private func reveal(_ entity: Entity, delay: TimeInterval) {
            guard !reduceMotion else { return }
            let finalTransform = entity.transform
            entity.scale = SIMD3(
                finalTransform.scale.x * 0.94,
                finalTransform.scale.y * 0.94,
                finalTransform.scale.z * 0.94
            )

            DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                entity.move(
                    to: finalTransform,
                    relativeTo: entity.parent,
                    duration: 0.28,
                    timingFunction: .easeOut
                )
            }
        }
    }
}

private extension simd_float4x4 {
    init(translation: SIMD3<Float>) {
        self = matrix_identity_float4x4
        columns.3 = SIMD4(translation.x, translation.y, translation.z, 1)
    }
}
