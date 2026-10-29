//
//  TeamView.swift
//  Untitled2
//

import SwiftUI

struct TeamView: View {
    @ObservedObject var store: CapacityStore
    @State private var newMemberName = ""
    @State private var newMemberHours = 40.0
    @State private var showAddMember = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ForEach(store.members) { member in
                        MemberHoursRow(member: member) { updated in
                            store.updateMember(updated)
                        }
                        .swipeActions {
                            Button(role: .destructive) {
                                store.removeMember(member)
                            } label: {
                                Label("Remove", systemImage: "trash")
                            }
                        }
                    }

                    Button {
                        showAddMember = true
                    } label: {
                        Label("Add Member", systemImage: "plus.circle")
                    }
                } header: {
                    Text("Available Hours This Week")
                } footer: {
                    Text("Each member sets their own realistically available, paid hours. The board totals them automatically.")
                }

                Section {
                    HStack {
                        Text("Total Available")
                        Spacer()
                        Text("\(formatHours(store.availableHours)) h")
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                    HStack {
                        Text("Total Committed")
                        Spacer()
                        Text("\(formatHours(store.committedHours)) h")
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                    HStack {
                        Text("Commitment Debt")
                        Spacer()
                        Text("\(store.commitmentDebt >= 0 ? "+" : "−")\(formatHours(abs(store.commitmentDebt))) h")
                            .monospacedDigit()
                            .fontWeight(.semibold)
                            .foregroundStyle(store.isOverCapacity ? Color.overload : .green)
                    }
                } header: {
                    Text("Plan Summary")
                }

                Section {
                    HStack {
                        Text("Team Name")
                        Spacer()
                        TextField("Team name", text: Binding(
                            get: { store.teamName },
                            set: { store.updateTeamName($0) }
                        ))
                        .multilineTextAlignment(.trailing)
                    }
                } footer: {
                    Text("This board and everything on it stays within this team. Nothing is shared with managers, employers, or any outside system.")
                }
            }
            .navigationTitle("Team")
            .navigationBarTitleDisplayMode(.inline)
            .alert("Add Member", isPresented: $showAddMember) {
                TextField("Name", text: $newMemberName)
                Stepper("\(Int(newMemberHours)) h/wk", value: $newMemberHours, in: 1...80, step: 1)
                Button("Add") {
                    store.addMember(TeamMember(name: newMemberName, weeklyHours: newMemberHours))
                    newMemberName = ""
                    newMemberHours = 40
                }
                Button("Cancel", role: .cancel) {
                    newMemberName = ""
                }
            } message: {
                Text("New members add their own weekly hours.")
            }
        }
    }

    private func formatHours(_ value: Double) -> String {
        value.truncatingRemainder(dividingBy: 1) == 0
            ? String(Int(value))
            : String(format: "%.1f", value)
    }
}

struct MemberHoursRow: View {
    let member: TeamMember
    let onUpdate: (TeamMember) -> Void

    @State private var hours: Double

    init(member: TeamMember, onUpdate: @escaping (TeamMember) -> Void) {
        self.member = member
        self.onUpdate = onUpdate
        _hours = State(initialValue: member.weeklyHours)
    }

    var body: some View {
        HStack {
            Text(member.initials)
                .font(.caption.weight(.bold))
                .frame(width: 30, height: 30)
                .background(Circle().fill(Color.indigo.opacity(0.12)))
                .foregroundStyle(.indigo)

            Text(member.name)

            Spacer()

            Stepper(value: $hours, in: 1...80, step: 0.5) {
                Text("\(formatHours(hours)) h/wk")
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            .fixedSize()
            .onChange(of: hours) { _, newValue in
                var updated = member
                updated.weeklyHours = newValue
                onUpdate(updated)
            }
        }
    }

    private func formatHours(_ value: Double) -> String {
        value.truncatingRemainder(dividingBy: 1) == 0
            ? String(Int(value))
            : String(format: "%.1f", value)
    }
}
