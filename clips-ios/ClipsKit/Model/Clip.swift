import Foundation
import SwiftData

/// Tek bir klip. CloudKit uyumu için bütün alanların varsayılanı var, ilişkiler isteğe bağlı.
@Model
public final class Clip {
    public var id: UUID = UUID()
    public var createdAt: Date = Date()
    public var modifiedAt: Date = Date()
    /// Kullanıcı başlık/not/etiket/klasör değiştirdi mi? (Otomatik temizlik düzenlenmemişleri siler.)
    public var isEdited: Bool = false

    public var kindRaw: String = ClipKind.text.rawValue
    public var linkKindRaw: String = LinkKind.generic.rawValue
    /// Tür kullanıcı tarafından elle değiştirildi.
    public var kindOverridden: Bool = false

    public var title: String = ""
    public var note: String = ""
    /// Metin içeriği (metin/kod/telefon/e-posta/adres) ya da bağlantının metni.
    public var text: String = ""
    public var urlString: String = ""
    public var siteName: String = ""
    public var linkDescription: String = ""

    /// Medya klasöründeki dosya adları (AppGroup.mediaURL'e göre).
    public var fileName: String = ""
    public var thumbnailName: String = ""
    public var iconName: String = ""
    public var originalFileName: String = ""
    public var contentType: String = ""

    public var byteSize: Int = 0
    public var pixelWidth: Int = 0
    public var pixelHeight: Int = 0
    public var duration: Double = 0
    public var pageCount: Int = 0
    /// EXIF özeti (JSON: [String: String]).
    public var exifJSON: String = ""

    public var tags: [String] = []
    public var isPinned: Bool = false
    public var isFavorite: Bool = false
    public var isArchived: Bool = false
    /// Gizli bölüm: yalnızca Face ID / şifreyle görülür.
    public var isHidden: Bool = false
    public var isTrashed: Bool = false
    public var trashedAt: Date? = nil

    public var folder: Folder? = nil

    public init(kind: ClipKind, title: String = "", text: String = "", urlString: String = "") {
        self.id = UUID()
        self.createdAt = Date()
        self.modifiedAt = Date()
        self.kindRaw = kind.rawValue
        self.title = title
        self.text = text
        self.urlString = urlString
    }

    public var kind: ClipKind {
        get { ClipKind(rawValue: kindRaw) ?? .text }
        set { kindRaw = newValue.rawValue }
    }

    public var linkKind: LinkKind {
        get { LinkKind(rawValue: linkKindRaw) ?? .generic }
        set { linkKindRaw = newValue.rawValue }
    }

    public var url: URL? { urlString.isEmpty ? nil : URL(string: urlString) }

    public var fileURL: URL? {
        fileName.isEmpty ? nil : AppGroup.mediaURL.appendingPathComponent(fileName)
    }

    public var thumbnailURL: URL? {
        thumbnailName.isEmpty ? nil : AppGroup.mediaURL.appendingPathComponent(thumbnailName)
    }

    public var iconURL: URL? {
        iconName.isEmpty ? nil : AppGroup.mediaURL.appendingPathComponent(iconName)
    }

    public var exif: [String: String] {
        guard let data = exifJSON.data(using: .utf8),
              let dict = try? JSONDecoder().decode([String: String].self, from: data) else { return [:] }
        return dict
    }

    /// Kartta gösterilecek başlık.
    public var displayTitle: String {
        if !title.isEmpty { return title }
        switch kind {
        case .link: return siteName.isEmpty ? (url?.host() ?? urlString) : siteName
        case .image, .gif, .video, .file:
            return originalFileName.isEmpty ? kind.title : originalFileName
        default:
            let firstLine = text.split(whereSeparator: \.isNewline).first.map(String.init) ?? ""
            return firstLine.isEmpty ? kind.title : String(firstLine.prefix(80))
        }
    }

    /// Arama için birleşik metin.
    public var searchBlob: String {
        [title, note, text, urlString, siteName, linkDescription, originalFileName, tags.joined(separator: " ")]
            .joined(separator: " ")
            .lowercased()
    }

    public func touch() {
        modifiedAt = Date()
        isEdited = true
    }

    /// Klibin diskteki dosyalarını siler (kalıcı silmeden önce).
    public func deleteFiles() {
        for url in [fileURL, thumbnailURL, iconURL].compactMap({ $0 }) {
            try? FileManager.default.removeItem(at: url)
        }
    }
}
