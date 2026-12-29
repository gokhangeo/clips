import Foundation
import ImageIO
import UniformTypeIdentifiers
import AVFoundation
import PDFKit
import UIKit

/// Medya dosyalarından bilgi ve küçük resim üretir. Tüm işlevler iş parçacığından bağımsızdır
/// ve yalnızca Sendable değerler (URL, Data, String) alıp döndürür.
public enum MediaProcessor {

    public struct Info: Sendable {
        public var width = 0
        public var height = 0
        public var duration: Double = 0
        public var pageCount = 0
        public var exif: [String: String] = [:]
        public var thumbnailName = ""
    }

    /// Dosya türüne göre bilgi + küçük resim (JPEG, en uzun kenar 600 px) üretir.
    public static func process(fileAt url: URL, kind: ClipKind) async -> Info {
        switch kind {
        case .image, .gif: return imageInfo(url)
        case .video: return await videoInfo(url)
        case .file:
            if url.pathExtension.lowercased() == "pdf" { return pdfInfo(url) }
            return Info()
        default: return Info()
        }
    }

    // MARK: Resim / GIF

    static func imageInfo(_ url: URL) -> Info {
        var info = Info()
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return info }
        if let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] {
            info.width = props[kCGImagePropertyPixelWidth] as? Int ?? 0
            info.height = props[kCGImagePropertyPixelHeight] as? Int ?? 0
            info.exif = exifSummary(props)
        }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 600
        ]
        if let thumb = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) {
            info.thumbnailName = writeThumbnail(UIImage(cgImage: thumb))
        }
        return info
    }

    static func exifSummary(_ props: [CFString: Any]) -> [String: String] {
        var out: [String: String] = [:]
        if let exif = props[kCGImagePropertyExifDictionary] as? [CFString: Any] {
            if let date = exif[kCGImagePropertyExifDateTimeOriginal] as? String { out["Tarih"] = date }
            if let f = exif[kCGImagePropertyExifFNumber] as? Double { out["Diyafram"] = String(format: "f/%.1f", f) }
            if let t = exif[kCGImagePropertyExifExposureTime] as? Double, t > 0 {
                out["Pozlama"] = t < 1 ? "1/\(Int((1 / t).rounded())) sn" : String(format: "%.1f sn", t)
            }
            if let iso = (exif[kCGImagePropertyExifISOSpeedRatings] as? [Int])?.first { out["ISO"] = "\(iso)" }
            if let lens = exif[kCGImagePropertyExifLensModel] as? String { out["Lens"] = lens }
            if let focal = exif[kCGImagePropertyExifFocalLength] as? Double { out["Odak"] = String(format: "%.0f mm", focal) }
        }
        if let tiff = props[kCGImagePropertyTIFFDictionary] as? [CFString: Any] {
            let make = tiff[kCGImagePropertyTIFFMake] as? String ?? ""
            let model = tiff[kCGImagePropertyTIFFModel] as? String ?? ""
            let camera = [make, model].filter { !$0.isEmpty }.joined(separator: " ")
            if !camera.isEmpty { out["Kamera"] = camera }
        }
        if let gps = props[kCGImagePropertyGPSDictionary] as? [CFString: Any],
           let lat = gps[kCGImagePropertyGPSLatitude] as? Double,
           let lon = gps[kCGImagePropertyGPSLongitude] as? Double {
            let latRef = gps[kCGImagePropertyGPSLatitudeRef] as? String ?? "N"
            let lonRef = gps[kCGImagePropertyGPSLongitudeRef] as? String ?? "E"
            out["Konum"] = String(format: "%.5f%@, %.5f%@", lat, latRef, lon, lonRef)
        }
        if let profile = props[kCGImagePropertyProfileName] as? String { out["Renk profili"] = profile }
        return out
    }

    // MARK: Video

    static func videoInfo(_ url: URL) async -> Info {
        var info = Info()
        let asset = AVURLAsset(url: url)
        if let duration = try? await asset.load(.duration) {
            info.duration = duration.seconds.isFinite ? duration.seconds : 0
        }
        if let track = try? await asset.loadTracks(withMediaType: .video).first,
           let size = try? await track.load(.naturalSize),
           let transform = try? await track.load(.preferredTransform) {
            let rect = CGRect(origin: .zero, size: size).applying(transform)
            info.width = Int(abs(rect.width))
            info.height = Int(abs(rect.height))
        }
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 600, height: 600)
        let time = CMTime(seconds: min(1, max(0, info.duration / 3)), preferredTimescale: 600)
        if let result = try? await generator.image(at: time) {
            info.thumbnailName = writeThumbnail(UIImage(cgImage: result.image))
        }
        return info
    }

    // MARK: PDF

    static func pdfInfo(_ url: URL) -> Info {
        var info = Info()
        guard let document = PDFDocument(url: url) else { return info }
        info.pageCount = document.pageCount
        if let page = document.page(at: 0) {
            let bounds = page.bounds(for: .mediaBox)
            info.width = Int(bounds.width)
            info.height = Int(bounds.height)
            let scale = 600 / max(bounds.width, bounds.height, 1)
            let image = page.thumbnail(of: CGSize(width: bounds.width * scale, height: bounds.height * scale), for: .mediaBox)
            info.thumbnailName = writeThumbnail(image)
        }
        return info
    }

    // MARK: Yardımcılar

    /// JPEG küçük resmi medya klasörüne yazar, dosya adını döndürür.
    public static func writeThumbnail(_ image: UIImage) -> String {
        guard let data = image.jpegData(compressionQuality: 0.82) else { return "" }
        return write(data, ext: "jpg", prefix: "thumb")
    }

    /// Veriyi medya klasörüne yazar, dosya adını döndürür.
    public static func write(_ data: Data, ext: String, prefix: String = "clip") -> String {
        let name = "\(prefix)-\(UUID().uuidString).\(ext.isEmpty ? "bin" : ext)"
        do {
            try data.write(to: AppGroup.mediaURL.appendingPathComponent(name), options: .atomic)
            return name
        } catch {
            return ""
        }
    }

    /// Dosyayı medya klasörüne kopyalar, dosya adını döndürür.
    public static func copy(fileAt url: URL) -> String {
        let ext = url.pathExtension
        let name = "clip-\(UUID().uuidString).\(ext.isEmpty ? "bin" : ext)"
        let target = AppGroup.mediaURL.appendingPathComponent(name)
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            try FileManager.default.copyItem(at: url, to: target)
            return name
        } catch {
            if let data = try? Data(contentsOf: url) {
                return write(data, ext: ext)
            }
            return ""
        }
    }

    public static func fileSize(_ url: URL) -> Int {
        ((try? FileManager.default.attributesOfItem(atPath: url.path(percentEncoded: false)))?[.size] as? NSNumber)?.intValue ?? 0
    }
}
