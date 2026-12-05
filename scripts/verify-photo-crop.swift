import Foundation
import CoreGraphics

@main enum PhotoCropChecks {
    static func main() {
        var checks = 0
        func check(_ value: Bool, _ message: String) { precondition(value, message); checks += 1 }
        let original = CGRect(x: 0.17, y: 0.15, width: 0.66, height: 0.7)
        let square = CGSize(width: 300, height: 300)
        let first = V6PhotoCropGeometry.rect(from: original, translation: .init(width: -40, height: 10), corner: 0, in: square)
        let overshoot = V6PhotoCropGeometry.rect(from: original, translation: .init(width: -70, height: 20), corner: 0, in: square)
        check(overshoot.minY > first.minY && overshoot.minX == 0, "horizontal overshoot must not freeze vertical resizing")
        let offsets: [CGFloat] = [-1000, -200, -20, 0, 20, 200, 1000]
        for size in [square, CGSize(width: 320, height: 180), CGSize(width: 240, height: 430)] {
            for corner in 0..<4 {
                for x in offsets { for y in offsets {
                    let next = V6PhotoCropGeometry.rect(from: original, translation: .init(width: x, height: y), corner: corner, in: size)
                    check(next.minX >= 0 && next.minY >= 0 && next.maxX <= 1.00000001 && next.maxY <= 1.00000001, "crop remains inside the photo")
                    check(next.width >= 0.24999999 && next.height >= 0.24999999, "corner never crosses the minimum size")
                    check(abs((corner.isMultiple(of: 2) ? next.maxX : next.minX) - (corner.isMultiple(of: 2) ? original.maxX : original.minX)) < 0.00000001,
                          "opposite horizontal edge stays anchored")
                    check(abs((corner < 2 ? next.maxY : next.minY) - (corner < 2 ? original.maxY : original.minY)) < 0.00000001,
                          "opposite vertical edge stays anchored")
                } }
            }
            for x in offsets { for y in offsets {
                let moved = V6PhotoCropGeometry.rect(from: original, translation: .init(width: x, height: y), corner: nil, in: size)
                check(moved.size == original.size && moved.minX >= 0 && moved.minY >= 0 && moved.maxX <= 1.00000001 && moved.maxY <= 1.00000001,
                      "moving preserves size and clamps both axes independently")
            } }
        }
        check(V6PhotoCropGeometry.rect(from: original, translation: .init(width: 10, height: 20), corner: 0, in: .zero) == original,
              "transient zero layout cannot corrupt the crop")
        let start = Date()
        var checksum = 0.0
        for sample in 0..<10000 {
            checksum += V6PhotoCropGeometry.rect(from: original, translation: .init(width: sample % 400 - 200, height: sample % 300 - 150),
                                                corner: sample % 4, in: square).width
        }
        check(checksum > 0, "continuous drag path stays valid")
        print("PASS: \(checks) photo crop checks; 10000 updates in \(Int(Date().timeIntervalSince(start) * 1000)) ms; no simulator")
    }
}
