//
//  DropCreepReminders.swift
//  Untitled2
//

import Foundation
import UserNotifications

extension ReminderCadence {
    /// Repeating local triggers: weekly reminders arrive Monday morning,
    /// monthly ones on the first of the month. Gentle local nudges only.
    var trigger: UNCalendarNotificationTrigger {
        var components = DateComponents()
        switch self {
        case .weekly:
            components.weekday = 2 // Monday
        case .monthly:
            components.day = 1
        }
        components.hour = 9
        components.minute = 0
        return UNCalendarNotificationTrigger(dateMatching: components, repeats: true)
    }

    /// When the cadence delivers its nudge, in plain words.
    var scheduleLabel: String {
        switch self {
        case .weekly: return "Mondays at 9:00"
        case .monthly: return "the 1st of each month at 9:00"
        }
    }
}

/// Schedules the gentle local reminders that keep stopped work stopped.
/// Local notifications only — nothing leaves the device, no push infrastructure.
final class DropCreepReminderScheduler {
    static let shared = DropCreepReminderScheduler()

    private let center = UNUserNotificationCenter.current()
    private let prefix = "dropcreep."

    private func identifier(for entryID: UUID) -> String {
        prefix + entryID.uuidString
    }

    /// Asks iOS for permission the first time a reminder is enabled.
    func requestAuthorization() async -> Bool {
        (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
    }

    /// Brings pending notifications back in line with the entries —
    /// called whenever a cadence changes and once at launch.
    func refresh(_ entries: [NotDoingEntry]) {
        Task {
            await refreshAsync(entries)
        }
    }

    private func refreshAsync(_ entries: [NotDoingEntry]) async {
        let settings = await center.notificationSettings()
        guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else { return }

        let pending = await center.pendingNotificationRequests()
        let active = entries.filter { $0.reminderCadence != nil }.map { identifier(for: $0.id) }
        let stale = pending.map(\.identifier).filter { $0.hasPrefix(prefix) && !active.contains($0) }
        center.removePendingNotificationRequests(withIdentifiers: stale)

        for entry in entries where entry.reminderCadence != nil {
            schedule(entry)
        }
    }

    /// One gentle, repeating nudge for one entry.
    private func schedule(_ entry: NotDoingEntry) {
        let content = UNMutableNotificationContent()
        content.title = "Still gone."
        content.body = "\(entry.title) was dropped on \(entry.stoppedAt.formatted(.dateTime.month().day())). It stays dropped."
        content.sound = .default

        let request = UNNotificationRequest(
            identifier: identifier(for: entry.id),
            content: content,
            trigger: entry.reminderCadence?.trigger
        )
        center.add(request)
    }

    /// Removes the pending reminder for an entry.
    func cancel(entryID: UUID) {
        center.removePendingNotificationRequests(withIdentifiers: [identifier(for: entryID)])
    }
}