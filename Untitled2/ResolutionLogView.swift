//
//  ResolutionLogView.swift
//  Untitled2
//

import SwiftUI

struct ResolutionLogView: View {
    @ObservedObject var store: CapacityStore

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    unresolvedStrip
                    logSection
                }
                .padding(.horizontal)
                .padding(.bottom, 24)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Resolution Log")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    // MARK: - Summary strip

    private var unresolvedStrip: some View {
        let unresolved = store.activeCommitments
            .sorted {
                WeekClock.daysOnBoard(since: $0.createdAt) > WeekClock.daysOnBoard(since: $1.createdAt)
            }

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Still on the Board")
                    .font(.title3.weight(.semibold))
                Spacer()
                Text("\(unresolved.count) unresolved")
                    .font(.caption.weight(.semibold).monospacedDigit())
                    .foregroundStyle(.secondary)
            }

            if unresolved.isEmpty {
                Text("Nothing unresolved. The current plan fits within the team's stated hours.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(unresolved) { commitment in
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text(store.member(for: commitment.ownerID)?.initials ?? "—")
                            .font(.caption2.weight(.bold))
                            .frame(width: 26, height: 26)
                            .background(Circle().fill(Color.indigo.opacity(0.12)))
                            .foregroundStyle(.indigo)

                        Text(commitment.title)
                            .font(.subheadline.weight(.medium))
                            .lineLimit(1)
                        Spacer()
                        Text("\(WeekClock.daysOnBoard(since: commitment.createdAt))d on board")
                            .font(.caption.weight(.semibold).monospacedDigit())
                            .foregroundStyle(
                                WeekClock.daysOnBoard(since: commitment.createdAt) > 14
                                    ? Color.overload
                                    : .secondary
                            )
                    }
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .shadow(color: .black.opacity(0.05), radius: 8, y: 3)
    }

    // MARK: - Log

    private var logSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Team Decisions")
                .font(.title3.weight(.semibold))
                .padding(.leading, 4)

            if store.resolvedCommitments.isEmpty {
                EmptyLogCard()
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(store.resolvedCommitments.enumerated()), id: \.element.id) { index, commitment in
                        LogEntryRow(store: store, commitment: commitment)
                        if index < store.resolvedCommitments.count - 1 {
                            Divider().padding(.leading, 58)
                        }
                    }
                }
                .background(Color(.secondarySystemGroupedBackground))
                .clipShape(RoundedRectangle(cornerRadius: 16))
                .shadow(color: .black.opacity(0.04), radius: 6, y: 2)
            }

            Text("This log stays within the team space. No reports, exports, or notifications ever leave it.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, 4)
        }
    }
}

// MARK: - Log entry

private struct LogEntryRow: View {
    @ObservedObject var store: CapacityStore
    let commitment: Commitment

    private var resolution: Resolution? { commitment.resolution }

    private var typeLabel: String {
        switch resolution?.type {
        case .dropped: return "Dropped"
        case .deferred: return "Deferred"
        case .reduced: return "Reduced"
        case nil: return ""
        }
    }

    private var icon: String {
        switch resolution?.type {
        case .dropped: return "xmark.circle"
        case .deferred: return "calendar.badge.clock"
        case .reduced: return "slider.horizontal.3"
        case nil: return "questionmark.circle"
        }
    }

    private var accent: Color {
        switch resolution?.type {
        case .dropped: return .overload
        case .deferred: return .indigo
        case .reduced: return .green
        case nil: return .secondary
        }
    }

    private var detail: String? {
        switch resolution?.type {
        case .dropped:
            return "Removed from the board"
        case .deferred:
            if let target = resolution?.targetWeekStart {
                return "Moved to week of \(WeekClock.weekStart(from: target).formatted(.dateTime.month().day()))"
            }
            return "Moved out of this week"
        case .reduced:
            if let previous = resolution?.previousHours, let new = resolution?.newHours {
                return "\(format(previous))h → \(format(new))h"
            }
            return "Scope reduced"
        case nil:
            return nil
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
                HStack(spacing: 6) {
                    Text(typeLabel.uppercased())
                        .font(.caption2.weight(.bold))
                        .kerning(0.6)
                        .foregroundStyle(accent)
                    if let detail {
                        Text("· \(detail)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }

                if resolution?.type == .deferred,
                   let note = resolution?.note, !note.isEmpty {
                    Text("“\(note)”")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 3) {
                if commitment.hoursReclaimed > 0 {
                    Text("−\(format(commitment.hoursReclaimed))h")
                        .font(.subheadline.weight(.semibold).monospacedDigit())
                        .foregroundStyle(.green)
                }
                Text(resolution?.decidedAt.formatted(.dateTime.month().day()) ?? "")
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(Color(.secondarySystemGroupedBackground))
        .accessibilityElement(children: .combine)
    }

    private func format(_ value: Double) -> String {
        value.truncatingRemainder(dividingBy: 1) == 0
            ? String(Int(value))
            : String(format: "%.1f", value)
    }
}

// MARK: - Empty state

private struct EmptyLogCard: View {
    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "scroll")
                .font(.title2)
                .foregroundStyle(.secondary)
            Text("No decisions recorded yet")
                .font(.subheadline.weight(.medium))
            Text("When the team drops, defers, or reduces a commitment, the decision is logged here.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 32)
        .padding(.horizontal, 16)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }
}