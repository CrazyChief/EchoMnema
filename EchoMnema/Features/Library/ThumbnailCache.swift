import ImageIO
import UIKit

/// Off-main cover rendering. Full-size covers are never decoded in `body`;
/// ImageIO downsamples straight to the pixels a grid tile needs.
actor ThumbnailCache {
    struct Key: Hashable, Sendable {
        let bookID: UUID
        let updatedAt: Date
        let maxPixelSize: Int
    }

    static let shared = ThumbnailCache()

    private var images: [Key: UIImage] = [:]
    private var recency: [Key] = []
    /// ~30 MB ceiling for 600 px 2:3 thumbnails; scrolling back re-decodes off-main.
    private let capacity = 30

    func thumbnail(
        for bookID: UUID,
        coverPath: String?,
        updatedAt: Date,
        maxPixelSize: Int
    ) -> UIImage? {
        guard let coverPath, !coverPath.isEmpty else { return nil }

        let key = Key(bookID: bookID, updatedAt: updatedAt, maxPixelSize: maxPixelSize)
        if let cached = images[key] {
            touch(key)
            return cached
        }

        guard let image = Self.downsample(path: coverPath, maxPixelSize: maxPixelSize) else {
            return nil
        }
        store(image, for: key)
        return image
    }

    private func store(_ image: UIImage, for key: Key) {
        if images[key] == nil, images.count >= capacity, let oldest = recency.first {
            images.removeValue(forKey: oldest)
            recency.removeFirst()
        }
        images[key] = image
        touch(key)
    }

    private func touch(_ key: Key) {
        if let index = recency.firstIndex(of: key) {
            recency.remove(at: index)
        }
        recency.append(key)
    }

    private static func downsample(path: String, maxPixelSize: Int) -> UIImage? {
        let url = URL(fileURLWithPath: path) as CFURL
        guard let source = CGImageSourceCreateWithURL(url, nil) else { return nil }

        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
            kCGImageSourceShouldCacheImmediately: true
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            return nil
        }
        return UIImage(cgImage: image)
    }
}
