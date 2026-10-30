//
//  CommitmentReviewView.swift
//  Untitled2
//

import SwiftUI

struct CommitmentReviewView: View {
    @ObservedObject var store: CapacityStore
    let commitmentID: UUID
    @Environment(\.dismiss) private var dismiss

    @State private var decision: ResolutionType?
    @State private var deferWeeks = 1
    @State private var newHours = 0.0
    @State private var showDeScope = false
    @State private var showEdit = false
    @State private var newQuestion = ""
    @State private var newExtra = ""

    private var commitment: Commitment? {
        store.commitments.first { $0.id == commitmentID }
    }

    /// A parked item stays decidable: the deferral pile exists so "later"
    /// can be dropped, deferred again, or shrunk — not just admired.
    private var isParked: Bool {
        commitment?.isParkedInDeferralPile == true
    }

    var body: some View {
        Group {
            if let commitment {
                ScrollView {
                    VStack(spacing: 20) {
                        detailCard(commitment)
                        flagSection(commitment)
                        clarificationSection(commitment)
                        andAlsoSection(commitment)
                        reminderSection(commitment)
                        deScopeSection(commitment)
                        decisionSection(commitment)
                    }
                    .padding(.horizontal)
                    .padding(.bottom, 24)
                }
                .background(Color(.systemGroupedBackground))
                .onAppear {
                    newHours = max(0.5, commitment.estimatedHours / 2)
                }
            } else {
                Text("This commitment is no longer on the board.")
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Commitment Review")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            // Only active commitments can be edited — resolved ones are
            // history, and the team decided them.
            if commitment?.resolution == nil {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showEdit = true
                    } label: {
                        Label("Edit", systemImage: "pencil")
                    }
                }
            }
        }
        .sheet(isPresented: $showEdit) {
            AddCommitmentView(store: store, editingCommitmentID: commitmentID)
        }
    }

    // MARK: - Details

    private func detailCard(_ commitment: Commitment) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(commitment.project.uppercased())
                .font(.caption.weight(.semibold))
                .kerning(0.6)
                .foregroundStyle(.secondary)

            Text(commitment.title)
                .font(.title2.weight(.semibold))

            HStack(spacing: 12) {
                Text(store.member(for: commitment.ownerID)?.initials ?? "—")
                    .font(.caption.weight(.bold))
                    .frame(width: 34, height: 34)
                    .background(Circle().fill(Color.indigo.opacity(0.12)))
                    .foregroundStyle(.indigo)

                VStack(alignment: .leading, spacing: 2) {
                    Text("Added by \(store.member(for: commitment.ownerID)?.name ?? "the team")")
                        .font(.subheadline.weight(.medium))
                    Text("On the board for \(WeekClock.daysOnBoard(since: commitment.createdAt)) days")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            HStack(spacing: 8) {
                DetailPill(
                    icon: "clock",
                    text: "\(formatHours(commitment.estimatedHours))h",
                    color: .indigo
                )
                DetailPill(
                    icon: "calendar",
                    text: dueLabel(commitment),
                    color: WeekClock.daysUntil(commitment.dueDate) < 3 ? .overload : .indigo
                )
                if commitment.resolution?.newOutcome != nil {
                    DetailPill(icon: "scissors", text: "De-scoped", color: .green)
                }
            }

            if let channel = commitment.channelOfRecord {
                VStack(alignment: .leading, spacing: 4) {
                    Text("CHANNEL OF RECORD")
                        .font(.caption2.weight(.semibold))
                        .kerning(0.6)
                        .foregroundStyle(.secondary)
                    Text(channel.displayName)
                        .font(.subheadline)
                    if channel.needsChannel {
                        Text("Verbal requests do not exist. Please resubmit through channels.")
                            .font(.caption)
                            .foregroundStyle(Color.overload)
                    }
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(.tertiarySystemFill))
                .clipShape(RoundedRectangle(cornerRadius: 12))
            }

            if !commitment.outcome.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("EXPECTED OUTCOME")
                        .font(.caption2.weight(.semibold))
                        .kerning(0.6)
                        .foregroundStyle(.secondary)
                    Text("“\(commitment.outcome)”")
                        .font(.subheadline)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.indigo.opacity(0.06))
                .clipShape(RoundedRectangle(cornerRadius: 12))
            }

            if let pactBadge = commitment.pactBadge {
                VStack(alignment: .leading, spacing: 4) {
                    Label("HELD THE LINE", systemImage: "calendar.badge.checkmark")
                        .font(.caption2.weight(.semibold))
                        .kerning(0.6)
                        .foregroundStyle(.indigo)
                    Text(pactBadge.text)
                        .font(.subheadline)
                    Text(pactBadge.declineLine)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.indigo.opacity(0.06))
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .accessibilityElement(children: .combine)
            }

            if let resolution = commitment.resolution,
               resolution.type == .reduced,
               let original = resolution.originalOutcome, !original.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("ORIGINAL SCOPE — DE-SCOPED \(resolution.decidedAt.formatted(.dateTime.month().day()))")
                        .font(.caption2.weight(.semibold))
                        .kerning(0.6)
                        .foregroundStyle(.secondary)
                    Text("“\(original)”")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(.tertiarySystemFill))
                .clipShape(RoundedRectangle(cornerRadius: 12))
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .shadow(color: .black.opacity(0.05), radius: 8, y: 3)
    }

    private func dueLabel(_ commitment: Commitment) -> String {
        let days = WeekClock.daysUntil(commitment.dueDate)
        if days < 0 { return "Overdue" }
        if days == 0 { return "Due today" }
        if days == 1 { return "Due tomorrow" }
        return "Due \(commitment.dueDate.formatted(.dateTime.month().day()))"
    }

    // MARK: - Flags

    private func flagSection(_ commitment: Commitment) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Team Flags")
                .font(.title3.weight(.semibold))

            HStack(spacing: 10) {
                FlagChip(
                    label: "Estimate unrealistic",
                    count: commitment.estimateFlags
                ) {
                    store.toggleFlag(commitmentID: commitment.id, isEstimate: true)
                }
                FlagChip(
                    label: "Deadline unrealistic",
                    count: commitment.deadlineFlags
                ) {
                    store.toggleFlag(commitmentID: commitment.id, isEstimate: false)
                }
            }

            Text("Flagging is visible to the team only. It is the polite way to say no.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 20))
    }

    // MARK: - Clarifications (questions logged before touching the work)

    private func clarificationSection(_ commitment: Commitment) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Clarifications")
                .font(.title3.weight(.semibold))

            Text("Ask before touching the work. Questions stay open until someone answers — the arithmetic continues either way.")
                .font(.footnote)
                .foregroundStyle(.secondary)

            HStack(alignment: .top, spacing: 8) {
                TextField("Is the deadline the deadline, or the aspiration?", text: $newQuestion, axis: .vertical)
                    .font(.subheadline)

                Button {
                    store.addClarification(newQuestion, to: commitment.id)
                    newQuestion = ""
                } label: {
                    Image(systemName: "plus.circle.fill")
                        .font(.subheadline.weight(.semibold))
                }
                .disabled(newQuestion.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(RoundedRectangle(cornerRadius: 12).fill(Color(.tertiarySystemFill)))

            if commitment.clarifications.isEmpty {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "questionmark.bubble")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.indigo)
                        .frame(width: 30, height: 30)
                        .background(Circle().fill(Color.indigo.opacity(0.12)))

                    Text("No questions asked. Suspicious. Someone has read the brief.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)

                    Spacer(minLength: 0)
                }
                .padding(12)
                .background(Color.indigo.opacity(0.06))
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .accessibilityElement(children: .combine)
            } else {
                VStack(spacing: 8) {
                    ForEach(commitment.clarifications.reversed()) { question in
                        ClarificationRow(store: store, commitment: commitment, question: question)
                    }
                }
            }

            Text("Open questions show the commitment as Pending clarification on the board. The questions make visible what the plan glossed over.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 20))
    }

    // MARK: - 'And also' (the quiet extras attached to the scope)

    private func andAlsoSection(_ commitment: Commitment) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("And Also")
                .font(.title3.weight(.semibold))

            Text("The quiet 'and also' extras attached to this scope over time — the work nobody wrote down but everyone does. When an agreement's check-in is answered 'No' twice in a row, its scope locks to the letter: the extras surface on the board and can be struck with one tap.")
                .font(.footnote)
                .foregroundStyle(.secondary)

            HStack(alignment: .top, spacing: 8) {
                TextField("and also…", text: $newExtra, axis: .vertical)
                    .font(.subheadline)

                Button {
                    store.addScopeExtra(newExtra, to: commitment.id)
                    newExtra = ""
                } label: {
                    Image(systemName: "plus.circle.fill")
                        .font(.subheadline.weight(.semibold))
                }
                .disabled(newExtra.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(RoundedRectangle(cornerRadius: 12).fill(Color(.tertiarySystemFill)))

            if commitment.scopeExtras.isEmpty {
                Text("No extras attached. The scope is exactly what was written down — enjoy it.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else {
                VStack(spacing: 8) {
                    ForEach(commitment.scopeExtras.reversed()) { extra in
                        ScopeExtraRow(store: store, commitment: commitment, extra: extra)
                    }
                }
            }

            if store.isLetterOfAgreementLocked && !commitment.scopeExtras.isEmpty {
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
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 20))
    }

    // MARK: - Deadline reminders

    private func reminderSection(_ commitment: Commitment) -> some View {
        let reminder = commitment.deadlineReminder ?? DeadlineReminderSettings()
        return VStack(alignment: .leading, spacing: 10) {
            Text("Deadline Reminders")
                .font(.title3.weight(.semibold))

            Text("A local nudge when the deadline sneaks up. The reminder only reaches whoever set it — it never leaves this device.")
                .font(.footnote)
                .foregroundStyle(.secondary)

            Toggle(isOn: nightBinding(commitment)) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("The night before")
                        .font(.subheadline.weight(.medium))
                    Text("Arrives at 8:00 in the evening.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            if commitment.deadlineReminder != nil {
                Toggle(isOn: morningBinding(commitment)) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("The morning it is due")
                            .font(.subheadline.weight(.medium))
                        Text("Arrives at 8:00 that day.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            if reminder.nightBefore {
                reminderPreview(DeadlineReminderCopy.nightBeforeBody(for: commitment))
            } else if reminder.morningOf {
                reminderPreview(DeadlineReminderCopy.morningOfBody(for: commitment))
            }

            Text("Turning both off silences the reminders — one tap.")
                .font(.caption)
                .foregroundStyle(.secondary)

            if store.notificationsDenied {
                Text("Notifications are turned off in iOS Settings, so reminders can't arrive.")
                    .font(.caption)
                    .foregroundStyle(Color.overload)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .tint(.indigo)
    }

    private func reminderPreview(_ body: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "bell.badge")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.indigo)
                .frame(width: 30, height: 30)
                .background(Circle().fill(Color.indigo.opacity(0.12)))

            VStack(alignment: .leading, spacing: 3) {
                Text("DEADLINE — PREVIEW")
                    .font(.caption2.weight(.semibold))
                    .kerning(0.6)
                    .foregroundStyle(.secondary)
                Text(body)
                    .font(.footnote)
            }

            Spacer(minLength: 0)
        }
        .padding(12)
        .background(Color.indigo.opacity(0.06))
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .accessibilityElement(children: .combine)
    }

    private func nightBinding(_ commitment: Commitment) -> Binding<Bool> {
        Binding(
            get: { commitment.deadlineReminder?.nightBefore ?? false },
            set: { store.setDeadlineReminder(commitmentID: commitment.id, nightBefore: $0, morningOf: commitment.deadlineReminder?.morningOf ?? false) }
        )
    }

    private func morningBinding(_ commitment: Commitment) -> Binding<Bool> {
        Binding(
            get: { commitment.deadlineReminder?.morningOf ?? false },
            set: { store.setDeadlineReminder(commitmentID: commitment.id, nightBefore: commitment.deadlineReminder?.nightBefore ?? false, morningOf: $0) }
        )
    }

    // MARK: - De-scope

    private func deScopeSection(_ commitment: Commitment) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("De-scope")
                .font(.title3.weight(.semibold))

            Text("Draft the smaller deliverable: same project, fewer hours, a rewritten outcome.")
                .font(.footnote)
                .foregroundStyle(.secondary)

            if commitment.estimatedHours <= 0.5 {
                Text("This is already as small as scope gets.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else {
                Button {
                    showDeScope = true
                } label: {
                    Label("Draft De-scope Card", systemImage: "scissors")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                }
                .buttonStyle(.bordered)
                .tint(.indigo)
                .disabled(!store.isOverCapacity)

                if !store.isOverCapacity {
                    Text("De-scoping is recorded when the plan is over capacity, like every other decision.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .sheet(isPresented: $showDeScope) {
            DeScopeCardView(store: store, commitmentID: commitmentID)
        }
    }

    // MARK: - Decision

    private func decisionSection(_ commitment: Commitment) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Team Decision")
                .font(.title3.weight(.semibold))

            if !store.isOverCapacity {
                if isParked {
                    Text("This one is parked in the deferral pile, so its decision stays open: drop it, defer it again, or shrink it whenever the team decides.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } else {
                    Text("The plan fits within paid hours. Enjoy it while it lasts — decisions unlock the moment it doesn't.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }

            HStack(spacing: 10) {
                DecisionCard(
                    title: "Drop",
                    icon: "xmark",
                    isSelected: decision == .dropped,
                    isEnabled: store.isOverCapacity || isParked
                ) {
                    withAnimation { decision = .dropped }
                }
                DecisionCard(
                    title: "Defer",
                    icon: "calendar.badge.clock",
                    isSelected: decision == .deferred,
                    isEnabled: store.isOverCapacity || isParked
                ) {
                    withAnimation { decision = .deferred }
                }
                DecisionCard(
                    title: "Reduce Scope",
                    icon: "slider.horizontal.3",
                    isSelected: decision == .reduced,
                    isEnabled: store.isOverCapacity || isParked
                ) {
                    withAnimation { decision = .reduced }
                }
            }

            if decision == .deferred {
                Picker("Target week", selection: $deferWeeks) {
                    ForEach(1...12, id: \.self) { weeks in
                        Text("Week of \(weekLabel(offset: weeks))")
                            .tag(weeks)
                    }
                }
                .pickerStyle(.menu)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
                .background(Color.indigo.opacity(0.06))
                .clipShape(RoundedRectangle(cornerRadius: 12))
            }

            if decision == .reduced {
                HStack {
                    Text("New Estimate")
                        .font(.subheadline)
                    Spacer()
                    Stepper(value: $newHours, in: 0.5...(commitment.estimatedHours - 0.5), step: 0.5) {
                        Text("\(formatHours(newHours)) h")
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                    .fixedSize()
                }
                .padding(12)
                .background(Color.indigo.opacity(0.06))
                .clipShape(RoundedRectangle(cornerRadius: 12))
            }

            Button {
                record(commitment)
            } label: {
                Text("Record Decision")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
            }
            .buttonStyle(.borderedProminent)
            .tint(.indigo)
            .disabled(!canRecord(commitment))

            Text("Logged for the team. Nobody else.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity)

            Divider()

            Toggle(isOn: complianceCopiesBinding) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Compliance copies")
                        .font(.subheadline.weight(.medium))
                    Text("Extra copies for extra legitimacy.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            if store.complianceCopiesEnabled {
                Text("Every decision files a ceremonial second copy in the log, addressed to an invented distribution list and carrying the same hours. Nothing is ever sent anywhere.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .tint(.indigo)
    }

    private var complianceCopiesBinding: Binding<Bool> {
        Binding(
            get: { store.complianceCopiesEnabled },
            set: { store.setComplianceCopies(enabled: $0) }
        )
    }

    private func canRecord(_ commitment: Commitment) -> Bool {
        guard store.isOverCapacity || isParked, decision != nil else { return false }
        if decision == .reduced && newHours >= commitment.estimatedHours { return false }
        return true
    }

    private func record(_ commitment: Commitment) {
        let targetWeek: Date? = decision == .deferred
            ? Calendar.current.date(byAdding: .weekOfYear, value: deferWeeks, to: Date())
            : nil
        store.resolve(
            commitment.id,
            type: decision ?? .dropped,
            targetWeekStart: targetWeek,
            newHours: decision == .reduced ? newHours : nil
        )
        dismiss()
    }

    private func weekLabel(offset weeks: Int) -> String {
        let date = Calendar.current.date(byAdding: .weekOfYear, value: weeks, to: Date()) ?? Date()
        return WeekClock.weekStart(from: date).formatted(.dateTime.month().day())
    }

    private func formatHours(_ value: Double) -> String {
        value.truncatingRemainder(dividingBy: 1) == 0
            ? String(Int(value))
            : String(format: "%.1f", value)
    }
}

// MARK: - Supporting pieces

/// One logged clarifying question. Open questions invite an answer inline;
/// answered ones go quiet and stay on record.
struct ClarificationRow: View {
    @ObservedObject var store: CapacityStore
    let commitment: Commitment
    let question: ClarificationQuestion

    @State private var answerText = ""

    private var canAnswer: Bool {
        !answerText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: question.isAnswered ? "checkmark.bubble.fill" : "questionmark.bubble")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(question.isAnswered ? .green : .indigo)
                    .padding(.top, 2)

                VStack(alignment: .leading, spacing: 2) {
                    Text(question.question)
                        .font(.subheadline)
                        .foregroundStyle(question.isAnswered ? .secondary : .primary)
                    Text(question.askedAt.formatted(.dateTime.month().day().hour().minute()))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }

            if question.isAnswered, let answer = question.answer {
                Text("“\(answer)”")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.leading, 30)
            } else {
                HStack(spacing: 8) {
                    TextField("Answer it…", text: $answerText)
                        .font(.subheadline)

                    Button("Answer") {
                        store.answerClarification(answerText, for: question.id, on: commitment.id)
                        answerText = ""
                    }
                    .font(.caption.weight(.semibold))
                    .disabled(!canAnswer)
                }
                .padding(.leading, 30)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 12).fill(
                question.isAnswered ? Color(.tertiarySystemFill) : Color.indigo.opacity(0.06)
            )
        )
        .accessibilityElement(children: .combine)
    }
}

/// One quiet 'and also' extra. Unstruck extras can be struck with one tap;
/// struck ones stay on record with a strikethrough, mute and out of the scope.
struct ScopeExtraRow: View {
    @ObservedObject var store: CapacityStore
    let commitment: Commitment
    let extra: ScopeExtra

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: extra.isStruck ? "minus.circle.fill" : "text.badge.plus")
                .font(.caption.weight(.semibold))
                .foregroundStyle(extra.isStruck ? Color.secondary : Color.indigo)
                .padding(.top, 2)

            VStack(alignment: .leading, spacing: 2) {
                Text("and also \(extra.text)")
                    .font(.subheadline)
                    .strikethrough(extra.isStruck)
                    .foregroundStyle(extra.isStruck ? .secondary : .primary)
                Text("attached \(extra.addedAt.formatted(.dateTime.month().day()))")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 8)

            Button(extra.isStruck ? "Restore" : "Strike") {
                withAnimation {
                    if extra.isStruck {
                        store.unstrikeScopeExtra(extra.id, on: commitment.id)
                    } else {
                        store.strikeScopeExtra(extra.id, on: commitment.id)
                    }
                }
            }
            .font(.caption.weight(.semibold))
            .buttonStyle(.plain)
            .foregroundStyle(extra.isStruck ? .indigo : Color.overload)
            .accessibilityHint(extra.isStruck ? "Puts this extra back on the scope." : "Removes this extra from the literal scope with one tap.")
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 12).fill(
                extra.isStruck ? Color(.tertiarySystemFill) : Color.indigo.opacity(0.06)
            )
        )
        .accessibilityElement(children: .combine)
    }
}

struct DetailPill: View {
    let icon: String
    let text: String
    let color: Color

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: icon)
                .font(.caption2)
            Text(text)
                .font(.caption.weight(.semibold).monospacedDigit())
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Capsule().fill(color.opacity(0.12)))
        .foregroundStyle(color)
    }
}

struct FlagChip: View {
    let label: String
    let count: Int
    let action: () -> Void

    private var isFlagged: Bool { count > 0 }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: isFlagged ? "flag.fill" : "flag")
                    .font(.caption2)
                Text(isFlagged ? "\(label) (\(count))" : label)
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(Capsule().fill(isFlagged ? Color.overload.opacity(0.14) : Color(.tertiarySystemFill)))
            .overlay(
                Capsule().strokeBorder(isFlagged ? Color.overload.opacity(0.5) : .clear, lineWidth: 1)
            )
            .foregroundStyle(isFlagged ? Color.overload : .secondary)
        }
        .buttonStyle(.plain)
    }
}

struct DecisionCard: View {
    let title: String
    let icon: String
    let isSelected: Bool
    let isEnabled: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.body)
                Text(title)
                    .font(.caption.weight(.semibold))
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(
                RoundedRectangle(cornerRadius: 14)
                    .fill(isSelected ? Color.indigo.opacity(0.12) : Color(.tertiarySystemFill))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14)
                    .strokeBorder(isSelected ? Color.indigo : .clear, lineWidth: 1.5)
            )
            .foregroundStyle(isSelected ? .indigo : (isEnabled ? .primary : .secondary))
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
    }
}