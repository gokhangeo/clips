import SwiftUI
import SwiftData
import ClipsKit

@main
struct ClipsApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var model = AppModel.shared
    @AppStorage(SettingsKey.appearance) private var appearance = Appearance.system.rawValue
    @AppStorage(SettingsKey.theme) private var themeRaw = AppTheme.lavender.rawValue

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .tint((AppTheme(rawValue: themeRaw) ?? .lavender).accent)
                .preferredColorScheme((Appearance(rawValue: appearance) ?? .system).colorScheme)
                .onOpenURL { url in model.handle(url: url) }
        }
        .modelContainer(model.container)
    }
}
