import Foundation

public struct DomainAmount<Tag: Sendable>: RawRepresentable, Codable, Hashable, Comparable, Sendable {
    public let rawValue: Int

    public init?(rawValue: Int) {
        guard rawValue >= 0 else { return nil }
        self.rawValue = rawValue
    }

    public init(validating rawValue: Int) throws {
        guard rawValue >= 0 else {
            throw ContractValueValidationError.negativeAmount(rawValue)
        }
        self.rawValue = rawValue
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        let rawValue = try container.decode(Int.self)
        guard rawValue >= 0 else {
            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "Domain amounts cannot be negative."
            )
        }
        self.rawValue = rawValue
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }

    public static func < (lhs: Self, rhs: Self) -> Bool {
        lhs.rawValue < rhs.rawValue
    }

    public static var zero: Self {
        Self(rawValue: 0)!
    }
}

public enum DomainAmountTag {
    public enum Experience: Sendable {}
    public enum Point: Sendable {}
}

public typealias ExperienceAmount = DomainAmount<DomainAmountTag.Experience>
public typealias PointAmount = DomainAmount<DomainAmountTag.Point>

public struct StudentLevel: RawRepresentable, Codable, Hashable, Comparable, Sendable {
    public let rawValue: Int

    public init?(rawValue: Int) {
        guard rawValue >= 1 else { return nil }
        self.rawValue = rawValue
    }

    public init(validating rawValue: Int) throws {
        guard rawValue >= 1 else {
            throw ContractValueValidationError.invalidLevel(rawValue)
        }
        self.rawValue = rawValue
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        let rawValue = try container.decode(Int.self)
        guard rawValue >= 1 else {
            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "Student levels start at one."
            )
        }
        self.rawValue = rawValue
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }

    public static func < (lhs: Self, rhs: Self) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
}

public struct ProgressFraction: RawRepresentable, Codable, Hashable, Comparable, Sendable {
    public let rawValue: Double

    public init?(rawValue: Double) {
        guard rawValue.isFinite, (0 ... 1).contains(rawValue) else { return nil }
        self.rawValue = rawValue
    }

    public init(validating rawValue: Double) throws {
        guard rawValue.isFinite, (0 ... 1).contains(rawValue) else {
            throw ContractValueValidationError.invalidProgress(rawValue)
        }
        self.rawValue = rawValue
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        let rawValue = try container.decode(Double.self)
        guard rawValue.isFinite, (0 ... 1).contains(rawValue) else {
            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "Progress fractions must be finite values from zero through one."
            )
        }
        self.rawValue = rawValue
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }

    public static func < (lhs: Self, rhs: Self) -> Bool {
        lhs.rawValue < rhs.rawValue
    }

    public static let zero = Self(rawValue: 0)!
    public static let complete = Self(rawValue: 1)!
}

public struct GardenPosition: Codable, Hashable, Sendable {
    public let x: Double
    public let y: Double

    public init(x: Double, y: Double) throws {
        guard x.isFinite, y.isFinite, (0 ... 1).contains(x), (0 ... 1).contains(y) else {
            throw ContractValueValidationError.invalidGardenPosition(x: x, y: y)
        }
        self.x = x
        self.y = y
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let x = try container.decode(Double.self, forKey: .x)
        let y = try container.decode(Double.self, forKey: .y)
        try self.init(x: x, y: y)
    }
}
