import Foundation
import UniformTypeIdentifiers

/// NSItemProvider Sendable değildir; süreçler arası (aktör sınırı) taşımak için sarmalanır.
/// Sağlayıcı yalnızca okunur, eşzamanlı değiştirilmez.
public struct ProviderBox: @unchecked Sendable {
    public let provider: NSItemProvider
    public init(_ provider: NSItemProvider) { self.provider = provider }
}

/// Kaydedilecek ham girdi.
public enum ClipInput: Sendable {
    case text(String)
    case url(URL)
    /// Geçici ya da kalıcı bir dosya; `suggestedName` görünen ad.
    case file(URL, suggestedName: String)
    case data(Data, type: String, suggestedName: String)
}

/// NSItemProvider'lardan ClipInput üretir (pano, paylaş eklentisi, sürükle-bırak).
public enum ItemLoader {

    public enum LoadError: Error { case empty }

    public static func data(_ box: ProviderBox, type: UTType) async throws -> Data {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Data, Error>) in
            _ = box.provider.loadDataRepresentation(for: type) { data, error in
                if let data { continuation.resume(returning: data) } else { continuation.resume(throwing: error ?? LoadError.empty) }
            }
        }
    }

    /// Dosya temsilini kalıcı bir geçici kopyaya alır (sağlayıcının dosyası kapanınca silinir).
    public static func file(_ box: ProviderBox, type: UTType) async throws -> URL {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<URL, Error>) in
            _ = box.provider.loadFileRepresentation(for: type, openInPlace: false) { url, _, error in
                guard let url else { continuation.resume(throwing: error ?? LoadError.empty); return }
                let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
                do {
                    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                    let target = dir.appendingPathComponent(url.lastPathComponent)
                    try FileManager.default.copyItem(at: url, to: target)
                    continuation.resume(returning: target)
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    public static func url(_ box: ProviderBox) async throws -> URL {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<URL, Error>) in
            _ = box.provider.loadObject(ofClass: URL.self) { url, error in
                if let url { continuation.resume(returning: url) } else { continuation.resume(throwing: error ?? LoadError.empty) }
            }
        }
    }

    public static func string(_ box: ProviderBox) async throws -> String {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<String, Error>) in
            _ = box.provider.loadObject(ofClass: String.self) { text, error in
                if let text { continuation.resume(returning: text) } else { continuation.resume(throwing: error ?? LoadError.empty) }
            }
        }
    }

    /// Bir sağlayıcıyı en uygun girdiye çevirir. Öncelik: GIF > video > PDF > resim > dosya > bağlantı > metin.
    public static func input(from box: ProviderBox) async -> ClipInput? {
        let provider = box.provider
        let name = provider.suggestedName ?? ""
        let types = provider.registeredTypeIdentifiers.compactMap { UTType($0) }

        if types.contains(where: { $0.conforms(to: .gif) }), let data = try? await data(box, type: .gif) {
            return .data(data, type: UTType.gif.identifier, suggestedName: name)
        }
        if let movie = types.first(where: { $0.conforms(to: .movie) }), let url = try? await file(box, type: movie) {
            return .file(url, suggestedName: name.isEmpty ? url.lastPathComponent : name)
        }
        if types.contains(where: { $0.conforms(to: .pdf) }), let url = try? await file(box, type: .pdf) {
            return .file(url, suggestedName: name.isEmpty ? url.lastPathComponent : name)
        }
        if let image = types.first(where: { $0.conforms(to: .image) }) {
            if let url = try? await file(box, type: image) {
                return .file(url, suggestedName: name.isEmpty ? url.lastPathComponent : name)
            }
            if let data = try? await data(box, type: image) {
                return .data(data, type: image.identifier, suggestedName: name)
            }
        }
        if types.contains(where: { $0.conforms(to: .fileURL) }), let url = try? await url(box), url.isFileURL {
            return .file(url, suggestedName: url.lastPathComponent)
        }
        if types.contains(where: { $0.conforms(to: .url) }), let url = try? await url(box) {
            return url.isFileURL ? .file(url, suggestedName: url.lastPathComponent) : .url(url)
        }
        if types.contains(where: { $0.conforms(to: .plainText) || $0.conforms(to: .text) }), let text = try? await string(box) {
            return .text(text)
        }
        if let other = types.first(where: { $0.conforms(to: .data) }), let url = try? await file(box, type: other) {
            return .file(url, suggestedName: name.isEmpty ? url.lastPathComponent : name)
        }
        return nil
    }

    public static func inputs(from boxes: [ProviderBox]) async -> [ClipInput] {
        var out: [ClipInput] = []
        for box in boxes {
            if let input = await input(from: box) { out.append(input) }
        }
        return out
    }
}
