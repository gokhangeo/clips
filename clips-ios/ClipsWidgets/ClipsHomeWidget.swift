import WidgetKit
import SwiftUI
import SwiftData
import ClipsKit

/// Widget'ta gösterilecek klip özeti (Sendable, süreçler arası güvenli).
struct ClipSnapshot: Identifiable, Sendable {
    let id: UUID
    let title: String
    let symbol: String
    let thumbnailPath: String?
}

struct ClipsEntry: TimelineEntry {
    let date: Date
    let clips: [ClipSnapshot]
    let total: Int
    let lastSummary: String?
}

struct ClipsProvider: TimelineProvider {
    func placeholder(in context: Context) -> ClipsEntry {
        ClipsEntry(date: Date(), clips: [
            ClipSnapshot(id: UUID(), title: "Örnek bağlantı", symbol: "link", thumbnailPath: nil),
            ClipSnapshot(id: UUID(), title: "Alışveriş listesi", symbol: "note.text", thumbnailPath: nil),
            ClipSnapshot(id: UUID(), title: "Fotoğraf", symbol: "photo.fill", thumbnailPath: nil)
        ], total: 42, lastSummary: nil)
    }

    func getSnapshot(in context: Context, completion: @escaping (ClipsEntry) -> Void) {
        completion(context.isPreview ? placeholder(in: context) : Self.loadEntry())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<ClipsEntry>) -> Void) {
        let entry = Self.loadEntry()
        completion(Timeline(entries: [entry], policy: .after(Date().addingTimeInterval(30 * 60))))
    }

    /// Ortak SwiftData deposundan son 3 klibi okur (App Group).
    static func loadEntry() -> ClipsEntry {
        let container = ClipStore.makeContainer()
        let context = ModelContext(container)
        let recent = ClipStore.recentClips(limit: 3, in: context).map { clip in
            ClipSnapshot(id: clip.id,
                         title: clip.displayTitle,
                         symbol: clip.kind == .link ? clip.linkKind.symbol : clip.kind.symbol,
                         thumbnailPath: clip.thumbnailURL?.path(percentEncoded: false))
        }
        let total = (try? context.fetchCount(FetchDescriptor<Clip>(predicate: #Predicate { $0.isTrashed == false }))) ?? 0
        return ClipsEntry(date: Date(), clips: recent, total: total, lastSummary: SharedFlags.lastSaveSummary)
    }
}

/// Ana ekran widget'ı (küçük + orta): büyük "+ Panodan Kaydet" düğmesi ve son 3 klip.
struct ClipsHomeWidget: Widget {
    let kind = "ClipsHomeWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: ClipsProvider()) { entry in
            ClipsHomeWidgetView(entry: entry)
                .containerBackground(for: .widget) {
                    LinearGradient(colors: [Color(red: 0.54, green: 0.36, blue: 1), Color(red: 0.24, green: 0.48, blue: 1)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing)
                }
        }
        .configurationDisplayName("Clips")
        .description("Panodakini tek dokunuşla kaydedin, son klipleri görün.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct ClipsHomeWidgetView: View {
    let entry: ClipsEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        switch family {
        case .systemMedium:
            HStack(spacing: 12) {
                pasteButton.frame(maxWidth: 130)
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(entry.clips) { clip in row(clip) }
                    if entry.clips.isEmpty {
                        Text("Henüz klip yok").font(.caption).foregroundStyle(.white.opacity(0.8))
                    }
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        default:
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Image(systemName: "paperclip").font(.headline.bold()).rotationEffect(.degrees(-35))
                    Spacer()
                    Text("\(entry.total)").font(.headline.monospacedDigit())
                }
                .foregroundStyle(.white)
                Spacer(minLength: 0)
                if let first = entry.clips.first {
                    Text(first.title).font(.caption2).foregroundStyle(.white.opacity(0.85)).lineLimit(1)
                }
                pasteButton
            }
        }
    }

    /// iOS 17 etkileşimli widget düğmesi. Widget süreci panoyu okuyamaz; intent uygulamayı kısa süre ön plana alır.
    private var pasteButton: some View {
        Button(intent: SaveFromPasteboardIntent()) {
            VStack(spacing: 4) {
                Image(systemName: "plus").font(.title2.weight(.heavy))
                Text("Panodan Kaydet").font(.caption.weight(.bold)).multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.8)
            }
            .foregroundStyle(Color(red: 0.36, green: 0.3, blue: 0.95))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.vertical, 6)
            .background(.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Panodan kaydet"))
    }

    private func row(_ clip: ClipSnapshot) -> some View {
        Link(destination: URL(string: "clips://clip/\(clip.id.uuidString)")!) {
            HStack(spacing: 8) {
                Group {
                    if let path = clip.thumbnailPath, let image = UIImage(contentsOfFile: path) {
                        Image(uiImage: image).resizable().scaledToFill()
                    } else {
                        Image(systemName: clip.symbol).font(.caption).foregroundStyle(.white)
                    }
                }
                .frame(width: 30, height: 30)
                .background(.white.opacity(0.2))
                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                Text(clip.title).font(.caption.weight(.semibold)).foregroundStyle(.white).lineLimit(2)
            }
        }
    }
}

/// Kilit ekranı widget'ı (yuvarlak + dikdörtgen + satır içi).
struct ClipsLockWidget: Widget {
    let kind = "ClipsLockWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: ClipsProvider()) { entry in
            ClipsLockWidgetView(entry: entry)
                .containerBackground(for: .widget) { Color.clear }
                .widgetURL(URL(string: "clips://paste"))
        }
        .configurationDisplayName("Clips · Kilit Ekranı")
        .description("Dokununca Clips açılır ve panoyu kaydeder.")
        .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

struct ClipsLockWidgetView: View {
    let entry: ClipsEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        switch family {
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                Image(systemName: "paperclip").font(.title3.bold()).rotationEffect(.degrees(-35))
            }
            .accessibilityLabel(Text("Clips: panodan kaydet"))
        case .accessoryInline:
            Label("\(entry.total) klip · Panodan kaydet", systemImage: "paperclip")
        default:
            VStack(alignment: .leading, spacing: 2) {
                Label("Clips", systemImage: "paperclip").font(.headline)
                Text(entry.clips.first?.title ?? String(localized: "Panodan kaydetmek için dokunun"))
                    .font(.caption).lineLimit(2)
            }
        }
    }
}
