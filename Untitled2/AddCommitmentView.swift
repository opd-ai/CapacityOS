//
//  AddCommitmentView.swift
//  Untitled2
//

import SwiftUI

struct AddCommitmentView: View {
    @ObservedObject var store: CapacityStore
    /// When set, the sheet edits an existing active commitment instead of adding one.
    var editingCommitmentID: UUID? = nil
    @Environment(\.dismiss) private var dismiss

    @State private var title = ""
    @State private var project = ""
    @State private var useNewProject = false
    @State private var newProjectName = ""
    @State private var ownerID: UUID?
    @State private var hours = 4.0
    @State private var dueDate = Date().addingTimeInterval(7 * 24 * 3600)
    @State private var outcome = ""
    @State private var notDoingMatch: NotDoingEntry?
    @State private var showTemplateSaved = false
    @State private var didPrefill = false
    @State private var channel: ChannelOfRecord = .circle

    private var isEditing: Bool { editingCommitmentID != nil }

    private var editingCommitment: Commitment? {
        guard let id = editingCommitmentID else { return nil }
        return store.commitments.first { $0.id == id }
    }

    private var canSave: Bool {
        !title.trimmingCharacters(in: .whitespaces).isEmpty && hours > 0
    }

    private var resolvedProject: String {
        useNewProject ? newProjectName : project
    }

    // MARK: - Capacity impact preview (quiet arithmetic under the form)

    /// The week's debt after this sheet saves: the current board plus the
    /// estimate as it is being typed. In edit mode the existing commitment's
    /// hours swap out for the new figure first.
    private var projectedDebt: Double {
        if let commitment = editingCommitment {
            return store.commitmentDebt - commitment.estimatedHours + hours
        }
        return store.commitmentDebt + hours
    }

    /// The delta phrase: what this commitment adds, frees, or nothing.
    private var deltaPhrase: String? {
        if let commitment = editingCommitment {
            let delta = hours - commitment.estimatedHours
            if delta > 0.001 { return "Adds \(store.formatHours(delta))h." }
            if delta < -0.001 { return "Frees \(store.formatHours(-delta))h." }
            return nil
        }
        return "Adds \(store.formatHours(hours))h."
    }

    /// The quiet one-liner: what the week looks like after this commitment.
    private var impactLine: String {
        let overNow = store.isOverCapacity
        let overAfter = projectedDebt > 0.001
        let delta = deltaPhrase.map { $0 + " " } ?? ""

        switch (overNow, overAfter) {
        case (false, true):
            return "\(delta)The week would go +\(store.formatHours(projectedDebt))h over capacity."
        case (true, true):
            return "\(delta)The week goes from +\(store.formatHours(store.commitmentDebt))h to +\(store.formatHours(projectedDebt))h over capacity."
        case (true, false):
            return "\(delta)The week comes back on plan."
        case (false, false):
            return "\(delta)The week stays on plan."
        }
    }

    /// True the moment the estimate tips a plan that fit over capacity.
    private var tipsOverJustNow: Bool {
        !store.isOverCapacity && projectedDebt > 0.001
    }

    var body: some View {
        NavigationStack {
            Form {
                if !store.templates.isEmpty && !isEditing {
                    Section {
                        Menu {
                            ForEach(store.templates) { template in
                                Button("\(template.title) — \(template.project), \(formatHours(template.hours)) h") {
                                    apply(template)
                                }
                            }
                        } label: {
                            HStack {
                                Label("Start from template", systemImage: "square.on.square.dashed")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.indigo)
                                Spacer()
                                Image(systemName: "chevron.up.chevron.down")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(.secondary)
                            }
                        }
                    } footer: {
                        Text("One tap fills in the task, project, effort, and outcome. Only owner and due date are left to you.")
                    }
                }

                Section("Task") {
                    TextField("What are we signing up for?", text: $title)
                        .font(.headline)
                }

                if let match = notDoingMatch {
                    Section {
                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: "exclamationmark.triangle")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(Color.overload)

                            VStack(alignment: .leading, spacing: 3) {
                                Text("This is on the not-doing list.")
                                    .font(.caption.weight(.bold))
                                    .kerning(0.4)
                                    .foregroundStyle(Color.overload)
                                Text("The team stopped “\(match.title)” on \(match.stoppedAt.formatted(.dateTime.month().day())). Adding it back undoes a decision.")
                                    .font(.footnote)
                                    .foregroundStyle(.primary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }

                            Spacer(minLength: 0)
                        }
                        .padding(.vertical, 2)
                    }
                }

                Section("Project") {
                    Picker("Project", selection: $useNewProject) {
                        ForEach(store.projectNames, id: \.self) { name in
                            Text(name).tag(false)
                        }
                        Text("New Project…").tag(true)
                    }

                    if useNewProject {
                        TextField("Project name", text: $newProjectName)
                    }
                }

                Section {
                    Picker("Owner", selection: $ownerID) {
                        Text("Unassigned").tag(UUID?.none)
                        ForEach(store.members) { member in
                            Text(member.name).tag(UUID?.some(member.id))
                        }
                    }

                    HStack {
                        Text("Estimated Effort")
                        Spacer()
                        Stepper(value: $hours, in: 0.5...80, step: 0.5) {
                            Text("\(formatHours(hours)) h")
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                        }
                    }

                    DatePicker("Due Date", selection: $dueDate, displayedComponents: .date)
                } header: {
                    Text("Effort & Schedule")
                } footer: {
                    Text("Estimate high enough to be true. Optimism is how the debt starts.")
                }

                Section {
                    Picker("Channel of record", selection: $channel) {
                        ForEach(ChannelOfRecord.allCases) { channel in
                            Text(channel.displayName).tag(channel)
                        }
                    }
                } header: {
                    Text("Channel of Record")
                } footer: {
                    Text("Where did this work enter from? Verbal requests do not exist. Please resubmit through channels.")
                }

                Section {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(impactLine)
                            .font(.footnote)
                            .foregroundStyle(projectedDebt > 0.001 ? Color.overload : .secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        if tipsOverJustNow {
                            Text("The plan was fine until just now.")
                                .font(.footnote)
                                .foregroundStyle(Color.overload)
                        }
                    }
                } header: {
                    Text("Capacity Impact")
                } footer: {
                    Text("New work enters the board as 'Under deliberation' for 48 hours. It counts toward Commitment Debt only after the window lapses — and can be declined cost-free in the meantime. Haste is a management value.")
                }

                Section {
                    TextEditor(text: $outcome)
                        .frame(minHeight: 72)
                        .scrollContentBackground(.hidden)
                } header: {
                    Text("Expected Outcome")
                } footer: {
                    Text("What does done look like? A rough guess is fine. Precision is a fantasy.")
                }

                Section {
                    Text("Visible to your team only. Always.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                }
            }
            .navigationTitle(isEditing ? "Edit Commitment" : "New Commitment")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                if !isEditing {
                    ToolbarItem(placement: .topBarTrailing) {
                        Menu {
                            Button {
                                saveAsTemplate()
                            } label: {
                                Label("Save as template", systemImage: "bookmark.plus")
                            }
                        } label: {
                            Image(systemName: "ellipsis.circle")
                        }
                        .disabled(title.trimmingCharacters(in: .whitespaces).isEmpty)
                        .accessibilityLabel("More actions")
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isEditing ? "Save" : "Add") {
                        save()
                    }
                    .disabled(!canSave || (useNewProject && newProjectName.trimmingCharacters(in: .whitespaces).isEmpty))
                }
            }
            .alert("Template saved", isPresented: $showTemplateSaved) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("Recurring work can now start from it. Templates store no owner or due date, and stay in the team space.")
            }
        }
        .presentationDetents([.large])
        .onAppear {
            guard !didPrefill else { return }
            didPrefill = true

            if let commitment = editingCommitment {
                // Edit mode: the sheet opens pre-filled with what's on the board.
                title = commitment.title
                hours = commitment.estimatedHours
                dueDate = commitment.dueDate
                outcome = commitment.outcome
                ownerID = commitment.ownerID
                channel = commitment.channelOfRecord ?? .circle

                if let existing = store.projectNames.first(where: {
                    $0.caseInsensitiveCompare(commitment.project) == .orderedSame
                }) {
                    project = existing
                    useNewProject = false
                } else {
                    useNewProject = true
                    newProjectName = commitment.project
                }
            } else {
                project = store.projectNames.first ?? ""
                useNewProject = project.isEmpty
                ownerID = store.members.first?.id
            }

            notDoingMatch = store.notDoingWarning(for: title)
        }
        .onChange(of: title) { _, newValue in
            notDoingMatch = store.notDoingWarning(for: newValue)
        }
    }

    /// One-tap start: fills the task, project, effort, and outcome from the
    /// template. Owner and due date stay for the member.
    private func apply(_ template: CommitmentTemplate) {
        title = template.title

        if let existing = store.projectNames.first(where: {
            $0.caseInsensitiveCompare(template.project) == .orderedSame
        }) {
            project = existing
            useNewProject = false
        } else if template.project != "Unassigned" {
            useNewProject = true
            newProjectName = template.project
        }

        hours = max(0.5, template.hours)
        outcome = template.outcome ?? ""
        notDoingMatch = store.notDoingWarning(for: template.title)
    }

    private func saveAsTemplate() {
        store.addTemplate(title: title, project: resolvedProject, hours: hours, outcome: outcome)
        showTemplateSaved = true
    }

    private func save() {
        if let commitment = editingCommitment {
            store.updateCommitment(
                commitment.id,
                title: title,
                project: resolvedProject,
                ownerID: ownerID,
                estimatedHours: hours,
                dueDate: dueDate,
                outcome: outcome
            )
            store.setChannelOfRecord(channel, for: commitment.id)
        } else {
            store.addCommitment(
                Commitment(
                    title: title,
                    project: resolvedProject,
                    ownerID: ownerID,
                    estimatedHours: hours,
                    dueDate: dueDate,
                    outcome: outcome,
                    channelOfRecord: channel
                )
            )
        }
        dismiss()
    }

    private func formatHours(_ value: Double) -> String {
        value.truncatingRemainder(dividingBy: 1) == 0
            ? String(Int(value))
            : String(format: "%.1f", value)
    }
}
