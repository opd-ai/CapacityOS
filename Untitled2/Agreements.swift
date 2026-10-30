//
//  Agreements.swift
//  Untitled2
//

import SwiftUI

// MARK: - Starter rules

enum StarterAgreements {
    static let all = [
        "No routine after-hours replies",
        "No new work without dropping something",
        "No meetings without a stated purpose",
        "No meetings that could have been an email",
        "Fridays are for finishing, not starting"
    ]
}

// MARK: - Agreements screen

struct AgreementsView: View {
    @ObservedObject var store: CapacityStore
    @State private var showAdd = false

    private var unAdoptedStarters: [String] {
        StarterAgreements.all.filter { starter in
            !store.agreements.contains { $0.text.caseInsensitiveCompare(starter) == .orderedSame }
        }
    }

    private var heldThisWeekCount: Int {
        store.agreements.filter { store.currentWeekCheckIn(for: $0)?.answer == .held }.count
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    statStrip
                    if store.agreements.isEmpty {
                        emptyCard
                    } else {
                        agreementsList
                    }
                    if !unAdoptedStarters.isEmpty {
                        starterCard
                    }
                    writeOwnCard
                    privacyFooter
                }
                .padding(.horizontal)
                .padding(.bottom, 24)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Agreements")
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
                AddAgreementView(store: store)
            }
        }
    }

    private var statStrip: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(store.agreements.count) \(store.agreements.count == 1 ? "rule" : "rules")")
                    .font(.title3.weight(.semibold).monospacedDigit())
                Text("what the team will no longer absorb")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text("\(heldThisWeekCount)")
                    .font(.title3.weight(.semibold).monospacedDigit())
                    .foregroundStyle(.green)
                Text("held this week")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(16)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .shadow(color: .black.opacity(0.05), radius: 8, y: 3)
    }

    private var agreementsList: some View {
        VStack(spacing: 12) {
            ForEach(store.agreements) { agreement in
                AgreementRow(store: store, agreement: agreement)
            }
        }
    }

    private var starterCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("STARTER RULES")
                .font(.caption2.weight(.bold))
                .kerning(0.8)
                .foregroundStyle(.secondary)

            ForEach(Array(unAdoptedStarters.enumerated()), id: \.element) { index, starter in
                HStack(spacing: 10) {
                    Text("“\(starter)”")
                        .font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)

                    Spacer(minLength: 8)

                    Button {
                        withAnimation { store.adoptAgreement(text: starter) }
                    } label: {
                        Text("Adopt")
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(Capsule().fill(Color.indigo.opacity(0.12)))
                            .foregroundStyle(.indigo)
                    }
                    .buttonStyle(.plain)
                }

                if index != unAdoptedStarters.count - 1 {
                    Divider()
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .shadow(color: .black.opacity(0.04), radius: 6, y: 2)
    }

    private var writeOwnCard: some View {
        Button {
            showAdd = true
        } label: {
            Label("Write your own rule", systemImage: "plus")
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
        }
        .buttonStyle(.bordered)
        .tint(.indigo)
    }

    private var emptyCard: some View {
        VStack(spacing: 8) {
            Image(systemName: "handshake")
                .font(.title2)
                .foregroundStyle(.secondary)
            Text("No agreements yet")
                .font(.subheadline.weight(.medium))
            Text("Rules for what the team will no longer absorb — written by the team, checked in weekly. Every rule here ends in an earlier log-off.")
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
        Text("Agreements belong to the team. Nothing here is sent to management — not now, not ever.")
            .font(.caption)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.top, 4)
    }
}

// MARK: - Agreement row

struct AgreementRow: View {
    @ObservedObject var store: CapacityStore
    let agreement: Agreement

    private var currentAnswer: AgreementCheckIn.Answer? {
        store.currentWeekCheckIn(for: agreement)?.answer
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "handshake")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.indigo)
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(Color.indigo.opacity(0.12)))

                VStack(alignment: .leading, spacing: 3) {
                    Text("“\(agreement.text)”")
                        .font(.subheadline.weight(.semibold))
                        .fixedSize(horizontal: false, vertical: true)

                    Text("Adopted \(agreement.adoptedAt.formatted(date: .abbreviated, time: .omitted))")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                Spacer(minLength: 4)
            }

            if let action = agreement.agreedAction, !action.isEmpty {
                HStack(alignment: .top, spacing: 6) {
                    Image(systemName: "checkmark.circle")
                        .font(.caption2)
                        .foregroundStyle(.green)
                    Text(action)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            if agreement.isLetterLocked {
                Button {
                    withAnimation { store.unlockLetterOfAgreement() }
                } label: {
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: "doc.text.magnifyingglass")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color.overload)
                            .frame(width: 30, height: 30)
                            .background(Circle().fill(Color.overload.opacity(0.12)))

                        VStack(alignment: .leading, spacing: 2) {
                            Text("LETTER OF THE AGREEMENT")
                                .font(.caption2.weight(.bold))
                                .kerning(0.6)
                                .foregroundStyle(Color.overload)
                            Text("We are honoring the text. The spirit is on sabbatical. Tap to unlock.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }

                        Spacer(minLength: 0)
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.overload.opacity(0.06))
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Letter of the agreement: tap to unlock")
            }

            Divider()

            VStack(alignment: .leading, spacing: 8) {
                Text("Did we hold this?")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)

                HStack(spacing: 8) {
                    ForEach([AgreementCheckIn.Answer.held, .mostly, .missed], id: \.rawValue) { answer in
                        CheckInButton(current: currentAnswer, answer: answer) {
                            withAnimation { store.recordCheckIn(agreementID: agreement.id, answer: answer) }
                        }
                    }
                }
            }

            if !agreement.checkIns.isEmpty {
                Divider()

                VStack(alignment: .leading, spacing: 4) {
                    Text("CHECK-IN HISTORY")
                        .font(.caption2.weight(.bold))
                        .kerning(0.6)
                        .foregroundStyle(.secondary)

                    ForEach(Array(agreement.checkIns.sorted { $0.weekStart > $1.weekStart }.prefix(4)), id: \.weekStart) { checkIn in
                        checkInHistoryRow(checkIn)
                    }
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .shadow(color: .black.opacity(0.04), radius: 6, y: 2)
        .contextMenu {
            Button(role: .destructive) {
                store.removeAgreement(agreement)
            } label: {
                Label("Remove rule", systemImage: "trash")
            }
        }
    }

    private func checkInHistoryRow(_ checkIn: AgreementCheckIn) -> some View {
        HStack {
            Circle()
                .fill(checkIn.answer.color)
                .frame(width: 6, height: 6)
            Text("Week of \(checkIn.weekStart.formatted(.dateTime.month().day()))")
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer()
            Text(checkIn.answer.displayName)
                .font(.caption.weight(.semibold))
                .foregroundStyle(checkIn.answer.color)
        }
    }
}

// MARK: - Check-in button

struct CheckInButton: View {
    let current: AgreementCheckIn.Answer?
    let answer: AgreementCheckIn.Answer
    let action: () -> Void

    private var isSelected: Bool { current == answer }

    var body: some View {
        Button(action: action) {
            Text(answer.displayName)
                .font(.caption.weight(.semibold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .background(Capsule().fill(isSelected ? answer.color : answer.color.opacity(0.12)))
                .foregroundStyle(isSelected ? Color.white : answer.color)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Did we hold this? \(answer.displayName)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

// MARK: - Add agreement sheet

struct AddAgreementView: View {
    @ObservedObject var store: CapacityStore
    @Environment(\.dismiss) private var dismiss

    @State private var text = ""
    @State private var agreedAction = ""

    private var canSave: Bool {
        !text.trimmingCharacters(in: .whitespaces).isEmpty
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Rule") {
                    TextField("What will the team no longer absorb?", text: $text)
                        .font(.headline)
                }

                Section {
                    TextField("e.g. Log off at 5, say no before yes", text: $agreedAction)
                } header: {
                    Text("Agreed action")
                } footer: {
                    Text("What the team will actually do to hold the rule. Optional.")
                }

                // The playbook feeding the agreements table: guide lines that read
                // as shared rules, one tap to pre-fill. The composer's own fields
                // and the screen's starter rules stay first.
                if !PlaybookContent.agreementShaped.isEmpty {
                    Section {
                        ForEach(PlaybookContent.agreementShaped) { line in
                            Button(line.text) { text = line.text }
                        }
                    } header: {
                        Label("From the playbook", systemImage: "book.closed")
                    } footer: {
                        Text("One tap to pre-fill. Support material, not a script — adopt the rules you already mean.")
                    }
                }

                Section {
                    Text("Agreements belong to the team. Nothing here is sent to management — not now, not ever.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("New Agreement")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Adopt") {
                        store.adoptAgreement(text: text, agreedAction: agreedAction)
                        dismiss()
                    }
                    .disabled(!canSave)
                }
            }
        }
        .presentationDetents([.large])
    }
}