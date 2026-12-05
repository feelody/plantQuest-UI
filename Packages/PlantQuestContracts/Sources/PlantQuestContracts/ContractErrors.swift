import Foundation

public enum ContractValueValidationError: Error, Equatable, Sendable {
    case invalidIdentifier
    case negativeAmount(Int)
    case zeroPointSpend
    case invalidLevel(Int)
    case invalidProgress(Double)
    case invalidGardenPosition(x: Double, y: Double)
    case invalidIndependenceKey
}

public enum ContractFailureCode: String, Codable, Hashable, Sendable {
    case invalidRequest
    case notFound
    case conflict
    case unauthorized
    case unavailable
    case unsupportedSchemaVersion
}

/// A stable cross-module failure for transport, persistence, and authorization errors.
/// Expected business rejections are represented by the typed command outcomes instead.
public struct ContractFailure: Error, Codable, Hashable, Sendable {
    public let code: ContractFailureCode
    public let diagnostic: String?
    public let isRetryable: Bool

    public init(
        code: ContractFailureCode,
        diagnostic: String? = nil,
        isRetryable: Bool = false
    ) {
        self.code = code
        self.diagnostic = diagnostic
        self.isRetryable = isRetryable
    }
}
