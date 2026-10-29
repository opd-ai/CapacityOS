//
//  BoardView.swift
//  Untitled2
//

import SwiftUI

struct BoardView: View {
    @ObservedObject var store: CapacityStore
    @State private var showAddCommitment = false

    private var maxScale: Double {
        max(store.availableHours, store.committedHours, 1)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    CapacityCard(store: store, maxScale: maxScale)
                    HeroicsAlertCard(store: store)
                    MeetingTaxCard(store: store)
                    InvisibleWorkCard(store: store)
                    SynergyMeterCard(store: store)
                    FakeMetricsCard(store: store)
                    bareMinimumBanner
                    insightsSection
                    commitmentsSection
                }
                .padding(.horizontal)
                .padding(.bottom, 24)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle(store.teamName.isEmpty ? "Weekly Capacity" : store.teamName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink {
                        WeeklyRecapView(store: store)
                    } label: {
                        Image(systemName: "chart.bar.doc.horizontal")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showAddCommitment = true
                    } label: {
                        Image(systemName: "plus")
                    }
                }
            }
            .sheet(isPresented: $showAddCommitment) {
                AddCommitmentView(store: store)
            }
        }
    }

    @ViewBuilder
    private var insightsSection: some View {
        let insights = SatiricalInsightEngine.insights(for: store)
        if !insights.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Text("Unsolicited Insights")
                    .font(.title3.weight(.semibold))
                    .padding(.leading, 4)

                VStack(spacing: 0) {
                    ForEach(Array(insights.enumerated()), id: \.element.id) { index, insight in
                        InsightRow(insight: insight)
                        if index != insights.count - 1 {
                            Divider().padding(.leading, 52)
                        }
                    }
                }
                .background(Color(.secondarySystemGroupedBackground))
                .clipShape(RoundedRectangle(cornerRadius: 16))
                .shadow(color: .black.opacity(0.04), radius: 6, y: 2)
            }
        }
    }

    @ViewBuilder
    private var bareMinimumBanner: some View {
        if BareMinimumEngine.isActive(for: store) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "moon.zzz")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Color.overload)
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(Color.overload.opacity(0.12)))

                VStack(alignment: .leading, spacing: 3) {
                    Text("BARE MINIMUM CONDITIONS")
                        .font(.caption.weight(.bold))
                        .kerning(0.8)
                        .foregroundStyle(Color.overload)
                    Text(BareMinimumEngine.bannerText(for: store))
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

    private var commitmentsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Commitments")
                .font(.title3.weight(.semibold))
                .padding(.leading, 4)

            let grouped = Dictionary(grouping: store.activeCommitments, by: \.project)
            let projects = grouped.keys.sorted()

            if projects.isEmpty {
                EmptyBoardCard()
            } else {
                ForEach(projects, id: \.self) { project in
                    let items = (grouped[project] ?? [])
                        .sorted { $0.dueDate < $1.dueDate }
                    VStack(alignment: .leading, spacing: 0) {
                        HStack {
                            Text(project.uppercased())
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                                .kerning(0.6)
                            Spacer()
                            Text("\(formatHours(items.reduce(0) { $0 + $1.estimatedHours }))h")
                                .font(.caption.weight(.semibold).monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                        .padding(.horizontal, 16)
                        .padding(.bottom, 6)

                        VStack(spacing: 0) {
                            ForEach(items) { commitment in
                                HStack(spacing: 10) {
                                    NavigationLink {
                                        CommitmentReviewView(store: store, commitmentID: commitment.id)
                                    } label: {
                                        CommitmentRow(store: store, commitment: commitment)
                                    }
                                    .buttonStyle(.plain)

                                    if commitment.resolution == nil {
                                        CommitmentReminderBell(store: store, commitment: commitment)
                                        NotThisWeekButton(store: store, commitment: commitment)
                                    }
                                }
                                if BareMinimumEngine.isActive(for: store),
                                   WeekClock.daysUntil(commitment.dueDate) < 0,
                                   commitment.resolution == nil {
                                    QuietQuitSuggestionCard(store: store, commitment: commitment)
                                }
                                if commitment.id != items.last?.id {
                                    Divider().padding(.leading, 62)
                                }
                            }
                        }
                        .background(Color(.secondarySystemGroupedBackground))
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                        .shadow(color: .black.opacity(0.04), radius: 6, y: 2)
                    }
                }
            }
        }
    }

    private func formatHours(_ value: Double) -> String {
        value.truncatingRemainder(dividingBy: 1) == 0
            ? String(Int(value))
            : String(format: "%.1f", value)
    }
}

// MARK: - Capacity card

struct CapacityCard: View {
    @ObservedObject var store: CapacityStore
    let maxScale: Double

    static var weekStartLabel: String {
        WeekClock.weekStart().formatted(.dateTime.month().day())
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Week of \(Self.weekStartLabel)")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    Text("Capacity Plan")
                        .font(.title3.weight(.semibold))
                }
                Spacer()
                StatusPill(isOverCapacity: store.isOverCapacity)
            }

            HStack(alignment: .firstTextBaseline) {
                Text(store.commitmentDebt >= 0 ? "+" : "")
                Text(formatDebt(abs(store.commitmentDebt)))
                    .font(.system(size: 40, weight: .bold, design: .monospaced))
                    .foregroundStyle(store.isOverCapacity ? Color.overload : .green)
                Text("h")
                    .font(.title2.weight(.semibold).monospacedDigit())
                    .foregroundStyle(store.isOverCapacity ? Color.overload : .green)
                VStack(alignment: .leading, spacing: 0) {
                    Text("Commitment Debt")
                        .font(.footnote.weight(.medium))
                    Text("committed − available")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                .padding(.leading, 4)
            }

            VStack(spacing: 10) {
                CapacityBar(
                    label: "Available Hours",
                    hours: store.availableHours,
                    maxScale: maxScale,
                    color: .indigo
                )
                CapacityBar(
                    label: "Committed Hours",
                    hours: store.committedHours,
                    maxScale: maxScale,
                    color: store.isOverCapacity
                        ? Color(red: 0.86, green: 0.33, blue: 0.27)
                        : .green
                )
                if store.meetingTaxThisWeek > 0 {
                    CapacityBar(
                        label: "Meeting Tax",
                        hours: store.meetingTaxThisWeek,
                        maxScale: maxScale,
                        color: .orange
                    )
                }
            }
        }
        .padding(16)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .shadow(color: .black.opacity(0.05), radius: 8, y: 3)
    }

    private func formatDebt(_ value: Double) -> String {
        value.truncatingRemainder(dividingBy: 1) == 0
            ? String(Int(value))
            : String(format: "%.1f", value)
    }
}

struct StatusPill: View {
    let isOverCapacity: Bool

    var body: some View {
        Text(isOverCapacity ? "OVER CAPACITY" : "ON PLAN")
            .font(.caption2.weight(.bold))
            .kerning(0.8)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(
                Capsule().fill(
                    (isOverCapacity ? Color(red: 0.86, green: 0.33, blue: 0.27) : Color.green).opacity(0.14)
                )
            )
            .foregroundStyle(isOverCapacity ? Color.overload : .green)
    }
}

struct CapacityBar: View {
    let label: String
    let hours: Double
    let maxScale: Double
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(label)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Text("\(format(hours))h")
                    .font(.caption.weight(.semibold).monospacedDigit())
            }
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(color.opacity(0.12))
                    Capsule()
                        .fill(color)
                        .frame(width: max(6, proxy.size.width * (hours / maxScale)))
                }
            }
            .frame(height: 10)
        }
    }

    private func format(_ value: Double) -> String {
        value.truncatingRemainder(dividingBy: 1) == 0
            ? String(Int(value))
            : String(format: "%.1f", value)
    }
}

// MARK: - Insight rows

struct InsightRow: View {
    let insight: SatiricalInsight

    private var accent: Color {
        switch insight.severity {
        case 3: return Color.overload
        case 2: return .orange
        case 1: return .indigo
        default: return .green
        }
    }

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: insight.icon)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(accent)
                .frame(width: 30, height: 30)
                .background(Circle().fill(accent.opacity(0.12)))

            Text(insight.text)
                .font(.footnote)
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(Color(.secondarySystemGroupedBackground))
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Commitment rows

struct CommitmentRow: View {
    @ObservedObject var store: CapacityStore
    let commitment: Commitment

    private var daysLeft: Int {
        WeekClock.daysUntil(commitment.dueDate)
    }

    private var dueLabel: String {
        if daysLeft < 0 { return "Overdue" }
        if daysLeft == 0 { return "Due today" }
        if daysLeft == 1 { return "Due tomorrow" }
        return "Due \(commitment.dueDate.formatted(.dateTime.month().day()))"
    }

    var body: some View {
        HStack(spacing: 12) {
            Text(store.member(for: commitment.ownerID)?.initials ?? "—")
                .font(.caption.weight(.bold))
                .frame(width: 34, height: 34)
                .background(Circle().fill(Color.indigo.opacity(0.12)))
                .foregroundStyle(.indigo)

            VStack(alignment: .leading, spacing: 3) {
                Text(commitment.title)
                    .font(.subheadline.weight(.medium))
                    .lineLimit(2)
                HStack(spacing: 6) {
                    Text("\(formatHours(commitment.estimatedHours))h")
                        .font(.caption.weight(.semibold).monospacedDigit())
                        .foregroundStyle(.indigo)
                    Text(dueLabel)
                        .font(.caption)
                        .foregroundStyle(daysLeft < 3 ? Color.overload : .secondary)
                    if let res = commitment.resolution, res.type == .reduced,
                       let previous = res.previousHours {
                        Text("Reduced from \(formatHours(previous))h")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(Color(.secondarySystemGroupedBackground))
        .accessibilityElement(children: .combine)
    }

    private func formatHours(_ value: Double) -> String {
        value.truncatingRemainder(dividingBy: 1) == 0
            ? String(Int(value))
            : String(format: "%.1f", value)
    }
}

struct EmptyBoardCard: View {
    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "tray")
                .font(.title2)
                .foregroundStyle(.secondary)
            Text("Nothing committed yet")
                .font(.subheadline.weight(.medium))
            Text("An empty board is the dream. Add only what the team has genuinely agreed to — every line here is hours of someone's week.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 32)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }
}

// MARK: - One-tap defer

struct CommitmentReminderBell: View {
    @ObservedObject var store: CapacityStore
    let commitment: Commitment

    private var reminder: DeadlineReminderSettings? {
        commitment.deadlineReminder
    }

    var body: some View {
        Button {
            if reminder == nil {
                store.enableDeadlineReminder(commitmentID: commitment.id)
            } else {
                store.setDeadlineReminder(commitmentID: commitment.id, nightBefore: false, morningOf: false)
            }
        } label: {
            Image(systemName: reminder == nil ? "bell" : "bell.fill")
                .font(.caption.weight(.semibold))
                .frame(width: 30, height: 30)
        }
        .background(Circle().fill(reminder == nil ? Color(.tertiarySystemFill) : Color.indigo.opacity(0.12)))
        .foregroundStyle(reminder == nil ? Color.secondary : Color.indigo)
        .buttonStyle(.plain)
        .accessibilityLabel(reminder == nil ? "Turn on deadline reminder" : "Turn off deadline reminder")
        .accessibilityHint("A local reminder the evening before this commitment is due.")
    }
}

struct NotThisWeekButton: View {
    @ObservedObject var store: CapacityStore
    let commitment: Commitment

    var body: some View {
        Button {
            withAnimation {
                store.deferToNextWeek(commitment.id)
            }
        } label: {
            Label("Not this week", systemImage: "arrow.right.circle")
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
        }
        .background(Capsule().fill(Color.indigo.opacity(0.12)))
        .foregroundStyle(.indigo)
        .buttonStyle(.plain)
        .padding(.trailing, 12)
        .accessibilityLabel("Not this week")
        .accessibilityHint("Marks this commitment deferred to next week with a ready-made explanation.")
    }
}

// MARK: - Bare minimum suggested responses

struct QuietQuitSuggestionCard: View {
    @ObservedObject var store: CapacityStore
    let commitment: Commitment

    private var suggestion: QuietQuitSuggestion {
        BareMinimumEngine.suggestion(for: commitment)
    }

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "moon.zzz")
                .font(.caption.weight(.bold))
                .foregroundStyle(Color.overload)
                .padding(.top, 2)

            VStack(alignment: .leading, spacing: 8) {
                Text("SUGGESTED RESPONSE")
                    .font(.caption2.weight(.semibold))
                    .kerning(0.6)
                    .foregroundStyle(.secondary)

                Text(suggestion.line)
                    .font(.footnote)
                    .foregroundStyle(.primary)

                Button {
                    adopt()
                } label: {
                    Text("Adopt")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 6)
                }
                .background(Capsule().fill(Color.overload.opacity(0.14)))
                .foregroundStyle(Color.overload)
                .buttonStyle(.plain)
                .accessibilityHint("Records this as a team decision in the resolution flow.")
            }

            Spacer(minLength: 0)
        }
        .padding(12)
        .background(Color.overload.opacity(0.06))
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .padding(.horizontal, 12)
        .padding(.bottom, 12)
        .accessibilityElement(children: .combine)
    }

    private func adopt() {
        let targetWeek: Date? = suggestion.type == .deferred
            ? Calendar.current.date(byAdding: .weekOfYear, value: 1, to: Date())
            : nil
        let newHours: Double? = suggestion.type == .reduced
            ? max(0.5, commitment.estimatedHours / 2)
            : nil
        withAnimation {
            store.resolve(
                commitment.id,
                type: suggestion.type,
                targetWeekStart: targetWeek,
                newHours: newHours
            )
        }
    }
}