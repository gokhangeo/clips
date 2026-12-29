import Foundation
import SwiftData

/// Ortak SwiftData kapsayıcısı. Uygulama, widget, paylaş eklentisi ve intent'ler aynı dosyayı açar
/// (App Group > Library/Application Support/Clips/Clips.store).
public enum ClipStore {
    public static var schema: Schema { Schema([Clip.self, Folder.self]) }

    /// Yeni bir ModelContainer üretir. Her süreç (uygulama / widget / eklenti) kendi örneğini açar;
    /// SwiftData aynı dosyayı süreçler arasında güvenle paylaşır.
    public static func makeContainer() -> ModelContainer {
        migrateLegacyStoreIfNeeded()
        #if CLIPS_CLOUDKIT_YES
        let cloud: ModelConfiguration.CloudKitDatabase = .automatic
        #else
        let cloud: ModelConfiguration.CloudKitDatabase = .none
        #endif
        let config = ModelConfiguration(
            "Clips",
            schema: schema,
            url: AppGroup.storeURL,
            allowsSave: true,
            cloudKitDatabase: cloud
        )
        do {
            return try ModelContainer(for: schema, configurations: [config])
        } catch {
            // Bozulmuş veritabanında uygulama açılabilsin diye bellekte çalış.
            let memory = ModelConfiguration("ClipsMemory", schema: schema, isStoredInMemoryOnly: true)
            // swiftlint:disable:next force_try
            return try! ModelContainer(for: schema, configurations: [memory])
        }
    }

    /// App Group sonradan açıldıysa: uygulamanın kendi klasöründeki eski veritabanı ve medyayı
    /// (grupta henüz veritabanı yoksa) ortak alana bir kez kopyalar. Eski dosyalar silinmez.
    static func migrateLegacyStoreIfNeeded() {
        guard AppGroup.isAvailable else { return }
        let fm = FileManager.default
        let legacy = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Clips", isDirectory: true)
        let target = AppGroup.rootURL
        guard legacy.standardizedFileURL != target.standardizedFileURL,
              fm.fileExists(atPath: legacy.appendingPathComponent("Clips.store").path),
              !fm.fileExists(atPath: AppGroup.storeURL.path) else { return }
        guard let items = try? fm.contentsOfDirectory(at: legacy, includingPropertiesForKeys: nil) else { return }
        var copied = 0
        for item in items {
            let dest = target.appendingPathComponent(item.lastPathComponent)
            if item.lastPathComponent == "Media",
               let media = try? fm.contentsOfDirectory(at: item, includingPropertiesForKeys: nil) {
                for file in media {
                    let d = AppGroup.mediaURL.appendingPathComponent(file.lastPathComponent)
                    if !fm.fileExists(atPath: d.path), (try? fm.copyItem(at: file, to: d)) != nil { copied += 1 }
                }
            } else if !fm.fileExists(atPath: dest.path), (try? fm.copyItem(at: item, to: dest)) != nil {
                copied += 1
            }
        }
        ClipLog.write("Eski veriler ortak alana taşındı: \(copied) dosya")
    }

    /// Aynı bağlantı zaten kayıtlı mı? (çöpe atılmamış)
    public static func existingClip(urlString: String, in context: ModelContext) -> Clip? {
        let normalized = normalize(urlString)
        guard !normalized.isEmpty else { return nil }
        var descriptor = FetchDescriptor<Clip>(predicate: #Predicate { $0.urlString == normalized && $0.isTrashed == false })
        descriptor.fetchLimit = 1
        return try? context.fetch(descriptor).first
    }

    /// Karşılaştırma için bağlantıyı sadeleştirir (sondaki /, #parça, utm_ parametreleri).
    public static func normalize(_ string: String) -> String {
        let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
        guard var comps = URLComponents(string: trimmed), comps.scheme != nil else { return trimmed }
        comps.fragment = nil
        comps.scheme = comps.scheme?.lowercased()
        comps.host = comps.host?.lowercased()
        if let items = comps.queryItems {
            let kept = items.filter { !$0.name.lowercased().hasPrefix("utm_") && $0.name != "fbclid" && $0.name != "igshid" }
            comps.queryItems = kept.isEmpty ? nil : kept
        }
        var out = comps.string ?? trimmed
        while out.hasSuffix("/") { out.removeLast() }
        return out
    }

    /// Verilen kimliklerdeki klipler (kayıt doğrulama ve bekleyen ayrıntılar için).
    public static func clips(ids: [UUID], in context: ModelContext) -> [Clip] {
        guard !ids.isEmpty else { return [] }
        let descriptor = FetchDescriptor<Clip>(predicate: #Predicate { ids.contains($0.id) })
        return (try? context.fetch(descriptor)) ?? []
    }

    /// Son klipler (widget için).
    public static func recentClips(limit: Int, in context: ModelContext) -> [Clip] {
        var descriptor = FetchDescriptor<Clip>(
            predicate: #Predicate { !$0.isTrashed && !$0.isArchived && !$0.isHidden },
            sortBy: [SortDescriptor(\.createdAt, order: .reverse)]
        )
        descriptor.fetchLimit = limit
        return (try? context.fetch(descriptor)) ?? []
    }

    /// Otomatik temizlik: düzenlenmemiş, sabitlenmemiş, favori olmayan eski klipleri çöpe atar;
    /// 30 günden eski çöpü kalıcı siler.
    @discardableResult
    public static func autoClean(olderThanDays days: Int, in context: ModelContext) -> Int {
        var count = 0
        if days > 0, let limit = Calendar.current.date(byAdding: .day, value: -days, to: Date()) {
            let descriptor = FetchDescriptor<Clip>(predicate: #Predicate { $0.isTrashed == false && $0.createdAt < limit })
            for clip in (try? context.fetch(descriptor)) ?? [] where !clip.isEdited && !clip.isPinned && !clip.isFavorite {
                clip.isTrashed = true
                clip.trashedAt = Date()
                count += 1
            }
        }
        if let trashLimit = Calendar.current.date(byAdding: .day, value: -30, to: Date()) {
            let trash = FetchDescriptor<Clip>(predicate: #Predicate { $0.isTrashed == true })
            for clip in (try? context.fetch(trash)) ?? [] where (clip.trashedAt ?? .distantPast) < trashLimit {
                clip.deleteFiles()
                context.delete(clip)
            }
        }
        try? context.save()
        return count
    }
}
