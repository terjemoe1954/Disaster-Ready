import ImageIO
import UIKit

enum PhotoImportSupport {
    static let maxInputBytes = 64 * 1024 * 1024
    static let maxPortraitBytes = 1024 * 1024

    static func image(_ data: Data, maxPixelSize: Int = 4096) throws -> UIImage {
        guard data.count <= maxInputBytes else { throw DocumentLibraryError.tooLarge }
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              CGImageSourceGetCount(source) > 0,
              let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
                kCGImageSourceShouldCacheImmediately: true
              ] as CFDictionary) else { throw DocumentLibraryError.invalidDocument }
        return UIImage(cgImage: cg)
    }

    static func portrait(_ data: Data) throws -> Data {
        let image = try image(data, maxPixelSize: 1024)
        guard let jpeg = image.jpegData(compressionQuality: 0.8), jpeg.count <= maxPortraitBytes else {
            throw DocumentLibraryError.tooLarge
        }
        return jpeg
    }
}
