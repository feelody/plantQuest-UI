import CoreImage
import UIKit
import Vision

nonisolated enum V6SmartPhotoCrop {
    static func analyze(_ image: UIImage) async -> Analysis? {
        guard let source = image.cgImage else { return nil }
        let orientation = exifOrientation(image.imageOrientation)
        let worker = Task.detached(priority: .userInitiated) {
            guard !Task.isCancelled else { return nil as Analysis? }
            return detect(in: source, orientation: orientation)
        }
        return await withTaskCancellationHandler {
            await worker.value
        } onCancel: {
            worker.cancel()
        }
    }

    private static func detect(in image: CGImage, orientation: CGImagePropertyOrientation) -> Analysis? {
        let upright = CIImage(cgImage: image).oriented(orientation)
        let scale = min(1, 768 / max(upright.extent.width, upright.extent.height))
        let reduced = upright.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        guard let preview = CIContext().createCGImage(reduced, from: reduced.extent.integral),
              !Task.isCancelled else { return nil }
        let handler = VNImageRequestHandler(cgImage: preview)
        let foreground = VNGenerateForegroundInstanceMaskRequest()
        let saliency = VNGenerateObjectnessBasedSaliencyImageRequest()
        // A missing foreground result must not prevent the independent saliency fallback.
        try? handler.perform([foreground])
        guard !Task.isCancelled else { return nil }
        try? handler.perform([saliency])
        guard !Task.isCancelled else { return nil }
        let regions = (saliency.results?.first?.salientObjects ?? []).map {
            let box = $0.boundingBox
            return CGRect(x: box.minX, y: 1 - box.maxY, width: box.width, height: box.height)
        }
        return analysis(mask: foreground.results?.first?.instanceMask, salientRegions: regions)
    }

    struct Analysis: Sendable {
        let subjects: [Subject]
        let labels: [UInt8]
        let maskWidth: Int
        let maskHeight: Int
        let salientRegions: [CGRect]

        var suggestedCrop: CGRect? {
            let ranked = subjects.map { subject -> (subject: Subject, score: CGFloat) in
                let center = CGPoint(x: 0.5, y: 0.5)
                let distance = hypot(subject.bounds.midX - center.x, subject.bounds.midY - center.y)
                let support = salientRegions.map { region in
                    let intersection = region.intersection(subject.bounds)
                    return intersection.isNull ? 0 : intersection.width * intersection.height / max(0.001, region.width * region.height)
                }.max() ?? 0
                // Broad background regions must not win solely by occupying more pixels.
                let size = min(0.35, subject.coverage).squareRoot()
                let score = size * (1 + support) / (1 + 3 * distance)
                return (subject, score)
            }.sorted { $0.score > $1.score }
            if let best = ranked.first,
               ranked.count == 1 || ranked[1].score < best.score * 0.80 {
                return Self.padded(best.subject.bounds)
            }
            // Saliency can rescue a photo with no distinct foreground. Retain context
            // around this less precise proposal, rather than cutting tightly into a leaf.
            if subjects.isEmpty, salientRegions.count == 1, let region = salientRegions.first,
               region.width * region.height >= 0.025 {
                return Self.padded(region, margin: 0.08)
            }
            return nil
        }

        func crop(at point: CGPoint) -> CGRect? {
            guard (0...1).contains(point.x), (0...1).contains(point.y) else { return nil }
            if maskWidth > 0, maskHeight > 0 {
                let x = min(maskWidth - 1, Int(point.x * CGFloat(maskWidth)))
                let y = min(maskHeight - 1, Int(point.y * CGFloat(maskHeight)))
                let label = labels[y * maskWidth + x]
                if let subject = subjects.first(where: { $0.label == label }) {
                    return Self.padded(subject.bounds)
                }
            }
            // A tap in a subject's small holes still selects that subject.
            if let subject = subjects.filter({ $0.bounds.contains(point) })
                .min(by: { $0.bounds.width * $0.bounds.height < $1.bounds.width * $1.bounds.height }) {
                return Self.padded(subject.bounds)
            }
            guard let region = salientRegions.filter({ $0.contains(point) })
                .min(by: { $0.width * $0.height < $1.width * $1.height }) else { return nil }
            return Self.padded(region, margin: 0.08)
        }

        static func padded(_ rect: CGRect, margin: CGFloat = 0.025) -> CGRect {
            let width = min(1, max(0.25, rect.width + max(margin * 2, rect.width * 0.08)))
            let height = min(1, max(0.25, rect.height + max(margin * 2, rect.height * 0.08)))
            return CGRect(x: min(1 - width, max(0, rect.midX - width / 2)),
                          y: min(1 - height, max(0, rect.midY - height / 2)),
                          width: width, height: height)
        }
    }

    struct Subject: Sendable {
        let label: UInt8
        let bounds: CGRect
        let coverage: CGFloat
    }

    private struct PixelSubject {
        var pixels = 0
        var columns: [Int]
        var rows: [Int]

        mutating func include(x: Int, y: Int) {
            pixels += 1
            columns[x] += 1
            rows[y] += 1
        }

        func bounds(width: Int, height: Int) -> CGRect {
            // Ignore isolated segmentation specks. Less than 0.2% is trimmed
            // from each side, leaving the crown, trunk and leaf tips intact.
            let trim = pixels / 500
            func limits(_ counts: [Int]) -> (Int, Int) {
                var total = 0
                let first = counts.indices.first { total += counts[$0]; return total > trim } ?? 0
                total = 0
                let last = counts.indices.reversed().first { total += counts[$0]; return total > trim } ?? counts.count - 1
                return (first, last + 1)
            }
            let (left, right) = limits(columns), (top, bottom) = limits(rows)
            return CGRect(x: CGFloat(left) / CGFloat(width), y: CGFloat(top) / CGFloat(height),
                          width: CGFloat(right - left) / CGFloat(width), height: CGFloat(bottom - top) / CGFloat(height))
        }
    }

    static func analysis(mask: CVPixelBuffer?, salientRegions: [CGRect]) -> Analysis {
        let fallback = Analysis(subjects: [], labels: [], maskWidth: 0, maskHeight: 0, salientRegions: salientRegions)
        guard let mask, CVPixelBufferGetPixelFormatType(mask) == kCVPixelFormatType_OneComponent8,
              CVPixelBufferLockBaseAddress(mask, .readOnly) == kCVReturnSuccess else { return fallback }
        defer { CVPixelBufferUnlockBaseAddress(mask, .readOnly) }
        guard let bytes = CVPixelBufferGetBaseAddress(mask)?.assumingMemoryBound(to: UInt8.self) else { return fallback }
        let width = CVPixelBufferGetWidth(mask), height = CVPixelBufferGetHeight(mask)
        guard width > 0, height > 0 else { return fallback }
        let stride = CVPixelBufferGetBytesPerRow(mask)
        var groups: [UInt8: PixelSubject] = [:]
        var labels = [UInt8](repeating: 0, count: width * height)
        for y in 0..<height {
            for x in 0..<width {
                let label = bytes[y * stride + x]
                labels[y * width + x] = label
                if label != 0 {
                    if groups[label] == nil {
                        groups[label] = PixelSubject(columns: Array(repeating: 0, count: width), rows: Array(repeating: 0, count: height))
                    }
                    groups[label]?.include(x: x, y: y)
                }
            }
        }
        let subjects = groups.compactMap { label, group -> Subject? in
            let coverage = CGFloat(group.pixels) / CGFloat(width * height)
            let bounds = group.bounds(width: width, height: height)
            guard coverage >= 0.008, bounds.width * bounds.height < 0.88 else { return nil }
            return Subject(label: label, bounds: bounds, coverage: coverage)
        }.sorted { $0.label < $1.label }
        return Analysis(subjects: subjects, labels: labels, maskWidth: width, maskHeight: height,
                        salientRegions: salientRegions)
    }

    private static func exifOrientation(_ orientation: UIImage.Orientation) -> CGImagePropertyOrientation {
        switch orientation {
        case .up: .up
        case .upMirrored: .upMirrored
        case .down: .down
        case .downMirrored: .downMirrored
        case .left: .left
        case .leftMirrored: .leftMirrored
        case .right: .right
        case .rightMirrored: .rightMirrored
        @unknown default: .up
        }
    }
}
