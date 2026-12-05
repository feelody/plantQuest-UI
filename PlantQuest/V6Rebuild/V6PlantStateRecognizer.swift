import Foundation
import CoreML
import CoreVideo
import CoreGraphics

protocol V6PlantStateRecognizing: Sendable {
    nonisolated func analyze(input: V6RecognitionInput, speciesID: String, scope: V6PlantPhotoScope) async throws -> V6PlantStateAnalysis?
}

/// Missing optional artifacts leave state unknown while species recognition
/// and photo archiving remain available through their normal entry points.
actor V6PlantStateRecognizer: V6PlantStateRecognizing {
    static let shared = V6PlantStateRecognizer()
    private let bundle: Bundle
    private var model: MLModel?
    private var contract: V6PlantStateContract?
    private var unavailable = false

    init(bundle: Bundle = .main) { self.bundle = bundle }

    func analyze(input: V6RecognitionInput, speciesID: String, scope: V6PlantPhotoScope = .unknown) async throws -> V6PlantStateAnalysis? {
        try Task.checkCancellation()
        guard let loaded = try load(), loaded.canAnalyze(speciesID) else { return nil }
        let image: CGImage
        switch try V6ModelImage.prepare(data: input.imageData, fileURL: input.fileURL, crop: input.crop) {
        case .failure: return nil
        case .success(let prepared): image = prepared
        }
        let buffer = try V6PlantStateImage.letterbox(image)
        let provider = try MLDictionaryFeatureProvider(dictionary: ["image": MLFeatureValue(pixelBuffer: buffer)])
        guard let model else { return nil }
        let output = try await model.prediction(from: provider)
        func scores(_ name: String, count: Int) throws -> [Double] {
            guard let values = output.featureValue(for: name)?.multiArrayValue,
                  values.shape.map(\.intValue) == [1, count], values.dataType == .float32 || values.dataType == .double else {
                throw V6PlantStateError.invalidOutput
            }
            return (0..<count).map { values[[0, NSNumber(value: $0)]].doubleValue }
        }
        try Task.checkCancellation()
        return try loaded.evaluate(photoID: input.photoID, speciesID: speciesID, scope: scope,
            logits: scores("stateLogits", count: loaded.labels.count),
            visibilityLogits: scores("visibilityLogits", count: loaded.visibilityLabels.count))
    }

    /// Background backfill is useful only for accepted production observations.
    /// Candidate suggestions are generated with the user's current photo flow.
    func availableVersion() -> String? {
        guard let loaded = try? load(), loaded.isEnabled else { return nil }
        return loaded.modelVersion
    }

    private func load() throws -> V6PlantStateContract? {
        if let contract { return contract }
        guard !unavailable else { return nil }
        defer { if contract == nil { unavailable = true } }
        guard let contractURL = bundle.url(forResource: "plant-state-contract", withExtension: "json"),
              let modelURL = bundle.url(forResource: "PQPlantState", withExtension: "mlmodelc") else { return nil }
        let loaded = try JSONDecoder().decode(V6PlantStateContract.self, from: Data(contentsOf: contractURL))
        try loaded.validate()
        guard loaded.hasRunnableLabels else { return nil }
        let configuration = MLModelConfiguration()
        configuration.computeUnits = .cpuOnly
        let candidate = try MLModel(contentsOf: modelURL, configuration: configuration)
        guard candidate.modelDescription.inputDescriptionsByName["image"]?.type == .image,
              Set(candidate.modelDescription.outputDescriptionsByName.keys) == ["stateLogits", "visibilityLogits"] else {
            throw V6PlantStateError.invalidContract
        }
        let metadata = candidate.modelDescription.metadata[.creatorDefinedKey] as? [String: String]
        guard metadata?["plantquestContract"] == loaded.version,
              metadata?["plantquestModelVersion"] == loaded.modelVersion else { throw V6PlantStateError.invalidContract }
        model = candidate
        contract = loaded
        return loaded
    }
}

/// The v4 state graph uses upright PIL tensors. Keep the existing species
/// preprocessing unchanged; orient only this model's independent pixel buffer.
nonisolated enum V6PlantStateImage {
    static func letterbox(_ image: CGImage) throws -> CVPixelBuffer {
        let buffer = try V6ModelImage.letterbox(image)
        CVPixelBufferLockBaseAddress(buffer, [])
        defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
        guard let base = CVPixelBufferGetBaseAddress(buffer) else { throw V6PlantStateError.invalidOutput }
        let height = CVPixelBufferGetHeight(buffer), stride = CVPixelBufferGetBytesPerRow(buffer)
        for y in 0..<(height / 2) {
            try Task.checkCancellation()
            let top = base.advanced(by: y * stride), bottom = base.advanced(by: (height - 1 - y) * stride)
            let saved = Data(bytes: top, count: stride)
            top.copyMemory(from: bottom, byteCount: stride)
            saved.withUnsafeBytes { bytes in bottom.copyMemory(from: bytes.baseAddress!, byteCount: stride) }
        }
        return buffer
    }
}
