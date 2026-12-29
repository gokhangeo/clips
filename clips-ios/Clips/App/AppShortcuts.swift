import AppIntents

/// Siri ve Kestirmeler'de hazır görünen kestirmeler (kurulum gerektirmez).
struct ClipsShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: SaveFromPasteboardIntent(),
            phrases: [
                "Panoyu \(.applicationName)'e kaydet",
                "\(.applicationName) panodan kaydet",
                "Save clipboard to \(.applicationName)"
            ],
            shortTitle: "Panodan Kaydet",
            systemImageName: "doc.on.clipboard"
        )
        AppShortcut(
            intent: SaveToClipsIntent(),
            phrases: [
                "\(.applicationName)'e kaydet",
                "Save to \(.applicationName)"
            ],
            shortTitle: "Clips'e Kaydet",
            systemImageName: "paperclip"
        )
    }

    static var shortcutTileColor: ShortcutTileColor { .purple }
}
