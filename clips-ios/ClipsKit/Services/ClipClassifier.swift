import Foundation
import UniformTypeIdentifiers

/// Kopyalanan içeriğin türünü tanır.
/// - Metin: NSDataDetector ile telefon / e-posta / adres / bağlantı; sezgisel kod tanıma.
/// - Bağlantı: alan adına göre alt tür (video, sosyal, müzik, alışveriş, makale, uygulama, konum).
/// - Dosya: UTType ile resim / GIF / video / PDF / dosya.
public enum ClipClassifier {

    public struct TextResult: Sendable, Equatable {
        public var kind: ClipKind
        public var url: URL?
        public var linkKind: LinkKind
    }

    // MARK: Metin

    public static func classify(text raw: String) -> TextResult {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return TextResult(kind: .text, url: nil, linkKind: .generic) }

        // 1) Tek başına bir bağlantı mı?
        if let url = singleURL(in: text) {
            return TextResult(kind: .link, url: url, linkKind: linkKind(for: url))
        }

        // 2) NSDataDetector: tüm metni kaplayan telefon / e-posta / adres
        let types: NSTextCheckingResult.CheckingType = [.phoneNumber, .link, .address]
        if let detector = try? NSDataDetector(types: types.rawValue) {
            let range = NSRange(text.startIndex..., in: text)
            let matches = detector.matches(in: text, options: [], range: range)
            if let match = matches.first, matches.count == 1, coverage(match.range, of: text) > 0.8 {
                switch match.resultType {
                case .phoneNumber:
                    return TextResult(kind: .phone, url: nil, linkKind: .generic)
                case .address:
                    return TextResult(kind: .address, url: nil, linkKind: .generic)
                case .link:
                    if match.url?.scheme == "mailto" {
                        return TextResult(kind: .email, url: nil, linkKind: .generic)
                    }
                default: break
                }
            }
        }
        if isEmail(text) { return TextResult(kind: .email, url: nil, linkKind: .generic) }

        // 3) Kod sezgisi
        if looksLikeCode(text) { return TextResult(kind: .code, url: nil, linkKind: .generic) }

        // 4) Kısa, çok satırlı ya da madde işaretli metinler "not", diğerleri düz metin
        let lines = text.split(whereSeparator: \.isNewline)
        let bulletPrefixes = ["- ", "• ", "* ", "[ ]", "[x]", "1."]
        if lines.count >= 2, lines.contains(where: { line in bulletPrefixes.contains { line.hasPrefix($0) } }) {
            return TextResult(kind: .note, url: nil, linkKind: .generic)
        }
        if text.count <= 140, lines.count <= 3 {
            return TextResult(kind: .note, url: nil, linkKind: .generic)
        }
        return TextResult(kind: .text, url: nil, linkKind: .generic)
    }

    /// Metin baştan sona tek bir http(s) bağlantısı mı?
    public static func singleURL(in text: String) -> URL? {
        guard !text.contains(" "), !text.contains("\n") else { return nil }
        if let url = URL(string: text), let scheme = url.scheme?.lowercased(), ["http", "https"].contains(scheme), url.host() != nil {
            return url
        }
        // "www.ornek.com" gibi şemasız
        if text.lowercased().hasPrefix("www."), let url = URL(string: "https://" + text), url.host() != nil {
            return url
        }
        return nil
    }

    static func coverage(_ range: NSRange, of text: String) -> Double {
        let total = (text as NSString).length
        return total == 0 ? 0 : Double(range.length) / Double(total)
    }

    static func isEmail(_ text: String) -> Bool {
        let pattern = #"^[A-Z0-9a-z._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}$"#
        return text.range(of: pattern, options: .regularExpression) != nil
    }

    /// Süslü parantez, noktalı virgül ve anahtar kelime sezgisi.
    public static func looksLikeCode(_ text: String) -> Bool {
        var score = 0
        let lines = text.split(whereSeparator: \.isNewline).map(String.init)
        let keywords = [
            "func ", "let ", "var ", "const ", "import ", "return ", "class ", "struct ", "def ", "public ",
            "private ", "#include", "function ", "=>", "if (", "for (", "while (", "SELECT ", "FROM ", "WHERE ",
            "<div", "</", "console.log", "print(", "self.", "this.", "async ", "await ", "enum ", "interface ",
            "package ", "using ", "namespace ", "#!/", "echo ", "fn ", "impl "
        ]
        for keyword in keywords where text.contains(keyword) { score += 2 }
        let braces = text.filter { "{}".contains($0) }.count
        if braces >= 2 { score += 3 }
        let semicolonLines = lines.filter { $0.trimmingCharacters(in: .whitespaces).hasSuffix(";") }.count
        if semicolonLines >= 2 { score += 3 } else if semicolonLines == 1 { score += 1 }
        let indented = lines.filter { $0.hasPrefix("    ") || $0.hasPrefix("\t") }.count
        if indented >= 2 { score += 2 }
        if text.contains("()") || text.contains("[]") { score += 1 }
        if text.contains("==") || text.contains("!=") || text.contains("->") { score += 1 }
        // Uzun düzyazı cümleleri kod değildir.
        let sentenceEnds = text.filter { ".!?".contains($0) }.count
        let words = text.split(separator: " ").count
        if words > 40, sentenceEnds > words / 15, braces == 0 { score -= 4 }
        return score >= 5
    }

    // MARK: Bağlantı alt türü

    public static func linkKind(for url: URL) -> LinkKind {
        let host = (url.host() ?? "").lowercased().replacingOccurrences(of: "www.", with: "")
        let path = url.path().lowercased()
        func has(_ list: [String]) -> Bool { list.contains { host == $0 || host.hasSuffix("." + $0) } }

        if has(["youtube.com", "youtu.be", "vimeo.com", "dailymotion.com", "twitch.tv"]) { return .video }
        if has(["instagram.com", "tiktok.com", "x.com", "twitter.com", "reddit.com", "facebook.com",
                "threads.net", "linkedin.com", "mastodon.social", "bsky.app", "pinterest.com"]) { return .social }
        if has(["music.apple.com", "spotify.com", "open.spotify.com", "soundcloud.com", "deezer.com", "music.youtube.com"]) {
            return .music
        }
        if host == "apps.apple.com" || host == "itunes.apple.com" || has(["play.google.com"]) { return .app }
        if has(["maps.apple.com", "maps.google.com", "goo.gl", "maps.app.goo.gl", "yandex.com.tr"]) && (path.contains("map") || host.contains("map")) {
            return .location
        }
        if host.hasPrefix("google.") || host.contains(".google.") {
            if path.hasPrefix("/maps") { return .location }
        }
        if has(["amazon.com", "amazon.com.tr", "amazon.de", "trendyol.com", "hepsiburada.com", "n11.com",
                "ciceksepeti.com", "aliexpress.com", "etsy.com", "ebay.com", "getir.com", "migros.com.tr", "a101.com.tr"]) {
            return .shopping
        }
        if has(["hurriyet.com.tr", "milliyet.com.tr", "sozcu.com.tr", "ntv.com.tr", "cnnturk.com", "haberturk.com",
                "sabah.com.tr", "bbc.com", "bbc.co.uk", "nytimes.com", "theguardian.com", "medium.com", "substack.com",
                "aa.com.tr", "trthaber.com", "t24.com.tr", "bianet.org", "reuters.com", "theverge.com", "wikipedia.org",
                "fanatik.com.tr", "fotomac.com.tr", "ekonomim.com", "dunya.com"]) {
            return .article
        }
        if path.contains("/news/") || path.contains("/haber") || path.contains("/article") || path.contains("/blog/") {
            return .article
        }
        return .generic
    }

    // MARK: Dosya türü

    public static func kind(for type: UTType) -> ClipKind {
        if type.conforms(to: .gif) { return .gif }
        if type.conforms(to: .movie) || type.conforms(to: .mpeg4Movie) || type.conforms(to: .video)
            || type.conforms(to: .quickTimeMovie) { return .video }
        if type.conforms(to: .image) { return .image }
        if type.conforms(to: .url) && !type.conforms(to: .fileURL) { return .link }
        if type.conforms(to: .sourceCode) { return .code }
        return .file
    }

    public static func kind(forFileExtension ext: String) -> ClipKind {
        guard let type = UTType(filenameExtension: ext.lowercased()) else { return .file }
        return kind(for: type)
    }
}
