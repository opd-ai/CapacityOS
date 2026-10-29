//
//  ResolutionLogView.swift
//  Untitled2
//

import SwiftUI

struct ResolutionLogView: View {
    @ObservedObject var store: CapacityStore

    // MARK: - Search & filters

    private enum DecisionFilter: String, CaseIterable {
        case all = "All"
        case dropped = "Dropped"
        case deferred = "Deferred"
        case reduced = "Reduced"

        var resolutionType: ResolutionType? {
            switch self {
            case .all: return nil
            case .dropped: return .dropped
            case .deferred: return .deferred
            case .reduced: return .reduced
            }
        }
    }

    private struct WeekOption: Identifiable {
        let date: Date? // nil = all weeks
        let title: String

        var id: Date { date ?? .distantPast }
    }

    @State private var searchText = ""
    @State private var decisionFilter: DecisionFilter = .all
    @State private var weekFilter: Date? = nil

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
            .searchable(
                text: $searchText,
                placement: .navigationBarDrawer(displayMode: .always),
                prompt: "Task, project, or member"
            )
            .scrollDismissesKeyboard(.immediately)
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
                Text("Nothing unresolved. The plan fits the paid hours. Statistically suspicious — enjoy it.")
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

    // MARK: - Filtering

    private var isFiltering: Bool {
        !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || decisionFilter != .all
            || weekFilter != nil
    }

    /// Search text (task title, project, or member name) combined with the active
    /// decision-type and week filters. The chronological order never changes.
    private var filteredLog: [Commitment] {
        store.resolvedCommitments.filter { commitment in
            guard let resolution = commitment.resolution else { return false }
            if let type = decisionFilter.resolutionType, resolution.type != type {
                return false
            }
            if let week = weekFilter, WeekClock.weekStart(from: resolution.decidedAt) != week {
                return false
            }
            let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
            if !query.isEmpty {
                let member = store.member(for: commitment.ownerID)?.name ?? ""
                let haystack = "\(commitment.title) \(commitment.project) \(member)"
                if !haystack.localizedStandardContains(query) {
                    return false
                }
            }
            return true
        }
    }

    // MARK: - Letter-of-the-agreement unlockings (filed alongside decisions)

    private enum LogEntry {
        case resolution(Commitment)
        case letterUnlock(LetterUnlockRecord)
        case complianceCopy(ComplianceCopyRecord)

        var id: UUID {
            switch self {
            case .resolution(let commitment): return commitment.id
            case .letterUnlock(let record): return record.id
            case .complianceCopy(let record): return record.id
            }
        }

        var date: Date {
            switch self {
            case .resolution(let commitment): return commitment.resolution?.decidedAt ?? .distantPast
            case .letterUnlock(let record): return record.unlockedAt
            case .complianceCopy(let record): return record.filedAt
            }
        }
    }

    private var totalEntryCount: Int {
        store.resolvedCommitments.count + store.letterUnlockRecords.count + store.complianceCopyRecords.count
    }

    /// Decisions, letter-of-the-agreement unlockings, and compliance copies,
    /// merged and chronological. The copies honor the same filters as the
    /// decisions they duplicate.
    private var logEntries: [LogEntry] {
        var entries = filteredLog.map { LogEntry.resolution($0) }
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let unlockRecords = store.letterUnlockRecords.filter { record in
            if decisionFilter != .all { return false }
            if let week = weekFilter, WeekClock.weekStart(from: record.unlockedAt) != week {
                return false
            }
            if !query.isEmpty, !record.agreementText.localizedStandardContains(query) {
                return false
            }
            return true
        }
        // Compliance copies carry the same decision type, week, and title as the
        // entry they duplicate — they pass the filters the same way, so the
        // paperwork stays consistent.
        let copies = store.complianceCopyRecords.filter { record in
            if let type = decisionFilter.resolutionType, record.decisionType != type {
                return false
            }
            if let week = weekFilter, WeekClock.weekStart(from: record.filedAt) != week {
                return false
            }
            if !query.isEmpty, !"\(record.commitmentTitle) \(record.distributionList)".localizedStandardContains(query) {
                return false
            }
            return true
        }
        entries.append(contentsOf: unlockRecords.map { LogEntry.letterUnlock($0) })
        entries.append(contentsOf: copies.map { LogEntry.complianceCopy($0) })
        return entries.sorted { $0.date > $1.date }
    }

    private var weekOptions: [WeekOption] {
        let weeks = Set(store.resolvedCommitments.compactMap { commitment in
            commitment.resolution.map { WeekClock.weekStart(from: $0.decidedAt) }
        })

        var options = [WeekOption(date: nil, title: "All weeks")]
        for week in weeks.sorted(by: >) {
            let title = week == WeekClock.weekStart()
                ? "This week"
                : "Week of \(week.formatted(.dateTime.month().day()))"
            options.append(WeekOption(date: week, title: title))
        }
        return options
    }

    /// Says exactly what was searched for and found nothing.
    private var noMatchesDescription: String {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        if !query.isEmpty {
            return "No matches for “\(query)” in the log."
        }
        let type = decisionFilter == .all ? nil : decisionFilter.rawValue.lowercased()
        let week = weekFilter.map {
            $0 == WeekClock.weekStart()
                ? "this week"
                : "the week of \($0.formatted(.dateTime.month().day()))"
        }
        switch (type, week) {
        case let (type?, week?):
            return "No \(type) decisions for \(week)."
        case let (type?, nil):
            return "No \(type) decisions in the log."
        case let (nil, week?):
            return "No decisions for \(week)."
        default:
            return "No decisions match the current filters."
        }
    }

    private func clearFilters() {
        searchText = ""
        decisionFilter = .all
        weekFilter = nil
    }

    // MARK: - Log

    private var logSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Team Decisions")
                    .font(.title3.weight(.semibold))
                if isFiltering {
                    Text("\(logEntries.count) of \(totalEntryCount)")
                        .font(.caption.weight(.semibold).monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }
            .padding(.leading, 4)

            filterChips

            if totalEntryCount == 0 {
                EmptyLogCard()
            } else if logEntries.isEmpty {
                NoMatchesCard(description: noMatchesDescription, onClear: clearFilters)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(logEntries.enumerated()), id: \.element.id) { index, entry in
                        switch entry {
                        case .resolution(let commitment):
                            LogEntryRow(store: store, commitment: commitment)
                        case .letterUnlock(let record):
                            LetterUnlockRow(record: record)
                        case .complianceCopy(let record):
                            ComplianceCopyRow(record: record)
                        }
                        if index < logEntries.count - 1 {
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

    private var filterChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(DecisionFilter.allCases, id: \.self) { filter in
                    FilterChip(title: filter.rawValue, isSelected: decisionFilter == filter) {
                        decisionFilter = filter
                    }
                }

                Divider()
                    .frame(height: 16)
                    .padding(.horizontal, 2)

                ForEach(weekOptions) { option in
                    FilterChip(title: option.title, isSelected: weekFilter == option.date) {
                        weekFilter = option.date
                    }
                }

                if isFiltering {
                    Divider()
                        .frame(height: 16)
                        .padding(.horizontal, 2)

                    FilterChip(title: "Clear filters", isSelected: false) {
                        clearFilters()
                    }
                }
            }
            .padding(.vertical, 2)
        }
        .animation(.easeOut(duration: 0.15), value: decisionFilter)
        .animation(.easeOut(duration: 0.15), value: weekFilter)
    }
}

// MARK: - Filter chip

private struct FilterChip: View {
    let title: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Capsule().fill(isSelected ? Color.indigo : Color(.tertiarySystemFill)))
                .foregroundStyle(isSelected ? .white : .secondary)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isSelected ? "\(title), selected" : title)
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

                if resolution?.duringDeliberation == true {
                    HStack(spacing: 4) {
                        Image(systemName: "hourglass")
                            .font(.caption2)
                        Text("Resolved during deliberation")
                            .font(.caption2.weight(.semibold))
                            .kerning(0.4)
                    }
                    .foregroundStyle(.indigo)
                }

                if let channel = commitment.channelOfRecord {
                    Text("Channel: \(channel.displayName)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                if let note = resolution?.note, !note.isEmpty {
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

// MARK: - Letter-of-the-agreement unlock entry

private struct LetterUnlockRow: View {
    let record: LetterUnlockRecord

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "doc.text.magnifyingglass")
                .font(.caption)
                .frame(width: 34, height: 34)
                .background(Circle().fill(Color.overload.opacity(0.12)))
                .foregroundStyle(Color.overload)

            VStack(alignment: .leading, spacing: 3) {
                Text("“\(record.agreementText)”")
                    .font(.subheadline.weight(.medium))
                    .lineLimit(1)
                HStack(spacing: 6) {
                    Text("AGREEMENT UNLOCKED")
                        .font(.caption2.weight(.bold))
                        .kerning(0.6)
                        .foregroundStyle(Color.overload)
                    Text("· The spirit returns from sabbatical.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }

            Spacer()

            Text(record.unlockedAt.formatted(.dateTime.month().day()))
                .font(.caption2.monospacedDigit())
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(Color(.secondarySystemGroupedBackground))
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Compliance copy entry (a ceremonial second copy of a decision)

private struct ComplianceCopyRow: View {
    let record: ComplianceCopyRecord

    private var typeLabel: String {
        switch record.decisionType {
        case .dropped: return "Dropped"
        case .deferred: return "Deferred"
        case .reduced: return "Reduced"
        }
    }

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "doc.on.doc")
                .font(.caption)
                .frame(width: 34, height: 34)
                .background(Circle().fill(Color.indigo.opacity(0.12)))
                .foregroundStyle(.indigo)

            VStack(alignment: .leading, spacing: 3) {
                Text(record.commitmentTitle)
                    .font(.subheadline.weight(.medium))
                    .lineLimit(1)
                HStack(spacing: 6) {
                    Text("COMPLIANCE COPY · \(typeLabel.uppercased())")
                        .font(.caption2.weight(.bold))
                        .kerning(0.6)
                        .foregroundStyle(.indigo)
                }
                Text("cc: \(record.distributionList)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 3) {
                if record.hours > 0 {
                    Text("−\(formatHours(record.hours))h")
                        .font(.subheadline.weight(.semibold).monospacedDigit())
                        .foregroundStyle(.green)
                }
                Text(record.filedAt.formatted(.dateTime.month().day()))
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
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

// MARK: - Empty states

private struct EmptyLogCard: View {
    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "scroll")
                .font(.title2)
                .foregroundStyle(.secondary)
            Text("No decisions recorded yet")
                .font(.subheadline.weight(.medium))
            Text("Every dropped, deferred, or reduced commitment is logged here — the team's greatest hits of saying no.")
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

private struct NoMatchesCard: View {
    let description: String
    let onClear: () -> Void

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.title2)
                .foregroundStyle(.secondary)
            Text(description)
                .font(.subheadline.weight(.medium))
                .multilineTextAlignment(.center)
            Button(action: onClear) {
                Label("Clear filters", systemImage: "xmark.circle")
                    .font(.caption.weight(.semibold))
            }
            .buttonStyle(.bordered)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 32)
        .padding(.horizontal, 16)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }
}
