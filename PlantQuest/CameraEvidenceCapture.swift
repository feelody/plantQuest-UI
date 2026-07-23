import AVFoundation
import SwiftUI
import UIKit

enum CameraPermission {
    static var hasCamera: Bool {
        AVCaptureDevice.default(for: .video) != nil
    }

    static func requestAccess() async -> Bool {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            return true
        case .notDetermined:
            return await AVCaptureDevice.requestAccess(for: .video)
        case .denied, .restricted:
            return false
        @unknown default:
            return false
        }
    }
}

enum EvidencePhotoStore {
    static func save(
        _ image: UIImage,
        questID: String,
        evidenceID: String
    ) throws -> String {
        let fileManager = FileManager.default
        let supportDirectory = try fileManager.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        let directory = supportDirectory
            .appendingPathComponent("PlantQuest", isDirectory: true)
            .appendingPathComponent("Evidence", isDirectory: true)
            .appendingPathComponent(questID, isDirectory: true)

        try fileManager.createDirectory(
            at: directory,
            withIntermediateDirectories: true
        )

        let fileURL = directory.appendingPathComponent("\(evidenceID).jpg")
        guard let data = image.jpegData(compressionQuality: 0.82) else {
            throw CocoaError(.fileWriteUnknown)
        }
        try data.write(to: fileURL, options: .atomic)
        return fileURL.path
    }
}

struct CameraEvidenceCaptureView: UIViewRepresentable {
    let captureRequestToken: Int
    let onCapture: (UIImage) -> Void
    let onFailure: (String) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeUIView(context: Context) -> CameraPreviewSurface {
        let view = CameraPreviewSurface()
        context.coordinator.previewSurface = view
        context.coordinator.configureSession()
        return view
    }

    func updateUIView(_ view: CameraPreviewSurface, context: Context) {
        context.coordinator.parent = self
        context.coordinator.captureIfRequested(token: captureRequestToken)
    }

    static func dismantleUIView(_ view: CameraPreviewSurface, coordinator: Coordinator) {
        coordinator.stopSession()
    }

    final class Coordinator: NSObject, AVCapturePhotoCaptureDelegate {
        var parent: CameraEvidenceCaptureView
        weak var previewSurface: CameraPreviewSurface?
        private let session = AVCaptureSession()
        private let photoOutput = AVCapturePhotoOutput()
        private let sessionQueue = DispatchQueue(label: "com.feelody.plantquest.camera")
        private var appliedCaptureToken: Int
        private var isConfigured = false

        init(parent: CameraEvidenceCaptureView) {
            self.parent = parent
            appliedCaptureToken = parent.captureRequestToken
        }

        func configureSession() {
            guard !isConfigured else { return }
            isConfigured = true

            sessionQueue.async { [weak self] in
                guard let self else { return }
                session.beginConfiguration()
                session.sessionPreset = .photo

                guard
                    let device = AVCaptureDevice.default(
                        .builtInWideAngleCamera,
                        for: .video,
                        position: .back
                    ),
                    let input = try? AVCaptureDeviceInput(device: device),
                    self.session.canAddInput(input),
                    self.session.canAddOutput(self.photoOutput)
                else {
                    self.session.commitConfiguration()
                    self.reportFailure("无法启动相机，请改用预置现场。")
                    return
                }

                self.session.addInput(input)
                self.session.addOutput(self.photoOutput)
                self.session.commitConfiguration()

                DispatchQueue.main.async {
                    self.previewSurface?.previewLayer.session = self.session
                    self.previewSurface?.previewLayer.videoGravity = .resizeAspectFill
                }

                self.session.startRunning()
            }
        }

        func captureIfRequested(token: Int) {
            guard token != appliedCaptureToken else { return }
            appliedCaptureToken = token
            guard session.isRunning else {
                reportFailure("相机还在准备，请稍后再试。")
                return
            }
            photoOutput.capturePhoto(with: AVCapturePhotoSettings(), delegate: self)
        }

        func stopSession() {
            sessionQueue.async { [weak self] in
                guard let self, self.session.isRunning else { return }
                self.session.stopRunning()
            }
        }

        func photoOutput(
            _ output: AVCapturePhotoOutput,
            didFinishProcessingPhoto photo: AVCapturePhoto,
            error: Error?
        ) {
            if let error {
                reportFailure("拍摄失败：\(error.localizedDescription)")
                return
            }

            guard
                let data = photo.fileDataRepresentation(),
                let image = UIImage(data: data)
            else {
                reportFailure("无法读取照片，请重新拍摄。")
                return
            }

            DispatchQueue.main.async {
                self.parent.onCapture(image)
            }
        }

        private func reportFailure(_ message: String) {
            DispatchQueue.main.async {
                self.parent.onFailure(message)
            }
        }
    }
}

final class CameraPreviewSurface: UIView {
    override class var layerClass: AnyClass {
        AVCaptureVideoPreviewLayer.self
    }

    var previewLayer: AVCaptureVideoPreviewLayer {
        layer as! AVCaptureVideoPreviewLayer
    }
}
