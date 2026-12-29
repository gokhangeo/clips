import Foundation
import LinkPresentation
import UniformTypeIdentifiers

/// LinkPresentation ile başlık, açıklama, küçük resim ve favicon çeker.
/// Hiçbir veri Clips sunucusuna gitmez; istek doğrudan bağlantının kendi sitesine yapılır.
public enum LinkMetadataFetcher {

    public struct LinkInfo: Sendable {
        public var title = ""
        public var summary = ""
        public var siteName = ""
        public var imageName = ""
        public var iconName = ""
        public var finalURL: URL?
    }

    public static func fetch(_ url: URL, timeout: TimeInterval = 10) async -> LinkInfo {
        var info = LinkInfo()
        info.siteName = (url.host() ?? "").replacingOccurrences(of: "www.", with: "")
        let provider = LPMetadataProvider()
        provider.timeout = timeout
        provider.shouldFetchSubresources = true
        guard let metadata = try? await provider.startFetchingMetadata(for: url) else { return info }
        info.title = metadata.title ?? ""
        info.finalURL = metadata.url
        // LPLinkMetadata açıklama vermez; sayfanın <meta name="description"> / og:description etiketi okunur.
        info.summary = await description(of: metadata.url ?? url)
        if let imageProvider = metadata.imageProvider.map(ProviderBox.init),
           let data = try? await ItemLoader.data(imageProvider, type: .image) {
            info.imageName = MediaProcessor.write(data, ext: "jpg", prefix: "linkimg")
        }
        if let iconProvider = metadata.iconProvider.map(ProviderBox.init),
           let data = try? await ItemLoader.data(iconProvider, type: .image) {
            info.iconName = MediaProcessor.write(data, ext: "png", prefix: "icon")
        }
        return info
    }

    /// Sayfanın ilk 256 KB'ından açıklama etiketini çıkarır.
    static func description(of url: URL) async -> String {
        guard let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" else { return "" }
        var request = URLRequest(url: url, timeoutInterval: 8)
        request.setValue("bytes=0-262143", forHTTPHeaderField: "Range")
        request.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile/15E148", forHTTPHeaderField: "User-Agent")
        guard let (data, _) = try? await URLSession.shared.data(for: request) else { return "" }
        let html = String(decoding: data.prefix(262_144), as: UTF8.self)
        let patterns = [
            #"<meta[^>]+property=["']og:description["'][^>]+content=["']([^"']+)["']"#,
            #"<meta[^>]+content=["']([^"']+)["'][^>]+property=["']og:description["']"#,
            #"<meta[^>]+name=["']description["'][^>]+content=["']([^"']+)["']"#,
            #"<meta[^>]+content=["']([^"']+)["'][^>]+name=["']description["']"#
        ]
        for pattern in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { continue }
            let range = NSRange(html.startIndex..., in: html)
            if let match = regex.firstMatch(in: html, options: [], range: range),
               let r = Range(match.range(at: 1), in: html) {
                return decodeEntities(String(html[r])).trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }
        return ""
    }

    static func decodeEntities(_ s: String) -> String {
        s.replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#39;", with: "'")
            .replacingOccurrences(of: "&#x27;", with: "'")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
    }
}
