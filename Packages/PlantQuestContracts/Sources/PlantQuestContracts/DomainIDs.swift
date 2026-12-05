import Foundation

public struct UUIDDomainID<Tag: Sendable>: RawRepresentable, Codable, Hashable, Comparable, Sendable,
    CustomStringConvertible
{
    public let rawValue: UUID

    public init(rawValue: UUID) {
        self.rawValue = rawValue
    }

    public init(_ rawValue: UUID = UUID()) {
        self.rawValue = rawValue
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        rawValue = try container.decode(UUID.self)
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }

    public static func < (lhs: Self, rhs: Self) -> Bool {
        lhs.rawValue.uuidString < rhs.rawValue.uuidString
    }

    public var description: String {
        rawValue.uuidString.lowercased()
    }
}

public struct StringDomainID<Tag: Sendable>: RawRepresentable, Codable, Hashable, Comparable, Sendable,
    CustomStringConvertible
{
    public let rawValue: String

    public init?(rawValue: String) {
        guard Self.isValid(rawValue) else { return nil }
        self.rawValue = rawValue
    }

    public init(validating rawValue: String) throws {
        guard Self.isValid(rawValue) else {
            throw ContractValueValidationError.invalidIdentifier
        }
        self.rawValue = rawValue
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        let rawValue = try container.decode(String.self)
        guard Self.isValid(rawValue) else {
            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "Domain identifiers must be non-empty and cannot contain surrounding whitespace."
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

    public var description: String {
        rawValue
    }

    private static func isValid(_ rawValue: String) -> Bool {
        !rawValue.isEmpty
            && rawValue == rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

public enum DomainIDTag {
    public enum Student: Sendable {}
    public enum Plant: Sendable {}
    public enum KnowledgeUnit: Sendable {}
    public enum Badge: Sendable {}
    public enum GardenPlot: Sendable {}
    public enum GardenPlantInstance: Sendable {}
    public enum GardenDecoration: Sendable {}
    public enum Event: Sendable {}
    public enum Command: Sendable {}
    public enum PointReservation: Sendable {}
    public enum PointTransaction: Sendable {}
    public enum ExperienceTransaction: Sendable {}
    public enum MasteryEvidence: Sendable {}
    public enum MemoryTreeEntry: Sendable {}
}

public typealias StudentID = UUIDDomainID<DomainIDTag.Student>
public typealias PlantID = StringDomainID<DomainIDTag.Plant>
public typealias KnowledgeUnitID = StringDomainID<DomainIDTag.KnowledgeUnit>
public typealias BadgeID = StringDomainID<DomainIDTag.Badge>
public typealias GardenPlotID = UUIDDomainID<DomainIDTag.GardenPlot>
public typealias GardenPlantInstanceID = UUIDDomainID<DomainIDTag.GardenPlantInstance>
public typealias GardenDecorationID = StringDomainID<DomainIDTag.GardenDecoration>
public typealias DomainEventID = UUIDDomainID<DomainIDTag.Event>
public typealias CommandID = UUIDDomainID<DomainIDTag.Command>
public typealias PointReservationID = UUIDDomainID<DomainIDTag.PointReservation>
public typealias PointTransactionID = UUIDDomainID<DomainIDTag.PointTransaction>
public typealias ExperienceTransactionID = UUIDDomainID<DomainIDTag.ExperienceTransaction>
public typealias MasteryEvidenceID = UUIDDomainID<DomainIDTag.MasteryEvidence>
public typealias MemoryTreeEntryID = UUIDDomainID<DomainIDTag.MemoryTreeEntry>
