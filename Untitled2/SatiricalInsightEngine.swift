//
//  SatiricalInsightEngine.swift
//  Untitled2
//

import Foundation

/// One satirical observation drawn from real board data.
/// Severity doubles as the escalation dial: 0 is wry, 3 is full quiet-quitting.
struct SatiricalInsight: Identifiable, Equatable {
    let id = UUID()
    let text: String
    let icon: String
    let severity: Int
}

@MainActor
enum SatiricalInsightEngine {

    /// How many consecutive recorded weeks opened over capacity.
    static func weeksOverCapacity(for store: CapacityStore) -> Int {
        store.weekRecords.filter { $0.debtAtStart > 0.001 }.count
    }

    static func insights(for store: CapacityStore) -> [SatiricalInsight] {
        var results: [SatiricalInsight] = []

        let over = store.isOverCapacity
        let weeksOver = weeksOverCapacity(for: store)
        let persistent = weeksOver >= 2
        let active = store.activeCommitments
        guard !active.isEmpty || over else { return [] }

        // Quiet-quitting tier: debt unchanged since last week.
        if store.debtUnchangedFromLastWeek {
            results.append(
                SatiricalInsight(
                    text: "Debt unchanged since last week. Bold. We are pivoting to doing exactly what the plan says, nothing more.",
                    icon: "moon.zzz",
                    severity: 3
                )
            )
        }

        // The arithmetic line, drier the longer the debt persists.
        if over {
            let hours = formatHours(store.commitmentDebt)
            let text = persistent
                ? "Week \(weeksOver) of carrying \(hours) hours of Commitment Debt. This is not a stretch goal; it is arithmetic."
                : "Your team has \(hours) hours of Commitment Debt. This is not a stretch goal; it is arithmetic."
            results.append(
                SatiricalInsight(
                    text: text,
                    icon: "function",
                    severity: persistent ? 2 : 1
                )
            )
        }

        // Zero buffer: the plan has no slack left for being human.
        if over, store.availableHours > 0, store.commitmentDebt >= store.availableHours * 0.25 {
            results.append(
                SatiricalInsight(
                    text: "Your plan assumes nobody gets sick, takes leave, or attends meetings.",
                    icon: "umbrella",
                    severity: persistent ? 2 : 1
                )
            )
        }

        // New commitments arrived, nothing was taken away.
        let addedThisWeek = active.filter {
            WeekClock.weekStart(from: $0.createdAt) == WeekClock.weekStart()
        }
        if over, !addedThisWeek.isEmpty, store.decisionsThisWeek.isEmpty {
            results.append(
                SatiricalInsight(
                    text: persistent
                        ? "Nothing was removed. The plan remains load-bearing."
                        : "A meeting was added. No work was removed.",
                    icon: "person.3",
                    severity: persistent ? 2 : 1
                )
            )
        }

        // Long-running commitments, urgency of a gym membership.
        if let stale = active
            .map({ ($0, WeekClock.daysOnBoard(since: $0.createdAt)) })
            .filter({ $1 >= 7 })
            .max(by: { $0.1 < $1.1 }) {
            let flagged = stale.0.deadlineFlags > 0
            let text = flagged
                ? "'\(stale.0.title)' has been marked urgent for \(stale.1) days. Urgency of a gym membership."
                : "'\(stale.0.title)' has been on the board for \(stale.1) days. It has the urgency of a gym membership."
            results.append(
                SatiricalInsight(
                    text: text,
                    icon: "clock.badge.exclamationmark",
                    severity: stale.1 >= 14 ? 2 : 1
                )
            )
        }

        // Everything is marked urgent. We sorted by due date.
        if active.count >= 3,
           let latest = active.map({ WeekClock.daysUntil($0.dueDate) }).max(),
           latest <= 5 {
            results.append(
                SatiricalInsight(
                    text: "Everything is marked urgent. We sorted by due date.",
                    icon: "calendar.badge.exclamationmark",
                    severity: 2
                )
            )
        }

        // On plan: reassure, with an expiry date.
        if !over {
            results.append(
                SatiricalInsight(
                    text: "The plan fits within paid hours. Enjoy it. Historically, this is a phase.",
                    icon: "checkmark.seal",
                    severity: 0
                )
            )
        }

        return results
            .sorted { $0.severity > $1.severity }
            .prefix(3)
            .map { $0 }
    }

    private static func formatHours(_ value: Double) -> String {
        value.truncatingRemainder(dividingBy: 1) == 0
            ? String(Int(value))
            : String(format: "%.1f", value)
    }
}
// MARK: - Bare Minimum Conditions

struct QuietQuitSuggestion {
    let line: String
    let type: ResolutionType
}

@MainActor
enum BareMinimumEngine {
    static func isActive(for store: CapacityStore) -> Bool {
        guard store.isSetUp, store.isOverCapacity else { return false }
        return store.weeksDebtPersisted >= 2
    }

    /// The banner escalates in dryness the longer the debt persists.
    static func bannerText(for store: CapacityStore) -> String {
        let weeks = store.weeksDebtPersisted
        if weeks >= 4 {
            return "Week \(weeks) of unchanged debt. The plan has been accepted exactly as written. Nothing more, nothing earlier, no follow-ups after 5."
        }
        if weeks >= 3 {
            return "The overload is now official. Scope is whatever the document says it is. Hours remain the hours."
        }
        return "Persistent overload detected. Defaulting to doing exactly what was written down. Nothing more, nothing earlier."
    }

    /// One suggested quiet-quitting response per overdue commitment, deterministic per commitment.
    static func suggestion(for commitment: Commitment) -> QuietQuitSuggestion {
        let reduce = QuietQuitSuggestion(
            line: "Complete the written scope. Reply \u{201C}per my last email\u{201D}. Log off at 5.",
            type: .reduced
        )
        let deferIt = QuietQuitSuggestion(
            line: "The deadline has been moved to next week. By then it will be someone else's problem.",
            type: .deferred
        )
        let drop = QuietQuitSuggestion(
            line: "This has been quietly retired. It will be missed briefly, in a meeting that could have been an email.",
            type: .dropped
        )
        var options = [reduce, deferIt, drop]
        if commitment.estimatedHours <= 1 { options.removeFirst() } // nothing meaningful to reduce
        let index = abs(commitment.id.hashValue) % options.count
        return options[index]
    }
}