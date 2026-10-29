//
//  Untitled2WidgetExtension.swift
//  Untitled2WidgetExtension
//

import WidgetKit
import SwiftUI

// MARK: - Snapshot (written by the app into the shared App Group container)

/// The small, device-only summary the board writes for the home screen.
/// No network, no background tricks — just the numbers already on the device.
struct WidgetSnapshot: Codable {
    var teamName: String
    var debt: Double
    var committedHours: Double
    var availableHours: Double
    var isOverCapacity: Bool
    var topOverdueTitle: String?
    var topOverdueDays: Int?

    static func load() -> WidgetSnapshot? {
        guard let defaults = UserDefaults(suiteName: "group.com.organizationName.Untitled2.shared"),
              let data = defaults.data(forKey: "capacityos.widget.snapshot.v1"),
              let snapshot = try? JSONDecoder().decode(WidgetSnapshot.self, from: data)
        else { return nil }
        return snapshot
    }

    /// "12.5" or "12" — hours, kept readable at widget size.
    var debtText: String {
        let value = max(0, debt)
        return value.truncatingRemainder(dividingBy: 1) == 0 ? String(Int(value)) : String(format: "%.1f", value)
    }
}

// MARK: - Timeline

struct DebtEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot?
}

struct DebtProvider: TimelineProvider {
    func placeholder(in context: Context) -> DebtEntry {
        DebtEntry(date: Date(), snapshot: nil)
    }

    func getSnapshot(in context: Context, completion: @escaping (DebtEntry) -> Void) {
        completion(DebtEntry(date: Date(), snapshot: WidgetSnapshot.load()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<DebtEntry>) -> Void) {
        // One entry, refreshed when the system asks again. No background refresh tricks.
        let entry = DebtEntry(date: Date(), snapshot: WidgetSnapshot.load())
        completion(Timeline(entries: [entry], policy: .atEnd))
    }
}

// MARK: - Views

private extension WidgetSnapshot {
    var statusWord: String { isOverCapacity ? "Over Capacity" : "On Plan" }
    var statusColor: Color { isOverCapacity ? .red : .green }
}

struct DebtWidgetSmallView: View {
    let snapshot: WidgetSnapshot?

    var body: some View {
        if let snapshot {
            VStack(alignment: .leading, spacing: 4) {
                Text(snapshot.teamName.uppercased())
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer(minLength: 0)
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text(snapshot.isOverCapacity ? "+\(snapshot.debtText)" : "0")
                        .font(.system(size: 38, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(snapshot.isOverCapacity ? Color.red : Color.green)
                    if snapshot.isOverCapacity {
                        Text("h")
                            .font(.headline.weight(.semibold))
                            .foregroundStyle(snapshot.isOverCapacity ? Color.red : Color.green)
                    }
                }
                Text(snapshot.statusWord)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(snapshot.statusColor)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .widgetBackground()
        } else {
            emptyState
        }
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("COMMITMENT DEBT")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
            Spacer(minLength: 0)
            Text("No board yet. The week remains unspoiled.")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .widgetBackground()
    }
}

struct DebtWidgetMediumView: View {
    let snapshot: WidgetSnapshot?

    var body: some View {
        if let snapshot {
            HStack(alignment: .top, spacing: 14) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(snapshot.teamName.uppercased())
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    HStack(alignment: .firstTextBaseline, spacing: 3) {
                        Text(snapshot.isOverCapacity ? "+\(snapshot.debtText)" : "0")
                            .font(.system(size: 34, weight: .bold, design: .rounded).monospacedDigit())
                            .foregroundStyle(snapshot.isOverCapacity ? Color.red : Color.green)
                        if snapshot.isOverCapacity {
                            Text("h")
                                .font(.headline.weight(.semibold))
                                .foregroundStyle(snapshot.isOverCapacity ? Color.red : Color.green)
                        }
                    }
                    Text(snapshot.statusWord)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(snapshot.statusColor)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Rectangle()
                    .fill(Color(.systemGray4))
                    .frame(width: 1)
                VStack(alignment: .leading, spacing: 4) {
                    Text("TOP OVERDUE")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 0)
                    if let title = snapshot.topOverdueTitle {
                        Text(title)
                            .font(.subheadline.weight(.semibold))
                            .lineLimit(2)
                            .minimumScaleFactor(0.7)
                        if let days = snapshot.topOverdueDays {
                            Text("Sitting for \(days) day\(days == 1 ? "" : "s").")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    } else {
                        Text("Nothing overdue. Enjoy it.")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .widgetBackground()
        } else {
            DebtWidgetSmallView(snapshot: nil)
        }
    }
}

private extension View {
    /// Plain background for iOS 17+ widgets; harmless on older runtimes.
    @ViewBuilder
    func widgetBackground() -> some View {
        if #available(iOSApplicationExtension 17.0, iOS 17.0, *) {
            containerBackground(for: .widget) {
                Color(.systemBackground)
            }
        } else {
            background(Color(.systemBackground))
        }
    }
}

// MARK: - Widget

struct DebtWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let snapshot: WidgetSnapshot?

    var body: some View {
        Group {
            switch family {
            case .systemMedium:
                DebtWidgetMediumView(snapshot: snapshot)
            default:
                DebtWidgetSmallView(snapshot: snapshot)
            }
        }
        .widgetURL(URL(string: "capacityos://board"))
    }
}

struct CommitmentDebtWidget: Widget {
    let kind: String = "com.organizationName.Untitled2.untitled2widgetextension.widget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: DebtProvider()) { entry in
            DebtWidgetView(snapshot: entry.snapshot)
        }
        .configurationDisplayName("Commitment Debt")
        .description("This week's committed-over-available hours and the On Plan / Over Capacity word, straight from the board. It is arithmetic, not motivation.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

@main
struct Untitled2WidgetExtensionBundle: WidgetBundle {
    var body: some Widget {
        CommitmentDebtWidget()
    }
}
