import ARKit
import RealityKit
import SwiftUI

enum ARClueGuidanceState: String, CaseIterable, Equatable {
    case finding
    case turnTowardClue
    case moveCloser
    case stepBack
    case ready

    var title: String {
        switch self {
        case .finding:
            "等待你标记真实线索"
        case .turnTowardClue:
            "沿光点方向转动镜头"
        case .moveCloser:
            "再靠近一点观察"
        case .stepBack:
            "稍微退后，让画面更清楚"
        case .ready:
            "距离合适，保持稳定"
        }
    }

    var symbol: String {
        switch self {
        case .finding:
            "hand.tap.fill"
        case .turnTowardClue:
            "arrow.triangle.turn.up.right.circle.fill"
        case .moveCloser:
            "arrow.up.left.and.arrow.down.right.circle.fill"
        case .stepBack:
            "arrow.down.right.and.arrow.up.left.circle.fill"
        case .ready:
            "checkmark.circle.fill"
        }
    }

    static func evaluate(distance: Float, alignment: Float) -> Self {
        guard distance.isFinite, alignment.isFinite, distance >= 0 else {
            return .finding
        }
        if alignment < 0.72 {
            return .turnTowardClue
        }
        if distance > 1.15 {
            return .moveCloser
        }
        if distance < 0.20 {
            return .stepBack
        }
        return .ready
    }
}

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

enum ARInvestigationPurpose: Equatable {
    case plantRecognition
    case evidenceCollection
}

struct ARInvestigationView: UIViewRepresentable {
    let purpose: ARInvestigationPurpose
    @Binding var isAreaLocked: Bool
    @Binding var guidance: String
    @Binding var trackingIssue: ARTrackingIssue?
    @Binding var clueGuidance: ARClueGuidanceState
    @Binding var placedEvidenceIndex: Int?
    let resetToken: Int
    let recoveryToken: Int
    let captureRequestToken: Int
    let activeEvidenceIndex: Int
    let activeObservationLens: ObservationLens
    let totalEvidenceCount: Int
    let captureGuideFrame: CGRect
    let onCapture: (UIImage) -> Void
    let onCaptureFailure: (String) -> Void

    static var isSupported: Bool {
        ARWorldTrackingConfiguration.isSupported
    }

    static var supportsSceneDepth: Bool {
        ARWorldTrackingConfiguration.supportsFrameSemantics(.smoothedSceneDepth)
            || ARWorldTrackingConfiguration.supportsFrameSemantics(.sceneDepth)
    }

    static func makeConfiguration() -> ARWorldTrackingConfiguration {
        let configuration = ARWorldTrackingConfiguration()
        configuration.planeDetection = [.horizontal, .vertical]
        configuration.environmentTexturing = .automatic

        if ARWorldTrackingConfiguration.supportsSceneReconstruction(.mesh) {
            configuration.sceneReconstruction = .mesh
        }

        if ARWorldTrackingConfiguration.supportsFrameSemantics(.smoothedSceneDepth) {
            configuration.frameSemantics.insert(.smoothedSceneDepth)
        } else if ARWorldTrackingConfiguration.supportsFrameSemantics(.sceneDepth) {
            configuration.frameSemantics.insert(.sceneDepth)
        }
        return configuration
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeUIView(context: Context) -> ARView {
        let view = ARView(frame: .zero)
        view.automaticallyConfigureSession = false
        view.session.delegate = context.coordinator
        context.coordinator.arView = view

        let configuration = Self.makeConfiguration()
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
        private var lastClueGuidanceCheck = Date.distantPast
        private var appliedActiveEvidenceIndex = -1
        private var latestClueGuidance: ARClueGuidanceState
        private var pendingClueGuidance: ARClueGuidanceState?
        private var pendingClueGuidanceSampleCount = 0

        init(parent: ARInvestigationView) {
            self.parent = parent
            appliedResetToken = parent.resetToken
            appliedRecoveryToken = parent.recoveryToken
            appliedCaptureToken = parent.captureRequestToken
            latestClueGuidance = parent.clueGuidance
        }

        @objc func handleTap(_ gesture: UITapGestureRecognizer) {
            guard let arView else { return }

            let point = gesture.location(in: arView)

            if parent.isAreaLocked, parent.purpose == .evidenceCollection {
                placeObservationPin(at: point, in: arView)
                return
            }

            guard !parent.isAreaLocked else { return }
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
                self.parent.guidance = self.parent.purpose == .plantRecognition
                    ? "植物位置已锁定。现在拍下整株植物。"
                    : "调查区域已锁定。点按植物上的线索位置，放下观察钉。"
                self.parent.trackingIssue = nil
                self.parent.clueGuidance = .finding
            }
        }

        private func placeObservationPin(at point: CGPoint, in arView: ARView) {
            guard let result = arView.raycast(
                from: point,
                allowing: .existingPlaneGeometry,
                alignment: .any
            ).first ?? arView.raycast(
                from: point,
                allowing: .estimatedPlane,
                alignment: .any
            ).first else {
                updateGuidance("这里还没有足够的表面特征。慢慢靠近叶片或树皮，再点一次。")
                HapticFeedback.warning()
                return
            }

            let index = parent.activeEvidenceIndex
            arView.scene.findEntity(named: "plantquest-clue-\(index)")?
                .removeFromParent()
            arView.scene.findEntity(named: "plantquest-clue-stem-\(index)")?
                .removeFromParent()
            arView.scene.findEntity(named: "plantquest-user-pin-\(index)")?
                .removeFromParent()

            let anchor = AnchorEntity(raycastResult: result)
            anchor.name = "plantquest-user-pin-\(index)"
            addObservationPin(
                to: anchor,
                index: index,
                lens: parent.activeObservationLens
            )
            arView.scene.addAnchor(anchor)
            updateActiveClue(index: index)

            DispatchQueue.main.async {
                self.parent.placedEvidenceIndex = index
                self.parent.clueGuidance = .ready
                self.parent.guidance = "第 \(index + 1) 枚观察钉已放好；点按别处可以移动它。"
                HapticFeedback.evidenceFound()
            }
        }

        func resumeTracking() {
            guard let arView else { return }
            let configuration = ARInvestigationView.makeConfiguration()
            arView.session.run(configuration)
            updateIssue(nil)
            updateGuidance("正在尝试恢复追踪，请缓慢移动镜头。")
        }

        func resetInvestigation() {
            guard let arView else { return }
            arView.scene.anchors.removeAll()

            let configuration = ARInvestigationView.makeConfiguration()
            arView.session.run(configuration, options: [.resetTracking, .removeExistingAnchors])

            DispatchQueue.main.async {
                self.parent.isAreaLocked = false
                self.parent.placedEvidenceIndex = nil
                self.parent.trackingIssue = nil
                self.parent.clueGuidance = .finding
                self.parent.guidance = "缓慢移动镜头，轻点植物附近的地面。"
            }
        }

        func captureIfRequested(token: Int) {
            guard token != appliedCaptureToken, let arView else { return }
            appliedCaptureToken = token
            let normalizedGuideRect = EvidenceCaptureFraming.normalizedGuideRect(
                guideFrame: parent.captureGuideFrame,
                previewBounds: arView.bounds
            )
            arView.snapshot(saveToHDR: false) { image in
                DispatchQueue.main.async {
                    if let image {
                        let framedImage = normalizedGuideRect.flatMap {
                            EvidenceCaptureFraming.crop(image, to: $0)
                        } ?? image
                        self.parent.onCapture(framedImage)
                    } else {
                        self.parent.onCaptureFailure(
                            "AR 画面暂时无法保存。请保持镜头稳定后重试，或切换预置现场。"
                        )
                    }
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
            if Date().timeIntervalSince(lastClueGuidanceCheck) > 0.18 {
                lastClueGuidanceCheck = .now
                updateClueGuidance(using: frame)
            }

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
            if parent.purpose == .plantRecognition {
                addPlantRecognitionMarker(to: anchor)
                return
            }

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

            updateActiveClue(index: parent.activeEvidenceIndex)
        }

        private func addPlantRecognitionMarker(to anchor: AnchorEntity) {
            let material = SimpleMaterial(
                color: UIColor(red: 0.74, green: 0.88, blue: 0.42, alpha: 0.82),
                isMetallic: false
            )
            let marker = ModelEntity(
                mesh: .generateCylinder(height: 0.012, radius: 0.14),
                materials: [material]
            )
            marker.name = "plantquest-plant-recognition-marker"
            marker.position = SIMD3(0, 0.008, 0)
            anchor.addChild(marker)

            let center = ModelEntity(
                mesh: .generateSphere(radius: 0.025),
                materials: [material]
            )
            center.position = SIMD3(0, 0.065, 0)
            anchor.addChild(center)
        }

        private func addObservationPin(
            to anchor: AnchorEntity,
            index: Int,
            lens: ObservationLens
        ) {
            let pinColor: UIColor = switch lens {
            case .outline:
                UIColor(red: 0.96, green: 0.68, blue: 0.18, alpha: 0.98)
            case .surface:
                UIColor(red: 0.20, green: 0.66, blue: 0.72, alpha: 0.98)
            case .context:
                UIColor(red: 0.52, green: 0.72, blue: 0.25, alpha: 0.98)
            }
            let material = SimpleMaterial(color: pinColor, isMetallic: false)

            let base = ModelEntity(
                mesh: .generateCylinder(height: 0.008, radius: 0.046),
                materials: [material]
            )
            base.name = "plantquest-clue-\(index)"
            base.position = SIMD3(0, 0.006, 0)
            anchor.addChild(base)

            let stem = ModelEntity(
                mesh: .generateCylinder(height: 0.075, radius: 0.006),
                materials: [material]
            )
            stem.name = "plantquest-clue-stem-\(index)"
            stem.position = SIMD3(0, 0.045, 0)
            anchor.addChild(stem)

            addLensHead(to: anchor, lens: lens, material: material)
        }

        private func addLensHead(
            to anchor: AnchorEntity,
            lens: ObservationLens,
            material: SimpleMaterial
        ) {
            switch lens {
            case .outline:
                let horizontal = ModelEntity(
                    mesh: .generateBox(size: 0.012),
                    materials: [material]
                )
                horizontal.position = SIMD3(0, 0.088, 0)
                horizontal.scale = SIMD3(4.8, 0.9, 0.9)
                anchor.addChild(horizontal)

                let vertical = ModelEntity(
                    mesh: .generateBox(size: 0.012),
                    materials: [material]
                )
                vertical.position = SIMD3(0, 0.088, 0)
                vertical.scale = SIMD3(0.9, 4.8, 0.9)
                anchor.addChild(vertical)
            case .surface:
                let head = ModelEntity(
                    mesh: .generateSphere(radius: 0.026),
                    materials: [material]
                )
                head.position = SIMD3(0, 0.092, 0)
                anchor.addChild(head)

                for angle in stride(from: Float(0), to: Float.pi * 2, by: Float.pi / 2) {
                    let satellite = ModelEntity(
                        mesh: .generateSphere(radius: 0.008),
                        materials: [material]
                    )
                    satellite.position = SIMD3(
                        cos(angle) * 0.042,
                        0.092,
                        sin(angle) * 0.042
                    )
                    anchor.addChild(satellite)
                }
            case .context:
                let head = ModelEntity(
                    mesh: .generateBox(size: 0.042, cornerRadius: 0.009),
                    materials: [material]
                )
                head.position = SIMD3(0, 0.092, 0)
                head.orientation = simd_quatf(angle: .pi / 4, axis: SIMD3(0, 1, 0))
                anchor.addChild(head)
            }
        }

        func updateActiveClue(index: Int) {
            guard let arView else { return }

            if appliedActiveEvidenceIndex != index {
                appliedActiveEvidenceIndex = index
                latestClueGuidance = .finding
                pendingClueGuidance = nil
                pendingClueGuidanceSampleCount = 0
                DispatchQueue.main.async {
                    self.parent.clueGuidance = .finding
                    if self.parent.placedEvidenceIndex != index {
                        self.parent.placedEvidenceIndex = nil
                    }
                }
            }

            for clueIndex in 0..<max(parent.totalEvidenceCount, 1) {
                let isActive = clueIndex == index
                let color = isActive
                    ? UIColor(red: 0.96, green: 0.73, blue: 0.24, alpha: 0.96)
                    : UIColor(red: 0.54, green: 0.68, blue: 0.42, alpha: 0.58)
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

        private func updateClueGuidance(using frame: ARFrame) {
            guard parent.purpose == .evidenceCollection else {
                updateClueGuidanceState(
                    parent.isAreaLocked ? .ready : .finding
                )
                return
            }
            guard
                parent.isAreaLocked,
                let arView,
                let clue = arView.scene.findEntity(
                    named: "plantquest-user-pin-\(parent.activeEvidenceIndex)"
                )
            else {
                updateClueGuidanceState(.finding)
                return
            }

            let cameraTransform = frame.camera.transform
            let cameraPosition = SIMD3<Float>(
                cameraTransform.columns.3.x,
                cameraTransform.columns.3.y,
                cameraTransform.columns.3.z
            )
            let cameraForward = SIMD3<Float>(
                -cameraTransform.columns.2.x,
                -cameraTransform.columns.2.y,
                -cameraTransform.columns.2.z
            )
            let cluePosition = clue.position(relativeTo: nil)
            let offset = cluePosition - cameraPosition
            let distance = simd_length(offset)
            guard distance > 0.001 else {
                updateClueGuidanceState(.stepBack)
                return
            }

            let direction = offset / distance
            let alignment = simd_dot(cameraForward, direction)
            updateClueGuidanceState(
                ARClueGuidanceState.evaluate(
                    distance: distance,
                    alignment: alignment
                )
            )
        }

        private func updateClueGuidanceState(_ state: ARClueGuidanceState) {
            guard latestClueGuidance != state else {
                pendingClueGuidance = nil
                pendingClueGuidanceSampleCount = 0
                return
            }

            if pendingClueGuidance == state {
                pendingClueGuidanceSampleCount += 1
            } else {
                pendingClueGuidance = state
                pendingClueGuidanceSampleCount = 1
            }

            guard pendingClueGuidanceSampleCount >= 2 else { return }
            latestClueGuidance = state
            pendingClueGuidance = nil
            pendingClueGuidanceSampleCount = 0
            DispatchQueue.main.async {
                self.parent.clueGuidance = state
            }
        }
    }
}
