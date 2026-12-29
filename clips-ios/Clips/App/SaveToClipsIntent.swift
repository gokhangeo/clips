import AppIntents
import SwiftUI
import SwiftData
import UniformTypeIdentifiers
import ClipsKit

/// "Clips'e Kaydet" — uygulama AÇILMADAN çalışır (openAppWhenRun = false).
///
/// iOS bir uygulamanın panoyu arka planda okumasına izin vermez. Bu yüzden panoyu Kestirmeler okur:
/// "Panoyu Al" eylemi + bu intent. Kestirmeler içeriği (metin, bağlantı, resim, GIF, video, dosya)
/// buraya parametre olarak verir; Clips yalnızca aldığını kaydeder ve kısa bir snippet döner.
///
/// 1.x düzeltmesi (Arkaya Dokun "kaydedildi" deyip kaydetmeme sorunu):
///  • Intent artık YALNIZCA ana uygulama hedefinde. Önceden widget eklentisinde de derleniyordu ve iOS
///    zaman zaman onu düşük bellekli widget sürecinde çalıştırıyordu.
///  • Uygulamanın kendi veritabanı bağlamı (AppModel.shared) kullanılır: uygulama açıksa liste anında güncellenir.
///  • Önce ham klip hemen kaydedilip diskte doğrulanır; bağlantı başlığı/resmi gibi yavaş işler SONRA yapılır.
///    Süreç o sırada dondurulsa bile klip kaybolmaz; eksik ayrıntılar uygulama açılınca tamamlanır.
///  • Kaydedilemezse "Kaydedilemedi" denir; asla yanlışlıkla "kaydedildi" denmez.
struct SaveToClipsIntent: AppIntent {
    static var title: LocalizedStringResource { "Clips'e Kaydet" }
    static var description: IntentDescription { IntentDescription("Verilen metni, bağlantıyı veya dosyaları Clips'e kaydeder. Kestirmeler'deki \"Panoyu Al\" eylemiyle birlikte kullanın.") }
    static var openAppWhenRun: Bool { false }

    @Parameter(title: "Dosyalar")
    var files: [IntentFile]?

    @Parameter(title: "Metin")
    var text: String?

    static var parameterSummary: some ParameterSummary {
        Summary("\(\.$files) ve \(\.$text) Clips'e kaydet")
    }

    init() {}

    init(text: String) {
        self.text = text
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog & ShowsSnippetView {
        ClipLog.write("Kestirme başladı: dosya=\(files?.count ?? 0) metin=\(text?.count ?? 0)")

        // 1) Girdileri hemen belleğe/App Group'a al (Kestirmeler'in geçici dosyaları sonra silinir).
        var inputs: [ClipInput] = []
        if let text, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            inputs.append(.text(text))
        }
        for file in files ?? [] {
            inputs.append(Self.input(from: file))
        }
        guard !inputs.isEmpty else {
            ClipLog.write("Pano boş geldi")
            return Self.reply("Pano boş görünüyor", symbol: "clipboard", warning: true)
        }

        // 2) Çift dokunma koruması.
        let fingerprint = Self.fingerprint(inputs)
        if SharedFlags.isRecentDuplicate(fingerprint, within: 5) {
            ClipLog.write("Aynı içerik 5 sn içinde tekrar geldi, atlandı")
            return Self.reply("Zaten kaydedildi", symbol: "checkmark.seal", warning: false)
        }

        // 3) Hızlı kayıt: bağlantı ayrıntısı beklenmeden yaz + açık save().
        let context = AppModel.shared.context
        let saver = ClipSaver(context: context)
        let outcome = await saver.save(inputs, options: ClipSaver.Options(fetchLinkMetadata: false))

        if let error = outcome.saveError {
            ClipLog.write("Kestirme: kaydedilemedi (\(error))")
            return Self.reply(outcome.summary, symbol: "xmark.octagon", warning: true)
        }

        // 4) Diskte gerçekten var mı? Ayrı bir bağlamla yeniden oku.
        let ids = outcome.saved.map(\.id)
        if !ids.isEmpty {
            let found = ClipStore.clips(ids: ids, in: ModelContext(AppModel.shared.container)).count
            ClipLog.write("Doğrulama: \(found)/\(ids.count) diskte")
            if found < ids.count {
                return Self.reply("Kaydedilemedi", symbol: "xmark.octagon", warning: true)
            }
            SharedFlags.markRecent(fingerprint)
        }

        // 5) Yavaş iş: bağlantı başlığı / resmi. Yarıda kalırsa uygulama açılınca tamamlanır.
        let links = outcome.saved.filter { $0.kind == .link }
        if !links.isEmpty {
            SharedFlags.addPendingMetadata(links.map(\.id))
            await saver.enrichLinks(links, timeout: 6)
        }

        let summary = outcome.summary
        let symbol = outcome.saved.first?.kind.symbol ?? (outcome.duplicates.isEmpty ? "tray" : "checkmark.seal")
        let duplicate = outcome.saved.isEmpty && !outcome.duplicates.isEmpty
        ClipLog.write("Kestirme bitti: \(summary)")
        return Self.reply(summary, symbol: symbol, warning: duplicate)
    }

    @MainActor
    private static func reply(_ message: String, symbol: String, warning: Bool) -> some IntentResult & ProvidesDialog & ShowsSnippetView {
        .result(dialog: IntentDialog(stringLiteral: message),
                view: SavedSnippetView(message: message, symbol: symbol, isDuplicate: warning))
    }

    /// Süreçler arasında aynı kalan basit parmak izi (hashValue her süreçte farklıdır, kullanılmaz).
    static func fingerprint(_ inputs: [ClipInput]) -> String {
        inputs.map { input -> String in
            switch input {
            case .text(let t): return "t:\(t.count):\(t.prefix(120))"
            case .url(let u): return "u:\(u.absoluteString)"
            case .file(let u, let name):
                let size = (try? FileManager.default.attributesOfItem(atPath: u.path)[.size] as? Int) ?? 0
                return "f:\(name):\(size)"
            case .data(let d, let type, _):
                return "d:\(type):\(d.count):\(d.prefix(48).base64EncodedString())"
            }
        }.joined(separator: "|")
    }

    /// Kestirmeler metni ve bağlantıları da dosya olarak verebilir (.txt / .url); bunları metne çevir.
    /// Dosya yolu varsa kayıt sırasında hemen App Group'a kopyalanır (intent bitmeden).
    static func input(from file: IntentFile) -> ClipInput {
        let type = file.type ?? UTType(filenameExtension: (file.filename as NSString).pathExtension) ?? .data
        if let t = ClipSaver.textFromRich(type, data: file.data) { return .text(t) }
        if type == .url,
           let string = String(data: file.data, encoding: .utf8) {
            return .text(string)
        }
        if let url = file.fileURL {
            return .file(url, suggestedName: file.filename)
        }
        return .data(file.data, type: type.identifier, suggestedName: file.filename)
    }
}

/// Kaydetme sonrası Kestirmeler / Siri'de görünen küçük kart.
struct SavedSnippetView: View {
    let message: String
    let symbol: String
    let isDuplicate: Bool

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: isDuplicate ? "exclamationmark.circle.fill" : symbol)
                .font(.title2.weight(.semibold))
                .foregroundStyle(.white)
                .frame(width: 48, height: 48)
                .background(
                    LinearGradient(colors: [Color(red: 0.48, green: 0.38, blue: 1), Color(red: 0.24, green: 0.48, blue: 1)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing),
                    in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                )
            VStack(alignment: .leading, spacing: 2) {
                Text(message).font(.headline)
                Text("Clips").font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding()
    }
}
