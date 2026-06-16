import Foundation
import IOKit.ps

enum MacBatteryMonitor {
    struct Status: Equatable {
        let percent: Int
        let charging: Bool
    }

    static func currentStatus() -> Status? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else {
            return nil
        }

        for source in sources {
            guard let description = IOPSGetPowerSourceDescription(info, source)?
                .takeUnretainedValue() as? [String: Any],
                  let current = description[kIOPSCurrentCapacityKey as String] as? Int,
                  let maxCapacity = description[kIOPSMaxCapacityKey as String] as? Int,
                  maxCapacity > 0 else {
                continue
            }
            let state = description[kIOPSPowerSourceStateKey as String] as? String
            let charging = (description[kIOPSIsChargingKey as String] as? Bool)
                ?? (state == kIOPSACPowerValue)
            let percent = Int((Double(current) / Double(maxCapacity) * 100).rounded())
            return Status(percent: Swift.min(Swift.max(percent, 0), 100), charging: charging)
        }
        return nil
    }
}
