import ARKit
import RealityKit
import SwiftUI

enum ARTrackingIssue: String, CaseIterable, Equatable {
    case lowLight
    case excessiveMotion
    case insufficientFeatures
    case relocalizing
    case interrupted
    case unavailable

    var title: String {
        switch self {
        case .lowLight: "现场光线不足"
        case .excessiveMotion: "移动速度过快"
        case .insufficientFeatures: "环境纹理太少"
        case .relocalizing: "正在寻找原调查区域"
        case .interrupted: "AR 调查已中断"
        case .unavailable: "暂时无法空间追踪"
        }
    }

    var message: String {
        switch self {
        case .lowLight:
            "换到光线更充足的位置，避免照片模糊。"
        case .excessiveMotion:
            "慢一点移动，让调查区域保持稳定。"
        case .insufficientFeatures:
            "对准地面、树皮或纹理更清晰的区域。"
        case .relocalizing:
            "回到刚才的位置，或重新选择调查区域。"
        case .interrupted:
            "回到 App 后可以尝试恢复，也可以重新定位。"
        case .unavailable:
            "你仍可重新定位，或切换到预置现场完成案件。"
        }
    }

    var symbol: String {
        switch self {
        case .lowLight: "sun.min.fill"
        case .excessiveMotion: "figure.walk.motion"
        case .insufficientFeatures: "viewfinder"
        case .relocalizing: "location.magnifyingglass"
        case .interrupted: "pause.circle.fill"
        case .unavailable: "exclamationmark.triangle.fill"
        }
    }
}

struct ARInvestigationView: UIViewRepresentable {
    @Binding var isAreaLocked: Bool
    @Binding var guidance: String
    @Binding var trackingIssue: ARTrackingIssue?
    let resetToken: Int
    let recoveryToken: Int
    let captureRequestToken: Int
    let activeEvidenceIndex: Int
    let onCapture: (UIImage) -> Void

    static var isSupported: Bool {
        ARWorldTrackingConfiguration.isSupported
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeUIView(context: Context) -> ARView {
        let view = ARView(frame: .zero)
        view.automaticallyConfigureSession = false
        view.session.delegate = context.coordinator
        context.coordinator.arView = view

        let configuration = ARWorldTrackingConfiguration()
        configuration.planeDetection = [.horizontal, .vertical]
        configuration.environmentTexturing = .automatic
        view.session.run(configuration, options: [.resetTracking, .removeExistingAnchors])

        let coaching = ARCoachingOverlayView()
        coaching.session = view.session
        coaching.goal = .horizontalPlane
        coaching.activatesAutomatically = true
        coaching.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(coaching)
        NSLayoutConstraint.activate([
            coaching.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            coaching.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            coaching.topAnchor.constraint(equalTo: view.topAnchor),
            coaching.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])

        let tapGesture = UITapGestureRecognizer(
            target: context.coordinator,
            action: #selector(Coordinator.handleTap(_:))
        )
        view.addGestureRecognizer(tapGesture)

        return view
    }

    func updateUIView(_ view: ARView, context: Context) {
        context.coordinator.parent = self
        context.coordinator.captureIfRequested(token: captureRequestToken)
        context.coordinator.updateActiveClue(index: activeEvidenceIndex)
        if recoveryToken != context.coordinator.appliedRecoveryToken {
            context.coordinator.appliedRecoveryToken = recoveryToken
            context.coordinator.resumeTracking()
        }
        if resetToken != context.coordinator.appliedResetToken {
            context.coordinator.appliedResetToken = resetToken
            context.coordinator.resetInvestigation()
        }
    }

    static func dismantleUIView(_ view: ARView, coordinator: Coordinator) {
        view.session.pause()
    }

    final class Coordinator: NSObject, ARSessionDelegate {
        var parent: ARInvestigationView
        weak var arView: ARView?
        var appliedResetToken: Int
        var appliedRecoveryToken: Int
        var appliedCaptureToken: Int
        private var lastLightCheck = Date.distantPast

        init(parent: ARInvestigationView) {
            self.parent = parent
            appliedResetToken = parent.resetToken
            appliedRecoveryToken = parent.recoveryToken
            appliedCaptureToken = parent.captureRequestToken
        }

        @objc func handleTap(_ gesture: UITapGestureRecognizer) {
            guard !parent.isAreaLocked, let arView else { return }

            let point = gesture.location(in: arView)
            guard let result = arView.raycast(
                from: point,
                allowing: .existingPlaneGeometry,
                alignment: .any
            ).first ?? arView.raycast(
                from: point,
                allowing: .estimatedPlane,
                alignment: .horizontal
            ).first else {
                updateGuidance("还没有找到稳定表面。缓慢移动镜头，再轻点地面。")
                return
            }

            let anchor = AnchorEntity(raycastResult: result)
            addInvestigationMarker(to: anchor)
            arView.scene.addAnchor(anchor)

            DispatchQueue.main.async {
                self.parent.isAreaLocked = true
                self.parent.guidance = "调查区域已锁定。现在按提示寻找证据。"
                self.parent.trackingIssue = nil
            }
        }

        func resumeTracking() {
            guard let arView else { return }
            let configuration = ARWorldTrackingConfiguration()
            configuration.planeDetection = [.horizontal, .vertical]
            configuration.environmentTexturing = .automatic
            arView.session.run(configuration)
            updateIssue(nil)
            updateGuidance("正在尝试恢复追踪，请缓慢移动镜头。")
        }

        func resetInvestigation() {
            guard let arView else { return }
            arView.scene.anchors.removeAll()

            let configuration = ARWorldTrackingConfiguration()
            configuration.planeDetection = [.horizontal, .vertical]
            configuration.environmentTexturing = .automatic
            arView.session.run(configuration, options: [.resetTracking, .removeExistingAnchors])

            DispatchQueue.main.async {
                self.parent.isAreaLocked = false
                self.parent.trackingIssue = nil
                self.parent.guidance = "缓慢移动镜头，轻点植物附近的地面。"
            }
        }

        func captureIfRequested(token: Int) {
            guard token != appliedCaptureToken, let arView else { return }
            appliedCaptureToken = token
            arView.snapshot(saveToHDR: false) { image in
                guard let image else { return }
                DispatchQueue.main.async {
                    self.parent.onCapture(image)
                }
            }
        }

        func session(_ session: ARSession, cameraDidChangeTrackingState camera: ARCamera) {
            switch camera.trackingState {
            case .normal:
                updateIssue(nil)
                if !parent.isAreaLocked {
                    updateGuidance("追踪稳定。轻点植物附近的地面，锁定调查区域。")
                }
            case .notAvailable:
                updateIssue(.unavailable)
            case .limited(let reason):
                switch reason {
                case .excessiveMotion:
                    updateIssue(.excessiveMotion)
                case .insufficientFeatures:
                    updateIssue(.insufficientFeatures)
                case .initializing:
                    updateIssue(nil)
                    updateGuidance("正在理解现场，请缓慢移动镜头。")
                case .relocalizing:
                    updateIssue(.relocalizing)
                @unknown default:
                    updateGuidance("正在恢复空间追踪。")
                }
            }
        }

        func session(_ session: ARSession, didUpdate frame: ARFrame) {
            guard Date().timeIntervalSince(lastLightCheck) > 1 else { return }
            lastLightCheck = .now
            guard case .normal = frame.camera.trackingState else { return }
            guard let intensity = frame.lightEstimate?.ambientIntensity else { return }

            if intensity < 260 {
                updateIssue(.lowLight)
            } else if intensity > 380, parent.trackingIssue == .lowLight {
                updateIssue(nil)
            }
        }

        func sessionWasInterrupted(_ session: ARSession) {
            updateIssue(.interrupted)
        }

        func sessionInterruptionEnded(_ session: ARSession) {
            updateIssue(.relocalizing)
        }

        func session(_ session: ARSession, didFailWithError error: Error) {
            updateIssue(.unavailable)
        }

        private func updateGuidance(_ text: String) {
            DispatchQueue.main.async {
                self.parent.guidance = text
            }
        }

        private func updateIssue(_ issue: ARTrackingIssue?) {
            DispatchQueue.main.async {
                let shouldWarn =
                    issue != nil && self.parent.trackingIssue != issue
                self.parent.trackingIssue = issue
                if let issue {
                    self.parent.guidance = issue.message
                }
                if shouldWarn {
                    HapticFeedback.warning()
                }
            }
        }

        private func addInvestigationMarker(to anchor: AnchorEntity) {
            let material = SimpleMaterial(
                color: UIColor(red: 0.72, green: 0.82, blue: 0.39, alpha: 0.92),
                isMetallic: false
            )

            let barMesh = MeshResource.generateBox(size: 0.04)
            let positions: [(SIMD3<Float>, SIMD3<Float>)] = [
                (SIMD3(0, 0.006, -0.18), SIMD3(8.5, 0.12, 0.22)),
                (SIMD3(0, 0.006, 0.18), SIMD3(8.5, 0.12, 0.22)),
                (SIMD3(-0.18, 0.006, 0), SIMD3(0.22, 0.12, 8.5)),
                (SIMD3(0.18, 0.006, 0), SIMD3(0.22, 0.12, 8.5))
            ]

            for (position, scale) in positions {
                let bar = ModelEntity(mesh: barMesh, materials: [material])
                bar.position = position
                bar.scale = scale
                anchor.addChild(bar)
            }

            let center = ModelEntity(
                mesh: .generateSphere(radius: 0.025),
                materials: [material]
            )
            center.position = SIMD3(0, 0.035, 0)
            anchor.addChild(center)

            addClueBeacons(to: anchor)
            updateActiveClue(index: parent.activeEvidenceIndex)
        }

        private func addClueBeacons(to anchor: AnchorEntity) {
            let positions: [SIMD3<Float>] = [
                SIMD3(-0.24, 0.22, -0.12),
                SIMD3(0.23, 0.30, -0.04),
                SIMD3(0.08, 0.10, 0.29),
                SIMD3(-0.22, 0.25, 0.22)
            ]

            for (index, position) in positions.enumerated() {
                let material = SimpleMaterial(
                    color: UIColor(
                        red: 0.82,
                        green: 0.88,
                        blue: 0.68,
                        alpha: 0.62
                    ),
                    isMetallic: false
                )
                let beacon = ModelEntity(
                    mesh: .generateSphere(radius: 0.032),
                    materials: [material]
                )
                beacon.name = "plantquest-clue-\(index)"
                beacon.position = position
                anchor.addChild(beacon)

                let stem = ModelEntity(
                    mesh: .generateBox(size: 0.012),
                    materials: [material]
                )
                stem.name = "plantquest-clue-stem-\(index)"
                stem.position = SIMD3(position.x, max(position.y / 2, 0.03), position.z)
                stem.scale = SIMD3(0.7, max(position.y / 0.012, 1), 0.7)
                anchor.addChild(stem)
            }
        }

        func updateActiveClue(index: Int) {
            guard let arView else { return }

            for clueIndex in 0..<4 {
                let isActive = clueIndex == index
                let color = isActive
                    ? UIColor(red: 0.96, green: 0.73, blue: 0.24, alpha: 0.96)
                    : UIColor(red: 0.76, green: 0.84, blue: 0.60, alpha: 0.42)
                let material = SimpleMaterial(color: color, isMetallic: false)

                if let beacon = arView.scene.findEntity(
                    named: "plantquest-clue-\(clueIndex)"
                ) as? ModelEntity {
                    beacon.model?.materials = [material]
                    beacon.scale = SIMD3(repeating: isActive ? 1.48 : 0.82)
                }

                if let stem = arView.scene.findEntity(
                    named: "plantquest-clue-stem-\(clueIndex)"
                ) as? ModelEntity {
                    stem.model?.materials = [material]
                }
            }
        }
    }
}
