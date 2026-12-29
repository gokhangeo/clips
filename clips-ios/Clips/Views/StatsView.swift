import SwiftUI
import SwiftData
import ClipsKit

/// İstatistikler: toplam klip, seri, tür dağılımı, seviyeler.
struct StatsView: View {
    @Query(filter: #Predicate<Clip> { $0.isTrashed == false }) private var clips: [Clip]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appeared = false

    struct Level {
        let name: LocalizedStringKey
        let symbol: String
        let minimum: Int
    }

    static let levels: [Level] = [
        Level(name: "Kağıt Kesiği", symbol: "scissors", minimum: 0),
        Level(name: "Ataç Çırağı", symbol: "paperclip", minimum: 10),
        Level(name: "Kupür Avcısı", symbol: "newspaper", minimum: 50),
        Level(name: "Arşiv Memuru", symbol: "archivebox", minimum: 150),
        Level(name: "Koleksiyoncu", symbol: "books.vertical", minimum: 400),
        Level(name: "Kütüphaneci", symbol: "building.columns", minimum: 800),
        Level(name: "Her Şeyi Bilen", symbol: "brain.head.profile", minimum: 1500)
    ]

    private var levelIndex: Int {
        Self.levels.lastIndex { clips.count >= $0.minimum } ?? 0
    }

    private var streak: (current: Int, best: Int) {
        let calendar = Calendar.current
        let days = Set(clips.map { calendar.startOfDay(for: $0.createdAt) })
        var current = 0
        var day = calendar.startOfDay(for: Date())
        if !days.contains(day) { day = calendar.date(byAdding: .day, value: -1, to: day) ?? day }
        while days.contains(day) {
            current += 1
            day = calendar.date(byAdding: .day, value: -1, to: day) ?? day
        }
        var best = 0, run = 0
        var previous: Date?
        for d in days.sorted() {
            if let p = previous, calendar.date(byAdding: .day, value: 1, to: p) == d { run += 1 } else { run = 1 }
            best = max(best, run)
            previous = d
        }
        return (current, best)
    }

    private var distribution: [(ClipKind, Int)] {
        ClipKind.allCases.map { kind in (kind, clips.filter { $0.kind == kind }.count) }
            .filter { $0.1 > 0 }
            .sorted { $0.1 > $1.1 }
    }

    var body: some View {
        let level = Self.levels[levelIndex]
        let next = levelIndex + 1 < Self.levels.count ? Self.levels[levelIndex + 1] : nil
        ScrollView {
            VStack(spacing: 16) {
                VStack(spacing: 10) {
                    Image(systemName: level.symbol)
                        .font(.system(size: 52, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 110, height: 110)
                        .background(Circle().fill(Color.accentColor.gradient))
                        .symbolEffect(.bounce, value: appeared)
                    Text(level.name).font(.title2.bold())
                    if let next {
                        let span = Double(next.minimum - level.minimum)
                        let progress = Double(clips.count - level.minimum) / max(span, 1)
                        ProgressView(value: appeared ? progress : 0)
                            .animation(reduceMotion ? nil : .easeOut(duration: 1), value: appeared)
                            .padding(.horizontal, 40)
                        Text("Sonraki seviye: \(Text(next.name)) · \(next.minimum - clips.count) klip kaldı")
                            .font(.caption).foregroundStyle(.secondary)
                    } else {
                        Text("En yüksek seviyedesiniz!").font(.caption).foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding()
                .background(.background.secondary, in: RoundedRectangle(cornerRadius: 22, style: .continuous))

                HStack(spacing: 12) {
                    statTile("Toplam", "\(clips.count)", "tray.full.fill")
                    statTile("Seri", "\(streak.current) gün", "flame.fill")
                    statTile("En iyi", "\(streak.best) gün", "trophy.fill")
                }

                VStack(alignment: .leading, spacing: 10) {
                    Text("Tür dağılımı").font(.headline)
                    let maxCount = distribution.map(\.1).max() ?? 1
                    ForEach(distribution, id: \.0) { kind, count in
                        HStack {
                            Label(kind.title, systemImage: kind.symbol).font(.subheadline).frame(width: 120, alignment: .leading)
                            GeometryReader { proxy in
                                Capsule().fill(Color.accentColor.gradient)
                                    .frame(width: appeared ? proxy.size.width * CGFloat(count) / CGFloat(maxCount) : 0)
                                    .animation(reduceMotion ? nil : .spring(response: 0.7, dampingFraction: 0.8), value: appeared)
                            }
                            .frame(height: 12)
                            Text("\(count)").font(.caption.monospacedDigit()).frame(width: 36, alignment: .trailing)
                        }
                        .accessibilityElement(children: .combine)
                    }
                    if distribution.isEmpty { Text("Henüz klip yok.").foregroundStyle(.secondary) }
                }
                .padding()
                .background(.background.secondary, in: RoundedRectangle(cornerRadius: 22, style: .continuous))

                VStack(alignment: .leading, spacing: 8) {
                    Text("Seviyeler").font(.headline)
                    ForEach(Array(Self.levels.enumerated()), id: \.offset) { index, item in
                        HStack {
                            Image(systemName: item.symbol).frame(width: 28)
                            Text(item.name)
                            Spacer()
                            Text("\(item.minimum)+").foregroundStyle(.secondary).monospacedDigit()
                        }
                        .opacity(index <= levelIndex ? 1 : 0.45)
                        .font(.subheadline)
                    }
                }
                .padding()
                .background(.background.secondary, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            }
            .padding()
        }
        .navigationTitle("İstatistikler")
        .onAppear { appeared = true }
    }

    private func statTile(_ title: LocalizedStringKey, _ value: String, _ symbol: String) -> some View {
        VStack(spacing: 6) {
            Image(systemName: symbol).foregroundStyle(.tint)
            Text(value).font(.headline.monospacedDigit()).contentTransition(.numericText())
            Text(title).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 14)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}
