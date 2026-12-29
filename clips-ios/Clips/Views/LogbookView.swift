import SwiftUI
import SwiftData
import ClipsKit

/// Arşiv (Logbook) ve Çöp Kutusu.
struct LogbookView: View {
    enum Mode { case archive, trash, hidden }
    let mode: Mode

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query(sort: \Clip.modifiedAt, order: .reverse) private var all: [Clip]
    @State private var confirmEmpty = false

    private var clips: [Clip] {
        switch mode {
        case .archive: all.filter { $0.isArchived && !$0.isTrashed && !$0.isHidden }
        case .hidden: all.filter { $0.isHidden && !$0.isTrashed }
        case .trash: all.filter(\.isTrashed)
        }
    }

    var body: some View {
        NavigationStack {
            List {
                if clips.isEmpty {
                    EmptyStateView(symbol: mode == .archive ? "archivebox" : mode == .hidden ? "lock" : "trash",
                                   title: mode == .archive ? "Logbook boş" : mode == .hidden ? "Gizli bölüm boş" : "Çöp kutusu boş",
                                   message: mode == .archive ? "Arşivlediğiniz klipler burada saklanır." : mode == .hidden ? "Bir klibe basılı tutup Gizle deyin." : "Silinen klipler 30 gün burada kalır.")
                        .listRowBackground(Color.clear)
                }
                ForEach(groupedDays, id: \.0) { day, items in
                    Section(day.formatted(date: .complete, time: .omitted)) {
                        ForEach(items) { clip in
                            ClipRow(clip: clip)
                                .contentShape(Rectangle())
                                .onTapGesture { if mode == .hidden { ClipActions.copy(clip); Haptics.success() } }
                                .swipeActions(edge: .leading) {
                                    Button { restore(clip) } label: { Label(mode == .hidden ? "Göster" : "Geri al", systemImage: mode == .hidden ? "lock.open" : "arrow.uturn.backward") }.tint(.green)
                                }
                                .swipeActions(edge: .trailing) {
                                    Button(role: .destructive) { deleteForever(clip) } label: { Label("Kalıcı sil", systemImage: "trash.slash") }
                                }
                        }
                    }
                }
            }
            .navigationTitle(mode == .archive ? "Arşiv (Logbook)" : mode == .hidden ? "Gizli" : "Çöp Kutusu")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Kapat") { dismiss() } }
                if mode == .trash && !clips.isEmpty {
                    ToolbarItem(placement: .destructiveAction) {
                        Button("Boşalt", role: .destructive) { confirmEmpty = true }
                    }
                }
            }
            .confirmationDialog("Çöp kutusu boşaltılsın mı?", isPresented: $confirmEmpty, titleVisibility: .visible) {
                Button("Hepsini kalıcı sil", role: .destructive) { clips.forEach(deleteForever) }
            } message: {
                Text("Bu işlem geri alınamaz.")
            }
        }
    }

    private var groupedDays: [(Date, [Clip])] {
        let calendar = Calendar.current
        let groups = Dictionary(grouping: clips) { calendar.startOfDay(for: mode == .trash ? ($0.trashedAt ?? $0.modifiedAt) : $0.modifiedAt) }
        return groups.sorted { $0.key > $1.key }.map { ($0.key, $0.value) }
    }

    private func restore(_ clip: Clip) {
        withAnimation {
            if mode == .archive { clip.isArchived = false } else if mode == .hidden { clip.isHidden = false } else { clip.isTrashed = false; clip.trashedAt = nil }
        }
        try? context.save()
        Haptics.success()
    }

    private func deleteForever(_ clip: Clip) {
        clip.deleteFiles()
        context.delete(clip)
        try? context.save()
    }
}
