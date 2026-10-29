//
//  NotDoingList.swift
//  Untitled2
//

import SwiftUI

// MARK: - Matching engine

/// Decides when a new commitment looks like work the team already stopped.
enum NotDoingListEngine {
    static func match(title: String, entries: [NotDoingEntry]) -> NotDoingEntry? {
        let target = normalize(title)
        guard !target.isEmpty else { return nil }

        for entry in entries {
            let known = normalize(entry.title)
            guard !known.isEmpty else { continue }

            // Direct containment, either direction.
            let targetPhrase = target.joined(separator: " ")
            let knownPhrase = known.joined(separator: " ")
            if knownPhrase.contains(targetPhrase) || targetPhrase.contains(knownPhrase) {
                return entry
            }

            // Token overlap: most meaningful words shared means same work coming back.
            let meaningful = (target.count <= known.count ? target : known).filter { $0.count >= 4 }
            guard !meaningful.isEmpty else { continue }
            let larger = Set(target.count <= known.count ? known : target)
            let hits = meaningful.filter { larger.contains($0) }.count
            if Double(hits) / Double(meaningful.count) >= 0.6 {
                return entry
            }
        }
        return nil
    }

    private static func normalize(_ text: String) -> [String] {
        text.lowercased()
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
    }
}

// MARK: - Not-doing list screen

struct NotDoingListView: View {
    @ObservedObject var store: CapacityStore
    @State private var showAdd = false

    private var sortedEntries: [NotDoingEntry] {
        store.notDoingEntries.sorted { $0.stoppedAt > $1.stoppedAt }
    }

    private var totalHoursReturned: Double {
        store.notDoingEntries.compactMap(\.hoursReturned).reduce(0, +)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    statStrip
                    if sortedEntries.isEmpty {
                        emptyCard
                    } else {
                        entriesList
                    }
                    addRow
                    privacyFooter
                }
                .padding(.horizontal)
                .padding(.bottom, 24)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Not-Doing List")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showAdd = true
                    } label: {
                        Image(systemName: "plus")
                    }
                }
            }
            .sheet(isPresented: $showAdd) {
                AddNotDoingEntryView(store: store)
            }
        }
    }

    private var statStrip: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(store.notDoingEntries.count) entries")
                    .font(.title3.weight(.semibold).monospacedDigit())
                Text("work the team has proudly stopped")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text("\(formatHours(totalHoursReturned))h")
                    .font(.title3.weight(.semibold).monospacedDigit())
                    .foregroundStyle(.green)
                Text("returned")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(16)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .shadow(color: .black.opacity(0.05), radius: 8, y: 3)
    }

    private var entriesList: some View {
        VStack(spacing: 12) {
            ForEach(sortedEntries) { entry in
                NotDoingEntryRow(store: store, entry: entry)
            }
        }
    }

    private var addRow: some View {
        Button {
            showAdd = true
        } label: {
            Label("Add stopped work", systemImage: "plus")
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
        }
        .buttonStyle(.bordered)
        .tint(.indigo)
    }

    private var emptyCard: some View {
        VStack(spacing: 8) {
            Image(systemName: "list.slash")
                .font(.title2)
                .foregroundStyle(.secondary)
            Text("Nothing stopped yet")
                .font(.subheadline.weight(.medium))
            Text("When the team stops work, it lands here so it can't sneak back. Nothing on this list ever needs doing again.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 32)
        .padding(.horizontal, 16)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    private var privacyFooter: some View {
        Text("This list belongs to the team. Nothing here is shared outside the team space.")
            .font(.caption)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.top, 4)
    }

    private func formatHours(_ value: Double) -> String {
        value.truncatingRemainder(dividingBy: 1) == 0
            ? String(Int(value))
            : String(format: "%.1f", value)
    }
}

// MARK: - Entry row

struct NotDoingEntryRow: View {
    @ObservedObject var store: CapacityStore
    let entry: NotDoingEntry

    private var stoppedByName: String {
        store.member(for: entry.stoppedByMemberID)?.name ?? "the team"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                if let hours = entry.hoursReturned {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.down.circle")
                            .font(.caption2)
                        Text("\(formatHours(hours))h returned")
                            .font(.caption.weight(.semibold).monospacedDigit())
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(Color.green.opacity(0.14)))
                    .foregroundStyle(.green)
                }
                Spacer()
                Text(entry.stoppedAt.formatted(.dateTime.month().day()))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            Text(entry.title)
                .font(.subheadline.weight(.semibold))
                .lineLimit(2)

            Text(entry.project.uppercased())
                .font(.caption2.weight(.semibold))
                .kerning(0.6)
                .foregroundStyle(.secondary)

            Text("“\(entry.reason)”")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            reminderControl

            Divider()

            HStack {
                Button {
                    withAnimation { store.markStillGone(entryID: entry.id) }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: entry.lastCheckedStillGone == nil ? "checkmark.circle" : "checkmark.circle.fill")
                            .font(.caption)
                        Text(stillGoneLabel)
                            .font(.caption.weight(.semibold))
                    }
                    .foregroundStyle(entry.lastCheckedStillGone == nil ? Color.secondary : Color.green)
                }
                .buttonStyle(.plain)

                Spacer()
                Text("Stopped by \(stoppedByName)")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .shadow(color: .black.opacity(0.04), radius: 6, y: 2)
    }

    // MARK: - Reminder control (optional, off by default, managed per entry)

    private var reminderControl: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Image(systemName: reminderIcon)
                    .font(.caption)
                    .foregroundStyle(entry.reminderCadence == nil ? Color.secondary : .indigo)

                Menu {
                    ForEach(ReminderCadence.allCases) { cadence in
                        Button(cadence.displayName) {
                            withAnimation { store.enableReminder(cadence, for: entry.id) }
                        }
                    }
                    if entry.reminderCadence != nil {
                        Divider()
                        Button("Turn off", role: .destructive) {
                            withAnimation { store.setReminderCadence(nil, for: entry.id) }
                        }
                    }
                } label: {
                    HStack(spacing: 5) {
                        Text(reminderStatusText)
                            .font(.caption.weight(.semibold))
                        Image(systemName: "chevron.up.chevron.down")
                            .font(.caption2.weight(.semibold))
                    }
                    .foregroundStyle(entry.reminderCadence == nil ? Color.secondary : .indigo)
                }

                Spacer()

                if entry.reminderCadence != nil {
                    Button {
                        withAnimation { store.silenceReminder(for: entry.id) }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "bell.slash.fill")
                                .font(.caption2)
                            Text("Silence for good")
                                .font(.caption2.weight(.semibold))
                        }
                        .foregroundStyle(Color.overload)
                    }
                    .buttonStyle(.plain)
                }
            }

            if let cadence = entry.reminderCadence {
                Text("Reminds \(cadence.displayName.lowercased()) — \(cadence.scheduleLabel)")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            Text(entry.reminderMessage)
                .font(.caption2)
                .foregroundStyle(.secondary)

            if store.notificationsDenied {
                Text("Notifications are turned off in iOS Settings, so reminders can't arrive.")
                    .font(.caption2)
                    .foregroundStyle(Color.overload)
            }
        }
    }

    private var reminderIcon: String {
        if entry.reminderCadence != nil { return "bell.fill" }
        return entry.reminderSilenced ? "bell.slash.fill" : "bell.slash"
    }

    private var reminderStatusText: String {
        if entry.reminderCadence != nil { return "Reminder on" }
        return entry.reminderSilenced ? "Silenced" : "Reminder off"
    }

    private var stillGoneLabel: String {
        guard let last = entry.lastCheckedStillGone else { return "Still gone?" }
        return "Still gone · checked \(last.formatted(.dateTime.month().day()))"
    }

    private func formatHours(_ value: Double) -> String {
        value.truncatingRemainder(dividingBy: 1) == 0
            ? String(Int(value))
            : String(format: "%.1f", value)
    }
}

// MARK: - Add entry sheet

struct AddNotDoingEntryView: View {
    @ObservedObject var store: CapacityStore
    @Environment(\.dismiss) private var dismiss

    @State private var title = ""
    @State private var project = ""
    @State private var stoppedByMemberID: UUID?
    @State private var stoppedAt = Date()
    @State private var hours = 2.0
    @State private var reason = ""

    private var canSave: Bool {
        !title.trimmingCharacters(in: .whitespaces).isEmpty
            && !reason.trimmingCharacters(in: .whitespaces).isEmpty
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Task") {
                    TextField("What did the team stop?", text: $title)
                        .font(.headline)
                }

                Section("Project") {
                    TextField("Project", text: $project)
                }

                Section("Stopped") {
                    Picker("Stopped by", selection: $stoppedByMemberID) {
                        Text("The team").tag(UUID?.none)
                        ForEach(store.members) { member in
                            Text(member.name).tag(UUID?.some(member.id))
                        }
                    }

                    DatePicker("Stopped on", selection: $stoppedAt, displayedComponents: .date)

                    HStack {
                        Text("Hours Returned")
                        Spacer()
                        Stepper(value: $hours, in: 0.5...80, step: 0.5) {
                            Text("\(formatHours(hours)) h")
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                        }
                        .fixedSize()
                    }
                }

                Section {
                    TextField("One line the team will recognize", text: $reason)
                } header: {
                    Text("Why we stopped")
                } footer: {
                    Text("A one-line why-we-stopped keeps the work from creeping back.")
                }

                Section {
                    Text("Visible to your team only. Always.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                }
            }
            .navigationTitle("Stopped Work")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") { save() }
                        .disabled(!canSave)
                }
            }
            .onAppear {
                project = store.projectNames.first ?? ""
                stoppedByMemberID = store.members.first?.id
            }
        }
        .presentationDetents([.large])
    }

    private func save() {
        store.addNotDoingEntry(
            title: title,
            project: project,
            stoppedByMemberID: stoppedByMemberID,
            stoppedAt: stoppedAt,
            hoursReturned: hours,
            reason: reason
        )
        dismiss()
    }

    private func formatHours(_ value: Double) -> String {
        value.truncatingRemainder(dividingBy: 1) == 0
            ? String(Int(value))
            : String(format: "%.1f", value)
    }
}