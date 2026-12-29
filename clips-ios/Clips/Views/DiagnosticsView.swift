import SwiftUI
import ClipsKit

/// Ayarlar > Tanılama: kestirme / widget / paylaş kayıtlarının günlüğü.
struct DiagnosticsView: View {
    @State private var log = ""

    var body: some View {
        ScrollView {
            Text(log.isEmpty ? "Günlük boş." : log)
                .font(.system(.caption, design: .monospaced))
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding()
        }
        .navigationTitle("Tanılama")
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                ShareLink(item: log.isEmpty ? "Günlük boş." : log) {
                    Image(systemName: "square.and.arrow.up")
                }
                Button(role: .destructive) {
                    ClipLog.clear()
                    reload()
                } label: {
                    Image(systemName: "trash")
                }
            }
        }
        .refreshable { reload() }
        .onAppear { reload() }
    }

    private func reload() {
        let lines = ClipLog.read().split(separator: "\n", omittingEmptySubsequences: true)
        log = lines.suffix(300).reversed().joined(separator: "\n")
    }
}
