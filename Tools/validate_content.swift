import Foundation

@main
private enum ContentValidator {
    static func main() throws {
        guard let inputPath = CommandLine.arguments.dropFirst().first else {
            throw ValidationToolError.missingInputPath
        }

        let data = try Data(
            contentsOf: URL(fileURLWithPath: inputPath)
        )
        let catalog = try LocalContentCatalog.decode(data)
        print(
            "Validated schema \(catalog.schemaVersion): "
                + "\(catalog.quests.count) quests, "
                + "\(catalog.plants.count) plants, "
                + "\(catalog.quests.flatMap(\.evidence).count) evidence items"
        )
    }
}

private enum ValidationToolError: Error {
    case missingInputPath
}
