import Foundation
import WidgetKit

extension WidgetSnapshot {
    init(board: Board) {
        self.init(title: board.displayTitle, year: board.year, squares: board.snapshot)
    }
}

enum WidgetSync {
    /// Writes the current card for widgets and reloads them only if it changed.
    static func update(_ snapshot: WidgetSnapshot?) {
        guard WidgetSnapshot.store(snapshot) else { return }
        for kind in WidgetSnapshot.widgetKinds {
            WidgetCenter.shared.reloadTimelines(ofKind: kind)
        }
    }
}
