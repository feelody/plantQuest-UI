import AVFoundation
import Combine
import SwiftUI
import UIKit

private final class V6SessionBox: @unchecked Sendable {
    let session = AVCaptureSession()
}

@MainActor
final class V6Camera: NSObject, ObservableObject, AVCapturePhotoCaptureDelegate {
    @Published private(set) var authorization: AVAuthorizationStatus = AVCaptureDevice.authorizationStatus(for: .video)
    @Published private(set) var photo: UIImage?
    @Published private(set) var errorMessage: String?

    private let sessionBox = V6SessionBox()
    var session: AVCaptureSession { sessionBox.session }
    private let photoOutput = AVCapturePhotoOutput()
    private let sessionQueue = DispatchQueue(label: "plantquest.v6.camera.session")
    private var configured = false
    private var shouldRun = false

    func activate() {
        shouldRun = true
        authorization = AVCaptureDevice.authorizationStatus(for: .video)
        if authorization == .authorized { configureAndStart() }
    }

    func requestAccess() async {
        if authorization == .notDetermined {
            let granted = await AVCaptureDevice.requestAccess(for: .video)
            authorization = granted ? .authorized : .denied
        }
        if shouldRun && authorization == .authorized { configureAndStart() }
    }

    func configureAndStart() {
        guard shouldRun && authorization == .authorized else { return }
        if !configured {
            session.beginConfiguration()
            session.sessionPreset = .photo
            do {
                guard let device = AVCaptureDevice.default(for: .video) else {
                    errorMessage = "此设备没有可用的相机"
                    session.commitConfiguration()
                    return
                }
                let input = try AVCaptureDeviceInput(device: device)
                guard session.canAddInput(input), session.canAddOutput(photoOutput) else {
                    errorMessage = "相机暂时无法启动"
                    session.commitConfiguration()
                    return
                }
                session.addInput(input)
                session.addOutput(photoOutput)
                configured = true
            } catch {
                errorMessage = error.localizedDescription
            }
            session.commitConfiguration()
        }
        if configured {
            let box = sessionBox
            sessionQueue.async {
                if !box.session.isRunning { box.session.startRunning() }
            }
        }
    }

    func stop() {
        shouldRun = false
        let box = sessionBox
        sessionQueue.async {
            if box.session.isRunning { box.session.stopRunning() }
        }
    }

    func capture() {
        guard configured else { return }
        photoOutput.capturePhoto(with: AVCapturePhotoSettings(), delegate: self)
    }

    nonisolated func photoOutput(_ output: AVCapturePhotoOutput,
                                 didFinishProcessingPhoto photo: AVCapturePhoto,
                                 error: Error?) {
        let data = photo.fileDataRepresentation()
        Task { @MainActor in
            if let error { errorMessage = error.localizedDescription }
            else if let data { self.photo = UIImage(data: data) }
        }
    }

    func takePhoto() -> UIImage? {
        defer { photo = nil }
        return photo
    }
}

struct V6CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession

    func makeUIView(context: Context) -> PreviewView {
        let view = PreviewView()
        view.isUserInteractionEnabled = false
        view.previewLayer.videoGravity = .resizeAspectFill
        view.previewLayer.session = session
        return view
    }

    func updateUIView(_ uiView: PreviewView, context: Context) {
        uiView.previewLayer.session = session
    }

    final class PreviewView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    }
}
