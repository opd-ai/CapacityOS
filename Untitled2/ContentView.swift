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
    @State private var selection = "board"

    var body: some View {
        TabView(selection: $selection) {
            BoardView(store: store)
                .tag("board")
                .tabItem {
                    Label("Board", systemImage: "square.grid.2x2")
                }
            ResolutionLogView(store: store)
                .tag("log")
                .tabItem {
                    Label("Log", systemImage: "scroll")
                }
            NotDoingListView(store: store)
                .tag("stopped")
                .tabItem {
                    Label("Stopped", systemImage: "list.slash")
                }
            AgreementsView(store: store)
                .tag("agreements")
                .tabItem {
                    Label("Agreements", systemImage: "handshake")
                }
            CirclesHomeView(store: store)
                .tag("circles")
                .tabItem {
                    Label("Circles", systemImage: "key")
                }
            TeamView(store: store, sync: store.sync)
                .tag("team")
                .tabItem {
                    Label("Team", systemImage: "person.2")
                }
        }
        .tint(.indigo)
        // Tapping the home-screen widget opens the board.
        .onOpenURL { url in
            if url.scheme == "capacityos" {
                selection = "board"
            }
        }
    }
}

#Preview {
    ContentView()
}
