import Foundation
import CoreVideo

@main enum SmartCropChecks {
    static func main() {
        var checks = 0
        func check(_ condition: Bool, _ message: String) {
            precondition(condition, message)
            checks += 1
        }
        func mask(_ regions: [(UInt8, Range<Int>, Range<Int>)]) -> CVPixelBuffer {
            var buffer: CVPixelBuffer?
            precondition(CVPixelBufferCreate(nil, 100, 100, kCVPixelFormatType_OneComponent8, nil, &buffer) == kCVReturnSuccess)
            let result = buffer!
            CVPixelBufferLockBaseAddress(result, [])
            let pixels = CVPixelBufferGetBaseAddress(result)!.assumingMemoryBound(to: UInt8.self)
            let stride = CVPixelBufferGetBytesPerRow(result)
            pixels.initialize(repeating: 0, count: 100 * stride)
            for (label, rows, columns) in regions {
                for y in rows { for x in columns { pixels[y * stride + x] = label } }
            }
            CVPixelBufferUnlockBaseAddress(result, [])
            return result
        }
        let clear = V6SmartPhotoCrop.analysis(mask: mask([(1, 20..<80, 30..<70)]), salientRegions: [])
        let rectangle = clear.suggestedCrop!
        check(rectangle.minX < 0.30 && rectangle.maxX > 0.70 && rectangle.minY < 0.20 && rectangle.maxY > 0.80,
              "the initial selection preserves the subject with a small margin")
        check(rectangle.width < 0.50 && rectangle.height < 0.70, "padding must not expand to the full photograph")
        let noisy = V6SmartPhotoCrop.analysis(mask: mask([
            (1, 20..<80, 30..<70), (1, 0..<1, 0..<1), (1, 99..<100, 99..<100)
        ]), salientRegions: [])
        check(noisy.suggestedCrop == rectangle, "isolated foreground specks must not drag the box to the image edges")
        let multiple = V6SmartPhotoCrop.analysis(mask: mask([
            (1, 30..<70, 10..<35), (2, 30..<70, 65..<90)
        ]), salientRegions: [])
        check(multiple.suggestedCrop == nil, "equally prominent plants require a user choice")
        check(multiple.crop(at: CGPoint(x: 0.2, y: 0.5))!.midX < 0.5, "tapping the left subject selects its instance")
        check(multiple.crop(at: CGPoint(x: 0.8, y: 0.5))!.midX > 0.5, "tapping the right subject selects its instance")
        check(multiple.crop(at: CGPoint(x: 0.5, y: 0.05)) == nil, "a background tap must not select an arbitrary plant")
        let top = V6SmartPhotoCrop.analysis(mask: mask([(1, 2..<20, 30..<60)]), salientRegions: [])
        check(top.suggestedCrop!.midY < 0.25, "mask coordinates use the same top-left origin as the crop editor")
        let edge = V6SmartPhotoCrop.analysis(mask: mask([(1, 70..<100, 88..<100)]), salientRegions: [])
        check(edge.suggestedCrop!.maxX == 1 && edge.suggestedCrop!.maxY == 1, "edge subjects stay inside the image")
        let region = CGRect(x: 0.30, y: 0.20, width: 0.25, height: 0.40)
        let fallback = V6SmartPhotoCrop.analysis(mask: nil, salientRegions: [region])
        check(fallback.suggestedCrop!.contains(region), "saliency fallback retains context when segmentation fails")
        check(fallback.crop(at: CGPoint(x: 0.4, y: 0.4)) != nil, "fallback regions remain selectable")
        check(V6SmartPhotoCrop.analysis(mask: nil, salientRegions: []).suggestedCrop == nil, "no evidence leaves manual selection available")
        let background = V6SmartPhotoCrop.analysis(mask: mask([(1, 0..<100, 0..<100)]), salientRegions: [])
        check(background.suggestedCrop == nil, "full-background masks must not be presented as a confident subject")
        for x in stride(from: 0.0, through: 0.9, by: 0.1) {
            for y in stride(from: 0.0, through: 0.9, by: 0.1) {
                let crop = V6SmartPhotoCrop.Analysis.padded(CGRect(x: x, y: y, width: 0.1, height: 0.1))
                check(crop.minX >= 0 && crop.minY >= 0 && crop.maxX <= 1.000001 && crop.maxY <= 1.000001,
                      "all padded crops remain in bounds")
                check(crop.width >= 0.25 && crop.height >= 0.25, "automatic crops respect the manual minimum size")
            }
        }
        print("PASS: \(checks) smart crop selection, speck removal, tap targeting and fallback checks")
    }
}
