//
//  Untitled2App.swift
//  Untitled2
//
//  Created by Neel Makhecha on 9/5/25.
//

import SwiftUI
import UserNotifications

@main
struct Untitled2App: App {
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
