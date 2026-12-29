import Foundation

/// App Group içindeki clips-log.txt dosyasına zaman damgalı satır yazar.
/// Uygulama, widget, paylaş eklentisi ve kestirmeler aynı dosyaya yazar; Ayarlar > Tanılama'da okunur.
public enum ClipLog {
    private static let queue = DispatchQueue(label: "com.gokhan.clips.log")
    private static let maxBytes = 200_000

    public static var fileURL: URL {
        AppGroup.rootURL.appendingPathComponent("clips-log.txt")
    }

    /// Senkron yazar: süreç hemen ardından dondurulsa bile satır diske ulaşır.
    public static func write(_ message: String) {
        let stamp = Date().formatted(.iso8601.year().month().day().time(includingFractionalSeconds: true))
        let who = (Bundle.main.bundleIdentifier ?? "?").components(separatedBy: ".").last ?? "?"
        let line = "\(stamp) [\(who)] \(message)\n"
        let url = fileURL
        queue.sync {
            let data = Data(line.utf8)
            if let handle = try? FileHandle(forWritingTo: url) {
                defer { try? handle.close() }
                _ = try? handle.seekToEnd()
                try? handle.write(contentsOf: data)
            } else {
                try? data.write(to: url, options: .atomic)
            }
            if let size = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int), size > maxBytes,
               let all = try? Data(contentsOf: url) {
                try? all.suffix(maxBytes / 2).write(to: url, options: .atomic)
            }
        }
    }

    public static func read() -> String {
        queue.sync { (try? String(contentsOf: fileURL, encoding: .utf8)) ?? "" }
    }

    public static func clear() {
        queue.sync { try? FileManager.default.removeItem(at: fileURL) }
    }
}
