//
//  WeeklyRecapView.swift
//  Untitled2
//

import SwiftUI

struct WeeklyRecapView: View {
    @ObservedObject var store: CapacityStore
    @State private var showShareSheet = false

    private var remainingOverload: Double {
        max(0, store.commitmentDebt)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                statCards
                fakeMetricsSection
                debtChart
                if !store.invisibleWorkEntries.isEmpty {
                    invisibleWorkSection
                }
                changesSection
                closingCard
            }
            .padding(.horizontal)
            .padding(.bottom, 24)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("Weekly Recap")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showShareSheet = true
                } label: {
                    Image(systemName: "square.and.arrow.up")
                }
                .accessibilityLabel("Share the recap")
            }
        }
        .sheet(isPresented: $showShareSheet) {
            RecapShareSheet(store: store)
        }
        .onAppear {
            store.refreshWeekSnapshot()
        }
    }

    // MARK: - Stat cards

    private var statCards: some View {
        HStack(spacing: 12) {
            StatCard(
                label: "Debt Reduced",
                value: store.debtReducedThisWeek > 0 ? "−\(fmt(store.debtReducedThisWeek))h" : "0h",
                color: store.debtReducedThisWeek > 0 ? .green : .secondary,
                icon: "arrow.down.circle"
            )
            StatCard(
                label: "Removed or Changed",
                value: "\(store.decisionsThisWeek.count)",
                color: .indigo,
                icon: "slider.horizontal.3"
            )
            StatCard(
                label: store.isOverCapacity ? "Remaining Overload" : "On Plan",
                value: store.isOverCapacity ? "+\(fmt(remainingOverload))h" : "0h",
                color: store.isOverCapacity ? .overload : .green,
                icon: "gauge.with.dots.needle.50percent"
            )
        }
    }

    // MARK: - Fake corporate metrics

    private var fakeMetricsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Team Metrics")
                .font(.title3.weight(.semibold))
                .padding(.leading, 4)

            VStack(spacing: 0) {
                ForEach(Array(store.fakeMetrics.enumerated()), id: \.element.id) { index, metric in
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: metric.feed.icon)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.indigo)
                            .frame(width: 30, height: 30)
                            .background(Circle().fill(Color.indigo.opacity(0.12)))

                        VStack(alignment: .leading, spacing: 2) {
                            Text(metric.name)
                                .font(.subheadline.weight(.medium))
                                .fixedSize(horizontal: false, vertical: true)
                            if let tagline = metric.tagline, !tagline.isEmpty {
                                Text(tagline)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }

                        Spacer()

                        Text(store.fakeMetricValue(for: metric.feed))
                            .font(.subheadline.weight(.bold).monospacedDigit())
                            .foregroundStyle(metric.feed == .hoursReclaimed ? .green : .indigo)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)

                    if index < store.fakeMetrics.count - 1 {
                        Divider().padding(.leading, 58)
                    }
                }
            }
            .background(Color(.secondarySystemGroupedBackground))
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .shadow(color: .black.opacity(0.04), radius: 6, y: 2)

            Text("Named and authored by \(store.teamName). Fed by real team data; measures nothing. It stays with the team.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.leading, 4)
        }
    }

    // MARK: - Debt chart

    private var debtChart: some View {
        let thisWeek = max(0, store.commitmentDebt)
        let lastWeek = store.lastWeekDebt.map { max(0, $0) }
        let scale = max(thisWeek, lastWeek ?? 0, 1)

        return VStack(alignment: .leading, spacing: 14) {
            Text("Commitment Debt")
                .font(.title3.weight(.semibold))

            VStack(spacing: 10) {
                if let lastWeek {
                    RecapBar(label: "Last Week", hours: lastWeek, scale: scale, color: .secondary)
                    RecapBar(
                        label: "This Week",
                        hours: thisWeek,
                        scale: scale,
                        color: store.isOverCapacity ? .overload : .green
                    )
                    HStack(spacing: 4) {
                        Image(systemName: lastWeek - thisWeek > 0.05 ? "arrow.down" : (thisWeek - lastWeek > 0.05 ? "arrow.up" : "arrow.right"))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(lastWeek - thisWeek > 0.05 ? .green : (thisWeek - lastWeek > 0.05 ? .overload : .secondary))
                        Text(lastWeek - thisWeek > 0.05
                             ? "Debt down \(fmt(lastWeek - thisWeek))h from last week. The team keeps receipts."
                             : (thisWeek - lastWeek > 0.05
                                ? "Debt up \(fmt(thisWeek - lastWeek))h from last week. The plan grew again."
                                : "Debt level week over week. A stalemate, in writing."))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                } else {
                    RecapBar(
                        label: "This Week",
                        hours: thisWeek,
                        scale: scale,
                        color: store.isOverCapacity ? .overload : .green
                    )
                    Text("First full week on the board. The history begins now.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .shadow(color: .black.opacity(0.05), radius: 8, y: 3)
    }

    // MARK: - Invisible work

    private var invisibleWorkSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Invisible Work")
                .font(.title3.weight(.semibold))
                .padding(.leading, 4)

            VStack(spacing: 0) {
                ForEach(Array(store.invisibleWorkEntries.enumerated()), id: \.element.id) { index, entry in
                    InvisibleWorkEntryRow(store: store, entry: entry)
                    if index < store.invisibleWorkEntries.count - 1 {
                        Divider().padding(.leading, 58)
                    }
                }
            }
            .background(Color(.secondarySystemGroupedBackground))
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .shadow(color: .black.opacity(0.04), radius: 6, y: 2)

            Text("Not in the plan. Still happening. \(fmt(store.invisibleWorkHours))h a week counts against available hours.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.leading, 4)
        }
    }

    // MARK: - What changed

    private var changesSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("What Changed")
                .font(.title3.weight(.semibold))
                .padding(.leading, 4)

            let changes = store.decisionsThisWeek

            if changes.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "minus.diamond")
                        .font(.title2)
                        .foregroundStyle(.secondary)
                    Text("Nothing was removed or changed this week.")
                        .font(.subheadline.weight(.medium))
                    Text("The plan simply continued, unchanged, into the weekend.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 28)
                .padding(.horizontal, 16)
                .background(Color(.secondarySystemGroupedBackground))
                .clipShape(RoundedRectangle(cornerRadius: 16))
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(changes.enumerated()), id: \.element.id) { index, change in
                        RecapChangeRow(store: store, commitment: change)
                        if index < changes.count - 1 {
                            Divider().padding(.leading, 58)
                        }
                    }
                }
                .background(Color(.secondarySystemGroupedBackground))
                .clipShape(RoundedRectangle(cornerRadius: 16))
                .shadow(color: .black.opacity(0.04), radius: 6, y: 2)
            }
        }
    }

    // MARK: - Closing note

    private var closingCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Closing Note")
                .font(.caption.weight(.semibold))
                .kerning(0.6)
                .foregroundStyle(.secondary)

            Text(closingLine)
                .font(.title3.weight(.medium))
                .fixedSize(horizontal: false, vertical: true)

            Text("Prepared for \(store.teamName). It stays with the team.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .shadow(color: .black.opacity(0.05), radius: 8, y: 3)
    }

    private var closingLine: String {
        if !store.isOverCapacity {
            return "The plan fits within paid hours. Nobody did anything heroic. Keep it that way."
        }
        if store.debtUnchangedFromLastWeek {
            return "Debt unchanged again. The team has entered its assigned-tasks-only era. Management will notice at the next all-hands."
        }
        return "You planned \(fmt(store.committedHours)) hours into \(fmt(store.availableHours)). The plan was the problem."
    }

    private func fmt(_ value: Double) -> String {
        value.truncatingRemainder(dividingBy: 1) == 0
            ? String(Int(value))
            : String(format: "%.1f", value)
    }
}

// MARK: - Stat card

private struct StatCard: View {
    let label: String
    let value: String
    let color: Color
    let icon: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: icon)
                .font(.subheadline)
                .foregroundStyle(color)
            Text(value)
                .font(.title3.weight(.bold).monospacedDigit())
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(label)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .shadow(color: .black.opacity(0.04), radius: 6, y: 2)
    }
}

// MARK: - Recap bar

private struct RecapBar: View {
    let label: String
    let hours: Double
    let scale: Double
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(label)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Text("\(fmt(hours))h")
                    .font(.caption.weight(.semibold).monospacedDigit())
                    .foregroundStyle(hours > 0 ? color : .secondary)
            }
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(color.opacity(0.12))
                    Capsule()
                        .fill(color)
                        .frame(width: max(hours > 0 ? 6 : 0, proxy.size.width * (hours / scale)))
                }
            }
            .frame(height: 10)
        }

        .accessibilityElement(children: .combine)
    }

    private func fmt(_ value: Double) -> String {
        value.truncatingRemainder(dividingBy: 1) == 0
            ? String(Int(value))
            : String(format: "%.1f", value)
    }
}

// MARK: - Change row

private struct RecapChangeRow: View {
    @ObservedObject var store: CapacityStore
    let commitment: Commitment

    private var typeLabel: String {
        switch commitment.resolution?.type {
        case .dropped: return "Dropped"
        case .deferred: return "Deferred"
        case .reduced: return "Reduced"
        case nil: return ""
        }
    }

    private var icon: String {
        switch commitment.resolution?.type {
        case .dropped: return "xmark.circle"
        case .deferred: return "calendar.badge.clock"
        case .reduced: return "slider.horizontal.3"
        case nil: return "questionmark.circle"
        }
    }

    private var accent: Color {
        switch commitment.resolution?.type {
        case .dropped: return .overload
        case .deferred: return .indigo
        case .reduced: return .green
        case nil: return .secondary
        }
    }

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.caption)
                .frame(width: 34, height: 34)
                .background(Circle().fill(accent.opacity(0.12)))
                .foregroundStyle(accent)

            VStack(alignment: .leading, spacing: 3) {
                Text(commitment.title)
                    .font(.subheadline.weight(.medium))
                    .lineLimit(1)
                Text(typeLabel.uppercased())
                    .font(.caption2.weight(.bold))
                    .kerning(0.6)
                    .foregroundStyle(accent)
            }

            Spacer()

            if commitment.hoursReclaimed > 0 {
                Text("−\(fmt(commitment.hoursReclaimed))h")
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                    .foregroundStyle(.green)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(Color(.secondarySystemGroupedBackground))
        .accessibilityElement(children: .combine)
    }

    private func fmt(_ value: Double) -> String {
        value.truncatingRemainder(dividingBy: 1) == 0
            ? String(Int(value))
            : String(format: "%.1f", value)
    }
}