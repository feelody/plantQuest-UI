import CoreML
import CoreVideo
import Foundation
import CoreGraphics
import ImageIO

nonisolated enum V6RecognitionError: LocalizedError {
    case modelMissing(String), invalidImage, invalidOutput

    var errorDescription: String? {
        switch self {
        case .modelMissing: "识别模型暂时不可用，请稍后再试。照片可以先保存。"
        case .invalidImage: "这张照片无法读取，请重新选择。"
        case .invalidOutput: "这次识别没有完成，请再试一次。照片可以先保存。"
        }
    }
}

/// Serial actor keeps graph loading, image processing and inference off the UI thread.
actor V6CoreMLRecognizer: V6PlantRecognizing {
    static let shared = V6CoreMLRecognizer()
    private var models: [String: MLModel] = [:]
    private var contract: V6RecognitionContract?
    private var cache: [UUID: (crop: CGRect, prediction: V6PhotoPrediction)] = [:]

    func recognize(photos: [V6RecognitionInput], evidenceRound: Int) async throws -> V6RecognitionOutcome {
        try Task.checkCancellation()
        let rules = try loadContract()
        var predictions: [V6PhotoPrediction] = []
        for input in photos {
            try Task.checkCancellation()
            if let cached = cache[input.photoID], cached.crop == input.crop {
                predictions.append(cached.prediction)
                continue
            }
            let result = try autoreleasepool { try predict(input, rules: rules) }
            switch result {
            case .failure(let issue): return .quality(issue, photoID: input.photoID)
            case .success(let prediction):
                if cache.count >= 12 { cache.removeAll(keepingCapacity: true) }
                cache[input.photoID] = (input.crop, prediction)
                predictions.append(prediction)
            }
        }
        try Task.checkCancellation()
        return V6RecognitionPolicy.evaluate(predictions, round: evidenceRound, contract: rules)
    }

    private func loadContract() throws -> V6RecognitionContract {
        if let contract { return contract }
        guard let url = Bundle.main.url(forResource: "recognition-contract", withExtension: "json") else {
            throw V6RecognitionError.modelMissing("recognition-contract")
        }
        let value = try JSONDecoder().decode(V6RecognitionContract.self, from: Data(contentsOf: url))
        contract = value
        return value
    }

    private func model(_ name: String) throws -> MLModel {
        if let model = models[name] { return model }
        guard let url = Bundle.main.url(forResource: name, withExtension: "mlmodelc") else {
            throw V6RecognitionError.modelMissing(name)
        }
        let configuration = MLModelConfiguration()
        configuration.computeUnits = .all
        let model = try MLModel(contentsOf: url, configuration: configuration)
        models[name] = model
        return model
    }

    private func output(_ name: String, feature: String, image: CVPixelBuffer) throws -> MLMultiArray {
        try Task.checkCancellation()
        let input = try MLDictionaryFeatureProvider(dictionary: ["image": MLFeatureValue(pixelBuffer: image)])
        guard let value = try model(name).prediction(from: input).featureValue(for: feature)?.multiArrayValue else {
            throw V6RecognitionError.invalidOutput
        }
        return value
    }

    private func predict(_ input: V6RecognitionInput, rules: V6RecognitionContract) throws
        -> Result<V6PhotoPrediction, V6PhotoQualityIssue> {
        let cropped: CGImage
        switch try V6ModelImage.prepare(data: input.imageData, fileURL: input.fileURL, crop: input.crop) {
        case .failure(let issue): return .failure(issue)
        case .success(let image): cropped = image
        }
        try Task.checkCancellation()
        let buffer = try V6ModelImage.letterbox(cropped)
        let gate = try V6Tensor(output("PQPlantGate", feature: "plantScores", image: buffer), shape: [1, 2])
        let plantProbability = gate.value(at: gate.strides[1])
        guard plantProbability.isFinite, (0...1).contains(plantProbability) else { throw V6RecognitionError.invalidOutput }
        if rules.notPlantCalibrated, plantProbability <= rules.nonplantMaxPlantProbability {
            return .success(.init(photoID: input.photoID, scores: [], plantProbability: plantProbability,
                                  organConfidence: 1, hasLeaf: false, visibleFeatures: []))
        }
        let species = try V6Tensor(output("PQSpecies", feature: "speciesScores", image: buffer),
                                   shape: [1, rules.labels.count])
        let scores = rules.labels.indices.map { species.value(at: $0 * species.strides[1]) }
        guard scores.allSatisfy({ $0.isFinite && (0...1).contains($0) }) else { throw V6RecognitionError.invalidOutput }
        let organs = try V6Tensor(output("PQOrgans", feature: "organPixelScores", image: buffer), shape: [1, 5, 224, 224])
        let summary = try organSummary(organs, image: buffer, rules: rules)
        return .success(.init(photoID: input.photoID, scores: scores, plantProbability: plantProbability,
                              organConfidence: summary.confidence, hasLeaf: summary.hasLeaf,
                              visibleFeatures: summary.features))
    }

    private func organSummary(_ tensor: V6Tensor, image: CVPixelBuffer, rules: V6RecognitionContract) throws
        -> (confidence: Double, hasLeaf: Bool, features: [String]) {
        var counts = [Int](repeating: 0, count: 5)
        var sums = [Double](repeating: 0, count: 5)
        var leafMask = [Bool](repeating: false, count: 224 * 224)
        for y in 0..<224 {
            if y.isMultiple(of: 32) { try Task.checkCancellation() }
            for x in 0..<224 {
                let offset = y * tensor.strides[2] + x * tensor.strides[3]
                var winner = 0
                var score = tensor.value(at: offset)
                for c in 1..<5 {
                    let value = tensor.value(at: c * tensor.strides[1] + offset)
                    if value > score { winner = c; score = value }
                }
                guard score.isFinite else { throw V6RecognitionError.invalidOutput }
                if rules.supportedPixelClasses.contains(winner), score >= rules.organPixelThreshold {
                    counts[winner] += 1
                    sums[winner] += score
                    leafMask[y * 224 + x] = winner == 2
                }
            }
        }
        let detected = rules.supportedPixelClasses.filter { Double(counts[$0]) / (224 * 224) >= 0.035 }
            .sorted { counts[$0] > counts[$1] }
        guard !detected.isEmpty else { return (1, false, []) }
        let confidence = detected.prefix(2).map { sums[$0] / Double(counts[$0]) }.min() ?? 1
        let terms = [1: "果实结构", 2: "叶片"]
        var features = detected.compactMap { terms[$0].map { "照片中可见\($0)" } }
        if detected.contains(2) {
            features += V6ModelImage.leafColors(image, mask: leafMask, confidence: sums[2] / Double(counts[2]))
        }
        return (confidence, detected.contains(2), features)
    }
}

/// Respect actual multi-array strides rather than assuming a contiguous output.
nonisolated private struct V6Tensor {
    let array: MLMultiArray
    let strides: [Int]
    init(_ array: MLMultiArray, shape: [Int]) throws {
        guard array.shape.map(\.intValue) == shape, array.dataType == .float32 || array.dataType == .double else {
            throw V6RecognitionError.invalidOutput
        }
        self.array = array
        strides = array.strides.map(\.intValue)
    }
    func value(at offset: Int) -> Double {
        if array.dataType == .float32 { return Double(array.dataPointer.assumingMemoryBound(to: Float.self)[offset]) }
        return array.dataPointer.assumingMemoryBound(to: Double.self)[offset]
    }
}

nonisolated enum V6ModelImage {
    static let qualityMaximumDimension = 512
    static let decodeMaximumDimension = 4096
    static let minimumCropPixels = 4096.0
    // Measured at bounded resolution; fixture checks cover clear/blurred leaves.
    static let minimumLaplacianVariance = 18.0

    /// Decode only the resolution needed by the selected region. ImageIO applies
    /// all EXIF rotations/mirroring before the normalized, top-left crop.
    /// Never decode the full source merely to reject an invalid/tiny crop.
    static func prepare(data: Data?, fileURL: URL?, crop: CGRect, checksQuality: Bool = true) throws
        -> Result<CGImage, V6PhotoQualityIssue> {
        try Task.checkCancellation()
        let sourceOptions = [kCGImageSourceShouldCache: false] as CFDictionary
        let source: CGImageSource?
        if let data { source = CGImageSourceCreateWithData(data as CFData, sourceOptions) }
        else if let fileURL { source = CGImageSourceCreateWithURL(fileURL as CFURL, sourceOptions) }
        else { throw V6RecognitionError.invalidImage }
        guard let source,
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, sourceOptions) as? [CFString: Any],
              let width = (properties[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue,
              let height = (properties[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue,
              width > 0, height > 0 else { throw V6RecognitionError.invalidImage }
        let orientation = (properties[kCGImagePropertyOrientation] as? NSNumber)?.intValue ?? 1
        let swapsAxes = (5...8).contains(orientation)
        let orientedWidth = swapsAxes ? height : width
        let orientedHeight = swapsAxes ? width : height
        guard let originalCrop = pixelCrop(crop, width: orientedWidth, height: orientedHeight) else {
            return .failure(.invalidCrop)
        }
        let originalPixels = Double(originalCrop.width) * Double(originalCrop.height)
        if originalPixels < minimumCropPixels { return .failure(.tooSmall) }
        let requestedEdge = ceil(Double(max(width, height)) * Double(qualityMaximumDimension)
                                 / Double(max(originalCrop.width, originalCrop.height)))
        let decodeEdge = Int(min(Double(decodeMaximumDimension), Double(max(width, height)), requestedEdge))
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: decodeEdge,
            kCGImageSourceShouldCacheImmediately: true
        ]
        try Task.checkCancellation()
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            throw V6RecognitionError.invalidImage
        }
        try Task.checkCancellation()
        guard let region = pixelCrop(crop, width: image.width, height: image.height),
              let cropped = image.cropping(to: region) else { return .failure(.invalidCrop) }
        // An extremely small crop cannot be represented within the decode budget.
        // Ask for a closer photo rather than falling back to an unbounded decode.
        if checksQuality, requestedEdge > Double(decodeMaximumDimension), region.width * region.height < minimumCropPixels {
            return .failure(.tooSmall)
        }
        if checksQuality, let issue = try quality(of: cropped, originalPixelCount: originalPixels) { return .failure(issue) }
        return .success(cropped)
    }

    static func qualityDimensions(width: Int, height: Int) -> (width: Int, height: Int) {
        let scale = min(1, Double(qualityMaximumDimension) / Double(max(width, height)))
        return (max(1, Int((Double(width) * scale).rounded(.toNearestOrEven))),
                max(1, Int((Double(height) * scale).rounded(.toNearestOrEven))))
    }

    static func pixelCrop(_ crop: CGRect, width: Int, height: Int) -> CGRect? {
        let values = [crop.minX, crop.minY, crop.width, crop.height]
        guard width > 0, height > 0, values.allSatisfy(\.isFinite), crop.minX >= 0, crop.minY >= 0,
              crop.width > 0, crop.height > 0, crop.maxX <= 1, crop.maxY <= 1 else { return nil }
        let x = (crop.minX * CGFloat(width)).rounded(.toNearestOrEven)
        let y = (crop.minY * CGFloat(height)).rounded(.toNearestOrEven)
        let right = (crop.maxX * CGFloat(width)).rounded(.toNearestOrEven)
        let bottom = (crop.maxY * CGFloat(height)).rounded(.toNearestOrEven)
        guard right > x, bottom > y else { return nil }
        return CGRect(x: x, y: y, width: right - x, height: bottom - y)
    }

    static func quality(of image: CGImage, originalPixelCount: Double? = nil) throws -> V6PhotoQualityIssue? {
        try Task.checkCancellation()
        if (originalPixelCount ?? Double(image.width) * Double(image.height)) < minimumCropPixels { return .tooSmall }
        let dimensions = qualityDimensions(width: image.width, height: image.height)
        let w = dimensions.width, h = dimensions.height
        var pixels = [UInt8](repeating: 0, count: w * h * 4)
        let drawn = pixels.withUnsafeMutableBytes { bytes -> Bool in
            guard let context = CGContext(data: bytes.baseAddress, width: w, height: h, bitsPerComponent: 8,
                                          bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(),
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.interpolationQuality = .medium
            context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        guard drawn else { throw V6RecognitionError.invalidImage }
        var gray = [Float](repeating: 0, count: w * h)
        var brightness = 0.0
        for i in gray.indices {
            if i.isMultiple(of: w * 32) { try Task.checkCancellation() }
            gray[i] = (Float(pixels[i * 4]) + Float(pixels[i * 4 + 1]) + Float(pixels[i * 4 + 2])) / 3
            brightness += Double(gray[i])
        }
        let mean = brightness / Double(gray.count)
        if mean <= 25 { return .tooDark }
        if mean >= 242 { return .tooBright }
        if w >= 3, h >= 3 {
            var sum = 0.0, squared = 0.0
            for y in 1..<(h - 1) {
                if y.isMultiple(of: 32) { try Task.checkCancellation() }
                for x in 1..<(w - 1) {
                    let i = y * w + x
                    let value = Double(-4 * gray[i] + gray[i - w] + gray[i + w] + gray[i - 1] + gray[i + 1])
                    sum += value
                    squared += value * value
                }
            }
            let count = Double((w - 2) * (h - 2))
            if squared / count - pow(sum / count, 2) < minimumLaplacianVariance { return .blurry }
        }
        return nil
    }

    static func letterbox(_ image: CGImage) throws -> CVPixelBuffer {
        try Task.checkCancellation()
        var buffer: CVPixelBuffer?
        let attributes: [CFString: Any] = [kCVPixelBufferCGImageCompatibilityKey: true,
                                           kCVPixelBufferCGBitmapContextCompatibilityKey: true]
        guard CVPixelBufferCreate(kCFAllocatorDefault, 224, 224, kCVPixelFormatType_32BGRA,
                                  attributes as CFDictionary, &buffer) == kCVReturnSuccess, let buffer else {
            throw V6RecognitionError.invalidImage
        }
        CVPixelBufferLockBaseAddress(buffer, [])
        defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
        guard let context = CGContext(data: CVPixelBufferGetBaseAddress(buffer), width: 224, height: 224,
                                      bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(buffer),
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) else {
            throw V6RecognitionError.invalidImage
        }
        context.setFillColor(CGColor(red: 127 / 255, green: 127 / 255, blue: 127 / 255, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 224, height: 224))
        let scale = 224.0 / Double(max(image.width, image.height))
        let w = max(1, Int((Double(image.width) * scale).rounded(.toNearestOrEven)))
        let h = max(1, Int((Double(image.height) * scale).rounded(.toNearestOrEven)))
        context.interpolationQuality = .medium
        // Both crop and letterbox use top-left image coordinates.
        context.translateBy(x: 0, y: 224)
        context.scaleBy(x: 1, y: -1)
        context.draw(image, in: CGRect(x: (224 - w) / 2, y: (224 - h) / 2, width: w, height: h))
        return buffer
    }

    static func leafColors(_ buffer: CVPixelBuffer, mask: [Bool], confidence: Double) -> [String] {
        CVPixelBufferLockBaseAddress(buffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        guard let bytes = CVPixelBufferGetBaseAddress(buffer)?.assumingMemoryBound(to: UInt8.self) else { return [] }
        let stride = CVPixelBufferGetBytesPerRow(buffer)
        var counts = [Int](repeating: 0, count: 5), total = 0
        for y in 0..<224 { for x in 0..<224 where mask[y * 224 + x] {
            let offset = y * stride + x * 4
            let r = Double(bytes[offset + 2]) / 255, g = Double(bytes[offset + 1]) / 255, b = Double(bytes[offset]) / 255
            let maxValue = max(r, g, b), minValue = min(r, g, b), delta = maxValue - minValue
            let saturation = maxValue == 0 ? 0 : delta / maxValue
            guard saturation > 0.20, maxValue > 0.18, maxValue < 0.98 else { continue }
            total += 1
            var hue = delta == 0 ? 0 : (maxValue == r ? (g - b) / delta : maxValue == g ? (b - r) / delta + 2 : (r - g) / delta + 4) * 60
            if hue < 0 { hue += 360 }
            if hue >= 65 && hue < 175 { counts[0] += 1 }
            if hue >= 48 && hue < 65 { counts[1] += 1 }
            if hue >= 32 && hue < 48 && maxValue >= 0.5 { counts[2] += 1 }
            if (hue < 32 || hue >= 335) && maxValue > 0.5 { counts[3] += 1 }
            if hue >= 10 && hue < 50 && maxValue <= 0.5 { counts[4] += 1 }
        }}
        guard total > 100 else { return [] }
        let names = ["绿色", "黄绿色", "黄色", "红色或橙色", "褐色"]
        return counts.indices.compactMap { index in
            let share = Double(counts[index]) / Double(total)
            return share >= 0.22 && min(0.79, confidence * share) >= 0.60 ? "可见叶片主要呈\(names[index])" : nil
        }
    }
}
