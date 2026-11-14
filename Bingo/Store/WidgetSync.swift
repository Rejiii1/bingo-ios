import Foundation
import WidgetKit

enum WidgetSync {
    /// Writes the current card for widgets and reloads them only if it changed.
    static func update(_ snapshot: WidgetSnapshot?) {
        guard WidgetSnapshot.store(snapshot) else { return }
        for kind in WidgetSnapshot.widgetKinds {
            WidgetCenter.shared.reloadTimelines(ofKind: kind)
        }
    }
}
