import Foundation
import WidgetKit

enum BatteryWidgetReloader {
    static func reload() {
        WidgetCenter.shared.reloadTimelines(ofKind: BatterySnapshotStore.widgetKind)
    }
}
