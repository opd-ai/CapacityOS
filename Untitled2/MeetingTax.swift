//
//  MeetingTax.swift
//  Untitled2
//

import SwiftUI

// MARK: - Meeting tax card (sits under the capacity card on the board)

struct MeetingTaxCard: View {
    @ObservedObject var store: CapacityStore
    @State private var showAddMeeting = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "clock")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.orange)
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(Color.orange.opacity(0.12)))

                VStack(alignment: .leading, spacing: 3) {
                    Text("MEETING TAX")
                        .font(.caption2.weight(.bold))
                        .kerning(0.8)
                        .foregroundStyle(.secondary)
                    Text("Meeting tax this week: \(formatHours(store.meetingTaxThisWeek))h of \(formatHours(store.availableHours))h available.")
                        .font(.footnote)
                        .fixedSize(horizontal: false, vertical: true)
                    if store.meetingHoursReturnedThisWeek > 0 {
                        Text("\(formatHours(store.meetingHoursReturnedThisWeek))h returned by canceled or shortened meetings. Canceling counts as productivity here.")
                            .font(.caption)
                            .foregroundStyle(.green)
                    }
                    Text("Counted against available hours. The plan is judged on what's left.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                Spacer(minLength: 8)

                Button {
                    showAddMeeting = true
                } label: {
                    Label("Log", systemImage: "plus")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                }
                .background(Capsule().fill(Color.indigo.opacity(0.12)))
                .foregroundStyle(.indigo)
                .buttonStyle(.plain)
            }
            .padding(14)

            if !store.meetingsThisWeek.isEmpty {
                Divider()
                VStack(spacing: 0) {
                    ForEach(Array(store.meetingsThisWeek.enumerated()), id: \.element.id) { index, entry in
                        MeetingEntryRow(store: store, entry: entry)
                        if index != store.meetingsThisWeek.count - 1 {
                            Divider().padding(.leading, 52)
                        }
                    }
                }
            }
        }
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .shadow(color: .black.opacity(0.04), radius: 6, y: 2)
        .sheet(isPresented: $showAddMeeting) {
            AddMeetingEntryView(store: store)
        }
    }

    private func formatHours(_ value: Double) -> String {
        value.truncatingRemainder(dividingBy: 1) == 0
            ? String(Int(value))
            : String(format: "%.1f", value)
    }
}

// MARK: - One logged meeting

struct MeetingEntryRow: View {
    @ObservedObject var store: CapacityStore
    let entry: MeetingEntry

    private var kindLabel: String {
        switch entry.kind {
        case .held: return "Held (alas)"
        case .canceled: return "Canceled"
        case .shortened: return "Shortened"
        }
    }

    private var kindIcon: String {
        switch entry.kind {
        case .held: return "clock"
        case .canceled: return "clock.badge.xmark"
        case .shortened: return "clock.arrow.circlepath"
        }
    }

    private var kindColor: Color {
        switch entry.kind {
        case .held: return .orange
        case .canceled: return .green
        case .shortened: return .indigo
        }
    }

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: kindIcon)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(kindColor)
                .frame(width: 30, height: 30)
                .background(Circle().fill(kindColor.opacity(0.12)))

            VStack(alignment: .leading, spacing: 2) {
                Text(entry.name)
                    .font(.subheadline.weight(.medium))
                    .lineLimit(1)
                HStack(spacing: 6) {
                    Text("\(formatHours(entry.hours))h × \(entry.headCount)")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                    if entry.hoursReturned > 0 {
                        Text("+\(formatHours(entry.hoursReturned))h returned")
                            .font(.caption.weight(.semibold).monospacedDigit())
                            .foregroundStyle(.green)
                    }
                }
            }

            Spacer()

            Text(kindLabel.uppercased())
                .font(.caption2.weight(.bold))
                .kerning(0.6)
                .foregroundStyle(kindColor)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Capsule().fill(kindColor.opacity(0.12)))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .accessibilityElement(children: .combine)
        .contextMenu {
            Button(role: .destructive) {
                store.removeMeetingEntry(entry)
            } label: {
                Label("Delete entry", systemImage: "trash")
            }
        }
    }

    private func formatHours(_ value: Double) -> String {
        value.truncatingRemainder(dividingBy: 1) == 0
            ? String(Int(value))
            : String(format: "%.1f", value)
    }
}

// MARK: - Log a meeting

struct AddMeetingEntryView: View {
    @ObservedObject var store: CapacityStore
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var hours = 1.0
    @State private var headCount = 1
    @State private var originalHours = 2.0
    @State private var kind: MeetingEntry.Kind = .held

    private var canSave: Bool {
        guard hours > 0 else { return false }
        if kind == .shortened { return originalHours > hours }
        return true
    }

    private var returnedHours: Double {
        switch kind {
        case .held: return 0
        case .canceled: return hours * Double(headCount)
        case .shortened: return max(0, (originalHours - hours) * Double(headCount))
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Meeting") {
                    TextField("Meeting name", text: $name)
                    Stepper("Hours: \(formatHours(hours))", value: $hours, in: 0.25...12, step: 0.25)
                    Stepper("Head count: \(headCount)", value: $headCount, in: 1...99)
                }

                Section {
                    Picker("What happened", selection: $kind) {
                        Text("Held").tag(MeetingEntry.Kind.held)
                        Text("Canceled").tag(MeetingEntry.Kind.canceled)
                        Text("Shortened").tag(MeetingEntry.Kind.shortened)
                    }
                    .pickerStyle(.segmented)

                    if kind == .shortened {
                        Stepper("Scheduled length: \(formatHours(originalHours))h", value: $originalHours, in: 0.5...16, step: 0.25)
                    }

                    if kind == .held {
                        Text("\(formatHours(hours * Double(headCount)))h of team capacity, counted against available hours.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    } else {
                        Text("\(formatHours(returnedHours))h returned to the week. The team says thank you, in the tone of someone who has heard that before.")
                            .font(.footnote)
                            .foregroundStyle(.green)
                    }
                } header: {
                    Text("What happened")
                }
            }
            .navigationTitle("Log Meeting")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Log") {
                        store.addMeetingEntry(
                            name: name,
                            hours: hours,
                            headCount: headCount,
                            kind: kind,
                            originalHours: kind == .shortened ? originalHours : nil
                        )
                        dismiss()
                    }
                    .disabled(!canSave)
                }
            }
            .onAppear {
                headCount = max(1, store.members.count)
            }
        }
    }

    private func formatHours(_ value: Double) -> String {
        value.truncatingRemainder(dividingBy: 1) == 0
            ? String(Int(value))
            : String(format: "%.1f", value)
    }
}