//
//  TeamView.swift
//  Untitled2
//

import SwiftUI

struct TeamView: View {
    @ObservedObject var store: CapacityStore
    @ObservedObject var sync: TeamSpaceSync
    @State private var newMemberName = ""
    @State private var newMemberHours = 40.0
    @State private var showAddMember = false

    // Personal quiet hours — on-device only, never synced, never shared.
    @AppStorage("quietHoursEnabled") private var quietHoursEnabled = false
    @AppStorage("quietHoursStartSeconds") private var quietHoursStart = 64800.0
    @AppStorage("quietHoursEndSeconds") private var quietHoursEnd = 28800.0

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
                    Text("Each member sets their own realistically available, paid hours. The board totals them automatically. Rounding down is not just allowed; it is encouraged.")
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
                    NavigationLink {
                        DebtHistoryView(store: store)
                    } label: {
                        Label("Debt History", systemImage: "chart.line.uptrend.xyaxis")
                    }
                } header: {
                    Text("Debt History")
                } footer: {
                    Text("The opening debt of every recorded week, charted: red over capacity, green under, hours marked. Tap a week for its details.")
                }

                Section {
                    NavigationLink {
                        KnowledgeMapView(store: store)
                    } label: {
                        Label("Knowledge Map", systemImage: "person.2")
                    }

                    NavigationLink {
                        QuietQuittingPlaybookView(store: store)
                    } label: {
                        Label("Quiet Quitting Playbook", systemImage: "book.closed")
                    }
                } header: {
                    Text("Knowledge Map")
                } footer: {
                    Text("Work that lives in one head, mapped: tag what only one member can execute, read the handover note it keeps asking for, and clear a tag by adding a second capable name. The playbook below it is the field guide of ready-made refusals.")
                }

                Section {
                    NavigationLink {
                        NoLedgerView(store: store)
                    } label: {
                        Label("No Ledger", systemImage: "notebook")
                    }
                } header: {
                    Text("No Ledger")
                } footer: {
                    Text("A private record of the noes you held this week: work declined under a circle's pledge or a held pact, playbook lines you copied, check-ins you marked. Yours only — never shared, never synced, never seen by anyone else.")
                }

                Section {
                    ForEach(AchievementType.allCases) { type in
                        AchievementRow(
                            type: type,
                            earned: store.earnedAchievement(for: type)
                        )
                    }
                } header: {
                    Text("Team Achievements")
                } footer: {
                    Text("Earned by the team for keeping commitments within paid hours. Team-level only — no leaderboards, no streaks, no badges for skipping assigned work.")
                }

                Section {
                    NavigationLink {
                        FakeMetricsEditorView(store: store)
                    } label: {
                        Label("Customize Fake Metrics", systemImage: "chart.bar")
                    }
                } header: {
                    Text("Fake Corporate Metrics")
                } footer: {
                    Text("Rename the built-ins or author metrics of your own — 'Heroics Prevented', 'Hours Returned to Humanity' — and choose which real team data feeds each. Defaults are provided; nothing is required.")
                }

                Section {
                    ForEach(store.templates) { template in
                        VStack(alignment: .leading, spacing: 3) {
                            Text(template.title)
                                .font(.subheadline.weight(.semibold))

                            Text("\(template.project) · \(formatHours(template.hours)) h")
                                .font(.caption)
                                .foregroundStyle(.secondary)

                            if let outcome = template.outcome, !outcome.isEmpty {
                                Text(outcome)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(2)
                            }
                        }
                        .padding(.vertical, 2)
                        .swipeActions {
                            Button(role: .destructive) {
                                store.removeTemplate(template)
                            } label: {
                                Label("Remove", systemImage: "trash")
                            }
                        }
                    }

                    if store.templates.isEmpty {
                        Text("No templates yet. Fill in recurring work once on the Add sheet, save it from the ••• menu, and never type it again. The work may recur; the typing doesn't have to.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .padding(.vertical, 2)
                    }
                } header: {
                    Text("Commitment Templates")
                } footer: {
                    Text("Recurring work starts from these with one tap on the Add sheet. A template stores the task, project, effort, and outcome — never an owner or due date — and stays in the team space.")
                }

                Section {
                    HStack(spacing: 12) {
                        Image(systemName: "arrow.triangle.2.circlepath.icloud")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(syncIconColor)
                            .frame(width: 32, height: 32)
                            .background(Circle().fill(Color.indigo.opacity(0.12)))

                        VStack(alignment: .leading, spacing: 2) {
                            Text("iCloud Sync")
                                .font(.subheadline.weight(.semibold))

                            Text(sync.statusLine)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }

                        Spacer()
                    }
                } header: {
                    Text("iCloud Sync")
                } footer: {
                    Text("Syncs through your own iCloud (private database): the board, the team's decisions, the not-doing list, agreements, templates, members, and weekly history. A new phone picks the team up mid-week. Conflicts resolve last-writer-wins per commitment. Never leaves the device: circles — their keys and chats stay here — plus meeting logs and invisible work. Nothing is sent to any employer or outside system.")
                }

                Section {
                    Toggle(isOn: $quietHoursEnabled) {
                        Label("Quiet hours", systemImage: "moon.stars")
                    }

                    if quietHoursEnabled {
                        HStack {
                            Text("Starts")
                            Spacer()
                            DatePicker("Quiet hours start", selection: quietStartBinding,
                                       displayedComponents: .hourAndMinute)
                                .labelsHidden()
                        }
                        HStack {
                            Text("Ends")
                            Spacer()
                            DatePicker("Quiet hours end", selection: quietEndBinding,
                                       displayedComponents: .hourAndMinute)
                                .labelsHidden()
                        }
                    }
                } header: {
                    Text("Quiet Hours")
                } footer: {
                    Text("Your own guardrail, stored on this device only: during quiet hours the board dims its add action, with a one-tap ten-minute lift that logs nothing. Nobody else ever sees this.")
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
                Text("New members add their own weekly hours. Fewer is fine.")
            }
        }
    }

    private var quietStartBinding: Binding<Date> {
        Binding(
            get: { QuietHours.date(fromSeconds: quietHoursStart) },
            set: { quietHoursStart = QuietHours.seconds(from: $0) }
        )
    }

    private var quietEndBinding: Binding<Date> {
        Binding(
            get: { QuietHours.date(fromSeconds: quietHoursEnd) },
            set: { quietHoursEnd = QuietHours.seconds(from: $0) }
        )
    }

    private var syncIconColor: Color {
        switch sync.status {
        case .unavailable, .failed: return .secondary
        default: return .indigo
        }
    }

    private func formatHours(_ value: Double) -> String {
        value.truncatingRemainder(dividingBy: 1) == 0
            ? String(Int(value))
            : String(format: "%.1f", value)
    }
}

struct AchievementRow: View {
    let type: AchievementType
    let earned: EarnedAchievement?

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: earned != nil ? type.icon : "lock")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(earned != nil ? .indigo : Color.secondary.opacity(0.45))
                .frame(width: 32, height: 32)
                .background(Circle().fill((earned != nil ? Color.indigo : Color.secondary).opacity(0.12)))

            VStack(alignment: .leading, spacing: 2) {
                Text(type.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(earned != nil ? .primary : .secondary)

                Text(type.achievementDescription)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            if let earned {
                Text(earned.date.formatted(date: .abbreviated, time: .omitted))
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
            } else {
                Text("Locked")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(.vertical, 2)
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
