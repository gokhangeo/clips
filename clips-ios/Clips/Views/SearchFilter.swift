import Foundation
import ClipsKit

/// Arama: başlık, not, URL, etiket ve metin içinde arar.
/// Kısayollar: `type:link` (tür:bağlantı), `tag:iş` (etiket:iş), `folder:ev` (klasör:ev),
/// `is:fav`, `is:pin`.
struct SearchFilter {
    var words: [String] = []
    var kinds: Set<ClipKind> = []
    var linkKinds: Set<LinkKind> = []
    var tags: [String] = []
    var folders: [String] = []
    var favoritesOnly = false
    var pinnedOnly = false

    init(_ query: String) {
        for raw in query.split(separator: " ").map({ String($0) }) where !raw.isEmpty {
            let token = raw.lowercased(with: Locale(identifier: "tr_TR"))
            guard let colon = token.firstIndex(of: ":") else { words.append(token); continue }
            let key = String(token[..<colon])
            let value = String(token[token.index(after: colon)...])
            guard !value.isEmpty else { continue }
            switch key {
            case "type", "tür", "tur", "t":
                if let kind = SearchFilter.kind(named: value) { kinds.insert(kind) }
                if let link = SearchFilter.linkKind(named: value) { linkKinds.insert(link) }
            case "tag", "etiket", "#":
                tags.append(value)
            case "folder", "klasör", "klasor":
                folders.append(value)
            case "is", "durum":
                if ["fav", "favori", "favorite", "star"].contains(value) { favoritesOnly = true }
                if ["pin", "sabit", "pinned"].contains(value) { pinnedOnly = true }
            default:
                words.append(token)
            }
        }
    }

    var isEmpty: Bool {
        words.isEmpty && kinds.isEmpty && linkKinds.isEmpty && tags.isEmpty && folders.isEmpty && !favoritesOnly && !pinnedOnly
    }

    func matches(_ clip: Clip) -> Bool {
        if !kinds.isEmpty || !linkKinds.isEmpty {
            let kindOK = kinds.contains(clip.kind)
            let linkOK = clip.kind == .link && linkKinds.contains(clip.linkKind)
            if !(kindOK || linkOK) { return false }
        }
        if favoritesOnly && !clip.isFavorite { return false }
        if pinnedOnly && !clip.isPinned { return false }
        let lowerTags = clip.tags.map { $0.lowercased(with: Locale(identifier: "tr_TR")) }
        for tag in tags where !lowerTags.contains(where: { $0.hasPrefix(tag) }) { return false }
        if !folders.isEmpty {
            let name = clip.folder?.name.lowercased(with: Locale(identifier: "tr_TR")) ?? ""
            if !folders.contains(where: { name.hasPrefix($0) }) { return false }
        }
        if !words.isEmpty {
            let blob = clip.searchBlob.lowercased(with: Locale(identifier: "tr_TR"))
            for word in words where !blob.contains(word) { return false }
        }
        return true
    }

    static func kind(named name: String) -> ClipKind? {
        let map: [String: ClipKind] = [
            "text": .text, "metin": .text, "note": .note, "not": .note, "code": .code, "kod": .code,
            "phone": .phone, "telefon": .phone, "email": .email, "eposta": .email, "e-posta": .email, "mail": .email,
            "address": .address, "adres": .address, "link": .link, "url": .link, "bağlantı": .link, "baglanti": .link,
            "image": .image, "resim": .image, "foto": .image, "gif": .gif, "video": .video, "file": .file, "dosya": .file,
            "pdf": .file
        ]
        return map[name]
    }

    static func linkKind(named name: String) -> LinkKind? {
        let map: [String: LinkKind] = [
            "social": .social, "sosyal": .social, "music": .music, "müzik": .music, "muzik": .music,
            "shopping": .shopping, "alışveriş": .shopping, "alisveris": .shopping, "article": .article,
            "makale": .article, "haber": .article, "app": .app, "uygulama": .app, "location": .location,
            "konum": .location, "harita": .location, "video": .video
        ]
        return map[name]
    }
}
