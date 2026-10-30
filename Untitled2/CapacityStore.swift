//
//  CapacityStore.swift
//  Untitled2
//

import SwiftUI
import WidgetKit

@MainActor
final class CapacityStore: ObservableObject {
    @Published private(set) var teamName: String = ""
    @Published private(set) var members: [TeamMember] = []
    @Published private(set) var commitments: [Commitment] = []
    @Published private(set) var weekRecords: [WeekRecord] = []
    @Published private(set) var achievements: [EarnedAchievement] = []
    @Published private(set) var notDoingEntries: [NotDoingEntry] = []
    @Published private(set) var meetingEntries: [MeetingEntry] = []
    @Published private(set) var invisibleWorkEntries: [InvisibleWorkEntry] = []
    @Published private(set) var agreements: [Agreement] = []
    /// Every recorded unlocking of a letter-of-the-agreement lock, filed in the
    /// resolution log. Device-local, like the meeting log.
    @Published private(set) var letterUnlockRecords: [LetterUnlockRecord] = []
    /// Team-level toggle: when on, every decision files a ceremonial second copy
    /// in the resolution log. Off by default — extra copies are opt-in bureaucracy.
    @Published private(set) var complianceCopiesEnabled: Bool = false
    /// The ceremonial second copies themselves. Device-local, like the meeting log.
    @Published private(set) var complianceCopyRecords: [ComplianceCopyRecord] = []
    @Published private(set) var customMetrics: [FakeMetric] = []
    @Published private(set) var templates: [CommitmentTemplate] = []
    @Published private(set) var circles: [CircleSpace] = []
    /// Single points of knowledge cleared by adding a second capable name —
    /// a team-level counter that feeds the fake metrics. Device-local.
    @Published private(set) var knowledgeSharedCount: Int = 0
    @Published private(set) var isSetUp: Bool = false
    /// True when iOS denied notification permission — reminders are on but can't arrive.
    @Published var notificationsDenied: Bool = false

    /// The team space's iCloud sync engine. Circles never ride it.
    let sync: TeamSpaceSync

    /// When the team space last changed locally — the document timestamp
    /// iCloud sync uses for last-writer-wins conflict resolution.
    private(set) var lastContentChange: Date = .distantPast

    private struct SavedState: Codable {
        var teamName: String
        var members: [TeamMember]
        var commitments: [Commitment]
        var isSetUp: Bool
        var achievements: [EarnedAchievement]?
        var weekRecords: [WeekRecord]?
        var notDoingEntries: [NotDoingEntry]?
        var meetingEntries: [MeetingEntry]?
        var invisibleWorkEntries: [InvisibleWorkEntry]?
        var agreements: [Agreement]?
        var customMetrics: [FakeMetric]?
        var templates: [CommitmentTemplate]?
        var circles: [CircleSpace]?
        var knowledgeSharedCount: Int?
        var letterUnlockRecords: [LetterUnlockRecord]?
        var complianceCopiesEnabled: Bool?
        var complianceCopyRecords: [ComplianceCopyRecord]?
        var lastContentChange: Date?

        init(teamName: String, members: [TeamMember], commitments: [Commitment], isSetUp: Bool, achievements: [EarnedAchievement], weekRecords: [WeekRecord], notDoingEntries: [NotDoingEntry], meetingEntries: [MeetingEntry], invisibleWorkEntries: [InvisibleWorkEntry], agreements: [Agreement], customMetrics: [FakeMetric], templates: [CommitmentTemplate], circles: [CircleSpace], knowledgeSharedCount: Int = 0, letterUnlockRecords: [LetterUnlockRecord] = [], complianceCopiesEnabled: Bool = false, complianceCopyRecords: [ComplianceCopyRecord] = [], lastContentChange: Date? = nil) {
            self.teamName = teamName
            self.members = members
            self.commitments = commitments
            self.isSetUp = isSetUp
            self.achievements = achievements
            self.weekRecords = weekRecords
            self.notDoingEntries = notDoingEntries
            self.meetingEntries = meetingEntries
            self.invisibleWorkEntries = invisibleWorkEntries
            self.agreements = agreements
            self.customMetrics = customMetrics
            self.templates = templates
            self.circles = circles
            self.knowledgeSharedCount = knowledgeSharedCount
            self.letterUnlockRecords = letterUnlockRecords
            self.complianceCopiesEnabled = complianceCopiesEnabled
            self.complianceCopyRecords = complianceCopyRecords
            self.lastContentChange = lastContentChange
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            teamName = try c.decode(String.self, forKey: .teamName)
            members = try c.decode([TeamMember].self, forKey: .members)
            commitments = try c.decode([Commitment].self, forKey: .commitments)
            isSetUp = try c.decode(Bool.self, forKey: .isSetUp)
            achievements = try c.decodeIfPresent([EarnedAchievement].self, forKey: .achievements) ?? []
            weekRecords = try c.decodeIfPresent([WeekRecord].self, forKey: .weekRecords) ?? []
            notDoingEntries = try c.decodeIfPresent([NotDoingEntry].self, forKey: .notDoingEntries) ?? []
            meetingEntries = try c.decodeIfPresent([MeetingEntry].self, forKey: .meetingEntries) ?? []
            invisibleWorkEntries = try c.decodeIfPresent([InvisibleWorkEntry].self, forKey: .invisibleWorkEntries) ?? []
            agreements = try c.decodeIfPresent([Agreement].self, forKey: .agreements) ?? []
            customMetrics = try c.decodeIfPresent([FakeMetric].self, forKey: .customMetrics) ?? []
            templates = try c.decodeIfPresent([CommitmentTemplate].self, forKey: .templates) ?? []
            circles = try c.decodeIfPresent([CircleSpace].self, forKey: .circles) ?? []
            knowledgeSharedCount = try c.decodeIfPresent(Int.self, forKey: .knowledgeSharedCount) ?? 0
            letterUnlockRecords = try c.decodeIfPresent([LetterUnlockRecord].self, forKey: .letterUnlockRecords) ?? []
            complianceCopiesEnabled = try c.decodeIfPresent(Bool.self, forKey: .complianceCopiesEnabled) ?? false
            complianceCopyRecords = try c.decodeIfPresent([ComplianceCopyRecord].self, forKey: .complianceCopyRecords) ?? []
            lastContentChange = try c.decodeIfPresent(Date.self, forKey: .lastContentChange)
        }
    }

    private static let storageKey = "capacityos.team.v1"

    init() {
        if let data = UserDefaults.standard.data(forKey: Self.storageKey),
           let saved = try? JSONDecoder().decode(SavedState.self, from: data) {
            teamName = saved.teamName
            members = saved.members
            commitments = saved.commitments
            achievements = saved.achievements ?? []
            weekRecords = saved.weekRecords ?? []
            notDoingEntries = saved.notDoingEntries ?? []
            meetingEntries = saved.meetingEntries ?? []
            invisibleWorkEntries = saved.invisibleWorkEntries ?? []
            agreements = saved.agreements ?? []
            customMetrics = saved.customMetrics ?? []
            templates = saved.templates ?? []
            circles = saved.circles ?? []
            knowledgeSharedCount = saved.knowledgeSharedCount ?? 0
            letterUnlockRecords = saved.letterUnlockRecords ?? []
            complianceCopiesEnabled = saved.complianceCopiesEnabled ?? false
            complianceCopyRecords = saved.complianceCopyRecords ?? []
            isSetUp = saved.isSetUp
            lastContentChange = saved.lastContentChange ?? .distantPast
        }
        // The team space rides the user's own iCloud — a new phone picks the
        // team up mid-week.
        let syncEngine = TeamSpaceSync()
        self.sync = syncEngine
        syncEngine.configure(store: self)
        refreshWeekSnapshot()
        // Keep pending local reminders in line with the entries at launch.
        DropCreepReminderScheduler.shared.refresh(notDoingEntries)
        DeadlineReminderScheduler.shared.refresh(activeCommitments)
        // Pick the team up from iCloud on launch (a fresh phone without a
        // local space restores the team's week straight from the private DB).
        Task { await sync.syncNow() }
    }

    // MARK: - Derived capacity figures

    /// Commitments still on this week's board: not dropped, and not deferred to a future week.
    var activeCommitments: [Commitment] { commitments.filter(\.isActiveThisWeek) }

    /// Every commitment the team has decided something about, newest decision first.
    var resolvedCommitments: [Commitment] {
        commitments
            .filter { $0.resolution != nil }
            .sorted { ($0.resolution?.decidedAt ?? .distantPast) > ($1.resolution?.decidedAt ?? .distantPast) }
    }

    var availableHours: Double { members.reduce(0) { $0 + $1.weeklyHours } }

    /// Committed hours: everything on the board except commitments still inside
    /// their 48-hour deliberation window — work that was never defined has not
    /// entered the arithmetic yet.
    var committedHours: Double {
        activeCommitments
            .filter { !$0.isUnderDeliberation }
            .reduce(0) { $0 + $1.estimatedHours }
    }

    /// Commitments still deliberating: on the board, not yet in the arithmetic.
    var deliberatingCommitments: [Commitment] {
        activeCommitments.filter(\.isUnderDeliberation)
    }

    /// Hours sitting in commitments that are still deliberating.
    var deliberatingHours: Double {
        deliberatingCommitments.reduce(0) { $0 + $1.estimatedHours }
    }

    var commitmentDebt: Double { committedHours - effectiveAvailableHours }
    var isOverCapacity: Bool { commitmentDebt > 0.001 }

    // MARK: - Deferral pile (deferred work tends to quietly become permanent)

    /// Work parked in the deferral pile: deferred to a week that hasn't
    /// arrived yet. The pile keeps "later" visible so it stays a decision
    /// the team can still make — not an accident the calendar absorbed.
    var deferredPile: [Commitment] {
        commitments
            .filter(\.isParkedInDeferralPile)
            .sorted { ($0.resolution?.targetWeekStart ?? .distantPast) < ($1.resolution?.targetWeekStart ?? .distantPast) }
    }

    /// Hours parked with the deferral pile.
    var deferredPileHours: Double {
        deferredPile.reduce(0) { $0 + $1.estimatedHours }
    }

    // MARK: - Meeting tax

    /// Meetings logged during the current week.
    var meetingsThisWeek: [MeetingEntry] {
        let current = WeekClock.weekStart()
        return meetingEntries.filter { WeekClock.weekStart(from: $0.loggedAt) == current }
    }

    /// Meeting time logged this week (duration × head count), counted against available hours.
    var meetingTaxThisWeek: Double {
        meetingsThisWeek.reduce(0) { $0 + $1.taxHours }
    }

    /// Hours returned this week by canceled or shortened meetings.
    var meetingHoursReturnedThisWeek: Double {
        meetingsThisWeek.reduce(0) { $0 + $1.hoursReturned }
    }

    /// Stated capacity minus the meeting tax and invisible work — what the week's plan is judged against.
    var effectiveAvailableHours: Double { max(0, availableHours - meetingTaxThisWeek - invisibleWorkHours) }

    /// Logs a meeting for this week. Logging a cancellation or shortening awards
    /// the team-level Meeting Canceled badge with the hours returned.
    func addMeetingEntry(name: String, hours: Double, headCount: Int, kind: MeetingEntry.Kind, originalHours: Double? = nil) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let entry = MeetingEntry(
            name: trimmed.isEmpty ? "Meeting" : trimmed,
            hours: max(0.25, hours),
            headCount: max(1, headCount),
            kind: kind,
            originalHours: kind == .shortened ? max(0.25, originalHours ?? hours) : nil
        )
        meetingEntries.append(entry)
        if entry.kind != .held {
            award(.meetingCanceled)
        }
        save()
    }

    /// Removes a logged entry (a correction made by the team itself).
    func removeMeetingEntry(_ entry: MeetingEntry) {
        meetingEntries.removeAll { $0.id == entry.id }
        save()
    }

    // MARK: - Invisible work

    /// Recurring coordination, cleanup, and emotional labor that was never in the plan.
    var invisibleWorkHours: Double {
        invisibleWorkEntries.reduce(0) { $0 + $1.weeklyHours }
    }

    func addInvisibleWorkEntry(category: InvisibleWorkEntry.Category, weeklyHours: Double, startedAt: Date) {
        guard weeklyHours > 0 else { return }
        invisibleWorkEntries.append(
            InvisibleWorkEntry(
                category: category,
                weeklyHours: min(30, max(0.5, weeklyHours)),
                startedAt: startedAt
            )
        )
        save()
    }

    /// Removes an entry (a correction made by the team itself).
    func removeInvisibleWorkEntry(_ entry: InvisibleWorkEntry) {
        invisibleWorkEntries.removeAll { $0.id == entry.id }
        save()
    }

    // MARK: - Team agreements

    /// Adopts a shared rule for what the team will no longer absorb — a starter
    /// rule or one the team writes itself. A duplicate rule (by text) is ignored.
    func adoptAgreement(text: String, agreedAction: String? = nil) {
        let trimmedText = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedText.isEmpty else { return }
        let trimmedAction = (agreedAction ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !agreements.contains(where: { $0.text.caseInsensitiveCompare(trimmedText) == .orderedSame }) else { return }
        agreements.append(Agreement(text: trimmedText, agreedAction: trimmedAction.isEmpty ? nil : trimmedAction))
        save()
    }

    /// Removes a rule (a decision made by the team itself).
    func removeAgreement(_ agreement: Agreement) {
        agreements.removeAll { $0.id == agreement.id }
        save()
    }

    /// The weekly check-in: 'Did we hold this? Yes / Mostly / No.' Answering for
    /// the current week records it; answering again updates this week's answer.
    /// Two consecutive 'No' answers lock the agreement's scope to the letter.
    func recordCheckIn(agreementID: UUID, answer: AgreementCheckIn.Answer) {
        guard let index = agreements.firstIndex(where: { $0.id == agreementID }) else { return }
        let week = WeekClock.weekStart()
        if let weekIndex = agreements[index].checkIns.firstIndex(where: { WeekClock.weekStart(from: $0.weekStart) == week }) {
            agreements[index].checkIns[weekIndex].answer = answer
            agreements[index].checkIns[weekIndex].loggedAt = Date()
        } else {
            agreements[index].checkIns.append(AgreementCheckIn(weekStart: week, answer: answer))
        }
        // 'Apply all regulations to the letter': a second consecutive 'No'
        // check-in locks the agreement's scope to its literal text.
        if answer == .missed {
            let previousCheckIn = agreements[index].checkIns
                .filter { WeekClock.weekStart(from: $0.weekStart) != week }
                .sorted { $0.weekStart > $1.weekStart }
                .first
            if previousCheckIn?.answer == .missed, agreements[index].letterLockedAt == nil {
                agreements[index].letterLockedAt = Date()
            }
        }
        save()
    }

    /// This week's check-in for an agreement, if the team has answered it.
    func currentWeekCheckIn(for agreement: Agreement) -> AgreementCheckIn? {
        let week = WeekClock.weekStart()
        return agreement.checkIns.first { WeekClock.weekStart(from: $0.weekStart) == week }
    }

    // MARK: - Letter of the agreement (apply all regulations to the letter)

    /// Agreements currently locked to the literal text of their scope.
    var letterLockedAgreements: [Agreement] {
        agreements.filter(\.isLetterLocked)
    }

    /// True while any agreement is locked to the letter: affected commitments
    /// display at their literal written scope only, with the badge.
    var isLetterOfAgreementLocked: Bool { !letterLockedAgreements.isEmpty }

    /// Attaches a quiet 'and also' extra to a commitment's scope.
    func addScopeExtra(_ text: String, to commitmentID: UUID) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let index = commitments.firstIndex(where: { $0.id == commitmentID }) else { return }
        commitments[index].scopeExtras.append(ScopeExtra(text: trimmed))
        commitments[index].updatedAt = Date()
        save()
    }

    /// One tap strikes a quiet 'and also' extra: not part of the literal scope anymore.
    func strikeScopeExtra(_ extraID: UUID, on commitmentID: UUID) {
        guard let index = commitments.firstIndex(where: { $0.id == commitmentID }),
              let extraIndex = commitments[index].scopeExtras.firstIndex(where: { $0.id == extraID })
        else { return }
        commitments[index].scopeExtras[extraIndex].struckAt = Date()
        commitments[index].updatedAt = Date()
        save()
    }

    /// Un-strikes an extra (a correction made by the team itself).
    func unstrikeScopeExtra(_ extraID: UUID, on commitmentID: UUID) {
        guard let index = commitments.firstIndex(where: { $0.id == commitmentID }),
              let extraIndex = commitments[index].scopeExtras.firstIndex(where: { $0.id == extraID })
        else { return }
        commitments[index].scopeExtras[extraIndex].struckAt = nil
        commitments[index].updatedAt = Date()
        save()
    }

    /// The single tap that restores the badge-free view: every letter-of-the-
    /// agreement lock opens, and each unlocking is filed in the resolution log.
    func unlockLetterOfAgreement() {
        let locked = letterLockedAgreements
        guard !locked.isEmpty else { return }
        for index in agreements.indices where agreements[index].isLetterLocked {
            agreements[index].letterLockedAt = nil
        }
        for agreement in locked {
            letterUnlockRecords.append(LetterUnlockRecord(agreementText: agreement.text))
        }
        save()
    }

    // MARK: - Compliance copies (multiply paperwork in plausible ways)

    /// Team-level toggle for the ceremonial second copies. Off by default.
    func setComplianceCopies(enabled: Bool) {
        complianceCopiesEnabled = enabled
        save()
    }

    /// With compliance copies on, a decision files a ceremonial second entry in
    /// the resolution log, addressed to an invented distribution list and carrying
    /// the same hours as the original so the totals stay honest.
    private func fileComplianceCopy(for commitment: Commitment, type: ResolutionType) {
        complianceCopyRecords.append(
            ComplianceCopyRecord(
                commitmentTitle: commitment.title,
                decisionType: type,
                hours: commitment.hoursReclaimed,
                distributionList: ComplianceCopyRecord.distributionLists.randomElement() ?? "the audit that does not exist"
            )
        )
    }

    // MARK: - Synergy meter & heroics (team-level fake metrics fed by real team data)

    /// Overdue commitments still on the board.
    var overdueCommitments: [Commitment] {
        activeCommitments.filter { WeekClock.daysUntil($0.dueDate) < 0 }
    }

    /// Hours tied up in overdue work that is still outstanding.
    var overdueHours: Double {
        overdueCommitments.reduce(0) { $0 + $1.estimatedHours }
    }

    /// The synergy meter: a corporate-metrics decoration fed by the team's real,
    /// collective acts of declining work — drops, defers, de-scopes, and agreements
    /// held this week. It can only rise. That is the satire, and it stays at team level.
    var synergyPercent: Int {
        var score = 0
        score += commitments.filter { $0.resolution?.type == .dropped }.count * 15
        score += commitments.filter { $0.resolution?.type == .deferred }.count * 10
        score += commitments.filter { $0.resolution?.type == .reduced }.count * 12
        for agreement in agreements {
            if let answer = currentWeekCheckIn(for: agreement)?.answer {
                if answer == .held {
                    score += 8
                } else if answer == .mostly {
                    score += 4
                }
            }
        }
        return min(99, score)
    }

    /// Whether the meter moved this week — any decline or agreement check-in recorded.
    var synergyIsClimbing: Bool {
        let week = WeekClock.weekStart()
        if commitments.contains(where: { commitment in
            guard let resolution = commitment.resolution else { return false }
            return WeekClock.weekStart(from: resolution.decidedAt) == week
        }) {
            return true
        }
        return agreements.contains { currentWeekCheckIn(for: $0) != nil }
    }

    /// Heroics detected: the plan depends on unpaid overtime — committed hours far
    /// exceed stated capacity while overdue items are still outstanding.
    var heroicsDetected: Bool {
        guard isOverCapacity, !overdueCommitments.isEmpty else { return false }
        return commitmentDebt > max(8, effectiveAvailableHours * 0.25)
    }

    // MARK: - Customizable fake metrics

    /// The fake corporate metrics shown on the board and recap: the team's authored
    /// set, or the built-in defaults so nothing is required.
    var fakeMetrics: [FakeMetric] {
        customMetrics.isEmpty ? FakeMetric.defaults : customMetrics
    }

    /// Whether the team has customized the metrics (the defaults are shown otherwise).
    var hasCustomizedMetrics: Bool { !customMetrics.isEmpty }

    /// The live value a metric shows, derived from the real team data that feeds it.
    func fakeMetricValue(for feed: FakeMetricFeed) -> String {
        switch feed {
        case .hoursReclaimed:
            let hours = commitments.reduce(0) { $0 + $1.hoursReclaimed }
            return hours > 0 ? "−\(formatHours(hours))h" : "0h"
        case .notDoingEntries:
            return "\(notDoingEntries.count)"
        case .agreementsHeld:
            let held = agreements.filter { currentWeekCheckIn(for: $0)?.answer == .held }.count
            return agreements.isEmpty ? "0" : "\(held)/\(agreements.count)"
        case .clarificationsRequested:
            let asked = commitments.reduce(0) { $0 + $1.clarifications.count }
            return asked > 0 ? "\(asked)" : "0"
        case .knowledgeShared:
            return "\(knowledgeSharedCount)"
        case .collectiveActions:
            // Collective action across the circle sessions this device has seen:
            // pledges signed, censuses answered, decisions confirmed together,
            // commitments declined under a pledge badge. Actions only — the
            // count never names anyone.
            return "\(CircleConnectionEngine.shared.totalSolidarityActions())"
        }
    }

    /// Creates or updates one authored metric.
    func upsertFakeMetric(_ metric: FakeMetric) {
        let name = metric.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        var updated = metric
        updated.name = name
        if let index = customMetrics.firstIndex(where: { $0.id == metric.id }) {
            customMetrics[index] = updated
        } else {
            customMetrics.append(updated)
        }
        save()
    }

    /// Removes an authored metric (a decision made by the team itself).
    func removeFakeMetric(_ metric: FakeMetric) {
        customMetrics.removeAll { $0.id == metric.id }
        save()
    }

    /// Replaces the whole set — used by "Edit Defaults" and the editor's reset.
    func setFakeMetrics(_ metrics: [FakeMetric]) {
        customMetrics = metrics.filter { !$0.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        save()
    }

    /// Back to the built-ins: deleting everything shows the defaults again.
    func resetFakeMetrics() {
        customMetrics = []
        save()
    }

    var projectNames: [String] {
        Array(Set(activeCommitments.map(\.project))).sorted()
    }

    // MARK: - Weekly history

    /// Decisions the team recorded during the current week.
    var decisionsThisWeek: [Commitment] {
        let current = WeekClock.weekStart()
        return resolvedCommitments.filter { commitment in
            guard let decidedAt = commitment.resolution?.decidedAt else { return false }
            return WeekClock.weekStart(from: decidedAt) == current
        }
    }

    /// Total hours reclaimed by this week's decisions.
    var debtReducedThisWeek: Double {
        decisionsThisWeek.reduce(0) { $0 + $1.hoursReclaimed }
    }

    /// Debt recorded when the previous week began, if there was one.
    var lastWeekDebt: Double? {
        guard weekRecords.count >= 2 else { return nil }
        return weekRecords[weekRecords.count - 2].debtAtStart
    }

    /// True when the plan is over capacity and the debt has not moved since last week.
    var debtUnchangedFromLastWeek: Bool {
        guard isOverCapacity, let lastWeek = lastWeekDebt else { return false }
        return abs(lastWeek - commitmentDebt) < 0.05
    }

    /// How many consecutive week snapshots opened with the same over-capacity debt.
    /// Two or more means the overload has persisted unchanged across weeks.
    var weeksDebtPersisted: Int {
        guard isOverCapacity else { return 0 }
        var count = 0
        for record in weekRecords.reversed() {
            guard abs(record.debtAtStart - commitmentDebt) < 0.05 else { break }
            count += 1
        }
        return count
    }

    /// Records the current week's opening debt, one snapshot per week.
    func refreshWeekSnapshot() {
        let current = WeekClock.weekStart()
        if let last = weekRecords.last,
           WeekClock.weekStart(from: last.weekStart) == current {
            checkWithinPaidHours()
            return
        }
        // New week: the previous week is closing as we found it. If its plan fit the
        // team's stated capacity, that week earned Within Paid Hours.
        if isSetUp, !members.isEmpty, availableHours > 0, commitmentDebt <= 0.001 {
            award(.withinPaidHours)
        }
        weekRecords.append(WeekRecord(weekStart: current, debtAtStart: commitmentDebt))
        if weekRecords.count > 26 {
            weekRecords.removeFirst(weekRecords.count - 26)
        }
        save()
    }

    func member(for id: UUID?) -> TeamMember? {
        guard let id else { return nil }
        return members.first { $0.id == id }
    }

    // MARK: - Mutations

    func createTeam(name: String, initialMembers: [TeamMember]) {
        teamName = name.trimmingCharacters(in: .whitespaces)
        members = initialMembers.filter { !$0.name.trimmingCharacters(in: .whitespaces).isEmpty }
        isSetUp = true
        save()
    }

    func updateTeamName(_ name: String) {
        teamName = name.trimmingCharacters(in: .whitespaces)
        save()
    }

    func addMember(_ member: TeamMember) {
        var trimmed = member
        trimmed.name = trimmed.name.trimmingCharacters(in: .whitespaces)
        guard !trimmed.name.isEmpty else { return }
        members.append(trimmed)
        save()
    }

    func updateMember(_ member: TeamMember) {
        guard let index = members.firstIndex(where: { $0.id == member.id }) else { return }
        members[index] = member
        save()
    }

    func removeMember(_ member: TeamMember) {
        members.removeAll { $0.id == member.id }
        commitments.removeAll { $0.ownerID == member.id }
        // A departed member can't be the one head the work lives in. Dropping
        // their name from a knowledge tag either clears the tag or, when a
        // second capable name remains, keeps it honest.
        for index in commitments.indices {
            guard var tag = commitments[index].soleKnowledgeTag else { continue }
            tag.capableMemberIDs.removeAll { $0 == member.id }
            commitments[index].soleKnowledgeTag = tag.capableMemberIDs.isEmpty ? nil : tag
        }
        save()
    }

    /// Attaches a circle's solidarity pledge to a commitment on the board,
    /// stiffening the no. The pledge itself is live-only; the badge is the
    /// commitment's own record that the circle declined it, together.
    func attachPledgeBadge(_ badge: PledgeBadge, to commitmentID: UUID) {
        guard let index = commitments.firstIndex(where: { $0.id == commitmentID }),
              commitments[index].isActiveThisWeek
        else { return }
        commitments[index].pledgeBadge = badge
        commitments[index].updatedAt = Date()
        save()
    }

    /// Attaches a held pact's 'Held the line' note to a commitment on the
    /// board, in the same flow as the pledge badge. The pact itself is
    /// live-only; the note is the commitment's own record that the circle
    /// held the refusal together.
    func attachPactBadge(_ badge: PactBadge, to commitmentID: UUID) {
        guard let index = commitments.firstIndex(where: { $0.id == commitmentID }),
              commitments[index].isActiveThisWeek
        else { return }
        commitments[index].pactBadge = badge
        commitments[index].updatedAt = Date()
        save()
    }

    func addCommitment(_ commitment: Commitment) {
        var toAdd = commitment
        toAdd.title = toAdd.title.trimmingCharacters(in: .whitespacesAndNewlines)
        toAdd.project = toAdd.project.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !toAdd.title.isEmpty, toAdd.estimatedHours > 0 else { return }
        if toAdd.project.isEmpty { toAdd.project = "Unassigned" }
        toAdd.updatedAt = Date()
        // Every new commitment enters the board under deliberation: 48 hours
        // before it counts toward the debt, in which it can be declined cost-free.
        if toAdd.deliberationEndsAt == nil {
            toAdd.deliberationEndsAt = toAdd.createdAt.addingTimeInterval(Commitment.deliberationWindow)
        }
        commitments.append(toAdd)
        // One In, One Out: the new commitment replaces one the team already let go this week.
        checkOneInOneOut()
        // Adding without pushing the plan past stated capacity is still Within Paid Hours.
        checkWithinPaidHours()
        save()
    }

    func removeCommitment(_ commitment: Commitment) {
        commitments.removeAll { $0.id == commitment.id }
        DeadlineReminderScheduler.shared.refresh(activeCommitments)
        save()
    }

    // MARK: - Deadline reminders (local nudges when a deadline sneaks up)

    /// Sets a commitment's deadline reminders. Both toggles off turns the
    /// reminder off entirely — silencing is one tap, local notifications only.
    func setDeadlineReminder(commitmentID: UUID, nightBefore: Bool, morningOf: Bool) {
        guard let index = commitments.firstIndex(where: { $0.id == commitmentID }) else { return }
        if nightBefore || morningOf {
            commitments[index].deadlineReminder = DeadlineReminderSettings(nightBefore: nightBefore, morningOf: morningOf)
        } else {
            commitments[index].deadlineReminder = nil
            DeadlineReminderScheduler.shared.cancel(commitmentID: commitmentID)
        }
        commitments[index].updatedAt = Date()
        save()
        DeadlineReminderScheduler.shared.refresh(activeCommitments)
    }

    /// Turns the night-before reminder on with one tap from the board row,
    /// asking iOS for notification permission the first time.
    func enableDeadlineReminder(commitmentID: UUID) {
        Task {
            let granted = await DeadlineReminderScheduler.shared.requestAuthorization()
            notificationsDenied = !granted
            setDeadlineReminder(commitmentID: commitmentID, nightBefore: true, morningOf: false)
        }
    }

    // MARK: - Flags & team decisions

    /// Edits an active, unresolved commitment. The board recalculates live
    /// and the edit is stamped so iCloud sync keeps the newest version.
    /// Resolved commitments are history — the team decided them, and they stay.
    func updateCommitment(
        _ id: UUID,
        title: String,
        project: String,
        ownerID: UUID?,
        estimatedHours: Double,
        dueDate: Date,
        outcome: String
    ) {
        guard let index = commitments.firstIndex(where: { $0.id == id }),
              commitments[index].resolution == nil else { return }

        var updated = commitments[index]
        updated.title = title
        updated.project = project.isEmpty ? "Unassigned" : project
        updated.ownerID = ownerID
        updated.estimatedHours = max(0.5, estimatedHours)
        updated.dueDate = dueDate
        updated.outcome = outcome
        updated.updatedAt = Date()
        commitments[index] = updated

        DeadlineReminderScheduler.shared.refresh(activeCommitments)
        save()
    }

    /// Assigns (or re-assigns) a commitment's channel of record. Verbal requests
    /// do not exist — one tap files the paperwork, no ceremony.
    func setChannelOfRecord(_ channel: ChannelOfRecord, for commitmentID: UUID) {
        guard let index = commitments.firstIndex(where: { $0.id == commitmentID }) else { return }
        commitments[index].channelOfRecord = channel
        commitments[index].updatedAt = Date()
        save()
    }

    func toggleFlag(commitmentID: UUID, isEstimate: Bool) {
        guard let index = commitments.firstIndex(where: { $0.id == commitmentID }) else { return }
        if isEstimate {
            commitments[index].estimateFlags = commitments[index].estimateFlags == 0 ? 1 : 0
        } else {
            commitments[index].deadlineFlags = commitments[index].deadlineFlags == 0 ? 1 : 0
        }
        commitments[index].updatedAt = Date()
        save()
    }

    // MARK: - Clarifications (misunderstand orders; ask endless clarifying questions)

    /// Logs a clarifying question before touching the work. Questions stay open
    /// until someone answers — the arithmetic never blocks.
    func addClarification(_ question: String, to commitmentID: UUID) {
        let trimmed = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        guard let index = commitments.firstIndex(where: { $0.id == commitmentID }) else { return }
        commitments[index].clarifications.append(ClarificationQuestion(question: trimmed))
        commitments[index].updatedAt = Date()
        save()
    }

    /// A member answers an open question. Answering clears the commitment's
    /// 'Pending clarification' status on the board.
    func answerClarification(_ answer: String, for questionID: UUID, on commitmentID: UUID) {
        let trimmed = answer.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        guard let index = commitments.firstIndex(where: { $0.id == commitmentID }),
              let questionIndex = commitments[index].clarifications.firstIndex(where: { $0.id == questionID })
        else { return }
        commitments[index].clarifications[questionIndex].answer = trimmed
        commitments[index].clarifications[questionIndex].answeredAt = Date()
        commitments[index].updatedAt = Date()
        save()
    }

    // MARK: - Knowledge map (never pass on your skill; the work must live in one head)

    /// Tags a commitment with the one member who knows how to execute it.
    /// One capable name is a single point of knowledge — the map flags it.
    func tagSoleKnowledge(commitmentID: UUID, capableMemberID: UUID) {
        guard let index = commitments.firstIndex(where: { $0.id == commitmentID }),
              members.contains(where: { $0.id == capableMemberID }) else { return }
        commitments[index].soleKnowledgeTag = SoleKnowledgeTag(capableMemberIDs: [capableMemberID])
        commitments[index].updatedAt = Date()
        save()
    }

    /// Records the handover note the Knowledge Map keeps suggesting.
    func setHandoverNote(_ note: String, for commitmentID: UUID) {
        let trimmed = note.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let index = commitments.firstIndex(where: { $0.id == commitmentID }),
              commitments[index].soleKnowledgeTag != nil else { return }
        commitments[index].soleKnowledgeTag?.handoverNote = trimmed
        commitments[index].updatedAt = Date()
        save()
    }

    /// Clears a single point of knowledge by adding a second capable name.
    /// The fragility leaves the map, and the act feeds the team's fake metrics.
    func addSecondCapableMember(_ memberID: UUID, for commitmentID: UUID) {
        guard let index = commitments.firstIndex(where: { $0.id == commitmentID }),
              var tag = commitments[index].soleKnowledgeTag else { return }
        guard !tag.capableMemberIDs.contains(memberID) else { return }
        let wasSinglePoint = tag.isSinglePointOfKnowledge
        tag.capableMemberIDs.append(memberID)
        commitments[index].soleKnowledgeTag = tag
        commitments[index].updatedAt = Date()
        if wasSinglePoint {
            knowledgeSharedCount += 1
        }
        save()
    }

    /// Removes the tag entirely (a correction made by the team itself).
    func removeSoleKnowledgeTag(for commitmentID: UUID) {
        guard let index = commitments.firstIndex(where: { $0.id == commitmentID }) else { return }
        commitments[index].soleKnowledgeTag = nil
        commitments[index].updatedAt = Date()
        save()
    }

    func resolve(
        _ commitmentID: UUID,
        type: ResolutionType,
        targetWeekStart: Date? = nil,
        newHours: Double? = nil
    ) {
        guard let index = commitments.firstIndex(where: { $0.id == commitmentID }) else { return }
        let wasUnderDeliberation = commitments[index].isUnderDeliberation
        let previous = commitments[index].estimatedHours
        if type == .reduced, let hours = newHours, hours > 0 {
            commitments[index].estimatedHours = hours
        }
        // A resolve inside the deliberation window is cost-free: those hours
        // never counted toward the debt, so the decision reclaims nothing.
        commitments[index].resolution = Resolution(
            type: type,
            previousHours: type == .reduced ? previous : nil,
            targetWeekStart: type == .deferred ? targetWeekStart : nil,
            newHours: type == .reduced ? newHours : nil,
            duringDeliberation: wasUnderDeliberation
        )
        if type == .dropped, wasUnderDeliberation {
            commitments[index].resolution?.note = "Declined during deliberation. It never existed, legally."
        }
        commitments[index].updatedAt = Date()
        // 'Multiply paperwork in plausible ways': with the toggle on, every Drop,
        // Defer, or Reduce automatically files its ceremonial second copy.
        if complianceCopiesEnabled {
            fileComplianceCopy(for: commitments[index], type: type)
        }
        switch type {
        case .reduced:
            award(.scopeCreepContained)
            checkOneInOneOut()
        case .deferred:
            // The deferral pile counts each time the team parks this work —
            // deferred twice is a fact the board will state, drier.
            commitments[index].deferredCount += 1
            award(.deadlineMeetsReality)
        case .dropped:
            // A deliberation-period drop is not a let-go for the ledger:
            // the work never existed, so there is nothing to guard against
            // creeping back and nothing the team gave up.
            if !wasUnderDeliberation {
                checkOneInOneOut()
                recordDroppedEntry(commitments[index])
                recordNoLedgerDrop(commitments[index])
            }
        }
        // If the decisions brought the plan inside stated capacity, that counts.
        checkWithinPaidHours()
        // A commitment that left the board should not keep firing reminders.
        DeadlineReminderScheduler.shared.refresh(activeCommitments)
        save()
    }

    /// One-tap defer: marks the commitment deferred to next week through the same
    /// resolution flow and attaches the team's dry, ready-made explanation. No ceremony.
    func deferToNextWeek(_ commitmentID: UUID) {
        guard commitments.contains(where: { $0.id == commitmentID }) else { return }
        let nextWeekStart = WeekClock.weekStart(from: WeekClock.weekStart().addingTimeInterval(7 * 24 * 3600))
        resolve(commitmentID, type: .deferred, targetWeekStart: nextWeekStart)
        guard let index = commitments.firstIndex(where: { $0.id == commitmentID }) else { return }
        commitments[index].resolution?.note = "Deferred. The week was already spoken for."
        commitments[index].updatedAt = Date()
        save()
    }

    // MARK: - Not-doing list

    /// Work the team has explicitly stopped, rather than letting it quietly return.
    /// Dropping a commitment records it here automatically; work can also be added directly.
    private func recordDroppedEntry(_ commitment: Commitment) {
        guard !notDoingEntries.contains(where: { $0.sourceCommitmentID == commitment.id }) else { return }
        notDoingEntries.append(
            NotDoingEntry(
                title: commitment.title,
                project: commitment.project,
                stoppedByMemberID: commitment.ownerID,
                reason: "Dropped by team decision. The week was already spoken for.",
                hoursReturned: commitment.estimatedHours,
                sourceCommitmentID: commitment.id
            )
        )
    }

    /// The private no ledger: a drop stiffened by a circle's pledge or a held
    /// pact is a no you held. Recorded on this device only, in your own notebook.
    private func recordNoLedgerDrop(_ commitment: Commitment) {
        if let badge = commitment.pledgeBadge {
            NoLedgerStore.shared.recordBadgeDrop(
                title: commitment.title,
                badgeLine: "Declined under circle pledge. \(badge.signedCountLine)",
                hours: commitment.hoursReclaimed
            )
        } else if let badge = commitment.pactBadge {
            NoLedgerStore.shared.recordBadgeDrop(
                title: commitment.title,
                badgeLine: badge.declineLine,
                hours: commitment.hoursReclaimed
            )
        }
    }

    func addNotDoingEntry(title: String, project: String, stoppedByMemberID: UUID?, stoppedAt: Date, hoursReturned: Double?, reason: String) {
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedTitle.isEmpty else { return }
        let trimmedProject = project.trimmingCharacters(in: .whitespacesAndNewlines)
        notDoingEntries.append(
            NotDoingEntry(
                title: trimmedTitle,
                project: trimmedProject.isEmpty ? "Unassigned" : trimmedProject,
                stoppedByMemberID: stoppedByMemberID,
                stoppedAt: stoppedAt,
                reason: reason.trimmingCharacters(in: .whitespacesAndNewlines),
                hoursReturned: hoursReturned
            )
        )
        save()
    }

    /// A manual 'Still gone?' check, made by a member looking at the list.
    func markStillGone(entryID: UUID) {
        guard let index = notDoingEntries.firstIndex(where: { $0.id == entryID }) else { return }
        notDoingEntries[index].lastCheckedStillGone = Date()
        save()
    }

    /// Warns when a commitment title matches work the team has already stopped.
    func notDoingWarning(for title: String) -> NotDoingEntry? {
        NotDoingListEngine.match(title: title, entries: notDoingEntries)
    }

    // MARK: - Drop-creep reminders (gentle local nudges that stopped work stays stopped)

    /// Turns on a reminder cadence for one entry, asking iOS for notification
    /// permission the first time. Reminders are off by default for every entry.
    func enableReminder(_ cadence: ReminderCadence, for entryID: UUID) {
        setReminderCadence(cadence, for: entryID)
        Task {
            let granted = await DropCreepReminderScheduler.shared.requestAuthorization()
            notificationsDenied = !granted
            if granted {
                DropCreepReminderScheduler.shared.refresh(notDoingEntries)
            }
        }
    }

    /// Sets or clears the reminder cadence for one entry (nil turns it off).
    func setReminderCadence(_ cadence: ReminderCadence?, for entryID: UUID) {
        guard let index = notDoingEntries.firstIndex(where: { $0.id == entryID }) else { return }
        notDoingEntries[index].reminderCadence = cadence
        if cadence != nil {
            notDoingEntries[index].reminderSilenced = false
        }
        save()
        DropCreepReminderScheduler.shared.refresh(notDoingEntries)
    }

    /// One tap silences the reminder for good.
    func silenceReminder(for entryID: UUID) {
        guard let index = notDoingEntries.firstIndex(where: { $0.id == entryID }) else { return }
        notDoingEntries[index].reminderCadence = nil
        notDoingEntries[index].reminderSilenced = true
        save()
        DropCreepReminderScheduler.shared.cancel(entryID: entryID)
    }

    /// De-scope: adopt a smaller deliverable for a commitment. Records a Reduce decision
    /// in the same resolution flow, keeps the original scope on record, and the hours
    /// reclaimed follow the existing Reduce arithmetic.
    func adoptDeScope(commitmentID: UUID, newHours: Double, newOutcome: String) {
        guard let index = commitments.firstIndex(where: { $0.id == commitmentID }) else { return }
        let originalOutcome = commitments[index].outcome
        resolve(commitmentID, type: .reduced, newHours: newHours)
        guard commitments[index].resolution?.type == .reduced else { return }
        commitments[index].outcome = newOutcome
        commitments[index].resolution?.newOutcome = newOutcome
        commitments[index].resolution?.originalOutcome = originalOutcome
        commitments[index].updatedAt = Date()
        save()
    }

    // MARK: - Commitment templates (recurring work, started in one tap)

    /// Saves recurring work as a template: task name, project, rough effort, and
    /// expected outcome. Deliberately no owner and no due date — those stay for
    /// whoever starts the next one.
    func addTemplate(title: String, project: String, hours: Double, outcome: String) {
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedTitle.isEmpty, hours > 0 else { return }
        let trimmedProject = project.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedOutcome = outcome.trimmingCharacters(in: .whitespacesAndNewlines)
        templates.append(
            CommitmentTemplate(
                title: trimmedTitle,
                project: trimmedProject.isEmpty ? "Unassigned" : trimmedProject,
                hours: hours,
                outcome: trimmedOutcome.isEmpty ? nil : trimmedOutcome
            )
        )
        save()
    }

    /// Removes a template (managed on the team page).
    func removeTemplate(_ template: CommitmentTemplate) {
        templates.removeAll { $0.id == template.id }
        save()
    }

    // MARK: - Circles (team-owned identity, keys generated on-device)

    /// Creates a circle with a temporary display name and a locally generated
    /// keypair. The private key never leaves this device; only public key
    /// material is ever shareable.
    func createCircle(name: String, displayName: String) {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedDisplayName = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty, !trimmedDisplayName.isEmpty else { return }
        circles.append(CircleSpace(name: trimmedName, displayName: trimmedDisplayName))
        save()
    }

    /// Issues a new single-use invite for a circle. Issuing one consumes the
    /// previous invite, so only one live invite exists per circle.
    func issueInvite(for circleID: UUID) {
        guard let index = circles.firstIndex(where: { $0.id == circleID }) else { return }
        circles[index].activeInvite = CircleInvite(for: circleID)
        save()
    }

    /// Consumes a token when someone uses it to join the circle. Returns true
    /// only if the token matches the circle's one live invite and hasn't
    /// expired — a used or stale token is never accepted twice.
    func consumeInvite(circleID: UUID, token: String) -> Bool {
        guard let index = circles.firstIndex(where: { $0.id == circleID }),
              let invite = circles[index].activeInvite,
              invite.token == token,
              invite.isValid()
        else { return false }
        circles[index].activeInvite = nil
        save()
        return true
    }

    /// Scan-to-join: a coworker scanned the invite QR in person and chose a
    /// temporary display name. The token is validated and consumed, and the
    /// new member is recorded as pending until an existing member approves them.
    func joinCircle(circleID: UUID, token: String, displayName: String) -> CircleJoinOutcome {
        let trimmed = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return .invalidToken }
        guard let index = circles.firstIndex(where: { $0.id == circleID }) else { return .unknownCircle }
        guard let invite = circles[index].activeInvite, invite.token == token else { return .invalidToken }
        guard invite.isValid() else { return .expiredToken }
        circles[index].activeInvite = nil
        circles[index].members.append(CircleMember(displayName: trimmed, status: .pending))
        circles[index].memberCount = circles[index].approvedMembers.count
        save()
        return .success
    }

    /// An existing member approves a pending one. Display names only — no
    /// directory, no roles.
    func approveMember(circleID: UUID, memberID: UUID) {
        guard let index = circles.firstIndex(where: { $0.id == circleID }),
              let memberIndex = circles[index].members.firstIndex(where: { $0.id == memberID })
        else { return }
        circles[index].members[memberIndex].status = .approved
        circles[index].memberCount = circles[index].approvedMembers.count
        save()
    }

    /// Removes a member from a circle. Any member can do this — no
    /// administrator role exists. The member list updates live, display
    /// names only.
    func removeCircleMember(circleID: UUID, memberID: UUID) {
        guard let index = circles.firstIndex(where: { $0.id == circleID }) else { return }
        circles[index].members.removeAll { $0.id == memberID }
        circles[index].memberCount = circles[index].approvedMembers.count
        save()
    }

    /// The circle disappears from this device — used when a member leaves,
    /// and when a circle is closed. Everything stays within the circle.
    func removeCircle(circleID: UUID) {
        circles.removeAll { $0.id == circleID }
        save()
    }

    // MARK: - Circle connection settings (the circle configures its own signaling)

    /// Sets the circle's signaling endpoint — a WebSocket URL that brokers
    /// connection setup only. The app ships with none, and none is hosted
    /// for you. A nil/empty URL clears the setting.
    func setSignalingEndpoint(_ urlString: String?, for circleID: UUID) {
        guard let index = circles.firstIndex(where: { $0.id == circleID }) else { return }
        let trimmed = urlString?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        circles[index].signalingURL = trimmed.isEmpty ? nil : trimmed
        save()
    }

    /// Enables or disables the optional encrypted relay fallback for one circle.
    func setRelayFallback(enabled: Bool, for circleID: UUID) {
        guard let index = circles.firstIndex(where: { $0.id == circleID }) else { return }
        circles[index].relayEnabled = enabled
        save()
    }

    // MARK: - Team achievements (earned by the team, never by individuals)

    func earnedAchievement(for type: AchievementType) -> EarnedAchievement? {
        achievements.first { $0.type == type }
    }

    private func award(_ type: AchievementType) {
        guard !achievements.contains(where: { $0.type == type }) else { return }
        achievements.append(EarnedAchievement(type: type, date: Date()))
    }

    /// One In, One Out: a commitment was added in the same week one was let go.
    private func checkOneInOneOut() {
        let weekStart = WeekClock.weekStart()
        let letGoThisWeek = commitments.contains { commitment in
            guard let resolution = commitment.resolution, resolution.type == .dropped else { return false }
            return WeekClock.weekStart(from: resolution.decidedAt) == weekStart
        }
        let addedThisWeek = commitments.contains { WeekClock.weekStart(from: $0.createdAt) == weekStart }
        if letGoThisWeek && addedThisWeek {
            award(.oneInOneOut)
        }
    }

    /// Within Paid Hours: the week's plan fits the team's stated capacity.
    private func checkWithinPaidHours() {
        guard isSetUp, !members.isEmpty, availableHours > 0, !activeCommitments.isEmpty else { return }
        if commitmentDebt <= 0.001 {
            award(.withinPaidHours)
        }
    }

    // MARK: - Persistence (local to this device's team space only)

    /// Shared small-number formatting for metric values.
    func formatHours(_ value: Double) -> String {
        value.truncatingRemainder(dividingBy: 1) == 0
            ? String(Int(value))
            : String(format: "%.1f", value)
    }

    private func save() {
        lastContentChange = Date()
        let state = SavedState(
            teamName: teamName,
            members: members,
            commitments: commitments,
            isSetUp: isSetUp,
            achievements: achievements,
            weekRecords: weekRecords,
            notDoingEntries: notDoingEntries,
            meetingEntries: meetingEntries,
            invisibleWorkEntries: invisibleWorkEntries,
            agreements: agreements,
            customMetrics: customMetrics,
            templates: templates,
            circles: circles,
            knowledgeSharedCount: knowledgeSharedCount,
            letterUnlockRecords: letterUnlockRecords,
            complianceCopiesEnabled: complianceCopiesEnabled,
            complianceCopyRecords: complianceCopyRecords,
            lastContentChange: lastContentChange
        )
        if let data = try? JSONEncoder().encode(state) {
            UserDefaults.standard.set(data, forKey: Self.storageKey)
        }
        writeWidgetSnapshot()
        // The board changed: iCloud sync picks it up shortly.
        sync.storeDidChange()
    }

    // MARK: - iCloud sync (the team's space rides the user's own private DB)

    /// The team-space document to push: board, resolutions, not-doing list,
    /// agreements, templates, members, and weekly history. No circles.
    func syncDocument() -> TeamSpaceSync.SyncDocument {
        TeamSpaceSync.SyncDocument(
            teamName: teamName,
            members: members,
            commitments: commitments,
            isSetUp: isSetUp,
            achievements: achievements,
            weekRecords: weekRecords,
            notDoingEntries: notDoingEntries,
            agreements: agreements,
            customMetrics: customMetrics,
            templates: templates,
            lastModified: lastContentChange
        )
    }

    /// Applies a merged team-space document. Circles and everything
    /// device-local (keys, chats, meeting logs, invisible work) stay untouched.
    func applySyncDocument(_ doc: TeamSpaceSync.SyncDocument) {
        teamName = doc.teamName
        members = doc.members
        commitments = doc.commitments
        achievements = doc.achievements
        weekRecords = doc.weekRecords
        notDoingEntries = doc.notDoingEntries
        agreements = doc.agreements
        customMetrics = doc.customMetrics
        templates = doc.templates
        isSetUp = doc.isSetUp
        // Re-arm deadline reminders for the (possibly new) commitments.
        DeadlineReminderScheduler.shared.refresh(activeCommitments)
        save()
    }

    // MARK: - Home-screen widget (drawn only from data already on the device)

    /// The compact figure set the widget reads. Field names must stay in
    /// step with the decoder in the widget extension.
    private struct WidgetSnapshotPayload: Codable {
        var teamName: String
        var debt: Double
        var committedHours: Double
        var availableHours: Double
        var isOverCapacity: Bool
        var topOverdueTitle: String?
        var topOverdueDays: Int?
    }

    /// Writes the widget's numbers into the shared App Group container.
    /// Local-only: nothing leaves the device, and there is no background
    /// refresh — the widget shows the board as the team last left it.
    private func writeWidgetSnapshot() {
        let defaults = UserDefaults(suiteName: "group.com.organizationName.Untitled2.shared")
        // Before team setup there is no board to summarize: clear any stale
        // snapshot so the widget shows its own honest empty state instead of
        // a zero-debt week that never happened.
        guard isSetUp, let defaults else {
            defaults?.removeObject(forKey: "capacityos.widget.snapshot.v1")
            WidgetCenter.shared.reloadAllTimelines()
            return
        }
        let mostOverdue = overdueCommitments
            .map { ($0, abs(WeekClock.daysUntil($0.dueDate))) }
            .min { $0.1 > $1.1 }
        let payload = WidgetSnapshotPayload(
            teamName: teamName.isEmpty ? "Team" : teamName,
            debt: commitmentDebt,
            committedHours: committedHours,
            availableHours: availableHours,
            isOverCapacity: isOverCapacity,
            topOverdueTitle: mostOverdue?.0.title,
            topOverdueDays: mostOverdue?.1
        )
        if let data = try? JSONEncoder().encode(payload) {
            defaults.set(data, forKey: "capacityos.widget.snapshot.v1")
        }
        // The board just changed: ask the widget to re-read the snapshot now
        // rather than waiting for the system's next scheduled refresh.
        WidgetCenter.shared.reloadAllTimelines()
    }
}
