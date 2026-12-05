import AppKit
import SwiftUI

func qaAsset(_ name: String) -> NSImage {
    let base = URL(fileURLWithPath: CommandLine.arguments[2]).appendingPathComponent("PlantQuest/Assets.xcassets/\(name).imageset")
    let files = (try? FileManager.default.contentsOfDirectory(at: base, includingPropertiesForKeys: nil)) ?? []
    guard let url = files.first(where: { ["png", "svg"].contains($0.pathExtension) }),
          let image = NSImage(contentsOf: url) else { fatalError("Missing \(name)") }
    return image
}

@main struct RenderCompanion {
    @MainActor static func main() throws {
        let out = URL(fileURLWithPath: CommandLine.arguments[1])
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        for crown in V6CompanionCrown.allCases {
            for (name, pose) in [("standing", V6CompanionArtwork.Pose.standing), ("camera", .camera), ("doorway", .doorway)] {
                let art = V6CompanionArtwork(crown: crown, pose: pose)
                    .frame(width: 180, height: 220).background(Color(red: 1, green: 249/255, blue: 237/255))
                try save(art, to: out.appendingPathComponent("\(crown.rawValue)-\(name).png"))
            }
        }
        for (name, size) in [("phone", CGSize(width: 393,height: 852)), ("short", .init(width: 375,height: 667)), ("wide", .init(width: 768,height: 1024))] {
            for crown in [V6CompanionCrown.sprout, .ginkgo, .camphor, .flower] {
                let store = V6ExperienceStore(); store.companionCrown = crown
                try save(V6GardenBackdrop().frame(width: size.width,height: size.height).environmentObject(store),
                         to: out.appendingPathComponent("garden-\(name)-\(crown.rawValue).png"))
            }
        }
        for (name, kind) in [("guidance", V6CompanionMessage.Kind.guidance), ("knowledge", .knowledge), ("affection", .affection)] {
            try save(V6CompanionSpeechBubble(message: .init(kind: kind, body: kind == .affection ? "不要再戳啦！\n我的小叶子都要打结了～" : V6CompanionInteraction.facts[0]))
                .frame(width: 248).padding(16).background(V6ProfileStyle.paper), to: out.appendingPathComponent("bubble-\(name).png"))
        }
        print("Rendered 25 crowns × 3 poses, 12 background crops and three bubbles using native SwiftUI")
    }
    @MainActor static func save<V: View>(_ view: V, to url: URL) throws {
        let renderer = ImageRenderer(content: view); renderer.scale = 2
        guard let cg = renderer.cgImage else { fatalError("Render failed: \(url)") }
        let bitmap = NSBitmapImageRep(cgImage: cg)
        guard let data = bitmap.representation(using: .png, properties: [:]) else { fatalError("PNG failed") }
        try data.write(to: url)
    }
}
