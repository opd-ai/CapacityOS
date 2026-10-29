//
//  DebtHistoryView.swift
//  Untitled2
//

import SwiftUI

/// Debt History: the opening debt of every recorded week, charted as a clean
/// timeline. Red bars over capacity, green under, hours marked. Tapping a week
/// shows its opening figure, the hours reclaimed by decisions, and a one-line
/// summary. The header's dry voice scales with the trend.
struct DebtHistoryView: View {
    @ObservedObject var store: CapacityStore

    @State private var selectedWeekStart: Date?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if certificateGate {
                    certificateCard
                }

                trendCard

                if store.weekRecords.isEmpty {
                    emptyCard
                } else {
                    chartCard
                    detailCard
                }
            }
            .padding(16)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("Debt History")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: ensureSelection)
    }

    // MARK: - Trend voice (scales with the weeks on record)

    private var trendLine: String {
        let records = store.weekRecords
        guard records.count >= 2 else {
            return "One week on record. The baseline is set."
        }

        var consecutiveRed = 0
        for record in records.reversed() {
            guard record.debtAtStart > 0.001 else { break }
            consecutiveRed += 1
        }

        if consecutiveRed >= 3 {
            return "The plan is not a phase. It is a lifestyle."
        }
        if consecutiveRed == 2 {
            return "Two weeks of red in a row. The overload is finding its rhythm."
        }

        let first = records[records.startIndex].debtAtStart
        let last = records[records.index(before: records.endIndex)].debtAtStart
        if last < first - 1 {
            return "Debt trending down. Someone keeps saying no."
        }
        if last > first + 1 {
            return "Debt trending up. The plan keeps winning."
        }
        return "Flat so far. The arithmetic remains unmoved."
    }

    private var trendCard: some View {
        HStack(spacing: 12) {
            Image(systemName: "chart.line.uptrend.xyaxis")
                .font(.headline)
                .foregroundStyle(.indigo)
                .frame(width: 36, height: 36)
                .background(Circle().fill(Color.indigo.opacity(0.12)))

            Text(trendLine)
                .font(.subheadline.weight(.medium))

            Spacer()
        }
        .padding(14)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    // MARK: - Department of Doing Less (earned after four straight red weeks)

    /// The gate: Commitment Debt opened over capacity for the fourth
    /// consecutive recorded week. One green week resets it — the certificate
    /// quietly goes back in the drawer.
    private var certificateGate: Bool {
        let tail = store.weekRecords.suffix(4)
        guard tail.count == 4 else { return false }
        return tail.allSatisfy { $0.debtAtStart > 0.001 }
    }

    /// Cumulative hours reclaimed across every recorded week of team decisions.
    private var totalHoursReclaimed: Double {
        store.commitments.reduce(0) { $0 + $1.hoursReclaimed }
    }

    private var certificateCard: some View {
        VStack(spacing: 10) {
            Image(systemName: "seal.fill")
                .font(.system(size: 30))
                .foregroundStyle(.indigo)
                .frame(width: 60, height: 60)
                .background(Circle().fill(Color.indigo.opacity(0.12)))

            Text(teamNameLabel)
                .font(.caption.weight(.semibold))
                .tracking(1.5)
                .foregroundStyle(.secondary)

            Text("Department of Doing Less")
                .font(.title3.weight(.semibold))
                .multilineTextAlignment(.center)

            Text("This team has met the bar. Lowered it. Then met the new one.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            Divider()

            HStack {
                Text("Hours reclaimed across all recorded weeks")
                    .multilineTextAlignment(.leading)
                Spacer()
                Text("\(store.formatHours(totalHoursReclaimed))h")
                    .monospacedDigit()
                    .fontWeight(.semibold)
                    .foregroundStyle(.indigo)
            }
            .font(.caption)
        }
        .padding(14)
        .frame(maxWidth: .infinity)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .strokeBorder(Color.indigo.opacity(0.35), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
        )
    }

    private var teamNameLabel: String {
        let trimmed = store.teamName.trimmingCharacters(in: .whitespaces)
        return trimmed.isEmpty ? "Team" : trimmed
    }

    // MARK: - Timeline

    private var chartCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Opening Debt by Week")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

            HStack(alignment: .bottom, spacing: 8) {
                ForEach(Array(store.weekRecords.enumerated()), id: \.element.weekStart) { index, record in
                    weekColumn(record, previous: index > 0 ? store.weekRecords[index - 1] : nil)
                }
            }
            .frame(maxWidth: .infinity)

            HStack(spacing: 12) {
                legendSwatch(.overload, label: "Over capacity")
                legendSwatch(.green, label: "Under capacity")
            }
            .font(.caption2)
            .foregroundStyle(.secondary)
        }
        .padding(14)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    private func weekColumn(_ record: WeekRecord, previous: WeekRecord?) -> some View {
        let isSelected = selectedWeekStart == record.weekStart
        let isOver = record.debtAtStart > 0.001
        let color: Color = isOver ? .overload : .green
        let barHeight = barHeight(for: record)

        return VStack(spacing: 4) {
            Text(signLabel(for: record.debtAtStart))
                .font(.caption2.weight(.semibold).monospacedDigit())
                .foregroundStyle(isSelected ? color : color.opacity(0.8))
                .lineLimit(1)
                .minimumScaleFactor(0.5)

            RoundedRectangle(cornerRadius: 4)
                .fill(color.opacity(isSelected ? 1 : 0.65))
                .overlay(
                    RoundedRectangle(cornerRadius: 4)
                        .strokeBorder(isSelected ? Color.indigo : .clear, lineWidth: 2)
                )
                .frame(height: barHeight)
                .frame(maxWidth: .infinity)

            Text(weekLabel(record.weekStart))
                .font(.caption2.monospacedDigit())
                .foregroundStyle(isSelected ? .primary : .secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
        }
        .contentShape(Rectangle())
        .onTapGesture {
            withAnimation(.snappy) {
                selectedWeekStart = record.weekStart
            }
        }
    }

    private func barHeight(for record: WeekRecord) -> CGFloat {
        let maxAbs = max(4, store.weekRecords.map { abs($0.debtAtStart) }.max() ?? 4)
        let fraction = min(1, abs(record.debtAtStart) / maxAbs)
        return max(8, fraction * 130)
    }

    private func signLabel(for debt: Double) -> String {
        let value = store.formatHours(abs(debt))
        return debt >= 0 ? "+\(value)h" : "−\(value)h"
    }

    private func weekLabel(_ date: Date) -> String {
        date.formatted(.dateTime.month(.abbreviated).day())
    }

    private func legendSwatch(_ color: Color, label: String) -> some View {
        HStack(spacing: 4) {
            RoundedRectangle(cornerRadius: 2)
                .fill(color)
                .frame(width: 10, height: 10)
            Text(label)
        }
    }

    // MARK: - Selected week detail

    private var detailCard: some View {
        Group {
            if let index = store.weekRecords.firstIndex(where: { $0.weekStart == selectedWeekStart }) {
                let record = store.weekRecords[index]
                let previous = index > 0 ? store.weekRecords[index - 1] : nil
                let reclaimed = hoursReclaimed(in: record.weekStart)

                VStack(alignment: .leading, spacing: 12) {
                    Text("Week of \(weekLabel(record.weekStart))")
                        .font(.subheadline.weight(.semibold))

                    HStack {
                        Text("Opened at")
                        Spacer()
                        Text(openingFigure(for: record))
                            .monospacedDigit()
                            .fontWeight(.semibold)
                            .foregroundStyle(record.debtAtStart > 0.001 ? Color.overload : .green)
                    }
                    .font(.subheadline)

                    HStack {
                        Text("Reclaimed by decisions")
                        Spacer()
                        if reclaimed.hours > 0 {
                            Text("\(store.formatHours(reclaimed.hours))h by \(reclaimed.count) decision\(reclaimed.count == 1 ? "" : "s")")
                                .monospacedDigit()
                                .fontWeight(.semibold)
                                .foregroundStyle(.indigo)
                        } else {
                            Text("Nothing yet.")
                                .foregroundStyle(.secondary)
                        }
                    }
                    .font(.subheadline)

                    Text(weekSummary(for: record, previous: previous))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14)
                .background(Color(.secondarySystemGroupedBackground))
                .clipShape(RoundedRectangle(cornerRadius: 16))
            }
        }
    }

    private func openingFigure(for record: WeekRecord) -> String {
        if record.debtAtStart > 0.001 {
            return "+\(store.formatHours(record.debtAtStart))h over capacity"
        }
        return "\(store.formatHours(abs(record.debtAtStart)))h under capacity"
    }

    private func hoursReclaimed(in weekStart: Date) -> (hours: Double, count: Int) {
        let inWeek = store.resolvedCommitments.filter { commitment in
            guard let decidedAt = commitment.resolution?.decidedAt else { return false }
            return WeekClock.weekStart(from: decidedAt) == weekStart
        }
        return (inWeek.reduce(0) { $0 + $1.hoursReclaimed }, inWeek.count)
    }

    /// The one-line summary: how this week's opening debt compares to the week before.
    private func weekSummary(for record: WeekRecord, previous: WeekRecord?) -> String {
        guard let previous else {
            return "First week on record. The baseline is set."
        }
        let delta = record.debtAtStart - previous.debtAtStart
        if abs(delta) < 0.05 {
            return "Debt unchanged from last week. Bold."
        }
        let value = store.formatHours(abs(delta))
        if delta < 0 {
            return "Debt down \(value)h. Someone said no."
        }
        return "Debt up \(value)h. The plan grew on its own again."
    }

    // MARK: - Selection bookkeeping

    private func ensureSelection() {
        if selectedWeekStart == nil || !store.weekRecords.contains(where: { $0.weekStart == selectedWeekStart }) {
            selectedWeekStart = store.weekRecords.last?.weekStart
        }
    }

    private var emptyCard: some View {
        VStack(spacing: 8) {
            Image(systemName: "chart.line.uptrend.xyaxis")
                .font(.title2)
                .foregroundStyle(.secondary)
            Text("No history yet.")
                .font(.subheadline.weight(.medium))
            Text("The timeline begins the first time a week opens on the board. Nothing to audit yet — savor it.")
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
