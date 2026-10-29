//
//  InvisibleWork.swift
//  Untitled2
//

import SwiftUI

// MARK: - Invisible work card (sits under the capacity card on the board)

struct InvisibleWorkCard: View {
    @ObservedObject var store: CapacityStore
    @State private var showAdd = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "iceberg")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.cyan)
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(Color.cyan.opacity(0.12)))

                VStack(alignment: .leading, spacing: 3) {
                    Text("INVISIBLE WORK")
                        .font(.caption2.weight(.bold))
                        .kerning(0.8)
                        .foregroundStyle(.secondary)
                    if store.invisibleWorkHours > 0 {
                        Text("Invisible work: \(fmt(store.invisibleWorkHours))h per week.")
                            .font(.footnote)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text("Not in the plan. Still happening.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                Spacer(minLength: 8)

                Button {
                    showAdd = true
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

            if !store.invisibleWorkEntries.isEmpty {
                Divider()
                VStack(spacing: 0) {
                    ForEach(Array(store.invisibleWorkEntries.enumerated()), id: \.element.id) { index, entry in
                        InvisibleWorkEntryRow(store: store, entry: entry)
                        if index != store.invisibleWorkEntries.count - 1 {
                            Divider().padding(.leading, 52)
                        }
                    }
                }
            }
        }
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .shadow(color: .black.opacity(0.04), radius: 6, y: 2)
        .sheet(isPresented: $showAdd) {
            AddInvisibleWorkEntryView(store: store)
        }
    }

    func fmt(_ value: Double) -> String {
        value.truncatingRemainder(dividingBy: 1) == 0
            ? String(Int(value))
            : String(format: "%.1f", value)
    }
}

// MARK: - One invisible-work entry

struct InvisibleWorkEntryRow: View {
    @ObservedObject var store: CapacityStore
    let entry: InvisibleWorkEntry

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: entry.category.icon)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.cyan)
                .frame(width: 30, height: 30)
                .background(Circle().fill(Color.cyan.opacity(0.12)))

            VStack(alignment: .leading, spacing: 2) {
                Text(entry.category.displayName)
                    .font(.subheadline.weight(.medium))
                HStack(spacing: 6) {
                    Text("\(fmt(entry.weeklyHours))h per week")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                    Text("Since \(entry.startedAt.formatted(.dateTime.month().year()))")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }

            Spacer()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .accessibilityElement(children: .combine)
        .contextMenu {
            Button(role: .destructive) {
                store.removeInvisibleWorkEntry(entry)
            } label: {
                Label("Delete entry", systemImage: "trash")
            }
        }
    }

    private func fmt(_ value: Double) -> String {
        value.truncatingRemainder(dividingBy: 1) == 0
            ? String(Int(value))
            : String(format: "%.1f", value)
    }
}

// MARK: - Log invisible work

struct AddInvisibleWorkEntryView: View {
    @ObservedObject var store: CapacityStore
    @Environment(\.dismiss) private var dismiss

    @State private var category: InvisibleWorkEntry.Category = .coordination
    @State private var weeklyHours = 1.0
    @State private var startedAt = Date()

    var body: some View {
        NavigationStack {
            Form {
                Section("Work that was never in the plan") {
                    Picker("Category", selection: $category) {
                        ForEach(InvisibleWorkEntry.Category.allCases) { category in
                            Label(category.displayName, systemImage: category.icon)
                                .tag(category)
                        }
                    }
                }

                Section {
                    Stepper("Recurring hours per week: \(fmt(weeklyHours))", value: $weeklyHours, in: 0.5...30, step: 0.5)
                } footer: {
                    Text("Rough is fine. The point is that the work gets named.")
                }

                Section {
                    DatePicker("Started", selection: $startedAt, displayedComponents: [.date])
                }
            }
            .navigationTitle("Log Invisible Work")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Log") {
                        store.addInvisibleWorkEntry(category: category, weeklyHours: weeklyHours, startedAt: startedAt)
                        dismiss()
                    }
                }
            }
        }
    }

    private func fmt(_ value: Double) -> String {
        value.truncatingRemainder(dividingBy: 1) == 0
            ? String(Int(value))
            : String(format: "%.1f", value)
    }
}