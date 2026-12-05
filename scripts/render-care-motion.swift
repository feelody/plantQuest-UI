import AppKit
import SwiftUI

private let assets = NSCache<NSString, NSImage>()
func qaAsset(_ name: String) -> NSImage {
    if let cached = assets.object(forKey: name as NSString) { return cached }
    let base = URL(fileURLWithPath: CommandLine.arguments[1]).appendingPathComponent("PlantQuest/Assets.xcassets/\(name).imageset")
    let files = (try? FileManager.default.contentsOfDirectory(at: base, includingPropertiesForKeys: nil)) ?? []
    guard let path = files.first(where: { ["png", "svg"].contains($0.pathExtension) }),
          let image = NSImage(contentsOf: path) else { preconditionFailure("Missing asset \(name)") }
    assets.setObject(image, forKey: name as NSString)
    return image
}

@main enum RenderCare {
    @MainActor static func main() throws {
        let out = URL(fileURLWithPath: CommandLine.arguments[2])
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        for kind in V6CareKind.allCases {
            let times = kind == .water ? [0,80,200,360,480,600] : [0,70,160,280,400,500]
            let grid = VStack(spacing: 18) {
                ForEach(0..<2) { row in
                    HStack(spacing: 18) {
                        ForEach(0..<3) { col in
                            let time = times[row * 3 + col]
                            VStack(alignment: .leading, spacing: 8) {
                                Text("\(kind.rawValue) · \(time) ms").font(.headline).foregroundStyle(.black)
                                    .frame(width: 440, height: 24, alignment: .leading)
                                scene(kind, milliseconds: time)
                            }
                        }
                    }
                }
            }.padding(20).background(Color.white)
            try save(grid, to: out.appendingPathComponent("\(kind.rawValue)-six-frames.png"))
            for time in times {
                try save(scene(kind, milliseconds: time), to: out.appendingPathComponent("\(kind.rawValue)-\(time).png"))
            }
            try save(scene(kind, milliseconds: 60, reduced: true), to: out.appendingPathComponent("\(kind.rawValue)-reduced.png"))
            print(out.appendingPathComponent("\(kind.rawValue)-six-frames.png").path)
        }
    }

    @MainActor private static func scene(_ kind: V6CareKind, milliseconds: Int, reduced: Bool = false) -> some View {
        let size = CGSize(width: 440, height: 268)
        let root = CGPoint(x: 276, y: 197)
        let plant = V6GardenObject(id: UUID(), root: root)
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let time = Double(milliseconds) / 1000
        let playbacks = [V6CarePlayback(plantID: plant.id, kind: kind, startedAt: start,
                                       reduceMotion: reduced, artworkObject: plant)]
        let sample = V6CareMotion.frame(kind, at: time, reduceMotion: reduced)
        return ZStack(alignment: .topLeading) {
            Image(nsImage: source("BackgroundSource.png")).resizable()
                .frame(width: 440, height: 898.3).offset(y: -265)
                .frame(width: 440, height: 268, alignment: .topLeading).clipped()
            Path { path in
                for row in -2...2 { for col in -2...2 {
                    let x = CGFloat(224 + 36 * col - 36 * row), y = CGFloat(166 + 18 * col + 18 * row)
                    path.move(to: CGPoint(x:x, y:y-18)); path.addLine(to: CGPoint(x:x+36, y:y))
                    path.addLine(to: CGPoint(x:x, y:y+18)); path.addLine(to: CGPoint(x:x-36, y:y)); path.closeSubpath()
                } }
            }.stroke(.white.opacity(0.28), lineWidth: 0.75)
            Image(nsImage: source("SoilSource.png")).resizable()
                .frame(width: 240.435, height: 127.98).offset(x: 150 - 12.2, y: 143 - 9.99)
            V6CareEffectsFrame(playbacks: playbacks, objects: [plant], size: size,
                               date: start.addingTimeInterval(time), plane: .underPlant)
            Image(nsImage: qaAsset("GardenPlantGinkgoSapling")).resizable()
                .frame(width: 309, height: 359.5)
                .offset(x: -94.2, y: -164.5)
                .frame(width: 109, height: 116, alignment: .topLeading).clipped()
                .position(x: 276, y: 139)
                .rotationEffect(.radians(sample.plantRotation), anchor: UnitPoint(x: root.x / 440, y: root.y / 268))
            V6CareEffectsFrame(playbacks: playbacks, objects: [plant], size: size,
                               date: start.addingTimeInterval(time), plane: .abovePlant)
        }.frame(width: size.width, height: size.height).clipped()
    }
    private static func source(_ name: String) -> NSImage {
        let path = URL(fileURLWithPath: CommandLine.arguments[1]).appendingPathComponent("DesignAssets/CareMotion/sources/\(name)")
        return NSImage(contentsOf: path)!
    }
    @MainActor private static func save<Content: View>(_ view: Content, to url: URL) throws {
        let renderer = ImageRenderer(content: view); renderer.scale = 1
        guard let image = renderer.cgImage else { preconditionFailure("render failed") }
        let bitmap = NSBitmapImageRep(cgImage: image)
        try bitmap.representation(using: .png, properties: [:])!.write(to: url)
    }
}
