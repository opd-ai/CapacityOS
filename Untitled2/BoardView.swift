//
//  BoardView.swift
//  Untitled2
//

import SwiftUI

struct BoardView: View {
    @ObservedObject var store: CapacityStore
    @State private var showAddCommitment = false
    @State private var searchText = ""
    @State private var selectedProject: String?
    @State private var now = Date()

    private let quietHoursClock = Timer.publish(every: 30, on: .main, in: .common).autoconnect()

    // Personal quiet hours — the board's own guardrail, stored on this
    // device only. Never enforced on anyone else.
    @AppStorage("quietHoursEnabled") private var quietHoursEnabled = false
    @AppStorage("quietHoursStartSeconds") private var quietHoursStart = 64800.0
    @AppStorage("quietHoursEndSeconds") private var quietHoursEnd = 28800.0
    @AppStorage("quietHoursLiftedUntil") private var quietHoursLiftedUntil = 0.0

    private var isInQuietWindow: Bool {
        QuietHours.isInWindow(startSeconds: quietHoursStart, endSeconds: quietHoursEnd, now: now)
    }

    private var isQuietGuarded: Bool {
        quietHoursEnabled && isInQuietWindow && now.timeIntervalSince1970 < quietHoursLiftedUntil
    }

    private var isFilterActive: Bool {
        !searchText.trimmingCharacters(in: .whitespaces).isEmpty || selectedProject != nil
    }

    private var filteredCommitments: [Commitment] {
        var items = store.activeCommitments
        if let selectedProject {
            items = items.filter { $0.project == selectedProject }
        }
        let query = searchText.trimmingCharacters(in: .whitespaces)
        if !query.isEmpty {
            items = items.filter { commitment in
                commitment.title.localizedStandardContains(query)
                    || commitment.project.localizedStandardContains(query)
                    || (store.member(for: commitment.ownerID)?.name ?? "")
                        .localizedStandardContains(query)
            }
        }
        return items
    }

    private var countLabel: String {
        let total = store.activeCommitments.count
        let shown = filteredCommitments.count
        if isFilterActive {
            return "\(total) commitments, \(shown) shown"
        }
        return total == 1 ? "1 commitment" : "\(total) commitments"
    }

    private func clearFilters() {
        searchText = ""
        selectedProject = nil
    }

    private var maxScale: Double {
        max(store.availableHours, store.committedHours, 1)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    CapacityCard(store: store, maxScale: maxScale)
                    quietHoursBanner
                    DeferralPileCard(store: store)
                    HeroicsAlertCard(store: store)
                    MeetingTaxCard(store: store)
                    InvisibleWorkCard(store: store)
                    SynergyMeterCard(store: store)
                    FakeMetricsCard(store: store)
                    bareMinimumBanner
                    insightsSection
                    commitmentsSection
                }
                .padding(.horizontal)
                .padding(.bottom, 24)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle(store.teamName.isEmpty ? "Weekly Capacity" : store.teamName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink {
                        WeeklyRecapView(store: store)
                    } label: {
                        Image(systemName: "chart.bar.doc.horizontal")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        // During quiet hours the first tap is the ten-minute
                        // lift ('Just flagging it') — nothing is logged; the
                        // second tap actually adds.
                        if isQuietGuarded {
                            liftQuietHours()
                        } else {
                            showAddCommitment = true
                        }
                    } label: {
                        Image(systemName: "plus")
                            .opacity(isQuietGuarded ? 0.35 : 1)
                    }
                    .accessibilityLabel(isQuietGuarded
                        ? "Quiet hours. Tap to lift the add action for ten minutes."
                        : "Add commitment")
                }
            }
            .sheet(isPresented: $showAddCommitment) {
                AddCommitmentView(store: store)
            }
            .onReceive(quietHoursClock) { now = $0 }
        }
    }

    // The soft indigo banner: shown through the quiet-hours window, dry by
    // default, and switched to the ten-minute lift state once flagged.
    @ViewBuilder
    private var quietHoursBanner: some View {
        if quietHoursEnabled && isInQuietWindow {
            QuietHoursBanner(
                windowLabel: QuietHours.timeLabel(fromSeconds: quietHoursStart)
                    + "–" + QuietHours.timeLabel(fromSeconds: quietHoursEnd),
                liftedMinutesLeft: isQuietGuarded
                    ? max(1, Int(ceil((quietHoursLiftedUntil - now.timeIntervalSince1970) / 60)))
                    : nil,
                onLift: liftQuietHours
            )
        }
    }

    private func liftQuietHours() {
        withAnimation {
            quietHoursLiftedUntil = now.timeIntervalSince1970 + QuietHours.liftDuration
        }
    }

    @ViewBuilder
    private var insightsSection: some View {
        let insights = SatiricalInsightEngine.insights(for: store)
        if !insights.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Text("Unsolicited Insights")
                    .font(.title3.weight(.semibold))
                    .padding(.leading, 4)

                VStack(spacing: 0) {
                    ForEach(Array(insights.enumerated()), id: \.element.id) { index, insight in
                        InsightRow(insight: insight)
                        if index != insights.count - 1 {
                            Divider().padding(.leading, 52)
                        }
                    }
                }
                .background(Color(.secondarySystemGroupedBackground))
                .clipShape(RoundedRectangle(cornerRadius: 16))
                .shadow(color: .black.opacity(0.04), radius: 6, y: 2)
            }
        }
    }

    @ViewBuilder
    private var bareMinimumBanner: some View {
        if BareMinimumEngine.isActive(for: store) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "moon.zzz")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Color.overload)
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(Color.overload.opacity(0.12)))

                VStack(alignment: .leading, spacing: 3) {
                    Text("BARE MINIMUM CONDITIONS")
                        .font(.caption.weight(.bold))
                        .kerning(0.8)
                        .foregroundStyle(Color.overload)
                    Text(BareMinimumEngine.bannerText(for: store))
                        .font(.footnote)
                        .foregroundStyle(.primary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 0)
            }
            .padding(14)
            .background(Color(.secondarySystemGroupedBackground))
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .shadow(color: .black.opacity(0.04), radius: 6, y: 2)
            .accessibilityElement(children: .combine)
        }
    }

    private var commitmentsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Commitments")
                .font(.title3.weight(.semibold))
                .padding(.leading, 4)

            if !store.activeCommitments.isEmpty {
                filterBar
                Text(countLabel)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.leading, 4)
            }

            let grouped = Dictionary(grouping: filteredCommitments, by: \.project)
            let projects = grouped.keys.sorted()

            if filteredCommitments.isEmpty {
                if store.activeCommitments.isEmpty {
                    EmptyBoardCard()
                } else {
                    BoardNoMatchesCard()
                }
            } else {
                ForEach(projects, id: \.self) { project in
                    let items = (grouped[project] ?? [])
                        .sorted { $0.dueDate < $1.dueDate }
                    VStack(alignment: .leading, spacing: 0) {
                        HStack {
                            Text(project.uppercased())
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                                .kerning(0.6)
                            Spacer()
                            Text("\(formatHours(items.reduce(0) { $0 + $1.estimatedHours }))h")
                                .font(.caption.weight(.semibold).monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                        .padding(.horizontal, 16)
                        .padding(.bottom, 6)

                        VStack(spacing: 0) {
                            ForEach(items) { commitment in
                                HStack(spacing: 10) {
                                    NavigationLink {
                                        CommitmentReviewView(store: store, commitmentID: commitment.id)
                                    } label: {
                                        CommitmentRow(store: store, commitment: commitment)
                                    }
                                    .buttonStyle(.plain)

                                    if commitment.resolution == nil {
                                        CommitmentReminderBell(store: store, commitment: commitment)
                                        NotThisWeekButton(store: store, commitment: commitment)
                                        if commitment.channelOfRecord?.needsChannel == true {
                                            ChannelAssignmentMenu(store: store, commitment: commitment)
                                        }
                                    }
                                }
                                if BareMinimumEngine.isActive(for: store),
                                   WeekClock.daysUntil(commitment.dueDate) < 0,
                                   commitment.resolution == nil {
                                    QuietQuitSuggestionCard(store: store, commitment: commitment)
                                }
                                if commitment.id != items.last?.id {
                                    Divider().padding(.leading, 62)
                                }
                            }
                        }
                        .background(Color(.secondarySystemGroupedBackground))
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                        .shadow(color: .black.opacity(0.04), radius: 6, y: 2)
                    }
                }
            }
        }
    }

    private func formatHours(_ value: Double) -> String {
        value.truncatingRemainder(dividingBy: 1) == 0
            ? String(Int(value))
            : String(format: "%.1f", value)
    }
}

// MARK: - Board search & project filters

extension BoardView {
    fileprivate var filterBar: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                TextField("Search commitments", text: $searchText)
                    .font(.subheadline)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .accessibilityLabel("Search commitments")
                    .accessibilityHint("Matches task titles, projects, and owners.")
                if !searchText.isEmpty {
                    Button {
                        searchText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Clear search")
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(RoundedRectangle(cornerRadius: 12).fill(Color(.tertiarySystemFill)))

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(store.projectNames, id: \.self) { project in
                        Button {
                            selectedProject = (selectedProject == project) ? nil : project
                        } label: {
                            Text(project)
                                .font(.caption.weight(.semibold))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7)
                        }
                        .background(
                            Capsule().fill(
                                selectedProject == project
                                    ? Color.indigo
                                    : Color(.tertiarySystemFill)
                            )
                        )
                        .foregroundStyle(selectedProject == project ? .white : .primary)
                        .buttonStyle(.plain)
                        .accessibilityLabel("Filter by project \(project)")
                        .accessibilityHint("Shows only this project's commitments. Tap again to clear.")
                    }

                    if isFilterActive {
                        Button {
                            clearFilters()
                        } label: {
                            Label("Clear", systemImage: "xmark")
                                .font(.caption.weight(.semibold))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7)
                        }
                        .background(Capsule().fill(Color.overload.opacity(0.14)))
                        .foregroundStyle(Color.overload)
                        .buttonStyle(.plain)
                        .accessibilityLabel("Clear all filters")
                    }
                }
                .padding(.vertical, 1)
            }
        }
    }
}

struct BoardNoMatchesCard: View {
    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.title2)
                .foregroundStyle(.secondary)
            Text("Nothing matches.")
                .font(.subheadline.weight(.medium))
            Text("The week is quieter than it looks.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 32)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }
}

struct CapacityCard: View {
    @ObservedObject var store: CapacityStore
    let maxScale: Double

    static var weekStartLabel: String {
        WeekClock.weekStart().formatted(.dateTime.month().day())
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Week of \(Self.weekStartLabel)")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    Text("Capacity Plan")
                        .font(.title3.weight(.semibold))
                }
                Spacer()
                StatusPill(isOverCapacity: store.isOverCapacity)
            }

            HStack(alignment: .firstTextBaseline) {
                Text(store.commitmentDebt >= 0 ? "+" : "")
                Text(formatDebt(abs(store.commitmentDebt)))
                    .font(.system(size: 40, weight: .bold, design: .monospaced))
                    .foregroundStyle(store.isOverCapacity ? Color.overload : .green)
                Text("h")
                    .font(.title2.weight(.semibold).monospacedDigit())
                    .foregroundStyle(store.isOverCapacity ? Color.overload : .green)
                VStack(alignment: .leading, spacing: 0) {
                    Text("Commitment Debt")
                        .font(.footnote.weight(.medium))
                    Text("committed − available")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                .padding(.leading, 4)
            }

            VStack(spacing: 10) {
                CapacityBar(
                    label: "Available Hours",
                    hours: store.availableHours,
                    maxScale: maxScale,
                    color: .indigo
                )
                CapacityBar(
                    label: "Committed Hours",
                    hours: store.committedHours,
                    maxScale: maxScale,
                    color: store.isOverCapacity
                        ? Color(red: 0.86, green: 0.33, blue: 0.27)
                        : .green
                )
                if store.meetingTaxThisWeek > 0 {
                    CapacityBar(
                        label: "Meeting Tax",
                        hours: store.meetingTaxThisWeek,
                        maxScale: maxScale,
                        color: .orange
                    )
                }
            }
        }
        .padding(16)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .shadow(color: .black.opacity(0.05), radius: 8, y: 3)
    }

    private func formatDebt(_ value: Double) -> String {
        value.truncatingRemainder(dividingBy: 1) == 0
            ? String(Int(value))
            : String(format: "%.1f", value)
    }
}

struct StatusPill: View {
    let isOverCapacity: Bool

    var body: some View {
        Text(isOverCapacity ? "OVER CAPACITY" : "ON PLAN")
            .font(.caption2.weight(.bold))
            .kerning(0.8)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(
                Capsule().fill(
                    (isOverCapacity ? Color(red: 0.86, green: 0.33, blue: 0.27) : Color.green).opacity(0.14)
                )
            )
            .foregroundStyle(isOverCapacity ? Color.overload : .green)
    }
}

struct CapacityBar: View {
    let label: String
    let hours: Double
    let maxScale: Double
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(label)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Text("\(format(hours))h")
                    .font(.caption.weight(.semibold).monospacedDigit())
            }
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(color.opacity(0.12))
                    Capsule()
                        .fill(color)
                        .frame(width: max(6, proxy.size.width * (hours / maxScale)))
                }
            }
            .frame(height: 10)
        }
    }

    private func format(_ value: Double) -> String {
        value.truncatingRemainder(dividingBy: 1) == 0
            ? String(Int(value))
            : String(format: "%.1f", value)
    }
}

// MARK: - Insight rows

struct InsightRow: View {
    let insight: SatiricalInsight

    private var accent: Color {
        switch insight.severity {
        case 3: return Color.overload
        case 2: return .orange
        case 1: return .indigo
        default: return .green
        }
    }

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: insight.icon)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(accent)
                .frame(width: 30, height: 30)
                .background(Circle().fill(accent.opacity(0.12)))

            Text(insight.text)
                .font(.footnote)
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(Color(.secondarySystemGroupedBackground))
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Commitment rows

struct CommitmentRow: View {
    @ObservedObject var store: CapacityStore
    let commitment: Commitment

    // The deliberation countdown ticks without waiting for a data change;
    // when the window lapses the row simply becomes a normal commitment.
    private let countdownTimer = Timer.publish(every: 30, on: .main, in: .common).autoconnect()
    @State private var now = Date()

    private var daysLeft: Int {
        WeekClock.daysUntil(commitment.dueDate)
    }

    private var dueLabel: String {
        if daysLeft < 0 { return "Overdue" }
        if daysLeft == 0 { return "Due today" }
        if daysLeft == 1 { return "Due tomorrow" }
        return "Due \(commitment.dueDate.formatted(.dateTime.month().day()))"
    }

    var body: some View {
        HStack(spacing: 12) {
            Text(store.member(for: commitment.ownerID)?.initials ?? "—")
                .font(.caption.weight(.bold))
                .frame(width: 34, height: 34)
                .background(Circle().fill(Color.indigo.opacity(0.12)))
                .foregroundStyle(.indigo)

            VStack(alignment: .leading, spacing: 3) {
                Text(commitment.title)
                    .font(.subheadline.weight(.medium))
                    .lineLimit(2)
                    // Open questions lighten the row: the work exists, but the
                    // plan glossed over something. A deliberating commitment is
                    // lighter still — it is not in the arithmetic yet.
                    .opacity(commitment.hasOpenClarification ? 0.55 : (commitment.isUnderDeliberation ? 0.75 : 1))
                HStack(spacing: 6) {
                    Text("\(formatHours(commitment.estimatedHours))h")
                        .font(.caption.weight(.semibold).monospacedDigit())
                        .foregroundStyle(.indigo)
                    Text(dueLabel)
                        .font(.caption)
                        .foregroundStyle(daysLeft < 3 ? Color.overload : .secondary)
                    if let res = commitment.resolution, res.type == .reduced,
                       let previous = res.previousHours {
                        Text("Reduced from \(formatHours(previous))h")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                if commitment.isUnderDeliberation {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("UNDER DELIBERATION")
                            .font(.caption2.weight(.bold))
                            .kerning(0.6)
                            .foregroundStyle(.indigo.opacity(0.55))
                        Text(deliberationLine)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                if commitment.hasOpenClarification {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("PENDING CLARIFICATION")
                            .font(.caption2.weight(.bold))
                            .kerning(0.6)
                            .foregroundStyle(.indigo.opacity(0.55))
                        Text(openClarificationLine)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                if commitment.channelOfRecord?.needsChannel == true {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("NEEDS A CHANNEL")
                            .font(.caption2.weight(.bold))
                            .kerning(0.6)
                            .foregroundStyle(Color.overload)
                        Text("Verbal requests do not exist. Please resubmit through channels.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                if commitment.isSinglePointOfKnowledge {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("SINGLE POINT OF KNOWLEDGE")
                            .font(.caption2.weight(.bold))
                            .kerning(0.6)
                            .foregroundStyle(Color.overload)
                        Text(singlePointLine)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                // Deferred twice is not an accident. The badge states the fact
                // in the driest tone available — gray, not alarm red.
                if commitment.deferredCount >= 2 {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(deferralBadgeTitle)
                            .font(.caption2.weight(.bold))
                            .kerning(0.6)
                            .foregroundStyle(.secondary)
                        Text(deferralBadgeLine)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                // The circle said no, together. The badge carries the refusal
                // onto the board so the no has backup when it's tested.
                if let badge = commitment.pledgeBadge {
                    VStack(alignment: .leading, spacing: 2) {
                        Label("CIRCLE PLEDGE", systemImage: "hand.raised.fill")
                            .font(.caption2.weight(.bold))
                            .kerning(0.6)
                            .foregroundStyle(.indigo)
                        Text(badge.text)
                            .font(.caption)
                            .foregroundStyle(.primary)
                        Text("Declined under circle pledge. \(badge.signedCountLine)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                // The pact had hands on it: the 'Held the line' note carries
                // the held refusal onto the board, the same way the pledge does.
                if let badge = commitment.pactBadge {
                    VStack(alignment: .leading, spacing: 2) {
                        Label("HELD THE LINE", systemImage: "calendar.badge.checkmark")
                            .font(.caption2.weight(.bold))
                            .kerning(0.6)
                            .foregroundStyle(.indigo)
                        Text(badge.text)
                            .font(.caption)
                            .foregroundStyle(.primary)
                        Text(badge.declineLine)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                if isLetterLocked {
                    letterLockedStatus
                }
            }

            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(Color(.secondarySystemGroupedBackground))
        .onReceive(countdownTimer) { now = $0 }
        .accessibilityElement(children: .combine)
    }

    private var deliberationLine: String {
        let countdown = commitment.deliberationCountdown ?? ""
        let left = countdown.isEmpty ? "" : " \(countdown) left in the window."
        return "Deliberating. Haste is a management value." + left
    }

    private var openClarificationLine: String {
        let open = commitment.openClarifications.count
        return open == 1 ? "One question open. The work waits." : "\(open) questions open. The work waits."
    }

    private var singlePointLine: String {
        let name = store.member(for: commitment.soleKnowledgeTag?.capableMemberIDs.first)?.name ?? "one"
        return "The \(commitment.title.lowercased()) lives in \(name)'s head. That head has PTO in May."
    }

    private var deferralBadgeTitle: String {
        commitment.deferredCount == 2
            ? "DEFERRED TWICE"
            : "DEFERRED \(commitment.deferredCount) TIMES"
    }

    private var deferralBadgeLine: String {
        commitment.deferredCount == 2
            ? "Twice parked. The calendar is now a suggestion."
            : "Parked \(commitment.deferredCount) times. The calendar gave up keeping score."
    }

    // The letter of the agreement: while any agreement's scope is locked, a
    // commitment with quiet 'and also' extras displays at its literal written
    // scope only — the extras surface here, strikable with one tap. A single
    // tap on the badge restores the badge-free view and files the unlocking.
    private var isLetterLocked: Bool {
        store.isLetterOfAgreementLocked && !commitment.scopeExtras.isEmpty
    }

    private var letterLockedStatus: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button {
                withAnimation { store.unlockLetterOfAgreement() }
            } label: {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "doc.text.magnifyingglass")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(Color.overload)
                        .padding(.top, 2)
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
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Letter of the agreement: tap to unlock")

            ForEach(commitment.unstruckScopeExtras) { extra in
                Button {
                    withAnimation { store.strikeScopeExtra(extra.id, on: commitment.id) }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "minus.circle")
                            .font(.caption2)
                            .foregroundStyle(Color.overload)
                        Text("and also \(extra.text)")
                            .font(.caption)
                            .foregroundStyle(.primary)
                            .multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("And also \(extra.text)")
                .accessibilityHint("Strikes this extra from the literal scope with one tap.")
            }
        }
    }

    private func formatHours(_ value: Double) -> String {
        value.truncatingRemainder(dividingBy: 1) == 0
            ? String(Int(value))
            : String(format: "%.1f", value)
    }
}

struct EmptyBoardCard: View {
    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "tray")
                .font(.title2)
                .foregroundStyle(.secondary)
            Text("Nothing committed yet")
                .font(.subheadline.weight(.medium))
            Text("An empty board is the dream. Add only what the team has genuinely agreed to — every line here is hours of someone's week.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 32)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }
}

// MARK: - Deferral pile (deferred work tends to quietly become permanent)

/// A collapsed summary under the capacity card — the count of parked
/// commitments and their combined hours — that expands inline into the
/// parked list. Each row opens the existing review flow, where the team can
/// drop it, defer it again, or shrink it. Vanishes when the pile is empty.
struct DeferralPileCard: View {
    @ObservedObject var store: CapacityStore
    @State private var isExpanded = false

    private var summary: String {
        let count = store.deferredPile.count
        let noun = count == 1 ? "deferred commitment" : "deferred commitments"
        return "\(count) \(noun), \(store.formatHours(store.deferredPileHours))h parked."
    }

    var body: some View {
        if !store.deferredPile.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) { isExpanded.toggle() }
                } label: {
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: "archivebox")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.indigo)
                            .frame(width: 30, height: 30)
                            .background(Circle().fill(Color.indigo.opacity(0.12)))

                        VStack(alignment: .leading, spacing: 3) {
                            Text("DEFERRAL PILE")
                                .font(.caption.weight(.bold))
                                .kerning(0.8)
                                .foregroundStyle(.indigo)
                            Text(summary)
                                .font(.footnote)
                                .foregroundStyle(.primary)
                            Text("Deferred work quietly becomes permanent. This pile keeps it loud.")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }

                        Spacer(minLength: 8)

                        Image(systemName: "chevron.down")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .rotationEffect(.degrees(isExpanded ? 180 : 0))
                    }
                    .padding(14)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Deferral pile: \(summary)")
                .accessibilityHint(isExpanded ? "Collapses the pile." : "Expands the list of parked commitments.")

                if isExpanded {
                    VStack(spacing: 0) {
                        ForEach(Array(store.deferredPile.enumerated()), id: \.element.id) { index, commitment in
                            NavigationLink {
                                CommitmentReviewView(store: store, commitmentID: commitment.id)
                            } label: {
                                DeferralPileRow(store: store, commitment: commitment)
                            }
                            .buttonStyle(.plain)

                            if index != store.deferredPile.count - 1 {
                                Divider().padding(.leading, 60)
                            }
                        }
                    }
                    .padding(.bottom, 6)
                }
            }
            .background(Color(.secondarySystemGroupedBackground))
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .shadow(color: .black.opacity(0.04), radius: 6, y: 2)
        }
    }
}

/// One parked commitment. Parked until the week it was deferred to arrives;
/// deferred twice earns the small, dry chip.
struct DeferralPileRow: View {
    @ObservedObject var store: CapacityStore
    let commitment: Commitment

    private var parkedLabel: String {
        let week = commitment.resolution?.targetWeekStart ?? Date()
        return "Parked until \(WeekClock.weekStart(from: week).formatted(.dateTime.month().day()))"
    }

    var body: some View {
        HStack(spacing: 12) {
            Text(store.member(for: commitment.ownerID)?.initials ?? "—")
                .font(.caption.weight(.bold))
                .frame(width: 34, height: 34)
                .background(Circle().fill(Color.indigo.opacity(0.12)))
                .foregroundStyle(.indigo)

            VStack(alignment: .leading, spacing: 2) {
                Text(commitment.title)
                    .font(.subheadline.weight(.medium))
                    .lineLimit(1)
                HStack(spacing: 6) {
                    Text("\(store.formatHours(commitment.estimatedHours))h")
                        .font(.caption.weight(.semibold).monospacedDigit())
                        .foregroundStyle(.indigo)
                    Text(parkedLabel)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    if commitment.deferredCount >= 2 {
                        Text("Deferred twice")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                }
            }

            Spacer(minLength: 0)

            Image(systemName: "chevron.right")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

// MARK: - One-tap defer

struct CommitmentReminderBell: View {
    @ObservedObject var store: CapacityStore
    let commitment: Commitment

    private var reminder: DeadlineReminderSettings? {
        commitment.deadlineReminder
    }

    var body: some View {
        Button {
            if reminder == nil {
                store.enableDeadlineReminder(commitmentID: commitment.id)
            } else {
                store.setDeadlineReminder(commitmentID: commitment.id, nightBefore: false, morningOf: false)
            }
        } label: {
            Image(systemName: reminder == nil ? "bell" : "bell.fill")
                .font(.caption.weight(.semibold))
                .frame(width: 30, height: 30)
        }
        .background(Circle().fill(reminder == nil ? Color(.tertiarySystemFill) : Color.indigo.opacity(0.12)))
        .foregroundStyle(reminder == nil ? Color.secondary : Color.indigo)
        .buttonStyle(.plain)
        .accessibilityLabel(reminder == nil ? "Turn on deadline reminder" : "Turn off deadline reminder")
        .accessibilityHint("A local reminder the evening before this commitment is due.")
    }
}

struct NotThisWeekButton: View {
    @ObservedObject var store: CapacityStore
    let commitment: Commitment

    var body: some View {
        Button {
            withAnimation {
                store.deferToNextWeek(commitment.id)
            }
        } label: {
            Label("Not this week", systemImage: "arrow.right.circle")
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
        }
        .background(Capsule().fill(Color.indigo.opacity(0.12)))
        .foregroundStyle(.indigo)
        .buttonStyle(.plain)
        .padding(.trailing, 12)
        .accessibilityLabel("Not this week")
        .accessibilityHint("Marks this commitment deferred to next week with a ready-made explanation.")
    }
}

// MARK: - Channel of record (the paperwork trail: hallway requests do not exist)

struct ChannelAssignmentMenu: View {
    @ObservedObject var store: CapacityStore
    let commitment: Commitment

    var body: some View {
        Menu {
            ForEach(ChannelOfRecord.realChannels) { channel in
                Button(channel.displayName) {
                    withAnimation {
                        store.setChannelOfRecord(channel, for: commitment.id)
                    }
                }
            }
        } label: {
            Label("Assign channel", systemImage: "folder.badge.plus")
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
        }
        .background(Capsule().fill(Color(.tertiarySystemFill)))
        .foregroundStyle(.indigo)
        .buttonStyle(.plain)
        .accessibilityLabel("Assign a channel of record")
        .accessibilityHint("Files the paperwork: this commitment arrived through a real channel. One tap, no ceremony.")
    }
}

// MARK: - Bare minimum suggested responses

struct QuietQuitSuggestionCard: View {
    @ObservedObject var store: CapacityStore
    let commitment: Commitment

    private var suggestion: QuietQuitSuggestion {
        BareMinimumEngine.suggestion(for: commitment)
    }

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "moon.zzz")
                .font(.caption.weight(.bold))
                .foregroundStyle(Color.overload)
                .padding(.top, 2)

            VStack(alignment: .leading, spacing: 8) {
                Text("SUGGESTED RESPONSE")
                    .font(.caption2.weight(.semibold))
                    .kerning(0.6)
                    .foregroundStyle(.secondary)

                Text(suggestion.line)
                    .font(.footnote)
                    .foregroundStyle(.primary)

                Button {
                    adopt()
                } label: {
                    Text("Adopt")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 6)
                }
                .background(Capsule().fill(Color.overload.opacity(0.14)))
                .foregroundStyle(Color.overload)
                .buttonStyle(.plain)
                .accessibilityHint("Records this as a team decision in the resolution flow.")
            }

            Spacer(minLength: 0)
        }
        .padding(12)
        .background(Color.overload.opacity(0.06))
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .padding(.horizontal, 12)
        .padding(.bottom, 12)
        .accessibilityElement(children: .combine)
    }

    private func adopt() {
        let targetWeek: Date? = suggestion.type == .deferred
            ? Calendar.current.date(byAdding: .weekOfYear, value: 1, to: Date())
            : nil
        let newHours: Double? = suggestion.type == .reduced
            ? max(0.5, commitment.estimatedHours / 2)
            : nil
        withAnimation {
            store.resolve(
                commitment.id,
                type: suggestion.type,
                targetWeekStart: targetWeek,
                newHours: newHours
            )
        }
    }
}