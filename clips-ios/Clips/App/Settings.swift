import SwiftUI
import UIKit

enum SettingsKey {
    static let appearance = "settings.appearance"
    static let theme = "settings.theme"
    static let haptics = "settings.haptics"
    static let funMode = "settings.funMode"
    static let layout = "settings.layout"
    static let sort = "settings.sort"
    static let autoClean = "settings.autoCleanDays"
    static let onboarded = "settings.onboarded"
}

enum Appearance: String, CaseIterable, Identifiable {
    case system, light, dark
    var id: String { rawValue }
    var title: LocalizedStringKey {
        switch self {
        case .system: "Sistem"
        case .light: "Açık"
        case .dark: "Koyu"
        }
    }
    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

/// En az 8 renk teması.
enum AppTheme: String, CaseIterable, Identifiable {
    case lavender, ocean, mint, sunset, rose, lemon, graphite, canary

    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .lavender: "Lavanta"
        case .ocean: "Okyanus"
        case .mint: "Nane"
        case .sunset: "Gün Batımı"
        case .rose: "Gül"
        case .lemon: "Limon"
        case .graphite: "Grafit"
        case .canary: "Kanarya"
        }
    }

    var colors: [Color] {
        switch self {
        case .lavender: [Color(hex: "#8A5CFF"), Color(hex: "#3D7BFF")]
        case .ocean: [Color(hex: "#00B8D9"), Color(hex: "#2F6BFF")]
        case .mint: [Color(hex: "#2BC48A"), Color(hex: "#0FA3A3")]
        case .sunset: [Color(hex: "#FF8A3D"), Color(hex: "#FF3D7F")]
        case .rose: [Color(hex: "#FF5C8A"), Color(hex: "#B84DFF")]
        case .lemon: [Color(hex: "#F5C400"), Color(hex: "#FF9F1C")]
        case .graphite: [Color(hex: "#5B6170"), Color(hex: "#23262E")]
        case .canary: [Color(hex: "#FFD200"), Color(hex: "#0A2A66")]
        }
    }

    var accent: Color {
        switch self {
        case .lemon: Color(hex: "#E0A800")
        case .canary: Color(hex: "#1A3F8F")
        default: colors[0]
        }
    }

    var gradient: LinearGradient {
        LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

enum LayoutMode: String, CaseIterable, Identifiable {
    case grid, list
    var id: String { rawValue }
}

enum SortMode: String, CaseIterable, Identifiable {
    case newest, oldest, type
    var id: String { rawValue }
    var title: LocalizedStringKey {
        switch self {
        case .newest: "En yeni"
        case .oldest: "En eski"
        case .type: "Türe göre"
        }
    }
}

/// Alternatif uygulama ikonları (Assets.xcassets içinde).
enum AppIconChoice: String, CaseIterable, Identifiable {
    case primary = "AppIcon"
    case night = "AppIcon-Gece"
    case sun = "AppIcon-Gunes"
    case mint = "AppIcon-Nane"

    var id: String { rawValue }
    var alternateName: String? { self == .primary ? nil : rawValue }
    var title: LocalizedStringKey {
        switch self {
        case .primary: "Mor-Mavi"
        case .night: "Gece"
        case .sun: "Güneş"
        case .mint: "Nane"
        }
    }
    var preview: [Color] {
        switch self {
        case .primary: [Color(hex: "#8A5CFF"), Color(hex: "#3D7BFF")]
        case .night: [Color(hex: "#1B1F3B"), Color(hex: "#0B0D1A")]
        case .sun: [Color(hex: "#FFB020"), Color(hex: "#FF3D7F")]
        case .mint: [Color(hex: "#2BC48A"), Color(hex: "#0FA3A3")]
        }
    }
}

enum Haptics {
    static var enabled: Bool {
        UserDefaults.standard.object(forKey: SettingsKey.haptics) as? Bool ?? true
    }

    @MainActor static func success() {
        guard enabled else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    @MainActor static func warning() {
        guard enabled else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
    }

    @MainActor static func tap() {
        guard enabled else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }
}

extension Color {
    init(hex: String) {
        var value: UInt64 = 0
        Scanner(string: hex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))).scanHexInt64(&value)
        self.init(red: Double((value >> 16) & 0xFF) / 255,
                  green: Double((value >> 8) & 0xFF) / 255,
                  blue: Double(value & 0xFF) / 255)
    }
}
