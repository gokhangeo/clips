import AppIntents
import ClipsKit

/// Widget, Kontrol Merkezi ve Siri'deki "Panodan Kaydet" düğmesi.
///
/// ÖNEMLİ: Widget ve Kontrol Merkezi süreçleri UIPasteboard'u OKUYAMAZ (iOS güvenlik kuralı).
/// Bu yüzden bu intent `openAppWhenRun = true` ile uygulamayı kısa süreliğine ön plana alır:
///   1. perform() ortak App Group ayarına "panodan kaydet bekliyor" işaretini yazar
///      (intent widget sürecinde çalışsa bile uygulama bu işareti görür),
///   2. sistem uygulamayı açar; uygulama ön plana gelince işareti okur, panoyu okur,
///      kaydetme animasyonunu oynatır ve kendini kapatmak yerine "Kaydedildi" ekranında kalır
///      (iOS uygulamaların kendini kapatmasına izin vermez; kullanıcı yukarı kaydırıp çıkar).
/// `ForegroundContinuableIntent` (önce arka planda başlayıp sonra ön plana isteyen intent) yerine
/// doğrudan `openAppWhenRun` seçildi: panoyu okuyacak olan zaten uygulama, arada bir adım gereksiz ve
/// bu yol iOS 17'den itibaren widget, Kontrol Merkezi, Siri ve Eylem Düğmesi'nde aynı çalışıyor.
struct SaveFromPasteboardIntent: AppIntent {
    static var title: LocalizedStringResource { "Panodan Kaydet" }
    static var description: IntentDescription { IntentDescription("Clips'i açar ve panodaki içeriği otomatik kaydeder.") }
    static var openAppWhenRun: Bool { true }

    init() {}

    @MainActor
    func perform() async throws -> some IntentResult {
        SharedFlags.pendingPasteSave = true
        return .result()
    }
}

/// Uygulamayı belirli bir ekranla açar (hızlı eylemler ve widget için).
struct OpenClipsIntent: AppIntent {
    static var title: LocalizedStringResource { "Clips'i Aç" }
    static var openAppWhenRun: Bool { true }

    init() {}

    @MainActor
    func perform() async throws -> some IntentResult {
        .result()
    }
}
