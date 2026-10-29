//
//  FakeMetrics.swift
//  Untitled2
//

import SwiftUI

// MARK: - Synergy meter

/// A corporate-metrics decoration that rises as the team collectively declines work:
/// drops, defers, de-scopes, and agreements held. It measures nothing and rewards
/// no one individually — the team level is the only level it has.
struct SynergyMeterCard: View {
    @ObservedObject var store: CapacityStore

    private var percent: Int { store.synergyPercent }

    private var headline: (value: String, status: String, statusColor: Color) {
        if percent == 0 {
            return ("0%", "awaiting its first decline", .secondary)
        }
        if store.synergyIsClimbing {
            return ("\(percent)%", "and climbing", .green)
        }
        return ("\(percent)%", "holding steady", .secondary)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Image(systemName: "gauge.with.needle")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.indigo)
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(Color.indigo.opacity(0.12)))

                VStack(alignment: .leading, spacing: 1) {
                    Text("SYNERGY METER")
                        .font(.caption.weight(.bold))
                        .kerning(0.8)
                        .foregroundStyle(.secondary)
                    Text("a team metric that only knows one direction")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                Spacer(minLength: 8)

                HStack(spacing: 3) {
                    ForEach(0..<3, id: \.self) { index in
                        let filled = percent >= (index + 1) * 30
                        Image(systemName: filled ? "star.fill" : "star")
                            .font(.caption2)
                            .foregroundStyle(filled ? .yellow : Color.secondary.opacity(0.4))
                    }
                }
            }

            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text("Synergy:")
                    .font(.footnote.weight(.medium))
                Text(headline.value)
                    .font(.system(size: 32, weight: .bold, design: .monospaced))
                    .foregroundStyle(.indigo)
                Text(headline.status)
                    .font(.footnote)
                    .foregroundStyle(headline.statusColor)
            }

            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.indigo.opacity(0.12))
                    Capsule()
                        .fill(Color.indigo)
                        .frame(width: max(6, proxy.size.width * Double(percent) / 100))
                }
            }
            .frame(height: 10)
            .animation(.spring(response: 0.5, dampingFraction: 0.8), value: percent)

            Text("Fed by drops, defers, de-scopes, and agreements held this week. It has never gone down. That is not an oversight.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .shadow(color: .black.opacity(0.04), radius: 6, y: 2)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Customizable fake metrics

/// The team's fake corporate metrics, shown on the board: renamed and authored by
/// the team, fed by real team data, and required for nothing. The defaults read
/// fine on their own.
struct FakeMetricsCard: View {
    @ObservedObject var store: CapacityStore

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Image(systemName: "chart.bar")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.indigo)
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(Color.indigo.opacity(0.12)))

                VStack(alignment: .leading, spacing: 1) {
                    Text("TEAM METRICS")
                        .font(.caption.weight(.bold))
                        .kerning(0.8)
                        .foregroundStyle(.secondary)
                    Text("numbers with full autonomy from meaning")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                Spacer(minLength: 8)
            }

            VStack(spacing: 0) {
                ForEach(Array(store.fakeMetrics.enumerated()), id: \.element.id) { index, metric in
                    FakeMetricRow(store: store, metric: metric)
                    if index < store.fakeMetrics.count - 1 {
                        Divider().padding(.leading, 32)
                    }
                }
            }
        }
        .padding(14)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .shadow(color: .black.opacity(0.04), radius: 6, y: 2)
        .accessibilityElement(children: .combine)
    }
}

/// One metric line: its name and tagline, with the live value from its real feed.
struct FakeMetricRow: View {
    @ObservedObject var store: CapacityStore
    /// The shared circle engine: the Collective Actions feed is live, so the row
    /// listens for session updates the same way the circle header does.
    @ObservedObject var links = CircleConnectionEngine.shared
    let metric: FakeMetric

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: metric.feed.icon)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.indigo)
                .frame(width: 22)
                .padding(.top, 1)

            VStack(alignment: .leading, spacing: 2) {
                Text(metric.name)
                    .font(.footnote.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
                if let tagline = metric.tagline, !tagline.isEmpty {
                    Text(tagline)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer(minLength: 12)

            Text(store.fakeMetricValue(for: metric.feed))
                .font(.subheadline.weight(.bold).monospacedDigit())
                .foregroundStyle(metric.feed == .hoursReclaimed ? .green : .indigo)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground))
    }
}

// MARK: - Fake metrics editor

/// Where the team renames and authors its fake corporate metrics, and chooses
/// which real team data feeds each. Nothing here is required.
struct FakeMetricsEditorView: View {
    @ObservedObject var store: CapacityStore

    @State private var showAdd = false
    @State private var editingMetric: FakeMetric?

    var body: some View {
        Form {
            if store.hasCustomizedMetrics {
                Section {
                    ForEach(store.customMetrics) { metric in
                        Button {
                            editingMetric = metric
                        } label: {
                            FakeMetricRow(store: store, metric: metric)
                        }
                        .buttonStyle(.plain)
                        .swipeActions {
                            Button(role: .destructive) {
                                store.removeFakeMetric(metric)
                            } label: {
                                Label("Remove", systemImage: "trash")
                            }
                        }
                    }
                } header: {
                    Text("Team metrics")
                } footer: {
                    Text("Tap a metric to rename it, edit its tagline, or rewire it to different team data. Swipe to remove one.")
                }

                Section {
                    Button(role: .destructive) {
                        store.resetFakeMetrics()
                    } label: {
                        Label("Reset to Defaults", systemImage: "arrow.counterclockwise")
                    }
                } footer: {
                    Text("A reset brings back the built-in metrics. Nothing real is lost — these never measured anything in the first place.")
                }
            } else {
                Section {
                    ForEach(FakeMetric.defaults) { metric in
                        FakeMetricRow(store: store, metric: metric)
                    }
                    Button {
                        store.setFakeMetrics(FakeMetric.defaults)
                    } label: {
                        Label("Edit Defaults", systemImage: "pencil")
                    }
                } header: {
                    Text("Built-in defaults")
                } footer: {
                    Text("Nothing is required — the board and recap read fine without any of this. Edit the defaults, or author a metric of your own.")
                }
            }

            Section {
                Button {
                    showAdd = true
                } label: {
                    Label("Author a Metric", systemImage: "plus.circle")
                }
            } header: {
                Text("Author your own")
            } footer: {
                Text("Name it in the corporate register, pick the real team data that feeds it, and it appears on the board and the recap.")
            }

            Section {
                ForEach(FakeMetricFeed.allCases) { feed in
                    HStack(spacing: 12) {
                        Image(systemName: feed.icon)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.indigo)
                            .frame(width: 30, height: 30)
                            .background(Circle().fill(Color.indigo.opacity(0.12)))

                        VStack(alignment: .leading, spacing: 2) {
                            Text(feed.displayName)
                                .font(.subheadline.weight(.medium))
                            Text(feed.feedDescription)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 2)
                }
            } header: {
                Text("What can feed a metric")
            } footer: {
                Text("Every feed is team-level: no individual performance scores, no streaks, and nothing leaves the team space.")
            }
        }
        .navigationTitle("Fake Metrics")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showAdd = true
                } label: {
                    Image(systemName: "plus")
                }
            }
        }
        .sheet(isPresented: $showAdd) {
            FakeMetricEditView(store: store)
        }
        .sheet(item: $editingMetric) { metric in
            FakeMetricEditView(store: store, metric: metric)
        }
    }
}

// MARK: - Metric edit sheet

struct FakeMetricEditView: View {
    @ObservedObject var store: CapacityStore
    @Environment(\.dismiss) private var dismiss

    let isNewMetric: Bool

    @State private var name: String
    @State private var feed: FakeMetricFeed
    @State private var tagline: String

    init(store: CapacityStore, metric: FakeMetric? = nil) {
        self.store = store
        isNewMetric = metric == nil
        _name = State(initialValue: metric?.name ?? "")
        _feed = State(initialValue: metric?.feed ?? .hoursReclaimed)
        _tagline = State(initialValue: metric?.tagline ?? "")
    }

    private var canSave: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("e.g. Unnecessary Deliverables Avoided", text: $name)
                        .font(.headline)
                } header: {
                    Text("Metric name")
                }

                Section {
                    Picker("Fed by", selection: $feed) {
                        ForEach(FakeMetricFeed.allCases) { feed in
                            Text(feed.displayName).tag(feed)
                        }
                    }
                    HStack {
                        Text("Current value")
                        Spacer()
                        Text(store.fakeMetricValue(for: feed))
                            .font(.subheadline.weight(.bold).monospacedDigit())
                            .foregroundStyle(.green)
                    }
                } header: {
                    Text("What feeds it")
                } footer: {
                    Text("\(feed.feedDescription) The value updates as the team's real data changes.")
                }

                Section {
                    TextField("Optional one-liner shown under the name", text: $tagline, axis: .vertical)
                } header: {
                    Text("Tagline")
                } footer: {
                    Text("e.g. 'Measured in hours the plan pretended didn't exist.'")
                }

                Section {
                    Text("Fake by design, fed by real team data. It measures nothing, rewards no one individually, and never leaves the team space.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle(isNewMetric ? "New Metric" : "Edit Metric")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let trimmedTagline = tagline.trimmingCharacters(in: .whitespacesAndNewlines)
                        store.upsertFakeMetric(
                            FakeMetric(
                                name: name,
                                feed: feed,
                                tagline: trimmedTagline.isEmpty ? nil : trimmedTagline
                            )
                        )
                        dismiss()
                    }
                    .disabled(!canSave)
                }
            }
        }
        .presentationDetents([.large])
    }
}

// MARK: - Heroics alert

/// A deadpan warning when the plan depends on unpaid overtime: committed hours far
/// exceeding stated capacity while overdue work is still outstanding. The alert
/// targets the plan, never the people.
struct HeroicsAlertCard: View {
    @ObservedObject var store: CapacityStore

    private var message: String {
        let debt = store.commitmentDebt
        let debtText = debt.truncatingRemainder(dividingBy: 1) == 0
            ? String(Int(debt))
            : String(format: "%.1f", debt)
        let count = store.overdueCommitments.count
        return "The plan depends on unpaid overtime. Committed hours exceed stated capacity by \(debtText)h, and \(count) overdue \(count == 1 ? "item is" : "items are") still waiting. Heroics are now load-bearing."
    }

    var body: some View {
        if store.heroicsDetected {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "exclamationmark.triangle")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Color.overload)
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(Color.overload.opacity(0.12)))

                VStack(alignment: .leading, spacing: 3) {
                    Text("HEROICS DETECTED")
                        .font(.caption.weight(.bold))
                        .kerning(0.8)
                        .foregroundStyle(Color.overload)
                    Text(message)
                        .font(.footnote)
                        .foregroundStyle(.primary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 0)
            }
            .padding(14)
            .background(Color(.secondarySystemGroupedBackground))
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .shadow(color: .black.opacity(0.04), radius: 6, y: 2)
            .accessibilityElement(children: .combine)
        }
    }
}