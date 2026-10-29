//
//  PactReminders.swift
//  Untitled2
//

import Foundation
import UserNotifications
import CryptoKit

// MARK: - Persisted pact-day reminder records

/// One pact-day reminder, kept on this device only. The pact itself is
/// live-only, so the reminder remembers its circle, its weekday, and its text —
/// nothing else, and nothing that leaves the phone.
struct PactReminderRecord: Codable, Identifiable, Equatable {
    var circleID: UUID
    var circleName: String
    var pactText: String
    var weekday: Int

    /// A stable identifier derived from the circle, the weekday, and the pact
    /// text — so the same pact rescheduled in a later session keeps its reminder.
    var id: String {
        PactReminderRecord.identifier(circleID: circleID, weekday: weekday, pactText: pactText)
    }

    static func identifier(circleID: UUID, weekday: Int, pactText: String) -> String {
        let material = "\(circleID.uuidString)|\(weekday)|\(pactText)"
        let digest = SHA256.hash(data: Data(material.utf8)).prefix(12)
        return "pactday." + digest.map { String(format: "%02x", $0) }.joined()
    }
}

// MARK: - Scheduler

/// Schedules the polite morning-of knock for one pact, repeating weekly on its
/// weekday. Local notifications only — no push infrastructure, nothing synced,
/// nothing leaves the device. Silencing is the same toggle that turned it on.
@MainActor
final class PactReminderScheduler: ObservableObject {
    static let shared = PactReminderScheduler()

    private let center = UNUserNotificationCenter.current()
    private let storageKey = "pactday.reminders"

    @Published private(set) var records: [PactReminderRecord] = []

    private init() {
        if let data = UserDefaults.standard.data(forKey: storageKey),
           let decoded = try? JSONDecoder().decode([PactReminderRecord].self, from: data) {
            records = decoded
        }
    }

    private func save() {
        if let data = try? JSONEncoder().encode(records) {
            UserDefaults.standard.set(data, forKey: storageKey)
        }
        objectWillChange.send()
    }

    /// Whether the morning-of reminder is on for a pact on this device.
    func isOn(circleID: UUID, weekday: Int, pactText: String) -> Bool {
        records.contains {
            $0.circleID == circleID && $0.weekday == weekday && $0.pactText == pactText
        }
    }

    /// When the knock arrives, in plain words.
    func scheduleLabel(for weekday: Int) -> String {
        let name = Calendar.current.weekdaySymbols[(weekday - 1) % 7]
        return "\(name)s at 8:30"
    }

    /// Turns the reminder on or off. Returns false only when iOS declined
    /// permission for a first-time enable — the toggle then stays off.
    func setEnabled(
        _ enabled: Bool,
        circleID: UUID,
        circleName: String,
        pactText: String,
        weekday: Int
    ) async -> Bool {
        let identifier = PactReminderRecord.identifier(
            circleID: circleID,
            weekday: weekday,
            pactText: pactText
        )
        center.removePendingNotificationRequests(withIdentifiers: [identifier])
        records.removeAll { $0.id == identifier }

        guard enabled else {
            save()
            return true
        }

        guard await requestAuthorization() else {
            save()
            return false
        }

        let name = Calendar.current.weekdaySymbols[(weekday - 1) % 7]
        let content = UNMutableNotificationContent()
        content.title = "It's \(name)."
        content.body = "\(pactText) The pact lives on your phone, nowhere else."
        content.sound = .default
        content.userInfo = ["circleID": circleID.uuidString]

        var components = DateComponents()
        components.weekday = weekday
        components.hour = 8
        components.minute = 30
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: true)

        try? await center.add(UNNotificationRequest(identifier: identifier, content: content, trigger: trigger))

        records.append(
            PactReminderRecord(
                circleID: circleID,
                circleName: circleName,
                pactText: pactText,
                weekday: weekday
            )
        )
        save()
        return true
    }

    /// When a circle is gone, its reminders go with it — the pact card that
    /// would carry the toggle no longer exists.
    func cancelAll(forCircleID circleID: UUID) {
        let identifiers = records.filter { $0.circleID == circleID }.map(\.id)
        guard !identifiers.isEmpty else { return }
        center.removePendingNotificationRequests(withIdentifiers: identifiers)
        records.removeAll { $0.circleID == circleID }
        save()
    }

    /// Asks iOS for permission the first time a reminder is enabled.
    private func requestAuthorization() async -> Bool {
        (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
    }
}

// MARK: - Tapping the knock opens that circle's chat

/// Carries a tapped pact reminder's circle to the tabs: Circles first, then
/// the circle's chat, presented like any other chat.
@MainActor
final class PactReminderRouter: ObservableObject {
    static let shared = PactReminderRouter()
    @Published var pendingCircleID: UUID?
}

/// The notification delegate: pact-day knocks are the only notifications that
/// deep-link, and they carry only the circle id — no message content ever
/// rides along, because there is no message content to ride along.
final class PactNotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    static let shared = PactNotificationDelegate()

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        guard response.notification.request.identifier.hasPrefix("pactday."),
              let circleIDString = response.notification.request.content.userInfo["circleID"] as? String,
              let circleID = UUID(uuidString: circleIDString)
        else { return }
        await MainActor.run {
            PactReminderRouter.shared.pendingCircleID = circleID
        }
    }

    /// The knock shows as a polite banner even when the app is open.
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }
}