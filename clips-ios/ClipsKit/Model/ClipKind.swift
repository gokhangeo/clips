import Foundation
import UniformTypeIdentifiers

/// Klibin ana türü.
public enum ClipKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case text, note, code, phone, email, address, link, image, gif, video, file

    public var id: String { rawValue }

    /// Kullanıcıya görünen ad (Türkçe kaynak, Localizable.xcstrings ile İngilizce).
    public var title: String {
        switch self {
        case .text: String(localized: "Metin", bundle: .clipsKit)
        case .note: String(localized: "Not", bundle: .clipsKit)
        case .code: String(localized: "Kod", bundle: .clipsKit)
        case .phone: String(localized: "Telefon", bundle: .clipsKit)
        case .email: String(localized: "E-posta", bundle: .clipsKit)
        case .address: String(localized: "Adres", bundle: .clipsKit)
        case .link: String(localized: "Bağlantı", bundle: .clipsKit)
        case .image: String(localized: "Resim", bundle: .clipsKit)
        case .gif: String(localized: "GIF", bundle: .clipsKit)
        case .video: String(localized: "Video", bundle: .clipsKit)
        case .file: String(localized: "Dosya", bundle: .clipsKit)
        }
    }

    public var symbol: String {
        switch self {
        case .text: "text.alignleft"
        case .note: "note.text"
        case .code: "chevron.left.forwardslash.chevron.right"
        case .phone: "phone.fill"
        case .email: "envelope.fill"
        case .address: "mappin.and.ellipse"
        case .link: "link"
        case .image: "photo.fill"
        case .gif: "sparkles.rectangle.stack.fill"
        case .video: "film.fill"
        case .file: "doc.fill"
        }
    }

    /// Metin tabanlı türler (tek dokunuşla değiştirilebilecek seçenekler).
    public static let textual: [ClipKind] = [.text, .note, .code, .phone, .email, .address, .link]
    public static let media: [ClipKind] = [.image, .gif, .video, .file]

    /// Bu türden hangi türlere geçilebilir?
    public var alternatives: [ClipKind] {
        ClipKind.textual.contains(self) ? ClipKind.textual : ClipKind.media
    }
}

/// Bağlantıların alt türü.
public enum LinkKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case generic, video, social, music, shopping, article, app, location

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .generic: String(localized: "Web", bundle: .clipsKit)
        case .video: String(localized: "Video", bundle: .clipsKit)
        case .social: String(localized: "Sosyal", bundle: .clipsKit)
        case .music: String(localized: "Müzik", bundle: .clipsKit)
        case .shopping: String(localized: "Alışveriş", bundle: .clipsKit)
        case .article: String(localized: "Makale", bundle: .clipsKit)
        case .app: String(localized: "Uygulama", bundle: .clipsKit)
        case .location: String(localized: "Konum", bundle: .clipsKit)
        }
    }

    public var symbol: String {
        switch self {
        case .generic: "globe"
        case .video: "play.rectangle.fill"
        case .social: "person.2.fill"
        case .music: "music.note"
        case .shopping: "cart.fill"
        case .article: "newspaper.fill"
        case .app: "app.badge.fill"
        case .location: "map.fill"
        }
    }
}

/// Ana ekrandaki kategori çipleri.
public enum ClipCategory: String, CaseIterable, Identifiable, Sendable {
    case all, text, links, images, gifs, videos, files, code, favorites

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .all: String(localized: "Tümü", bundle: .clipsKit)
        case .text: String(localized: "Metin", bundle: .clipsKit)
        case .links: String(localized: "Bağlantılar", bundle: .clipsKit)
        case .images: String(localized: "Resimler", bundle: .clipsKit)
        case .gifs: String(localized: "GIF'ler", bundle: .clipsKit)
        case .videos: String(localized: "Videolar", bundle: .clipsKit)
        case .files: String(localized: "Dosyalar", bundle: .clipsKit)
        case .code: String(localized: "Kod", bundle: .clipsKit)
        case .favorites: String(localized: "Favoriler", bundle: .clipsKit)
        }
    }

    public var symbol: String {
        switch self {
        case .all: "square.grid.2x2.fill"
        case .text: "text.alignleft"
        case .links: "link"
        case .images: "photo.fill"
        case .gifs: "sparkles"
        case .videos: "film.fill"
        case .files: "doc.fill"
        case .code: "chevron.left.forwardslash.chevron.right"
        case .favorites: "star.fill"
        }
    }

    /// Bir tür hangi kategoriye "uçar"?
    public static func category(for kind: ClipKind) -> ClipCategory {
        switch kind {
        case .text, .note, .phone, .email, .address: .text
        case .code: .code
        case .link: .links
        case .image: .images
        case .gif: .gifs
        case .video: .videos
        case .file: .files
        }
    }

    public func matches(kind: ClipKind, isFavorite: Bool) -> Bool {
        switch self {
        case .all: true
        case .favorites: isFavorite
        default: ClipCategory.category(for: kind) == self
        }
    }
}

/// ClipsKit kaynak paketi (yerelleştirme için).
public extension Bundle {
    static var clipsKit: Bundle { Bundle(for: ClipsKitMarker.self) }
}

final class ClipsKitMarker {}
