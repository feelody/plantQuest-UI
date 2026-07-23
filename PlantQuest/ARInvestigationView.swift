import ARKit
import RealityKit
import SwiftUI

struct ARInvestigationView: UIViewRepresentable {
    @Binding var isAreaLocked: Bool
    @Binding var guidance: String
    let resetToken: Int
    let captureRequestToken: Int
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
        guard resetToken != context.coordinator.appliedResetToken else { return }
        context.coordinator.appliedResetToken = resetToken
        context.coordinator.resetInvestigation()
    }

    static func dismantleUIView(_ view: ARView, coordinator: Coordinator) {
        view.session.pause()
    }

    final class Coordinator: NSObject, ARSessionDelegate {
        var parent: ARInvestigationView
        weak var arView: ARView?
        var appliedResetToken: Int
        var appliedCaptureToken: Int

        init(parent: ARInvestigationView) {
            self.parent = parent
            appliedResetToken = parent.resetToken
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
            }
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
                if !parent.isAreaLocked {
                    updateGuidance("追踪稳定。轻点植物附近的地面，锁定调查区域。")
                }
            case .notAvailable:
                updateGuidance("暂时无法追踪。你可以重新定位或改用预置现场。")
            case .limited(let reason):
                switch reason {
                case .excessiveMotion:
                    updateGuidance("慢一点移动，让调查区域保持稳定。")
                case .insufficientFeatures:
                    updateGuidance("对准纹理更清晰、光线更充足的区域。")
                case .initializing:
                    updateGuidance("正在理解现场，请缓慢移动镜头。")
                case .relocalizing:
                    updateGuidance("正在恢复调查区域，请回到刚才的位置。")
                @unknown default:
                    updateGuidance("正在恢复空间追踪。")
                }
            }
        }

        func sessionWasInterrupted(_ session: ARSession) {
            updateGuidance("调查暂时中断。回到 App 后可尝试恢复。")
        }

        func sessionInterruptionEnded(_ session: ARSession) {
            updateGuidance("请重新确认调查区域是否稳定。")
        }

        private func updateGuidance(_ text: String) {
            DispatchQueue.main.async {
                self.parent.guidance = text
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
        }
    }
}
