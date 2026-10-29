//
//  TeamSetupView.swift
//  Untitled2
//

import SwiftUI

struct TeamSetupView: View {
    @ObservedObject var store: CapacityStore

    @State private var teamName = ""
    @State private var members: [TeamMember] = [
        TeamMember(name: "", weeklyHours: 40)
    ]

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("e.g. Platform Crew", text: $teamName)
                        .font(.headline)
                } header: {
                    Text("Team Name")
                } footer: {
                    Text("The board belongs to the people on it — the only stakeholders here are the people. Nothing is ever shared outside this team.")
                }

                Section {
                    ForEach($members) { $member in
                        HStack {
                            TextField("Name", text: $member.name)
                            Spacer()
                            TextField("0", value: $member.weeklyHours, format: .number)
                                .keyboardType(.decimalPad)
                                .multilineTextAlignment(.trailing)
                                .frame(maxWidth: 70)
                                .monospacedDigit()
                            Text("h/wk")
                                .foregroundStyle(.secondary)
                                .font(.caption)
                        }
                    }
                    .onDelete { offsets in
                        guard members.count > 1 else { return }
                        members.remove(atOffsets: offsets)
                    }

                    Button {
                        members.append(TeamMember(name: "", weeklyHours: 40))
                    } label: {
                        Label("Add Member", systemImage: "plus.circle")
                    }
                } header: {
                    Text("Members & Weekly Hours")
                } footer: {
                    Text("Hours should reflect paid, realistically available time — not a hopeful maximum. Nobody gets a prize for rounding up.")
                }

                Section {
                    Button {
                        store.createTeam(name: teamName, initialMembers: members)
                    } label: {
                        Text("Create Board")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                    }
                    .disabled(teamName.trimmingCharacters(in: .whitespaces).isEmpty
                              || members.allSatisfy { $0.name.trimmingCharacters(in: .whitespaces).isEmpty })
                }
            }
            .navigationTitle("Set Up Your Team")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

#Preview {
    TeamSetupView(store: CapacityStore())
}
