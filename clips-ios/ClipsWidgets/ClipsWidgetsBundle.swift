import WidgetKit
import SwiftUI

@main
struct ClipsWidgetsBundle: WidgetBundle {
    var body: some Widget {
        ClipsHomeWidget()
        ClipsLockWidget()
        if #available(iOS 18.0, *) {
            ClipsPasteControl()
        }
    }
}
