import WidgetKit
import SwiftUI
import AppIntents

/// iOS 18 Kontrol Merkezi düğmesi: "Panodan Kaydet".
/// Kontrol Merkezi de panoyu okuyamaz; SaveFromPasteboardIntent uygulamayı açar, uygulama kaydeder.
@available(iOS 18.0, *)
struct ClipsPasteControl: ControlWidget {
    static let kind = "ClipsPasteControl"

    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: Self.kind) {
            ControlWidgetButton(action: SaveFromPasteboardIntent()) {
                Label("Panodan Kaydet", systemImage: "doc.on.clipboard")
            }
        }
        .displayName("Panodan Kaydet")
        .description("Panodaki içeriği Clips'e kaydeder.")
    }
}
