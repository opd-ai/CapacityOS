//
//  DeadlineReminders.swift
//  Untitled2
//

import Foundation
import UserNotifications

/// The copy a deadline reminder carries. It stays on the team's side:
/// when the work is due and how long it has been sitting there.
enum DeadlineReminderCopy {
    /// "Due tomorrow: the revised pricing deck. It has been urgent for 11 days."
    static func nightBeforeBody(for commitment: Commitment) -> String {
        "Due tomorrow: \(commitment.title). It has been urgent for \(WeekClock.daysOnBoard(since: commitment.createdAt)) days."
    }

    /// "Due today: the revised pricing deck. It has been urgent for 12 days."
    static func morningOfBody(for commitment: Commitment) -> String {
        "Due today: \(commitment.title). It has been urgent for \(WeekClock.daysOnBoard(since: commitment.createdAt)) days."
    }
}

/// Schedules the local deadline reminders members turn on per commitment.
/// Local notifications only — nothing leaves the device, no push infrastructure.
final class DeadlineReminderScheduler {
    static let shared = DeadlineReminderScheduler()

    private let center = UNUserNotificationCenter.current()
    private let prefix = "deadline."

    /// Requests notification permission the first time a reminder is enabled.
    func requestAuthorization() async -> Bool {
        (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
    }

    /// Brings pending deadline notifications back in line with the commitments —
    /// called whenever reminders change, when commitments leave the board, and at launch.
    func refresh(_ commitments: [Commitment]) {
        Task {
            await refreshAsync(commitments)
        }
    }

    private func refreshAsync(_ commitments: [Commitment]) async {
        let settings = await center.notificationSettings()
        guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else {
            return
        }

        let pending = await center.pendingNotificationRequests()
        var expected: Set<String> = []
        let now = Date()
        for commitment in commitments where commitment.resolution == nil {
            guard let reminder = commitment.deadlineReminder else { continue }
            if reminder.nightBefore {
                let fire = fireDate(for: commitment.dueDate, timing: .nightBefore)
                if fire > now {
                    let id = notificationID(for: commitment.id, timing: .nightBefore)
                    expected.insert(id)
                    schedule(commitment, timing: .nightBefore, identifier: id, fireDate: fire)
                }
            }
            if reminder.morningOf {
                let fire = fireDate(for: commitment.dueDate, timing: .morningOf)
                if fire > now {
                    let id = notificationID(for: commitment.id, timing: .morningOf)
                    expected.insert(id)
                    schedule(commitment, timing: .morningOf, identifier: id, fireDate: fire)
                }
            }
        }
        let stale = pending.map(\.identifier).filter { $0.hasPrefix(prefix) && !expected.contains($0) }
        if !stale.isEmpty {
            center.removePendingNotificationRequests(withIdentifiers: stale)
        }
    }

    /// Removes every pending reminder for a commitment (the one-tap silence).
    func cancel(commitmentID: UUID) {
        center.removePendingNotificationRequests(withIdentifiers: [
            notificationID(for: commitmentID, timing: .nightBefore),
            notificationID(for: commitmentID, timing: .morningOf)
        ])
    }

    private enum Timing {
        case nightBefore
        case morningOf
    }

    private func notificationID(for commitmentID: UUID, timing: Timing) -> String {
        switch timing {
        case .nightBefore: return prefix + commitmentID.uuidString + ".night"
        case .morningOf: return prefix + commitmentID.uuidString + ".morning"
        }
    }

    /// Night-before reminders fire at 20:00 the evening before the due date;
    /// morning-of reminders at 08:00 on the due day. One-shot, non-repeating.
    private func fireDate(for dueDate: Date, timing: Timing) -> Date {
        let calendar = Calendar.current
        let hour: Int
        let dayOffset: Int
        switch timing {
        case .nightBefore:
            hour = 20
            dayOffset = -1
        case .morningOf:
            hour = 8
            dayOffset = 0
        }
        var components = calendar.dateComponents([.year, .month, .day], from: dueDate)
        components.day = (components.day ?? 1) + dayOffset
        components.hour = hour
        components.minute = 0
        return calendar.date(from: components) ?? .distantPast
    }

    /// One local reminder for one commitment at one moment in time.
    private func schedule(_ commitment: Commitment, timing: Timing, identifier: String, fireDate: Date) {
        let content = UNMutableNotificationContent()
        content.title = "Deadline"
        switch timing {
        case .nightBefore:
            content.body = DeadlineReminderCopy.nightBeforeBody(for: commitment)
        case .morningOf:
            content.body = DeadlineReminderCopy.morningOfBody(for: commitment)
        }
        content.sound = .default

        var components = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: fireDate)
        components.second = 0
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        center.add(UNNotificationRequest(identifier: identifier, content: content, trigger: trigger))
    }
}