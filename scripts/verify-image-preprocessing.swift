import Foundation
import CoreGraphics
import CoreVideo
import ImageIO
import Darwin
import CoreML

private struct Failure: Error { let message: String }
@main struct VerifyImagePreprocessing {
    static func fixture(width: Int, height: Int, style: String = "sharp") -> CGImage {
        var bytes = [UInt8](repeating: 255, count: width * height * 4)
        for y in 0..<height { for x in 0..<width {
            let offset = (y * width + x) * 4
            let color: [UInt8]
            if style == "quadrants" {
                color = [[220,30,30], [30,220,30], [30,30,220], [220,220,30]][(y < height / 2 ? 0 : 2) + (x < width / 2 ? 0 : 1)]
            } else {
                let value: UInt8
                switch style {
                case "dark": value = 10
                case "bright": value = 250
                case "blurred": value = UInt8(128 + 40 * sin(Double(x) / Double(width) * 2 * .pi))
                default: value = ((x / max(1,width/32) + y / max(1,height/32)) % 2 == 0) ? 60 : 190
                }
                color = [value,value,value]
            }
            for channel in 0..<3 { bytes[offset + channel] = color[channel] }
        }}
        let provider = CGDataProvider(data: Data(bytes) as CFData)!
        return CGImage(width:width,height:height,bitsPerComponent:8,bitsPerPixel:32,bytesPerRow:width*4,
                       space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGBitmapInfo(rawValue:CGImageAlphaInfo.premultipliedLast.rawValue),
                       provider:provider,decode:nil,shouldInterpolate:false,intent:.defaultIntent)!
    }
    static func jpeg(_ image: CGImage, orientation: Int = 1) -> Data {
        let data=NSMutableData()
        let destination=CGImageDestinationCreateWithData(data,"public.jpeg" as CFString,1,nil)!
        CGImageDestinationAddImage(destination,image,[kCGImageDestinationLossyCompressionQuality:0.95,
                                                      kCGImagePropertyOrientation:orientation] as CFDictionary)
        precondition(CGImageDestinationFinalize(destination))
        return data as Data
    }
    static func pixels(_ image: CGImage) -> [UInt8] {
        var values=[UInt8](repeating:0,count:image.width*image.height*4)
        values.withUnsafeMutableBytes { bytes in
            let context=CGContext(data:bytes.baseAddress,width:image.width,height:image.height,bitsPerComponent:8,
                                  bytesPerRow:image.width*4,space:CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
            context.draw(image,in:CGRect(x:0,y:0,width:image.width,height:image.height))
        }
        return values
    }
    static func bufferBytes(_ buffer: CVPixelBuffer) -> [UInt8] {
        CVPixelBufferLockBaseAddress(buffer,.readOnly);defer { CVPixelBufferUnlockBaseAddress(buffer,.readOnly) }
        let source=CVPixelBufferGetBaseAddress(buffer)!.assumingMemoryBound(to:UInt8.self)
        let stride=CVPixelBufferGetBytesPerRow(buffer)
        return (0..<224).flatMap { Array(UnsafeBufferPointer(start:source+$0*stride,count:224*4)) }
    }
    static func main() async throws {
        setbuf(stdout,nil)
        if CommandLine.arguments.count > 3 && CommandLine.arguments[3] != "--models" {
            let start = Date()
            let image = try V6ModelImage.prepare(data:nil,fileURL:URL(fileURLWithPath:CommandLine.arguments[3]),
                                                 crop:CGRect(x:0,y:0,width:1,height:1)).get()
            _ = try V6ModelImage.letterbox(image)
            print("bounded decode + quality + letterbox ms:", Date().timeIntervalSince(start)*1000)
            return
        }
        let root=URL(fileURLWithPath:CommandLine.arguments[1]), temporary=URL(fileURLWithPath:CommandLine.arguments[2])
        var checks=0
        func check(_ value:Bool,_ message:String) throws { guard value else { throw Failure(message:message) };checks += 1 }
        let full=CGRect(x:0,y:0,width:1,height:1)
        for size in [(4000,3000),(8000,6000),(100_000,1),(1,100_000),(64,64)] {
            let dimensions=V6ModelImage.qualityDimensions(width:size.0,height:size.1)
            try check(dimensions.width<=512 && dimensions.height<=512 && dimensions.width>0 && dimensions.height>0,"unbounded quality dimensions")
        }
        try check(512*512*(MemoryLayout<UInt8>.stride*4+MemoryLayout<Float>.stride)==2_097_152,"quality scratch budget")
        for (style,expected) in [("sharp",nil),("blurred",V6PhotoQualityIssue.blurry),("dark",.tooDark),("bright",.tooBright)] {
            let image=fixture(width:1600,height:1200,style:style)
            try check(try V6ModelImage.quality(of:image)==expected,"bounded quality classification: \(style)")
            let result=try V6ModelImage.prepare(data:jpeg(image),fileURL:nil,crop:full)
            switch result {
            case .failure(let issue): try check(issue==expected,"encoded quality classification: \(style)")
            case .success(let crop): try check(expected==nil && max(crop.width,crop.height)<=512,"encoded sharp classification")
            }
        }
        try check(try V6ModelImage.quality(of:fixture(width:63,height:64)) == .tooSmall,"original too-small check")
        let largeData=autoreleasepool { jpeg(fixture(width:4000,height:3000)) }
        let url=temporary.appendingPathComponent("12mp.jpg");try largeData.write(to:url)
        let start=Date()
        let decoded=try V6ModelImage.prepare(data:nil,fileURL:url,crop:full).get()
        print("12MP decode + quality ms:",Date().timeIntervalSince(start)*1000,"crop:",decoded.width,decoded.height)
        try check(max(decoded.width,decoded.height)<=512,"large file was fully decoded")
        try check(try V6ModelImage.prepare(data:largeData,fileURL:nil,crop:CGRect(x:0.4,y:0.4,width:0.15,height:0.15)).get().width>=500,"crop-aware resolution")
        let extraLargeData=autoreleasepool { jpeg(fixture(width:8000,height:6000)) }
        let extraLarge=try V6ModelImage.prepare(data:extraLargeData,fileURL:nil,crop:full).get()
        try check(max(extraLarge.width,extraLarge.height)<=512,"48MP bounded decode")
        for rect in [CGRect(x:-0.1,y:0,width:1,height:1),CGRect(x:0,y:0,width:0,height:1),CGRect(x:0,y:0,width:1.1,height:1),CGRect(x:CGFloat.nan,y:0,width:1,height:1)] {
            switch try V6ModelImage.prepare(data:largeData,fileURL:nil,crop:rect) {
            case .failure(.invalidCrop): checks += 1
            default: throw Failure(message:"invalid crop accepted")
            }
        }
        switch try V6ModelImage.prepare(data:largeData,fileURL:nil,crop:CGRect(x:0.1,y:0.1,width:0.001,height:0.001)) {
        case .failure(.tooSmall): checks += 1
        default: throw Failure(message:"tiny original crop accepted")
        }
        switch try V6ModelImage.prepare(data:extraLargeData,fileURL:nil,crop:CGRect(x:0.1,y:0.1,width:0.015,height:0.015)) {
        case .failure(.tooSmall): checks += 1
        default: throw Failure(message:"decode-budget crop silently undersampled")
        }
        do { _=try V6ModelImage.prepare(data:Data("bad image".utf8),fileURL:nil,crop:full);throw Failure(message:"invalid image accepted") }
        catch V6RecognitionError.invalidImage { checks += 1 }
        // EXIF expected top-left, top-right, bottom-left, bottom-right quadrant IDs.
        let mappings=[[0,1,2,3],[1,0,3,2],[3,2,1,0],[2,3,0,1],[0,2,1,3],[2,0,3,1],[3,1,2,0],[1,3,0,2]]
        let colors:[[UInt8]]=[[220,30,30],[30,220,30],[30,30,220],[220,220,30]]
        let quadrants=fixture(width:320,height:240,style:"quadrants")
        for orientation in 1...8 {
            let bytes=jpeg(quadrants,orientation:orientation)
            let image=try V6ModelImage.prepare(data:bytes,fileURL:nil,crop:full).get()
            try check(image.width == (orientation>=5 ? 240:320),"orientation width \(orientation)")
            let values=pixels(image)
            for quadrant in 0..<4 {
                let x=image.width*(quadrant%2==0 ? 1:3)/4,y=image.height*(quadrant<2 ? 1:3)/4
                let offset=(y*image.width+x)*4,expected=colors[mappings[orientation-1][quadrant]]
                try check((0..<3).allSatisfy { abs(Int(values[offset+$0])-Int(expected[$0]))<15 },"orientation/mirror \(orientation), quadrant \(quadrant)")
            }
            let cropped=try V6ModelImage.prepare(data:bytes,fileURL:nil,crop:CGRect(x:0,y:0,width:0.6,height:0.6)).get()
            let preview = try V6ModelImage.prepare(data: bytes, fileURL: nil, crop: CGRect(x: 0, y: 0, width: 0.6, height: 0.6), checksQuality: false).get()
            try check(preview.width == cropped.width && preview.height == cropped.height && pixels(preview) == pixels(cropped), "result preview uses identical oriented crop pixels \(orientation)")
            let saved = temporary.appendingPathComponent("oriented-\(orientation).jpg")
            try bytes.write(to: saved)
            for region in [CGRect(x: 0.17, y: 0.31, width: 0.62, height: 0.53), CGRect(x: 0.5, y: 0.05, width: 0.47, height: 0.9)] {
                let modelCrop = image.cropping(to: V6ModelImage.pixelCrop(region, width: image.width, height: image.height)!)!
                let shownCrop = try V6ModelImage.prepare(data: nil, fileURL: saved, crop: region, checksQuality: false).get()
                try check(modelCrop.width == shownCrop.width && modelCrop.height == shownCrop.height && pixels(modelCrop) == pixels(shownCrop), "saved off-center crop matches result preview \(orientation)")
            }
            let cv=pixels(cropped), offset=(cropped.height/4*cropped.width+cropped.width/4)*4
            let expected=colors[mappings[orientation-1][0]]
            try check((0..<3).allSatisfy { abs(Int(cv[offset+$0])-Int(expected[$0]))<15 },"oriented crop coordinates \(orientation)")
        }
        let source=CGImageSourceCreateWithData(largeData as CFData,nil)!
        let original=CGImageSourceCreateImageAtIndex(source,0,nil)!
        let previous=bufferBytes(try V6ModelImage.letterbox(original))
        let current=bufferBytes(try V6ModelImage.letterbox(decoded))
        let mean=zip(previous,current).reduce(0.0) { $0+Double(abs(Int($1.0)-Int($1.1))) }/Double(previous.count)
        print("model buffer mean absolute byte difference:",mean)
        try check(mean<8,"model buffer changed substantially")
        let modelBuffer=try V6ModelImage.letterbox(decoded)
        try check(CVPixelBufferGetWidth(modelBuffer)==224 && CVPixelBufferGetHeight(modelBuffer)==224,"model input shape")
        let bytes=bufferBytes(modelBuffer)
        print("padding bytes:", Array(bytes[0..<3]))
        try check(Array(bytes[0..<3])==Array(previous[0..<3]),"letterbox padding changed")
        for name in ["V6GinkgoExampleLeaf","V6GinkgoExampleLeafBlurry","V6GinkgoExampleWhole"] {
            let dir=root.appendingPathComponent("PlantQuest/Assets.xcassets/\(name).imageset")
            if let path=try FileManager.default.contentsOfDirectory(at:dir,includingPropertiesForKeys:nil).first(where:{["jpg","png"].contains($0.pathExtension)}) {
                let result=try V6ModelImage.prepare(data:nil,fileURL:path,crop:full)
                print("photo fixture:",name, result.map { "\($0.width)x\($0.height)" })
                if name != "V6GinkgoExampleLeafBlurry" { _=try result.get();checks += 1 }
                else { switch result { case .failure(.blurry): checks += 1; default: throw Failure(message:"blurred leaf fixture accepted") } }
            }
        }
        if CommandLine.arguments.contains("--models") {
            for (modelName, feature) in [("PQPlantGate","plantScores"),("PQSpecies","speciesScores"),("PQOrgans","organPixelScores")] {
                let compiled=try await MLModel.compileModel(at:root.appendingPathComponent("PlantQuest/Models/\(modelName).mlpackage"))
                defer { try? FileManager.default.removeItem(at:compiled) }
                let configuration=MLModelConfiguration();configuration.computeUnits = .cpuOnly
                let model=try MLModel(contentsOf:compiled,configuration:configuration)
                for name in ["V6GinkgoExampleLeaf","V6GinkgoExampleWhole"] {
                    let directory=root.appendingPathComponent("PlantQuest/Assets.xcassets/\(name).imageset")
                    let path=try FileManager.default.contentsOfDirectory(at:directory,includingPropertiesForKeys:nil).first { ["jpg","png"].contains($0.pathExtension) }!
                    let imageSource=CGImageSourceCreateWithURL(path as CFURL,nil)!
                    let original=CGImageSourceCreateThumbnailAtIndex(imageSource,0,[kCGImageSourceCreateThumbnailFromImageAlways:true,
                        kCGImageSourceCreateThumbnailWithTransform:true,kCGImageSourceThumbnailMaxPixelSize:100_000] as CFDictionary)!
                    let optimized=try V6ModelImage.prepare(data:nil,fileURL:path,crop:full).get()
                    func scores(_ image:CGImage) throws -> [Double] {
                        let provider=try MLDictionaryFeatureProvider(dictionary:["image":MLFeatureValue(pixelBuffer:V6ModelImage.letterbox(image))])
                        let output=try model.prediction(from:provider).featureValue(for:feature)!.multiArrayValue!
                        return (0..<output.count).map { output[$0].doubleValue }
                    }
                    let old=try scores(original),new=try scores(optimized)
                    let error=zip(old,new).map { abs($0-$1) }.max()!
                    if modelName == "PQOrgans" {
                        let rules=try JSONDecoder().decode(V6RecognitionContract.self,from:Data(contentsOf:root.appendingPathComponent("PlantQuest/Models/recognition-contract.json")))
                        func detected(_ values:[Double]) -> [Int] {
                            var counts=[Int](repeating:0,count:5)
                            for pixel in 0..<(224*224) {
                                let winner=(0..<5).max { values[$0*224*224+pixel]<values[$1*224*224+pixel] }!
                                if rules.supportedPixelClasses.contains(winner),values[winner*224*224+pixel]>=rules.organPixelThreshold { counts[winner] += 1 }
                            }
                            return counts
                        }
                        let a=detected(old),b=detected(new)
                        let oldVisible=a.indices.filter { Double(a[$0])/Double(224*224)>=0.035 }
                        let newVisible=b.indices.filter { Double(b[$0])/Double(224*224)>=0.035 }
                        print("model:",modelName,"fixture:",name,"detected:",oldVisible,newVisible,"max score change:",error)
                        try check(oldVisible==newVisible,"visible organ classes changed")
                        try check(zip(a,b).allSatisfy { abs($0-$1)<224*224/10 },"organ coverage changed substantially")
                    } else {
                        let oldTop=old.indices.max { old[$0]<old[$1] }!,newTop=new.indices.max { new[$0]<new[$1] }!
                        print("model:",modelName,"fixture:",name,"max score change:",error,"top:",oldTop,newTop)
                        try check(oldTop==newTop,"model top candidate changed: \(modelName), \(name)")
                        try check(error<0.05,"model score drift exceeds fixture tolerance")
                    }
                }
            }
        }
        let cancelled=Task.detached {
            try? await Task.sleep(for:.seconds(1))
            return try V6ModelImage.prepare(data:largeData,fileURL:nil,crop:full)
        }
        cancelled.cancel()
        do { _=try await cancelled.value;throw Failure(message:"cancellation ignored") }
        catch is CancellationError { checks += 1 }
        print("PASS: \(checks) image preprocessing checks; actual source on macOS, no simulator/device")
    }
}
