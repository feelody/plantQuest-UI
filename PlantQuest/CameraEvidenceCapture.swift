import AVFoundation
import CoreImage
import CoreImage.CIFilterBuiltins
import SwiftUI
import UIKit

enum CameraAccessStatus: Equatable {
    case authorized
    case notDetermined
    case denied
    case restricted
    case unavailable
}

enum CameraEntryDecision: Equatable {
    case begin
    case explainBeforeRequest
    case offerFallback
}

enum CameraEntryPolicy {
    static func decision(for status: CameraAccessStatus) -> CameraEntryDecision {
        switch status {
        case .authorized:
            .begin
        case .notDetermined:
            .explainBeforeRequest
        case .denied, .restricted, .unavailable:
            .offerFallback
        }
    }
}

enum CameraZoomPolicy {
    static func normalizedFactor(
        requested: CGFloat,
        maximumSupported: CGFloat
    ) -> CGFloat {
        min(max(requested, 1), max(maximumSupported, 1))
    }
}

enum CameraPermission {
    static var hasCamera: Bool {
        AVCaptureDevice.default(for: .video) != nil
    }

    static var status: CameraAccessStatus {
        guard hasCamera else { return .unavailable }

        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            return .authorized
        case .notDetermined:
            return .notDetermined
        case .denied:
            return .denied
        case .restricted:
            return .restricted
        @unknown default:
            return .unavailable
        }
    }

    static func requestAccess() async -> CameraAccessStatus {
        switch status {
        case .authorized, .denied, .restricted, .unavailable:
            return status
        case .notDetermined:
            let granted = await AVCaptureDevice.requestAccess(for: .video)
            return granted ? .authorized : .denied
        }
    }
}

enum EvidenceCaptureFraming {
    static func normalizedGuideRect(
        guideFrame: CGRect,
        previewBounds: CGRect
    ) -> CGRect? {
        let bounds = previewBounds.standardized
        guard bounds.width > 0, bounds.height > 0 else { return nil }

        let visibleGuide = guideFrame.standardized.intersection(bounds)
        guard
            !visibleGuide.isNull,
            visibleGuide.width > 1,
            visibleGuide.height > 1
        else {
            return nil
        }

        return CGRect(
            x: (visibleGuide.minX - bounds.minX) / bounds.width,
            y: (visibleGuide.minY - bounds.minY) / bounds.height,
            width: visibleGuide.width / bounds.width,
            height: visibleGuide.height / bounds.height
        )
    }

    static func crop(
        _ sourceImage: UIImage,
        to normalizedRect: CGRect
    ) -> UIImage? {
        let image = normalized(sourceImage)
        guard let cgImage = image.cgImage else { return nil }

        let unitRect = CGRect(x: 0, y: 0, width: 1, height: 1)
        let visibleRect = normalizedRect.standardized.intersection(unitRect)
        guard
            !visibleRect.isNull,
            visibleRect.width > 0,
            visibleRect.height > 0
        else {
            return nil
        }

        let pixelBounds = CGRect(
            x: 0,
            y: 0,
            width: cgImage.width,
            height: cgImage.height
        )
        let requestedPixels = CGRect(
            x: visibleRect.minX * pixelBounds.width,
            y: visibleRect.minY * pixelBounds.height,
            width: visibleRect.width * pixelBounds.width,
            height: visibleRect.height * pixelBounds.height
        )
        let cropPixels = requestedPixels.integral.intersection(pixelBounds)
        guard
            cropPixels.width > 1,
            cropPixels.height > 1,
            let cropped = cgImage.cropping(to: cropPixels)
        else {
            return nil
        }

        return UIImage(
            cgImage: cropped,
            scale: image.scale,
            orientation: .up
        )
    }

    private static func normalized(_ image: UIImage) -> UIImage {
        guard image.imageOrientation != .up else { return image }

        let format = UIGraphicsImageRendererFormat()
        format.scale = image.scale
        let renderer = UIGraphicsImageRenderer(size: image.size, format: format)
        return renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: image.size))
        }
    }
}

enum EvidencePhotoStore {
    static func save(
        _ image: UIImage,
        questID: String,
        evidenceID: String,
        rootDirectory: URL? = nil
    ) throws -> String {
        let fileManager = FileManager.default
        let supportDirectory = try rootDirectory ?? fileManager.url(
                for: .applicationSupportDirectory,
                in: .userDomainMask,
                appropriateFor: nil,
                create: true
            )
        let directory = supportDirectory
            .appendingPathComponent("PlantQuest", isDirectory: true)
            .appendingPathComponent("Evidence", isDirectory: true)
            .appendingPathComponent(safePathComponent(questID), isDirectory: true)

        try fileManager.createDirectory(
            at: directory,
            withIntermediateDirectories: true,
            attributes: [
                .protectionKey: FileProtectionType.completeUntilFirstUserAuthentication
            ]
        )

        var resourceValues = URLResourceValues()
        resourceValues.isExcludedFromBackup = true
        var protectedDirectory = directory
        try? protectedDirectory.setResourceValues(resourceValues)

        let fileURL = directory.appendingPathComponent("\(safePathComponent(evidenceID)).jpg")
        // Re-encoding a UIImage intentionally drops source EXIF and GPS metadata.
        guard let data = image.jpegData(compressionQuality: 0.82) else {
            throw CocoaError(.fileWriteUnknown)
        }
        try data.write(
            to: fileURL,
            options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]
        )
        return fileURL.path
    }

    private static func safePathComponent(_ value: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_"))
        let sanitized = value.unicodeScalars.map { scalar in
            allowed.contains(scalar) ? String(scalar) : "-"
        }
        .joined()
        .trimmingCharacters(in: CharacterSet(charactersIn: "-"))
        return sanitized.isEmpty ? "evidence" : sanitized
    }
}

enum EvidencePhotoPrivacyProcessor {
    static func obscuringSurroundings(in sourceImage: UIImage) -> UIImage {
        let normalizedImage = normalized(sourceImage)
        guard let inputImage = CIImage(image: normalizedImage) else {
            return normalizedImage
        }

        let extent = inputImage.extent
        let blur = CIFilter.gaussianBlur()
        blur.inputImage = inputImage.clampedToExtent()
        blur.radius = Float(max(18, min(extent.width, extent.height) * 0.025))

        guard let blurredImage = blur.outputImage?.cropped(to: extent) else {
            return normalizedImage
        }

        let maskRendererFormat = UIGraphicsImageRendererFormat()
        maskRendererFormat.scale = 1
        maskRendererFormat.opaque = true
        let mask = UIGraphicsImageRenderer(
            size: extent.size,
            format: maskRendererFormat
        )
        .image { context in
            UIColor.black.setFill()
            context.fill(CGRect(origin: .zero, size: extent.size))

            let clearFrame = CGRect(
                x: extent.width * 0.12,
                y: extent.height * 0.13,
                width: extent.width * 0.76,
                height: extent.height * 0.7
            )
            UIColor.white.setFill()
            UIBezierPath(
                roundedRect: clearFrame,
                cornerRadius: min(clearFrame.width, clearFrame.height) * 0.13
            )
            .fill()
        }

        guard let maskImage = CIImage(image: mask) else {
            return normalizedImage
        }

        let feather = CIFilter.gaussianBlur()
        feather.inputImage = maskImage.clampedToExtent()
        feather.radius = Float(max(12, min(extent.width, extent.height) * 0.018))

        let blend = CIFilter.blendWithMask()
        blend.inputImage = inputImage
        blend.backgroundImage = blurredImage
        blend.maskImage = feather.outputImage?.cropped(to: extent)

        let context = CIContext(options: [.cacheIntermediates: false])
        guard
            let output = blend.outputImage?.cropped(to: extent),
            let cgImage = context.createCGImage(output, from: extent)
        else {
            return normalizedImage
        }
        return UIImage(cgImage: cgImage, scale: normalizedImage.scale, orientation: .up)
    }

    private static func normalized(_ image: UIImage) -> UIImage {
        guard image.imageOrientation != .up else { return image }
        let format = UIGraphicsImageRendererFormat()
        format.scale = image.scale
        let renderer = UIGraphicsImageRenderer(size: image.size, format: format)
        return renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: image.size))
        }
    }
}

struct EvidencePhotoQuality: Equatable {
    enum Issue: String, Identifiable {
        case tooDark
        case tooBright
        case lowContrast
        case possiblyBlurred

        var id: String { rawValue }

        var title: String {
            switch self {
            case .tooDark: "光线偏暗"
            case .tooBright: "高光过亮"
            case .lowContrast: "细节不够清楚"
            case .possiblyBlurred: "画面可能有些虚"
            }
        }

        var guidance: String {
            switch self {
            case .tooDark: "靠近自然光，或让叶片落在较亮的位置。"
            case .tooBright: "避开直射阳光，轻微改变拍摄角度。"
            case .lowContrast: "让叶片与背景分开，保留清晰的叶缘和叶脉。"
            case .possiblyBlurred: "稳住手机，轻点叶片后再拍一次。"
            }
        }

        var symbol: String {
            switch self {
            case .tooDark: "moon.fill"
            case .tooBright: "sun.max.fill"
            case .lowContrast: "circle.lefthalf.filled"
            case .possiblyBlurred: "camera.metering.center.weighted"
            }
        }
    }

    let issues: [Issue]

    var isGoodEnough: Bool {
        issues.isEmpty
    }
}

enum EvidencePhotoQualityAnalyzer {
    static func analyze(_ image: UIImage) -> EvidencePhotoQuality {
        let side = 64
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: side, height: side))
        let normalized = renderer.image { _ in
            image.draw(in: CGRect(x: 0, y: 0, width: side, height: side))
        }

        guard let cgImage = normalized.cgImage else {
            return EvidencePhotoQuality(issues: [])
        }

        // UIGraphics may produce extended-range, BGRA or 16-bit buffers on
        // newer devices. Convert into a known RGBA8 layout before reading
        // channels so exposure checks do not depend on renderer internals.
        let bytesPerPixel = 4
        let bytesPerRow = side * bytesPerPixel
        var pixels = [UInt8](repeating: 0, count: side * bytesPerRow)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGBitmapInfo.byteOrder32Big.rawValue
            | CGImageAlphaInfo.premultipliedLast.rawValue
        let didDraw = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(
                data: buffer.baseAddress,
                width: side,
                height: side,
                bitsPerComponent: 8,
                bytesPerRow: bytesPerRow,
                space: colorSpace,
                bitmapInfo: bitmapInfo
            ) else {
                return false
            }
            context.interpolationQuality = .medium
            context.draw(
                cgImage,
                in: CGRect(x: 0, y: 0, width: side, height: side)
            )
            return true
        }
        guard didDraw else { return EvidencePhotoQuality(issues: []) }

        var luminance = Array(repeating: 0.0, count: side * side)
        var sum = 0.0

        for y in 0..<side {
            for x in 0..<side {
                let offset = y * bytesPerRow + x * bytesPerPixel
                let red = Double(pixels[offset]) / 255
                let green = Double(pixels[offset + 1]) / 255
                let blue = Double(pixels[offset + 2]) / 255
                let value = 0.2126 * red + 0.7152 * green + 0.0722 * blue
                luminance[y * side + x] = value
                sum += value
            }
        }

        let mean = sum / Double(luminance.count)
        let variance = luminance.reduce(0.0) { partial, value in
            let delta = value - mean
            return partial + delta * delta
        } / Double(luminance.count)

        var edgeEnergy = 0.0
        var edgeSamples = 0
        for y in 1..<side {
            for x in 1..<side {
                let value = luminance[y * side + x]
                edgeEnergy += abs(value - luminance[y * side + x - 1])
                edgeEnergy += abs(value - luminance[(y - 1) * side + x])
                edgeSamples += 2
            }
        }
        edgeEnergy /= Double(edgeSamples)

        var issues: [EvidencePhotoQuality.Issue] = []
        if mean < 0.16 {
            issues.append(.tooDark)
        } else if mean > 0.91 {
            issues.append(.tooBright)
        }
        if variance.squareRoot() < 0.065 {
            issues.append(.lowContrast)
        }
        if edgeEnergy < 0.010 {
            issues.append(.possiblyBlurred)
        }
        return EvidencePhotoQuality(issues: issues)
    }
}

struct CameraEvidenceCaptureView: UIViewRepresentable {
    let captureRequestToken: Int
    let zoomFactor: CGFloat
    let onCapture: (UIImage) -> Void
    let onFailure: (String) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeUIView(context: Context) -> CameraPreviewSurface {
        let view = CameraPreviewSurface()
        context.coordinator.previewSurface = view
        context.coordinator.startObservingApplicationLifecycle()
        context.coordinator.configureSession()
        return view
    }

    func updateUIView(_ view: CameraPreviewSurface, context: Context) {
        context.coordinator.parent = self
        context.coordinator.applyZoomFactor(zoomFactor)
        context.coordinator.captureIfRequested(token: captureRequestToken)
    }

    static func dismantleUIView(_ view: CameraPreviewSurface, coordinator: Coordinator) {
        coordinator.shutdown()
    }

    final class Coordinator: NSObject, AVCapturePhotoCaptureDelegate {
        var parent: CameraEvidenceCaptureView
        weak var previewSurface: CameraPreviewSurface?
        private let session = AVCaptureSession()
        private let photoOutput = AVCapturePhotoOutput()
        private let sessionQueue = DispatchQueue(label: "com.feelody.plantquest.camera")
        private var appliedCaptureToken: Int
        private var isConfigured = false
        private var isSessionReady = false
        private var captureDevice: AVCaptureDevice?
        private var appliedZoomFactor: CGFloat = 1
        private var lifecycleObservers: [NSObjectProtocol] = []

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
                self.captureDevice = device
                self.isSessionReady = true
                self.applyZoomFactor(self.parent.zoomFactor)

                DispatchQueue.main.async {
                    self.previewSurface?.previewLayer.session = self.session
                    self.previewSurface?.previewLayer.videoGravity = .resizeAspectFill
                }

                self.startSessionIfPossible()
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

        func applyZoomFactor(_ requestedFactor: CGFloat) {
            let normalizedFactor = max(requestedFactor, 1)
            guard abs(normalizedFactor - appliedZoomFactor) > 0.001 else { return }
            appliedZoomFactor = normalizedFactor

            sessionQueue.async { [weak self] in
                guard let self, let captureDevice else { return }
                let supportedFactor = CameraZoomPolicy.normalizedFactor(
                    requested: normalizedFactor,
                    maximumSupported: min(
                        captureDevice.activeFormat.videoMaxZoomFactor,
                        3
                    )
                )
                do {
                    try captureDevice.lockForConfiguration()
                    captureDevice.videoZoomFactor = supportedFactor
                    captureDevice.unlockForConfiguration()
                } catch {
                    self.reportFailure("暂时无法调整放大倍率，请保持当前距离继续观察。")
                }
            }
        }

        func startObservingApplicationLifecycle() {
            guard lifecycleObservers.isEmpty else { return }
            let center = NotificationCenter.default
            lifecycleObservers = [
                center.addObserver(
                    forName: UIApplication.willResignActiveNotification,
                    object: nil,
                    queue: .main
                ) { [weak self] _ in
                    self?.pauseSession()
                },
                center.addObserver(
                    forName: UIApplication.didBecomeActiveNotification,
                    object: nil,
                    queue: .main
                ) { [weak self] _ in
                    self?.resumeSession()
                }
            ]
        }

        func resumeSession() {
            sessionQueue.async { [weak self] in
                self?.startSessionIfPossible()
            }
        }

        func pauseSession() {
            sessionQueue.async { [weak self] in
                guard let self, self.session.isRunning else { return }
                self.session.stopRunning()
            }
        }

        func shutdown() {
            let center = NotificationCenter.default
            lifecycleObservers.forEach(center.removeObserver)
            lifecycleObservers.removeAll()
            pauseSession()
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

        private func startSessionIfPossible() {
            guard isSessionReady, !session.isRunning else { return }
            session.startRunning()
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
