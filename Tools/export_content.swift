import Foundation

// Build from the repository root:
// xcrun swiftc PlantQuest/DomainModels.swift PlantQuest/ContentCatalog.swift \
//   PlantQuest/SampleContent.swift Tools/export_content.swift -o /tmp/export_content

private struct ExportCatalog: Encodable {
    let schemaVersion: Int
    let quests: [Quest]
    let plants: [PlantProfile]
}

@main
private enum ContentExporter {
    static func main() throws {
        guard let outputPath = CommandLine.arguments.dropFirst().first else {
            throw ExportError.missingOutputPath
        }

        let catalog = ExportCatalog(
            schemaVersion: LocalContentCatalog.supportedSchemaVersion,
            quests: SampleContent.allQuests,
            plants: SampleContent.plants
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [
            .prettyPrinted,
            .sortedKeys,
            .withoutEscapingSlashes
        ]
        let data = try encoder.encode(catalog)
        try data.write(
            to: URL(fileURLWithPath: outputPath),
            options: .atomic
        )
    }
}

private enum ExportError: Error {
    case missingOutputPath
}
