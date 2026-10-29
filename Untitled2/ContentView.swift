//
//  ContentView.swift
//  Untitled2
//

import SwiftUI

struct ContentView: View {
    @StateObject private var store = CapacityStore()
    @AppStorage("hasSeenFirstRunTour") private var hasSeenFirstRunTour = false

    var body: some View {
        if !hasSeenFirstRunTour && !store.isSetUp {
            FirstRunTourView {
                // One tap on Skip or on the final card — never shown again.
                hasSeenFirstRunTour = true
            }
        } else if store.isSetUp {
            MainTabView(store: store)
        } else {
            TeamSetupView(store: store)
        }
    }
}

struct MainTabView: View {
    @ObservedObject var store: CapacityStore

    var body: some View {
        TabView {
            BoardView(store: store)
                .tabItem {
                    Label("Board", systemImage: "square.grid.2x2")
                }
            ResolutionLogView(store: store)
                .tabItem {
                    Label("Log", systemImage: "scroll")
                }
            NotDoingListView(store: store)
                .tabItem {
                    Label("Stopped", systemImage: "list.slash")
                }
            AgreementsView(store: store)
                .tabItem {
                    Label("Agreements", systemImage: "handshake")
                }
            CirclesHomeView(store: store)
                .tabItem {
                    Label("Circles", systemImage: "key")
                }
            TeamView(store: store)
                .tabItem {
                    Label("Team", systemImage: "person.2")
                }
        }
        .tint(.indigo)
    }
}

#Preview {
    ContentView()
}
