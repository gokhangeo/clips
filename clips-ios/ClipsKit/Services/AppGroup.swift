import Foundation

/// Uygulama, widget, paylaş eklentisi ve App Intent'lerin ortak kullandığı App Group kapsayıcısı.
/// Grup kimliği her hedefin Info.plist dosyasındaki `ClipsAppGroup` anahtarından okunur
/// (değer Config.xcconfig > CLIPS_APP_GROUP).
public enum AppGroup {
    /// Info.plist'teki grup kimliği (ör. group.com.gokhan.clips).
    public static var identifier: String {
        (Bundle.main.object(forInfoDictionaryKey: "ClipsAppGroup") as? String) ?? "group.com.gokhan.clips"
    }

    /// App Group kapsayıcısı. Yetki (entitlement) yoksa nil döner.
    public static var containerURL: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: identifier)
    }

    /// App Group gerçekten kullanılabiliyor mu? (Portalda grup açılmamışsa false.)
    public static var isAvailable: Bool { containerURL != nil }

    /// Ortak kök klasör. Grup yoksa uygulamanın kendi Application Support klasörüne düşer.
    public static var rootURL: URL {
        let base: URL
        if let group = containerURL {
            base = group.appendingPathComponent("Library/Application Support", isDirectory: true)
        } else {
            base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        }
        let root = base.appendingPathComponent("Clips", isDirectory: true)
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        return root
    }

    /// Medya dosyalarının (resim, GIF, video, PDF, küçük resim) durduğu klasör.
    public static var mediaURL: URL {
        let url = rootURL.appendingPathComponent("Media", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    /// SwiftData veritabanı dosyası.
    public static var storeURL: URL {
        rootURL.appendingPathComponent("Clips.store")
    }

    /// Ortak UserDefaults (grup yoksa standart).
    public static var defaults: UserDefaults {
        UserDefaults(suiteName: identifier) ?? .standard
    }
}

/// Uygulama, widget ve intent'ler arasında taşınan küçük işaretler.
public enum SharedFlags {
    private static let pendingPasteKey = "clips.pendingPasteSave"
    private static let lastSaveKey = "clips.lastSaveSummary"

    /// Widget / Kontrol Merkezi düğmesi "panodan kaydet" istedi; uygulama ön plana gelince okur.
    public static var pendingPasteSave: Bool {
        get { AppGroup.defaults.bool(forKey: pendingPasteKey) }
        set { AppGroup.defaults.set(newValue, forKey: pendingPasteKey) }
    }

    private static let pendingMetaKey = "clips.pendingMetadataIDs"
    private static let recentKey = "clips.recentFingerprint"
    private static let recentAtKey = "clips.recentFingerprintAt"

    /// Başlığı / küçük resmi henüz çekilmemiş bağlantı klipleri (kestirme hızlı kaydetti, ayrıntı sonra).
    public static var pendingMetadataIDs: [UUID] {
        get { (AppGroup.defaults.stringArray(forKey: pendingMetaKey) ?? []).compactMap(UUID.init(uuidString:)) }
        set { AppGroup.defaults.set(Array(Set(newValue.map(\.uuidString))), forKey: pendingMetaKey) }
    }

    public static func addPendingMetadata(_ ids: [UUID]) {
        guard !ids.isEmpty else { return }
        pendingMetadataIDs = pendingMetadataIDs + ids
    }

    public static func removePendingMetadata(_ id: UUID) {
        pendingMetadataIDs = pendingMetadataIDs.filter { $0 != id }
    }

    /// Çift dokunma koruması: aynı içerik birkaç saniye içinde ikinci kez gelirse kaydetme.
    public static func isRecentDuplicate(_ fingerprint: String, within seconds: TimeInterval) -> Bool {
        guard !fingerprint.isEmpty,
              AppGroup.defaults.string(forKey: recentKey) == fingerprint else { return false }
        let at = AppGroup.defaults.double(forKey: recentAtKey)
        return Date().timeIntervalSince1970 - at < seconds
    }

    public static func markRecent(_ fingerprint: String) {
        AppGroup.defaults.set(fingerprint, forKey: recentKey)
        AppGroup.defaults.set(Date().timeIntervalSince1970, forKey: recentAtKey)
    }

    /// Son kaydın kısa özeti (widget'ta gösterilir).
    public static var lastSaveSummary: String? {
        get { AppGroup.defaults.string(forKey: lastSaveKey) }
        set { AppGroup.defaults.set(newValue, forKey: lastSaveKey) }
    }
}
