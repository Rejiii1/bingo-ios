import Foundation
import ImageIO
import UIKit

enum ImageTools {
    struct Encoded {
        var photo: Data
        var thumbnail: Data
    }

    /// Re-encodes any picked or imported image as a JPEG without decoding the
    /// full bitmap first. Metadata (EXIF, GPS) is dropped on the way.
    static func encode(_ data: Data) -> Encoded? {
        guard data.count <= Limits.photoInputBytes,
              let photo = jpeg(data, maxPixels: Limits.photoPixels, quality: 0.8),
              let thumb = jpeg(data, maxPixels: Limits.thumbPixels, quality: 0.7) else { return nil }
        return Encoded(photo: photo, thumbnail: thumb)
    }

    static func jpeg(_ data: Data, maxPixels: Int, quality: CGFloat) -> Data? {
        let opts = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let src = CGImageSourceCreateWithData(data as CFData, opts),
              CGImageSourceGetCount(src) > 0 else { return nil }
        let thumbOpts = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixels,
        ] as CFDictionary
        guard let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, thumbOpts) else { return nil }
        return UIImage(cgImage: cg).jpegData(compressionQuality: quality)
    }

    /// A small square JPEG for profile pictures (center crop, no metadata).
    static func avatar(_ data: Data) -> Data? {
        guard data.count <= Limits.photoInputBytes else { return nil }
        let opts = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let src = CGImageSourceCreateWithData(data as CFData, opts), CGImageSourceGetCount(src) > 0 else { return nil }
        let thumbOpts = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: Limits.avatarPixels * 2,
        ] as CFDictionary
        guard let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, thumbOpts) else { return nil }
        let side = min(cg.width, cg.height)
        guard side > 0, let square = cg.cropping(to: CGRect(x: (cg.width - side) / 2, y: (cg.height - side) / 2, width: side, height: side)) else { return nil }
        let size = CGSize(width: Limits.avatarPixels, height: Limits.avatarPixels)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let image = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            UIImage(cgImage: square).draw(in: CGRect(origin: .zero, size: size))
        }
        return image.jpegData(compressionQuality: 0.8)
    }
}
