import SwiftUI
import SwiftData
import UIKit
import ClipsKit

/// Uygulama genel durumu: bekleyen eylemler, animasyon tetikleyicileri, bildirimler.
@MainActor
@Observable
final class AppModel {
    static let shared = AppModel()

    /// Ortak SwiftData kapsayıcısı (App Group içindeki veritabanı).
    let container: ModelContainer = ClipStore.makeContainer()
    var context: ModelContext { container.mainContext }

    enum PendingAction: Equatable {
        case pasteSave, newNote, search
    }

    struct Toast: Equatable, Identifiable {
        let id = UUID()
        var message: String
        var symbol: String
        var isWarning = false
    }

    /// Yeni kaydedilen klibin kategori çipine "uçması" için.
    struct Flight: Equatable, Identifiable {
        let id = UUID()
        var kind: ClipKind
        var category: ClipCategory
    }

    var pendingAction: PendingAction?
    var toast: Toast?
    var flight: Flight?
    /// Sayacı zıplatılacak çip.
    var bumpedCategory: ClipCategory?
    var bumpToken = 0
    var confettiToken = 0
    /// Widget / Kontrol Merkezi'nden gelindi: kaydedince "Kaydedildi" ekranında kal.
    var savedScreen: SavedScreen?
    var isSaving = false
    var selectedCategory: ClipCategory = .all
    var openClipID: UUID?
    var searchActivated = false
    var showComposer = false

    struct SavedScreen: Equatable, Identifiable {
        let id = UUID()
        var message: String
        var symbol: String
    }

    private init() {}

    // MARK: Dış tetikleyiciler

    func handle(shortcutType type: String) {
        if type.hasSuffix(".paste") { pendingAction = .pasteSave }
        else if type.hasSuffix(".note") { pendingAction = .newNote }
        else if type.hasSuffix(".search") { pendingAction = .search }
    }

    /// clips://paste, clips://new, clips://search, clips://clip/<uuid>
    /// PasteButton ve sürükle-bırak sağlayıcılarını kaydeder.
    func savePasted(_ boxes: [ProviderBox]) {
        Task { await save(boxes: boxes, context: context) }
    }

    func handle(url: URL) {
        guard url.scheme == "clips" else { return }
        switch url.host() {
        case "paste": pendingAction = .pasteSave
        case "new": pendingAction = .newNote
        case "search": pendingAction = .search
        case "clip":
            if let id = UUID(uuidString: url.lastPathComponent) { openClipID = id }
        default: break
        }
    }

    /// Uygulama ön plana geldiğinde çağrılır.
    func processPending(context: ModelContext) {
        if SharedFlags.pendingPasteSave {
            // Widget / Kontrol Merkezi / Siri'den "Panodan Kaydet".
            SharedFlags.pendingPasteSave = false
            Task { await savePasteboard(context: context, stayOnSavedScreen: true) }
            return
        }
        guard let action = pendingAction else { return }
        pendingAction = nil
        switch action {
        case .pasteSave:
            Task { await savePasteboard(context: context, stayOnSavedScreen: false) }
        case .newNote:
            showComposer = true
        case .search:
            searchActivated = true
        }
    }

    /// Kestirmenin hızlı kaydettiği bağlantıların eksik başlık / küçük resimlerini tamamlar.
    private var isEnriching = false
    func enrichPending(context: ModelContext) {
        let ids = SharedFlags.pendingMetadataIDs
        guard !ids.isEmpty, !isEnriching else { return }
        let clips = ClipStore.clips(ids: ids, in: context)
        // Silinmiş kliplerin kimliklerini listeden at.
        let found = Set(clips.map(\.id))
        for id in ids where !found.contains(id) { SharedFlags.removePendingMetadata(id) }
        guard !clips.isEmpty else { return }
        isEnriching = true
        Task {
            await ClipSaver(context: context).enrichLinks(clips)
            isEnriching = false
        }
    }

    // MARK: Kaydetme

    /// Panoyu okur ve kaydeder. Uygulama ön plandayken çağrılmalıdır.
    func savePasteboard(context: ModelContext, stayOnSavedScreen: Bool) async {
        let pasteboard = UIPasteboard.general
        guard pasteboard.numberOfItems > 0 else {
            show(Toast(message: String(localized: "Pano boş"), symbol: "clipboard", isWarning: true))
            Haptics.warning()
            return
        }
        let boxes = pasteboard.itemProviders.map(ProviderBox.init)
        await save(boxes: boxes, context: context, stayOnSavedScreen: stayOnSavedScreen)
    }

    func save(boxes: [ProviderBox], context: ModelContext, stayOnSavedScreen: Bool = false) async {
        isSaving = true
        defer { isSaving = false }
        let inputs = await ItemLoader.inputs(from: boxes)
        await save(inputs: inputs, context: context, stayOnSavedScreen: stayOnSavedScreen)
    }

    func save(inputs: [ClipInput], context: ModelContext, options: ClipSaver.Options = .init(), stayOnSavedScreen: Bool = false) async {
        let saver = ClipSaver(context: context)
        let outcome = await saver.save(inputs, options: options)
        report(outcome, stayOnSavedScreen: stayOnSavedScreen)
    }

    func report(_ outcome: ClipSaver.Outcome, stayOnSavedScreen: Bool) {
        if let clip = outcome.saved.first {
            let category = ClipCategory.category(for: clip.kind)
            flight = Flight(kind: clip.kind, category: category)
            confettiToken += 1
            Haptics.success()
            if stayOnSavedScreen {
                savedScreen = SavedScreen(message: outcome.summary, symbol: clip.kind.symbol)
            } else {
                show(Toast(message: outcome.summary, symbol: clip.kind.symbol))
            }
        } else if !outcome.duplicates.isEmpty {
            Haptics.warning()
            let toast = Toast(message: outcome.summary, symbol: "exclamationmark.circle.fill", isWarning: true)
            if stayOnSavedScreen {
                savedScreen = SavedScreen(message: outcome.summary, symbol: "checkmark.seal")
            } else {
                show(toast)
            }
        } else {
            Haptics.warning()
            show(Toast(message: outcome.summary, symbol: "tray", isWarning: true))
        }
    }

    /// Uçuş animasyonu çipe varınca sayacı zıplat.
    func landFlight() {
        if let flight {
            bumpedCategory = flight.category
            bumpToken += 1
        }
        flight = nil
    }

    func show(_ toast: Toast) {
        self.toast = toast
        let id = toast.id
        Task {
            try? await Task.sleep(for: .seconds(2.6))
            if self.toast?.id == id { self.toast = nil }
        }
    }
}
