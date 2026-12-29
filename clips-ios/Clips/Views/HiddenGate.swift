import SwiftUI
import LocalAuthentication

/// Gizli bölümü Face ID / Touch ID ya da iPhone şifresiyle açar.
struct HiddenGate: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @State private var unlocked = false
    @State private var failed = false

    var body: some View {
        Group {
            if unlocked {
                LogbookView(mode: .hidden)
            } else {
                VStack(spacing: 18) {
                    Image(systemName: "lock.fill").font(.system(size: 54)).foregroundStyle(Color.accentColor)
                    Text("Gizli").font(.title.bold())
                    if failed { Text("Kimlik doğrulanamadı").foregroundStyle(.secondary) }
                    Button { authenticate() } label: {
                        Label("Kilidi aç", systemImage: "faceid").frame(maxWidth: 220)
                    }.buttonStyle(.borderedProminent).controlSize(.large)
                    Button("Kapat") { dismiss() }
                }
                .padding()
            }
        }
        .task { authenticate() }
        .onChange(of: scenePhase) { _, phase in if phase != .active { unlocked = false } }
    }

    private func authenticate() {
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else { unlocked = true; return }
        context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: String(localized: "Gizli klipleri görmek için")) { ok, _ in
            Task { @MainActor in
                withAnimation { unlocked = ok; failed = !ok }
            }
        }
    }
}
