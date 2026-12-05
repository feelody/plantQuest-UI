// Offscreen QA entry used by the local preview harness; it renders the actual
// V6DigEffectsFrame and GardenGrid, not a second implementation of the motion.
import SwiftUI
import AppKit

private let assetCache = NSCache<NSString, NSImage>()
func qaAsset(_ name: String) -> NSImage {
    if let cached = assetCache.object(forKey:name as NSString) { return cached }
    let base = URL(fileURLWithPath: CommandLine.arguments[1]).appendingPathComponent("PlantQuest/Assets.xcassets/\(name).imageset")
    let files = (try? FileManager.default.contentsOfDirectory(at: base,includingPropertiesForKeys:nil)) ?? []
    guard let url = files.first(where: { ["png","svg"].contains($0.pathExtension) }),
          let image = NSImage(contentsOf: url) else { preconditionFailure("Missing preview asset: \(name)") }
    assetCache.setObject(image, forKey:name as NSString); return image
}

@main enum RenderDigging {
    @MainActor static func main() throws {
        let out = URL(fileURLWithPath: "/private/tmp/plantquest-dig-preview")
        try FileManager.default.createDirectory(at: out,withIntermediateDirectories:true)
        let viewport = CGSize(width:393,height:852)
        let cell = V6GardenCell(column:2,row:0)
        let center = V6GardenProjection.point(for:cell,in:viewport)
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let milliseconds = [0,40,100,160,220,280]
        let contact = VStack(spacing:16) {
            ForEach(0..<2) { row in
                HStack(spacing:16) {
                    ForEach(0..<3) { column in
                        let ms = milliseconds[row*3+column]
                        VStack(alignment:.leading,spacing:6) {
                            Text("\(ms) ms").font(.headline).foregroundStyle(.black)
                            patch(ms:ms,reduced:false,viewport:viewport,cell:cell,center:center,start:start)
                                .scaleEffect(3,anchor:.topLeading)
                                .frame(width:440,height:268,alignment:.topLeading).clipped()
                        }
                    }
                }
            }
        }.padding(16).background(Color.white)
        try save(contact,to:out.appendingPathComponent("six-frames.png"),scale:1)
        for ms in milliseconds {
            let content=patch(ms:ms,reduced:false,viewport:viewport,cell:cell,center:center,start:start)
            try save(content,to:out.appendingPathComponent("frame-\(ms).png"),scale:3)
        }
        print(out.appendingPathComponent("six-frames.png").path)
    }

    @MainActor private static func patch(ms:Int,reduced:Bool,viewport:CGSize,cell:V6GardenCell,center:CGPoint,start:Date)->some View {
        let playbacks=[V6DigPlayback(cell:cell,startedAt:start,reduceMotion:reduced)]
        return ZStack(alignment:.topLeading) {
            Image(nsImage:qaAsset("V6GardenBackground")).resizable().scaledToFill()
                .frame(width:viewport.width,height:viewport.height).clipped()
            GardenGrid(hiddenSoil:[cell],dug:[cell],paved:[],showsGrid:true,size:viewport,usesPageFivePaths:false)
            V6DigEffectsFrame(playbacks:playbacks,dug:[cell],size:viewport,date:start.addingTimeInterval(Double(ms)/1000))
        }
        .frame(width:viewport.width,height:viewport.height)
        .offset(x:73.333333333-center.x,y:53-center.y)
        .frame(width:146.666666667,height:89.333333333,alignment:.topLeading).clipped()
    }

    @MainActor private static func save<Content:View>(_ content:Content,to url:URL,scale:Double)throws {
        let renderer=ImageRenderer(content:content); renderer.scale=scale
        guard let image=renderer.cgImage else { preconditionFailure("Offscreen render failed") }
        let rep=NSBitmapImageRep(cgImage:image)
        try rep.representation(using:.png,properties:[:])!.write(to:url)
    }
}
