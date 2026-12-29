import Foundation
import SwiftData

/// Klasör: renk + SF Symbol ikon.
@Model
public final class Folder {
    public var id: UUID = UUID()
    public var name: String = ""
    public var colorHex: String = "#7B61FF"
    public var symbol: String = "folder.fill"
    public var createdAt: Date = Date()
    public var sortIndex: Int = 0

    @Relationship(deleteRule: .nullify, inverse: \Clip.folder)
    public var clips: [Clip]? = []

    public init(name: String, colorHex: String = "#7B61FF", symbol: String = "folder.fill") {
        self.id = UUID()
        self.name = name
        self.colorHex = colorHex
        self.symbol = symbol
        self.createdAt = Date()
    }

    public static let palette: [String] = ["#7B61FF", "#3D7BFF", "#00B8D9", "#2BC48A", "#FFB020", "#FF6B3D", "#FF3D7F", "#8E8E93"]
    public static let symbols: [String] = [
        "folder.fill", "star.fill", "heart.fill", "briefcase.fill", "house.fill", "book.fill",
        "cart.fill", "airplane", "gamecontroller.fill", "music.note", "camera.fill", "lightbulb.fill",
        "graduationcap.fill", "fork.knife", "car.fill", "map.fill"
    ]
}
