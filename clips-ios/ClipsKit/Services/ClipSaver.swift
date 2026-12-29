import Foundation
import SwiftData
import UniformTypeIdentifiers
import WidgetKit

/// Girdileri sınıflandırıp kaydeder. Uygulama, paylaş eklentisi ve App Intent'ler aynı yolu kullanır.
@MainActor
public final class ClipSaver {

    public struct Outcome {
        public var saved: [Clip] = []
        /// "Zaten kayıtlı" olan bağlantılar.
        public var duplicates: [Clip] = []
        /// Veritabanına yazılamadıysa hata metni (asla sessizce "kaydedildi" denmez).
        public var saveError: String?

        public var isEmpty: Bool { saved.isEmpty && duplicates.isEmpty }

        /// "Resim kaydedildi" gibi kısa özet.
        public var summary: String {
            if saveError != nil { return String(localized: "Kaydedilemedi", bundle: .clipsKit) }
            if saved.isEmpty, let first = duplicates.first {
                return String(localized: "Zaten kayıtlı: \(first.displayTitle)", bundle: .clipsKit)
            }
            if saved.count == 1, let clip = saved.first {
                return String(localized: "\(clip.kind.title) kaydedildi", bundle: .clipsKit)
            }
            if saved.isEmpty { return String(localized: "Kaydedilecek bir şey bulunamadı", bundle: .clipsKit) }
            return String(localized: "\(saved.count) klip kaydedildi", bundle: .clipsKit)
        }
    }

    public struct Options {
        public var title = ""
        public var note = ""
        public var tags: [String] = []
        public var folder: Folder?
        /// false ise aynı bağlantı yine de kaydedilmez, yalnızca "zaten kayıtlı" döner.
        public var fetchLinkMetadata = true
        public init(title: String = "", note: String = "", tags: [String] = [], folder: Folder? = nil, fetchLinkMetadata: Bool = true) {
            self.title = title
            self.note = note
            self.tags = tags
            self.folder = folder
            self.fetchLinkMetadata = fetchLinkMetadata
        }
    }

    public let context: ModelContext

    public init(context: ModelContext) {
        self.context = context
    }

    public func save(_ inputs: [ClipInput], options: Options = Options()) async -> Outcome {
        var outcome = Outcome()
        for input in inputs {
            switch await makeClip(from: input, options: options) {
            case .saved(let clip): outcome.saved.append(clip)
            case .duplicate(let clip): outcome.duplicates.append(clip)
            case .none: break
            }
        }
        if !outcome.saved.isEmpty {
            do {
                try context.save()
                SharedFlags.lastSaveSummary = outcome.summary
                ClipLog.write("Kaydedildi: \(outcome.saved.map { $0.kind.rawValue }.joined(separator: ","))")
            } catch {
                outcome.saveError = error.localizedDescription
                ClipLog.write("HATA save(): \(error)")
                for clip in outcome.saved { context.delete(clip) }
                outcome.saved = []
            }
            WidgetCenter.shared.reloadAllTimelines()
        }
        return outcome
    }

    /// Hızlı kaydedilmiş bağlantıların başlık, açıklama ve küçük resmini sonradan doldurur.
    /// Kayıt zaten diskte olduğundan bu adım yarıda kalsa bile klip kaybolmaz.
    public func enrichLinks(_ clips: [Clip], timeout: TimeInterval = 8) async {
        var changed = false
        for clip in clips {
            let raw = clip.urlString.isEmpty ? clip.text : clip.urlString
            guard let url = URL(string: raw), url.scheme?.hasPrefix("http") == true else {
                SharedFlags.removePendingMetadata(clip.id)
                continue
            }
            let info = await LinkMetadataFetcher.fetch(url, timeout: timeout)
            if clip.title.isEmpty { clip.title = info.title }
            if clip.linkDescription.isEmpty { clip.linkDescription = info.summary }
            if !info.siteName.isEmpty { clip.siteName = info.siteName }
            if clip.thumbnailName.isEmpty { clip.thumbnailName = info.imageName }
            if clip.iconName.isEmpty { clip.iconName = info.iconName }
            SharedFlags.removePendingMetadata(clip.id)
            changed = true
        }
        guard changed else { return }
        do {
            try context.save()
            ClipLog.write("Bağlantı ayrıntıları dolduruldu: \(clips.count)")
        } catch {
            ClipLog.write("HATA enrich save(): \(error)")
        }
        WidgetCenter.shared.reloadAllTimelines()
    }

    private enum SaveResult {
        case saved(Clip)
        case duplicate(Clip)
    }

    private func makeClip(from input: ClipInput, options: Options) async -> SaveResult? {
        switch input {
        case .text(let raw):
            let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { return nil }
            let result = ClipClassifier.classify(text: text)
            if result.kind == .link, let url = result.url {
                return await makeLink(url, options: options)
            }
            let clip = Clip(kind: result.kind, title: options.title, text: text)
            apply(options, to: clip)
            context.insert(clip)
            return .saved(clip)

        case .url(let url):
            if url.isFileURL { return await makeFile(at: url, suggestedName: url.lastPathComponent, options: options) }
            return await makeLink(url, options: options)

        case .file(let url, let name):
            if let text = Self.textFromRich(UTType(filenameExtension: url.pathExtension), data: try? Data(contentsOf: url)) {
                return await makeClip(from: .text(text), options: options)
            }
            return await makeFile(at: url, suggestedName: name, options: options)

        case .data(let data, let typeID, let name):
            let type = UTType(typeID) ?? .data
            if let text = Self.textFromRich(type, data: data) {
                return await makeClip(from: .text(text), options: options)
            }
            let ext = type.preferredFilenameExtension ?? "bin"
            let fileName = MediaProcessor.write(data, ext: ext)
            guard !fileName.isEmpty else { return nil }
            let kind = ClipClassifier.kind(for: type)
            let clip = Clip(kind: kind, title: options.title)
            clip.fileName = fileName
            clip.contentType = type.identifier
            clip.byteSize = data.count
            clip.originalFileName = name.isEmpty ? "" : name
            await fillMedia(clip, kind: kind)
            apply(options, to: clip)
            context.insert(clip)
            return .saved(clip)
        }
    }

    /// HTML/RTF/düz metin dosyalarını (Kestirmeler panoyu böyle verir) metne çevirir.
    public nonisolated static func textFromRich(_ type: UTType?, data: Data?) -> String? {
        guard let type, let data, data.count < 2_000_000 else { return nil }
        if type.conforms(to: .html) {
            guard var s = String(data: data, encoding: .utf8) else { return nil }
            // Kestirmeler panodaki adresi sayfaya çevirip HTML verebilir: sayfanın kendi adresini al.
            for pattern in [#"<link[^>]+rel=["']canonical["'][^>]+href=["'](https?://[^"']+)["']"#,
                            #"<meta[^>]+property=["']og:url["'][^>]+content=["'](https?://[^"']+)["']"#,
                            #"<meta[^>]+content=["'](https?://[^"']+)["'][^>]+property=["']og:url["']"#] {
                if let re = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive),
                   let m = re.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)),
                   let r = Range(m.range(at: 1), in: s) {
                    return String(s[r]).replacingOccurrences(of: "&amp;", with: "&")
                }
            }
            if let r = s.range(of: #"href=\"(https?://[^\"]+)\""#, options: .regularExpression),
               s.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
                   .trimmingCharacters(in: .whitespacesAndNewlines).count < 400 {
                let href = String(s[r]).dropFirst(6).dropLast()
                return String(href)
            }
            s = s.replacingOccurrences(of: "(?is)<(script|style|head)[^>]*>.*?</\\1>", with: "", options: .regularExpression)
            s = s.replacingOccurrences(of: "(?i)<br\\s*/?>|</p>|</div>|</li>|</h[1-6]>", with: "\n", options: .regularExpression)
            s = s.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
            for (k, v) in ["&nbsp;": " ", "&amp;": "&", "&lt;": "<", "&gt;": ">", "&quot;": "\"", "&#39;": "'", "&#x27;": "'", "&apos;": "'"] {
                s = s.replacingOccurrences(of: k, with: v)
            }
            s = s.replacingOccurrences(of: "\n[ \t]*\n+", with: "\n", options: .regularExpression)
            let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
            return t.isEmpty ? nil : t
        }
        if type.conforms(to: .rtf),
           let a = try? NSAttributedString(data: data, options: [.documentType: NSAttributedString.DocumentType.rtf], documentAttributes: nil) {
            let t = a.string.trimmingCharacters(in: .whitespacesAndNewlines)
            return t.isEmpty ? nil : t
        }
        if type.conforms(to: .plainText), !type.conforms(to: .sourceCode),
           let t = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty {
            return t
        }
        return nil
    }

    private func makeLink(_ url: URL, options: Options) async -> SaveResult? {
        let normalized = ClipStore.normalize(url.absoluteString)
        if let existing = ClipStore.existingClip(urlString: normalized, in: context) {
            return .duplicate(existing)
        }
        let clip = Clip(kind: .link, title: options.title, text: url.absoluteString, urlString: normalized)
        clip.linkKind = ClipClassifier.linkKind(for: url)
        if options.fetchLinkMetadata {
            let info = await LinkMetadataFetcher.fetch(url)
            if clip.title.isEmpty { clip.title = info.title }
            clip.linkDescription = info.summary
            clip.siteName = info.siteName
            clip.thumbnailName = info.imageName
            clip.iconName = info.iconName
        } else {
            clip.siteName = (url.host() ?? "").replacingOccurrences(of: "www.", with: "")
        }
        apply(options, to: clip)
        context.insert(clip)
        return .saved(clip)
    }

    private func makeFile(at url: URL, suggestedName: String, options: Options) async -> SaveResult? {
        let fileName = MediaProcessor.copy(fileAt: url)
        guard !fileName.isEmpty else { return nil }
        let type = UTType(filenameExtension: url.pathExtension) ?? .data
        var kind = ClipClassifier.kind(for: type)
        let clip = Clip(kind: .file, title: options.title)
        clip.fileName = fileName
        clip.contentType = type.identifier
        clip.originalFileName = suggestedName
        if let stored = clip.fileURL { clip.byteSize = MediaProcessor.fileSize(stored) }
        // Kaynak kodu dosyaları (ör. .swift) metin olarak da okunur.
        if kind == .code, let stored = clip.fileURL, let text = try? String(contentsOf: stored, encoding: .utf8) {
            clip.text = text
        } else if kind == .code {
            kind = .file
        }
        clip.kind = kind
        await fillMedia(clip, kind: kind)
        apply(options, to: clip)
        context.insert(clip)
        return .saved(clip)
    }

    private func fillMedia(_ clip: Clip, kind: ClipKind) async {
        guard let url = clip.fileURL else { return }
        let info = await MediaProcessor.process(fileAt: url, kind: kind)
        clip.pixelWidth = info.width
        clip.pixelHeight = info.height
        clip.duration = info.duration
        clip.pageCount = info.pageCount
        clip.thumbnailName = info.thumbnailName
        if !info.exif.isEmpty, let data = try? JSONEncoder().encode(info.exif) {
            clip.exifJSON = String(decoding: data, as: UTF8.self)
        }
    }

    private func apply(_ options: Options, to clip: Clip) {
        if !options.note.isEmpty { clip.note = options.note }
        if !options.tags.isEmpty { clip.tags = options.tags }
        if let folder = options.folder { clip.folder = folder }
        // Kullanıcı başlık/not/etiket/klasör verdiyse klip "düzenlenmiş" sayılır (otomatik temizlik dokunmaz).
        if !options.title.isEmpty || !options.note.isEmpty || !options.tags.isEmpty || options.folder != nil {
            clip.isEdited = true
        }
    }

    // MARK: Tür değiştirme

    /// Yanlış tanınan klibin türünü değiştirir.
    public func change(_ clip: Clip, to kind: ClipKind) {
        clip.kind = kind
        clip.kindOverridden = true
        if kind == .link, clip.urlString.isEmpty, let url = ClipClassifier.singleURL(in: clip.text) {
            clip.urlString = ClipStore.normalize(url.absoluteString)
            clip.linkKind = ClipClassifier.linkKind(for: url)
        }
        clip.touch()
        try? context.save()
        WidgetCenter.shared.reloadAllTimelines()
    }
}
