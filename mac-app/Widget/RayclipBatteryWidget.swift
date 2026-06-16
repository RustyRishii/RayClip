import SwiftUI
import WidgetKit

struct RayclipBatteryEntry: TimelineEntry {
    let date: Date
    let snapshot: BatterySnapshot
}

struct RayclipBatteryProvider: TimelineProvider {
    func placeholder(in context: Context) -> RayclipBatteryEntry {
        RayclipBatteryEntry(date: Date(), snapshot: BatterySnapshotStore.load())
    }

    func getSnapshot(in context: Context, completion: @escaping (RayclipBatteryEntry) -> Void) {
        completion(RayclipBatteryEntry(date: Date(), snapshot: BatterySnapshotStore.load()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<RayclipBatteryEntry>) -> Void) {
        let entry = RayclipBatteryEntry(date: Date(), snapshot: BatterySnapshotStore.load())
        let nextRefresh = Calendar.current.date(byAdding: .minute, value: 5, to: Date()) ?? Date()
        completion(Timeline(entries: [entry], policy: .after(nextRefresh)))
    }
}

struct RayclipBatteryWidgetView: View {
    let entry: RayclipBatteryEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Rayclip Battery")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.white)
                .lineLimit(1)

            BatteryRow(reading: entry.snapshot.local)
            BatteryRow(reading: entry.snapshot.peer)
        }
        .padding(16)
        .background(Color(red: 0.07, green: 0.07, blue: 0.07))
    }
}

private struct BatteryRow: View {
    let reading: BatteryReading

    private var percentText: String {
        guard let percent = reading.percent else { return "--%" }
        return "\(percent)%"
    }

    private var statusText: String {
        guard reading.percent != nil else { return "Waiting for update" }
        return reading.charging ? "Charging" : "On battery"
    }

    private var progress: Double {
        Double(reading.percent ?? 0) / 100.0
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(reading.name)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.white.opacity(0.82))
                        .lineLimit(1)
                    Text(statusText)
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.55))
                        .lineLimit(1)
                }
                Spacer(minLength: 8)
                Text(percentText)
                    .font(.system(size: 24, weight: .regular, design: .rounded))
                    .foregroundStyle(.white)
                    .monospacedDigit()
                    .lineLimit(1)
            }

            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.20))
                    Capsule()
                        .fill(Color.white)
                        .frame(width: max(0, proxy.size.width * progress))
                }
            }
            .frame(height: 5)
            .opacity(reading.percent == nil ? 0 : 1)
        }
    }
}

@main
struct RayclipBatteryWidget: Widget {
    let kind = BatterySnapshotStore.widgetKind

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: RayclipBatteryProvider()) { entry in
            RayclipBatteryWidgetView(entry: entry)
        }
        .configurationDisplayName("Rayclip Battery")
        .description("Shows the battery level of this Mac and your paired phone.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}
