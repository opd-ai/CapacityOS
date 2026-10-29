//
//  AddCommitmentView.swift
//  Untitled2
//

import SwiftUI

struct AddCommitmentView: View {
    @ObservedObject var store: CapacityStore
    @Environment(\.dismiss) private var dismiss

    @State private var title = ""
    @State private var project = ""
    @State private var useNewProject = false
    @State private var newProjectName = ""
    @State private var ownerID: UUID?
    @State private var hours = 4.0
    @State private var dueDate = Date().addingTimeInterval(7 * 24 * 3600)
    @State private var outcome = ""

    private var canSave: Bool {
        !title.trimmingCharacters(in: .whitespaces).isEmpty && hours > 0
    }

    private var resolvedProject: String {
        useNewProject ? newProjectName : project
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Task") {
                    TextField("What needs doing?", text: $title)
                        .font(.headline)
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

                Section("Effort & Schedule") {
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
            .navigationTitle("New Commitment")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") {
                        save()
                    }
                    .disabled(!canSave || (useNewProject && newProjectName.trimmingCharacters(in: .whitespaces).isEmpty))
                }
            }
        }
        .presentationDetents([.large])
        .onAppear {
            project = store.projectNames.first ?? ""
            useNewProject = project.isEmpty
            ownerID = store.members.first?.id
        }
    }

    private func save() {
        store.addCommitment(
            Commitment(
                title: title,
                project: resolvedProject,
                ownerID: ownerID,
                estimatedHours: hours,
                dueDate: dueDate,
                outcome: outcome
            )
        )
        dismiss()
    }

    private func formatHours(_ value: Double) -> String {
        value.truncatingRemainder(dividingBy: 1) == 0
            ? String(Int(value))
            : String(format: "%.1f", value)
    }
}
