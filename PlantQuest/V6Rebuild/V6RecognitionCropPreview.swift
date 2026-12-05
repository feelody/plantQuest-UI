import SwiftUI
import UIKit

/// Decode the saved recognition photo with the model's EXIF transform and crop.
struct V6RecognitionCropPreview: View {
    let image: UIImage
    let crop: CGRect
    var fileURL: URL? = nil
    @State private var preview: UIImage?
    @State private var unavailable = false

    var body: some View {
        Group {
            if let preview { Image(uiImage: preview).resizable().scaledToFit() }
            else if unavailable { Image(systemName: "photo").foregroundStyle(V6ProfileStyle.muted) }
            else { ProgressView() }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(V6ProfileStyle.mint)
        .task(id: "\(ObjectIdentifier(image))-\(crop)-\(fileURL?.path ?? "")") {
            preview = nil; unavailable = false
            let image = image, region = crop, url = fileURL
            let work = Task.detached(priority: .userInitiated) { () throws -> CGImage in
                let data = url == nil ? image.jpegData(compressionQuality: 0.95) : nil
                switch try V6ModelImage.prepare(data: data, fileURL: url, crop: region, checksQuality: false) {
                case .success(let selected): return selected
                case .failure: throw V6RecognitionError.invalidImage
                }
            }
            do {
                let selected = try await withTaskCancellationHandler(operation: { try await work.value }, onCancel: { work.cancel() })
                try Task.checkCancellation()
                preview = UIImage(cgImage: selected)
            } catch is CancellationError { }
            catch { if !Task.isCancelled { unavailable = true } }
        }
    }
}
