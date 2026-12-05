import SwiftUI
import AppKit

private let assetCache = NSCache<NSString, NSImage>()
func qaOptionalAsset(named name: String) -> NSImage? { qaAsset(name) }
func qaAsset(_ name: String) -> NSImage {
    if let image = assetCache.object(forKey: name as NSString) { return image }
    let folder = URL(fileURLWithPath: CommandLine.arguments[1]).appendingPathComponent("PlantQuest/Assets.xcassets/\(name).imageset")
    let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
    guard let file = files.first(where: { ["png", "svg"].contains($0.pathExtension) }), let image = NSImage(contentsOf: file) else {
        preconditionFailure("Missing planted asset: \(name)")
    }
    assetCache.setObject(image, forKey: name as NSString); return image
}

@main struct GardenVisibilityChecks {
    @MainActor static func main() throws {
        var count = 0
        func check(_ value: Bool, _ message: String) throws {
            guard value else { throw NSError(domain: "GardenVisibility", code: 1, userInfo: [NSLocalizedDescriptionKey: message]) }; count += 1
        }
        let size = CGSize(width: 393, height: 852)
        @MainActor func render(_ object: V6GardenObject, visible: Bool, reference: Bool = false) -> CGImage {
            let art = V6GardenArtworkGeometry.forObject(object)
            let point = V6GardenProjection.point(for: object, in: size)
            let image = ImageRenderer(content: ZStack(alignment: .topLeading) {
                GardenGrid(dug: object.occupiedCells, paved: [], showsGrid: true, size: size, usesPageFivePaths: false)
                if visible {
                    V6GardenObjectArtwork(object: object).frame(width: art.size.width, height: art.size.height)
                        .position(x: point.x + art.offset.width, y: point.y + art.offset.height)
                        .zIndex(reference ? 10_000 : qaDepth(object))
                }
            }.frame(width: size.width, height: size.height).background(Color(red: 0.65, green: 0.72, blue: 0.34)))
            return image.cgImage!
        }
        func pixels(_ image: CGImage) -> [UInt8] {
            var data = [UInt8](repeating: 0, count: image.width * image.height * 4)
            let color = CGColorSpaceCreateDeviceRGB()
            data.withUnsafeMutableBytes {
                let context = CGContext(data: $0.baseAddress, width: image.width, height: image.height,
                    bitsPerComponent: 8, bytesPerRow: image.width * 4, space: color, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
                context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
            }
            return data
        }
        // Compare visible artwork, not transparent canvas height: Page 7's
        // four mature trees all rise about 210–220 points above a 240-point plot.
        @MainActor func renderArtwork(_ object: V6GardenObject) -> CGImage {
            let art = V6GardenArtworkGeometry.forObject(object)
            return ImageRenderer(content: V6GardenObjectArtwork(object: object)
                .frame(width: art.size.width, height: art.size.height)
                .position(x: 100 + art.offset.width, y: 210 + art.offset.height)
                .frame(width: 200, height: 260)).cgImage!
        }
        func visibleBounds(_ image: CGImage) -> CGRect {
            let data = pixels(image)
            var left = image.width, top = image.height, right = 0, bottom = 0
            for y in 0..<image.height { for x in 0..<image.width where data[(y * image.width + x) * 4 + 3] > 32 {
                left = min(left, x); top = min(top, y); right = max(right, x + 1); bottom = max(bottom, y + 1)
            } }
            return CGRect(x: left, y: top, width: right - left, height: bottom - top)
        }
        let sampleCell = V6GardenCell(column: 0, row: 0)
        let ginkgoBounds = visibleBounds(renderArtwork(.init(kind: .ginkgo, anchor: sampleCell, growth: 100)))
        for kind in [V6GardenObjectKind.ginkgo, .cherry, .maple, .camphor] {
            let bounds = visibleBounds(renderArtwork(.init(kind: kind, anchor: sampleCell, growth: 100)))
            print("Mature \(kind.rawValue): visible height=\(bounds.height), ground delta=\(bounds.maxY - ginkgoBounds.maxY)")
            try check(abs(bounds.height / ginkgoBounds.height - 1) < 0.1,
                      "Page 7 mature \(kind.rawValue) must be within 10% of the unchanged ginkgo's visible height")
            try check(abs(bounds.maxY - ginkgoBounds.maxY) < 5,
                      "Page 7 mature \(kind.rawValue) roots must remain aligned to the occupied plot")
        }
        for (growth, width, bottom) in [(0, 31.0, 217.0), (15, 27.0, 216.0), (40, 41.0, 219.0), (80, 47.0, 220.0)] {
            let plant = V6GardenObject(kind: .dandelion, anchor: sampleCell, growth: growth)
            let bounds = visibleBounds(renderArtwork(plant))
            try check(plant.occupiedCells == [sampleCell], "dandelion growth \(growth) occupies one tile")
            try check(abs(bounds.width - width) < 2 && bounds.width <= 48,
                      "dandelion growth \(growth) must retain its one-tile Figma width, got \(bounds.width)")
            try check(abs(bounds.maxY - bottom) < 2,
                      "dandelion growth \(growth) must keep its Figma ground alignment, got \(bounds.maxY)")
        }
        let root = URL(fileURLWithPath: "/private/tmp/plantquest-garden-visible-\(UUID())")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let save = root.appendingPathComponent("formal.json")
        var state = V6ExperienceSnapshot.formal
        state.points = 100; state.inventory = [.ginkgo: 1]
        try JSONEncoder().encode(state).write(to: save)
        let store = V6ExperienceStore(saveURL: save)
        let anchor = V6GardenCell(column: 0, row: -1)
        for row in -1...1 { for column in 0...2 { try store.dig(.init(column: column, row: row)) } }
        try store.placeFromBag(.ginkgo, at: anchor)
        let planted = store.current.objects.first { $0.kind == .ginkgo }!
        try check(planted.anchor == anchor && store.current.inventory[.ginkgo, default: 0] == 0, "actual store places and consumes the seed in the upper lawn")
        let soil = pixels(render(planted, visible: false)), seed = render(planted, visible: true)
        let rep = NSBitmapImageRep(cgImage: seed)
        try rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "/private/tmp/plantquest-upper-ginkgo-visibility.png"))
        let changed = zip(soil, pixels(seed)).filter { abs(Int($0) - Int($1)) > 4 }.count
        let expected = zip(soil, pixels(render(planted, visible: true, reference: true))).filter { abs(Int($0) - Int($1)) > 4 }.count
        FileHandle.standardOutput.write(Data("Upper-lawn planted seed: anchor=\(anchor), depth=\(qaDepth(planted)), visible color components=\(changed), expected=\(expected)\n".utf8))
        try check(expected > 300 && Double(changed) >= Double(expected) * 0.95, "planted upper-lawn ginkgo is fully hidden by its soil")
        try check(V6ExperienceStore(saveURL: save).current.objects.contains { $0.id == planted.id }, "upper-lawn plant survives relaunch")
        for cell in V6GardenLayout.orderedCells {
            let object = V6GardenObject(kind: .stool, anchor: cell)
            try check(qaDepth(object) > 0, "every selectable object must be above ground and its touch surface: \(cell)")
        }
        for cell in [anchor, .init(column: 1, row: -3), .init(column: 7, row: 7)] {
            for growth in [0, 15, 40, 80] {
                let object = V6GardenObject(kind: .ginkgo, anchor: cell, growth: growth)
                let blank = pixels(render(object, visible: false)), picture = pixels(render(object, visible: true))
                try check(zip(blank, picture).filter { abs(Int($0) - Int($1)) > 4 }.count > 60, "every ginkgo stage renders above upper and lower lawn soil")
            }
        }
        print("PASS: \(count) actual placement, persistence, native soil/artwork rendering and depth checks; no simulator")
    }
}
