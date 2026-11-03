//
//  Untitled2App.swift
//  CapacityOS
//

import SwiftUI
import UserNotifications

@main
struct CapacityOSApp: App {
    init() {
        // Pact-day reminder knocks deep-link into the tapped circle's chat.
        UNUserNotificationCenter.current().delegate = PactNotificationDelegate.shared
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}
