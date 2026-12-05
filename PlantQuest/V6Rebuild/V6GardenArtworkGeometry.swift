import CoreGraphics
import SwiftUI
import UIKit

/// The picture's transparent canvas and the occupied ground are independent.
/// Page 6 uses 72.8×36.4 reference cells; Page 7 uses 80×40 cells.
/// Convert both to the garden's 48×24 cells without estimating sprite sizes.
struct V6GardenArtworkGeometry {
    let size: CGSize
    let offset: CGSize

    private init(rect: CGRect, groundCenter: CGPoint, scale: CGFloat) {
        size = CGSize(width: rect.width * scale, height: rect.height * scale)
        offset = CGSize(width: (rect.midX - groundCenter.x) * scale,
                        height: (rect.midY - groundCenter.y) * scale)
    }

    static func forObject(_ object: V6GardenObject, matchesPageFiveTrees: Bool = false) -> Self {
        if object.kind.isPlant, let artwork = object.sceneArtwork {
            let bounds: CGRect
            // Page 5 sprite canvas relative to the occupied-cell center.
            switch artwork {
            case "V6DemoCherrySmall": bounds = rect(-44, -81, 88, 99)
            case "V6DemoCherry": bounds = rect(-50, -92, 100, 110)
            case "V6DemoHydrangea": bounds = rect(-36, -45, 72, 63)
            case "V6DemoRose": bounds = rect(-36, -46, 72, 64)
            case "V6FriendSeedling": bounds = rect(-16, -5, 36, 34)
            default:
                var standard = object; standard.sceneArtwork = nil
                return forObject(standard, matchesPageFiveTrees: matchesPageFiveTrees)
            }
            return Self(rect: bounds, groundCenter: .zero, scale: 1)
        }
        if let garden = object.kind.definition?.garden,
           let stage = garden.stage(for: object.growth) {
            let values = stage.rect
            let treeScale = matchesPageFiveTrees && object.growth >= 80 ? garden.demoMatureScale : 1
            return Self(rect: rect(values[0], values[1], values[2], values[3]),
                        groundCenter: CGPoint(x: garden.groundCenter[0], y: garden.groundCenter[1]),
                        scale: 48 / garden.referenceCellWidth * treeScale)
        }

        if let item = object.kind.merchantFurniture {
            let values = object.facesRight ? item.rightRect : item.leftRect
            let footprint = object.footprint
            return Self(rect: rect(values[0], values[1], values[2], values[3]),
                        groundCenter: CGPoint(x: Double(footprint.columns + footprint.rows) * 18.2,
                                              y: Double(footprint.columns + footprint.rows) * 9.1), scale: 48 / 72.8)
        }
        let bounds: CGRect
        switch object.kind {
        // Latest Page 6: each canvas is relative to its occupied grid's top-left.
        // Preserve the designer's transparent margins and ground alignment.
        case .birdStation: bounds = rect(-5.2, -66.4, 170, 177.5) // 818:32 / 918:24
        case .bench: bounds = rect(31.91185, -56.17969, 153.84024, 153.84024) // 570:2
        case .flowerbox: bounds = rect(9.89996, -60.55, 183.13947, 183.13947) // 570:3
        case .lamp: bounds = rect(-11.86668, -104.26669, 169.29, 169.29) // 570:4
        case .stool: bounds = rect(-4.1, -31.8, 80.5, 68) // 566:3
        case .observationDesk: bounds = rect(25.95007, -41.40001, 166.5, 150.75) // 566:2
        case .birdBath: bounds = rect(-13.77995, -96.21859, 172.33543, 172.33543) // 570:5
        case .toolRack: bounds = rect(57.2, -40.4, 104.25, 130.5) // 571:5
        case .sign: bounds = rect(13.4, -43.3, 52.78, 76.44) // 571:6
        case .trellis: bounds = rect(27.45007, -78.14996, 163.8, 159.978) // 571:7
        case .fountain: bounds = rect(0, -119.2, 249.6, 264.8) // 571:8
        case .swing: bounds = rect(36.6, -103.2, 237, 249) // 918:22
        case .well: bounds = rect(-6.3, -147.14996, 230.6304, 248.47682) // 571:12
        default: bounds = rect(0, 0, 72.8, 72.8)
        }
        let footprint = object.kind.footprint
        return Self(rect: bounds,
                    groundCenter: CGPoint(x: CGFloat(footprint.columns + footprint.rows) * 18.2,
                                          y: CGFloat(footprint.columns + footprint.rows) * 9.1),
                    scale: 48 / 72.8)
    }

    private static func rect(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat) -> CGRect {
        CGRect(x: x, y: y, width: width, height: height)
    }
}

/// Transparent sprite margins must not intercept taps on neighbouring objects.
struct V6GardenArtworkHitShape: Shape {
    private let outline: Path
    private let mirrored: Bool
    private let imageAspect: CGFloat
    private let bottomAligned: Bool
    private let fillsFrame: Bool
    private let relaxed: Bool

    @MainActor init(asset: String, mirrored: Bool = false, bottomAligned: Bool = false, fillsFrame: Bool = false,
                    relaxed: Bool = false) {
        outline = V6GardenArtworkHitMasks.outline(for: asset)
        self.mirrored = mirrored
        let size = UIImage(named: asset)?.size ?? CGSize(width: 1, height: 1)
        imageAspect = size.width / max(1, size.height)
        self.bottomAligned = bottomAligned
        self.fillsFrame = fillsFrame
        self.relaxed = relaxed
    }

    func path(in rect: CGRect) -> Path {
        let width = fillsFrame ? max(rect.width, rect.height * imageAspect) : min(rect.width, rect.height * imageAspect)
        let height = width / imageAspect
        let picture = CGRect(x: rect.midX - width / 2, y: bottomAligned ? rect.maxY - height : rect.midY - height / 2,
                             width: width, height: height)
        let transform = CGAffineTransform(a: mirrored ? -picture.width : picture.width, b: 0,
                                          c: 0, d: picture.height,
                                          tx: mirrored ? picture.maxX : picture.minX, ty: picture.minY)
        let visible = outline.applying(transform)
        guard relaxed else { return visible }
        let bounds = visible.isEmpty ? picture : visible.boundingRect
        let target = bounds.insetBy(dx: -max(6, (44 - bounds.width) / 2),
                                    dy: -max(6, (44 - bounds.height) / 2))
        return Path(roundedRect: target, cornerRadius: 8)
    }
}

@MainActor
private enum V6GardenArtworkHitMasks {
    private static var cache: [String: Path] = [:]

    static func outline(for asset: String) -> Path {
        if let cached = cache[asset] { return cached }
        guard let image = UIImage(named: asset)?.cgImage else { return Path() }
        // A small cached mask keeps hit testing cheap while retaining holes and margins.
        let width = 96
        let height = max(1, Int((Double(image.height) / Double(image.width) * Double(width)).rounded()))
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let didDraw = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(data: buffer.baseAddress, width: width, height: height,
                                          bitsPerComponent: 8, bytesPerRow: width * 4,
                                          space: CGColorSpaceCreateDeviceRGB(),
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard didDraw else { return Path() }
        var path = Path()
        for row in 0..<height {
            var column = 0
            while column < width {
                guard pixels[(row * width + column) * 4 + 3] > 32 else { column += 1; continue }
                let start = column
                while column < width, pixels[(row * width + column) * 4 + 3] > 32 { column += 1 }
                path.addRect(CGRect(x: CGFloat(start) / CGFloat(width), y: CGFloat(row) / CGFloat(height),
                                    width: CGFloat(column - start) / CGFloat(width), height: 1 / CGFloat(height)))
            }
        }
        cache[asset] = path
        return path
    }
}
