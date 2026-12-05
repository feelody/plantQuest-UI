import SwiftUI
import AppKit

private let assetCache = NSCache<NSString, NSImage>()
func qaAsset(_ name: String) -> NSImage {
    if let image = assetCache.object(forKey: name as NSString) { return image }
    let directory = URL(fileURLWithPath: CommandLine.arguments[1])
        .appendingPathComponent("PlantQuest/Assets.xcassets/\(name).imageset")
    let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
    guard let file = files.first(where: { ["svg", "png"].contains($0.pathExtension) }),
          let image = NSImage(contentsOf: file) else { preconditionFailure("Missing asset: \(name)") }
    assetCache.setObject(image, forKey: name as NSString)
    return image
}

@main enum GardenGridChecks {
    @MainActor static func main() throws {
        var checks = 0
        func check(_ value: Bool, _ message: String) { precondition(value, message); checks += 1 }
        let size = CGSize(width: 393, height: 852)
        let cells = V6ExperienceSnapshot.validCells
        check(cells.count == 185 && V6GardenLayout.origin == CGPoint(x: 184, y: 322), "approved v7 layout")
        check(cells.contains(.init(column: -5, row: -1)), "mailbox-side island is playable")
        check(!cells.contains(.init(column: -5, row: 0)), "flowerbed below island stays protected")
        for cell in V6GardenLayout.orderedCells {
            let p = V6GardenProjection.point(for: cell, in: size)
            check(V6GardenProjection.cell(at: p, in: size) == cell, "all cells including negative rows retain touch mapping")
            let next = V6GardenProjection.point(for: .init(column: cell.column + 1, row: cell.row), in: size)
            check(next.x - p.x == 24 && next.y - p.y == 12, "all cells use identical isometric spacing")
        }
        let root = URL(fileURLWithPath: "/private/tmp/plantquest-grid-check-\(UUID())")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let save = root.appendingPathComponent("garden.json")
        var state = V6ExperienceSnapshot.formal
        state.points = 100; state.inventory = [.ginkgo: 1, .stool: 1]
        try JSONEncoder().encode(state).write(to: save)
        let store = V6ExperienceStore(saveURL: save)
        for row in 10...12 { for column in 10...12 { try store.dig(.init(column: column, row: row)) } }
        try store.placeFromBag(.ginkgo, at: .init(column: 10, row: 10))
        try store.placeFromBag(.stool, at: .init(column: -5, row: -1))
        check(store.current.objects.count == 2, "new area accepts a full 3x3 plant and furniture")
        let reloaded = V6ExperienceStore(saveURL: save)
        check(reloaded.current.objects == store.current.objects, "expanded-area placements survive relaunch")
        check(!V6ExperienceSnapshot.isValid(.init(column: 99, row: 99)), "outside lawn stays unavailable")

        var legacy = V6ExperienceSnapshot.formal
        legacy.layoutVersion = 2; legacy.points = 77; legacy.experience = 123
        var tree = V6GardenObject(kind: .ginkgo, anchor: .init(column: 13, row: 10), growth: 63)
        tree.lastCareAt = Date(timeIntervalSince1970: 1_790_000_000)
        legacy.objects = [tree, .init(kind: .stool, anchor: .init(column: 0, row: 0))]
        legacy.dugCells = tree.occupiedCells
        let unmigrated = legacy
        try JSONEncoder().encode(unmigrated).write(to: URL(fileURLWithPath: "/private/tmp/plantquest-grid-before-migration.json"), options: .atomic)
        check(V6GardenLayout.migrate(&legacy), "legacy snapshot migrates exactly once")
        check(legacy.layoutVersion == 3 && legacy.objects.count == 2 && legacy.points == 77 && legacy.totalExperience == 123,
              "migration preserves plant identities and balances")
        check(legacy.objects[0].id == tree.id && legacy.objects[0].growth == 63 && legacy.objects[0].lastCareAt == tree.lastCareAt,
              "relocation preserves growth and care")
        check(legacy.objects.allSatisfy { $0.occupiedCells.isSubset(of: cells) } && legacy.objects[0].occupiedCells.isSubset(of: legacy.dugCells),
              "relocated plant has safe soil and furniture stays off rocks")
        check(legacy.objects[1].anchor == unmigrated.objects[1].anchor, "already-valid placements stay put")
        let migrated = try JSONEncoder().encode(legacy)
        let migrationCopy = try JSONDecoder().decode(V6ExperienceSnapshot.self, from: migrated)
        check(!V6GardenLayout.migrate(&legacy) && legacy.objects[0].anchor == migrationCopy.objects[0].anchor,
              "reopening never relocates twice")
        let legacyFile = root.appendingPathComponent("legacy.json")
        try JSONEncoder().encode(unmigrated).write(to: legacyFile)
        let legacyStore = V6ExperienceStore(saveURL: legacyFile)
        check(legacyStore.current.layoutVersion == 3 && legacyStore.current.objects[0].anchor == legacy.objects[0].anchor,
              "load path performs the same migration")
        let fixture = root.appendingPathComponent("migration.json")
        try JSONEncoder().encode(legacy).write(to: fixture)
        let evidence = URL(fileURLWithPath: "/private/tmp/plantquest-grid-migration.json")
        try Data(contentsOf: fixture).write(to: evidence, options: .atomic)
        var full = V6ExperienceSnapshot.formal
        full.layoutVersion = 2
        full.objects = V6GardenLayout.orderedCells.map { .init(kind: .stool, anchor: $0) }
        full.objects.append(tree)
        V6GardenLayout.migrate(&full)
        check(full.objects.count == 185 && full.retrievedPlants?.contains(where: { $0.id == tree.id && $0.growth == 63 }) == true
              && full.inventory[.ginkgo] == 1, "full garden safely returns the displaced plant to the bag")

        let dug = Set((7...9).flatMap { row in (7...9).map { V6GardenCell(column: $0, row: row) } })
        let seed = V6ContentCatalog.shared.plant("maple")!.garden!.stages[0].rect
        let scene = ZStack(alignment: .topLeading) {
            Image(nsImage: qaAsset("V6GardenBackground")).resizable().scaledToFill()
                .frame(width: size.width, height: size.height).clipped()
            GardenGrid(dug: dug, paved: [], showsGrid: true, size: size, usesPageFivePaths: false)
            Image(nsImage: qaAsset("GardenPlantMapleSeed")).resizable()
                .frame(width: seed[2] * 0.6, height: seed[3] * 0.6)
                .position(x: V6GardenLayout.origin.x + (seed[0] + seed[2] / 2 - 196) * 0.6,
                          y: 514 + (seed[1] + seed[3] / 2 - 375) * 0.6)
        }.frame(width: size.width, height: size.height)
        let renderer = ImageRenderer(content: scene); renderer.scale = 3
        guard let image = renderer.cgImage else { preconditionFailure("Native grid render failed") }
        let output = URL(fileURLWithPath: "/private/tmp/plantquest-garden-grid-approved.png")
        try NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])!.write(to: output)
        print("PASS: \(checks) garden bounds/placement/projection checks; preview: \(output.path)")
    }
}
