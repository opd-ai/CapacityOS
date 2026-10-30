//
//  Models.swift
//  Untitled2
//

import Foundation
import SwiftUI

struct TeamMember: Identifiable, Codable, Hashable {
    var id = UUID()
    var name: String
    var weeklyHours: Double

    var initials: String {
        let parts = name.trimmingCharacters(in: .whitespaces).split(separator: " ")
        let letters = parts.compactMap { $0.first }
        if letters.isEmpty { return "?" }
        if letters.count == 1 { return String(letters[0]).uppercased() }
        return String(letters[0]).uppercased() + String(letters[1]).uppercased()
    }
}

enum ResolutionType: String, Codable, Hashable {
    case dropped
    case deferred
    case reduced
}

struct Resolution: Codable, Hashable {
    var type: ResolutionType
    var decidedAt: Date = Date()
    var previousHours: Double?
    var targetWeekStart: Date?
    var newHours: Double?
    /// For de-scope cards: the rewritten deliverable line, and the original scope it replaced.
    var newOutcome: String?
    var originalOutcome: String?
    /// The team's ready-made explanation, attached by one-tap defers ("Not this week").
    var note: String?
    /// True when the decision landed inside the commitment's 48-hour deliberation
    /// window. The hours never counted toward the debt, so the resolve is cost-free.
    var duringDeliberation: Bool = false

    private enum CodingKeys: String, CodingKey {
        case type, decidedAt, previousHours, targetWeekStart, newHours, newOutcome
        case originalOutcome, note, duringDeliberation
    }

    init(
        type: ResolutionType,
        decidedAt: Date = Date(),
        previousHours: Double? = nil,
        targetWeekStart: Date? = nil,
        newHours: Double? = nil,
        newOutcome: String? = nil,
        originalOutcome: String? = nil,
        note: String? = nil,
        duringDeliberation: Bool = false
    ) {
        self.type = type
        self.decidedAt = decidedAt
        self.previousHours = previousHours
        self.targetWeekStart = targetWeekStart
        self.newHours = newHours
        self.newOutcome = newOutcome
        self.originalOutcome = originalOutcome
        self.note = note
        self.duringDeliberation = duringDeliberation
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        type = try c.decode(ResolutionType.self, forKey: .type)
        decidedAt = try c.decodeIfPresent(Date.self, forKey: .decidedAt) ?? Date()
        previousHours = try c.decodeIfPresent(Double.self, forKey: .previousHours)
        targetWeekStart = try c.decodeIfPresent(Date.self, forKey: .targetWeekStart)
        newHours = try c.decodeIfPresent(Double.self, forKey: .newHours)
        newOutcome = try c.decodeIfPresent(String.self, forKey: .newOutcome)
        originalOutcome = try c.decodeIfPresent(String.self, forKey: .originalOutcome)
        note = try c.decodeIfPresent(String.self, forKey: .note)
        duringDeliberation = try c.decodeIfPresent(Bool.self, forKey: .duringDeliberation) ?? false
    }
}

/// A commitment's deadline-reminder settings: the night-before nudge (on when
/// the reminder is enabled) and the optional morning-of nudge. Off by default,
/// chosen per commitment, local notifications only.
struct DeadlineReminderSettings: Codable, Hashable {
    var nightBefore: Bool = true
    var morningOf: Bool = false

    var isOn: Bool { nightBefore || morningOf }
}

/// The paperwork trail a commitment claims to have arrived through.
/// 'Insist on doing everything through channels' — a hallway does not count.
enum ChannelOfRecord: String, Codable, CaseIterable, Identifiable {
    case circle
    case meeting
    case emailChain
    case slackThread
    case hallway

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .circle: return "In a circle"
        case .meeting: return "In a meeting"
        case .emailChain: return "Email chain"
        case .slackThread: return "Slack thread (13 messages, 0 decisions)"
        case .hallway: return "A hallway, which does not count"
        }
    }

    /// A hallway is not a channel — the commitment keeps asking for paperwork
    /// until a real one is assigned.
    var needsChannel: Bool { self == .hallway }

    /// The channels that count, for one-tap assignment on the board.
    static var realChannels: [ChannelOfRecord] { allCases.filter { !$0.needsChannel } }
}

/// A clarifying question logged before work begins. From 'misunderstand orders;
/// ask endless questions': questions stay open until someone answers — no
/// blocking, the arithmetic continues, the questions just make visible what the
/// plan glossed over.
struct ClarificationQuestion: Identifiable, Codable, Hashable {
    var id = UUID()
    var question: String
    var askedAt: Date = Date()
    var answer: String?
    var answeredAt: Date?

    /// Open until someone answers. An empty answer never counts.
    var isAnswered: Bool {
        !(answer ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private enum CodingKeys: String, CodingKey {
        case id, question, askedAt, answer, answeredAt
    }

    init(id: UUID = UUID(), question: String, askedAt: Date = Date(), answer: String? = nil, answeredAt: Date? = nil) {
        self.id = id
        self.question = question
        self.askedAt = askedAt
        self.answer = answer
        self.answeredAt = answeredAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        question = try c.decode(String.self, forKey: .question)
        askedAt = try c.decodeIfPresent(Date.self, forKey: .askedAt) ?? Date()
        answer = try c.decodeIfPresent(String.self, forKey: .answer)
        answeredAt = try c.decodeIfPresent(Date.self, forKey: .answeredAt)
    }
}

/// One quiet 'and also' extra attached to a commitment's scope by members over
/// time — the work nobody wrote down but everyone does. While a letter-of-the-
/// agreement lock is active these surface and can be struck with one tap.
struct ScopeExtra: Identifiable, Codable, Hashable {
    var id = UUID()
    var text: String
    var addedAt: Date = Date()
    var struckAt: Date?

    /// Struck extras are no longer part of the literal scope.
    var isStruck: Bool { struckAt != nil }

    private enum CodingKeys: String, CodingKey {
        case id, text, addedAt, struckAt
    }

    init(id: UUID = UUID(), text: String, addedAt: Date = Date(), struckAt: Date? = nil) {
        self.id = id
        self.text = text
        self.addedAt = addedAt
        self.struckAt = struckAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        text = try c.decode(String.self, forKey: .text)
        addedAt = try c.decodeIfPresent(Date.self, forKey: .addedAt) ?? Date()
        struckAt = try c.decodeIfPresent(Date.self, forKey: .struckAt)
    }
}

/// 'Never pass on your skill; the work must live in one head': a tag marking
/// the commitments only specific members know how to execute. One capable name
/// is a single point of knowledge; adding a second clears the fragility.
struct SoleKnowledgeTag: Codable, Hashable {
    /// The members who can execute the work. One is fragile; two or more is knowledge, shared.
    var capableMemberIDs: [UUID] = []
    /// The handover note the Knowledge Map keeps suggesting.
    var handoverNote: String?
    var taggedAt: Date = Date()

    private enum CodingKeys: String, CodingKey {
        case capableMemberIDs, handoverNote, taggedAt
    }

    init(capableMemberIDs: [UUID] = [], handoverNote: String? = nil, taggedAt: Date = Date()) {
        self.capableMemberIDs = capableMemberIDs
        self.handoverNote = handoverNote
        self.taggedAt = taggedAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        capableMemberIDs = try c.decodeIfPresent([UUID].self, forKey: .capableMemberIDs) ?? []
        handoverNote = try c.decodeIfPresent(String.self, forKey: .handoverNote)
        taggedAt = try c.decodeIfPresent(Date.self, forKey: .taggedAt) ?? Date()
    }

    /// Exactly one head holds this skill. The board badges it; the map flags it.
    var isSinglePointOfKnowledge: Bool { capableMemberIDs.count == 1 }
}

/// A circle solidarity pledge attached to a commitment to stiffen the no.
/// The pledge itself lives only while the circle session does; the badge is
/// the commitment's own record that the circle declined it, together.
struct PledgeBadge: Codable, Hashable {
    var text: String
    var signedCount: Int
    var attachedAt: Date = Date()

    private enum CodingKeys: String, CodingKey {
        case text, signedCount, attachedAt
    }

    init(text: String, signedCount: Int, attachedAt: Date = Date()) {
        self.text = text
        self.signedCount = signedCount
        self.attachedAt = attachedAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        text = try c.decode(String.self, forKey: .text)
        signedCount = try c.decodeIfPresent(Int.self, forKey: .signedCount) ?? 0
        attachedAt = try c.decodeIfPresent(Date.self, forKey: .attachedAt) ?? Date()
    }

    /// "Signed by 5 people." / "Signed by 1 person."
    var signedCountLine: String {
        "Signed by \(signedCount) \(signedCount == 1 ? "person" : "people")."
    }
}

/// A circle pact's 'Held the line' note, attached to a commitment after the
/// pact's day was held by quorum. The pact itself lives only while the circle
/// session does; the note is the commitment's own record that the circle
/// held the refusal together.
struct PactBadge: Codable, Hashable {
    var text: String
    var heldCount: Int
    var weekday: Int
    var attachedAt: Date = Date()

    private enum CodingKeys: String, CodingKey {
        case text, heldCount, weekday, attachedAt
    }

    init(text: String, heldCount: Int, weekday: Int, attachedAt: Date = Date()) {
        self.text = text
        self.heldCount = heldCount
        self.weekday = weekday
        self.attachedAt = attachedAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        text = try c.decode(String.self, forKey: .text)
        heldCount = try c.decodeIfPresent(Int.self, forKey: .heldCount) ?? 0
        weekday = try c.decodeIfPresent(Int.self, forKey: .weekday) ?? 1
        attachedAt = try c.decodeIfPresent(Date.self, forKey: .attachedAt) ?? Date()
    }

    private var weekdayName: String {
        Calendar.current.weekdaySymbols[(weekday - 1) % 7]
    }

    /// "Declined Wednesday under a pact held by 4 people."
    var declineLine: String {
        "Declined \(weekdayName) under a pact held by \(heldCount) \(heldCount == 1 ? "person" : "people")."
    }
}

struct Commitment: Identifiable, Codable, Hashable {
    var id = UUID()
    var title: String
    var project: String
    var ownerID: UUID?
    var estimatedHours: Double
    var dueDate: Date
    var outcome: String
    var createdAt: Date = Date()
    /// When this commitment last changed locally — feeds last-writer-wins
    /// conflict resolution during iCloud sync.
    var updatedAt: Date = Date()
    var estimateFlags: Int = 0
    var deadlineFlags: Int = 0
    var resolution: Resolution?
    /// Optional local deadline reminder, off by default.
    var deadlineReminder: DeadlineReminderSettings?
    /// The paperwork trail this commitment claims to have arrived through.
    var channelOfRecord: ChannelOfRecord?
    /// Clarifying questions logged before touching the work.
    var clarifications: [ClarificationQuestion] = []
    /// When the commitment's 48-hour deliberation window ends. Set when the
    /// commitment enters the board; nil for commitments added before the window existed.
    var deliberationEndsAt: Date?
    /// The 'never pass on your skill' tag: who alone knows how to execute this,
    /// plus the optional handover note the Knowledge Map keeps suggesting.
    var soleKnowledgeTag: SoleKnowledgeTag?
    /// The quiet 'and also' extras attached to this scope over time.
    var scopeExtras: [ScopeExtra] = []
    /// How many times the team has parked this work in the deferral pile.
    /// Deferred twice is not an accident — the board says so, drier.
    var deferredCount: Int = 0
    /// The badge of a circle solidarity pledge attached to stiffen the no.
    var pledgeBadge: PledgeBadge?
    /// The 'Held the line' note from a quorum-held circle pact.
    var pactBadge: PactBadge?

    /// Work that was never defined gets 48 hours in which it can be declined
    /// cost-free — it does not count toward the debt until the window lapses.
    static let deliberationWindow: TimeInterval = 48 * 3600

    private enum CodingKeys: String, CodingKey {
        case id, title, project, ownerID, estimatedHours, dueDate, outcome
        case createdAt, updatedAt, estimateFlags, deadlineFlags, resolution, deadlineReminder
        case channelOfRecord, clarifications, deliberationEndsAt, soleKnowledgeTag
        case scopeExtras, deferredCount, pledgeBadge, pactBadge
    }

    init(
        id: UUID = UUID(),
        title: String,
        project: String,
        ownerID: UUID?,
        estimatedHours: Double,
        dueDate: Date,
        outcome: String,
        createdAt: Date = Date(),
        updatedAt: Date? = nil,
        estimateFlags: Int = 0,
        deadlineFlags: Int = 0,
        resolution: Resolution? = nil,
        deadlineReminder: DeadlineReminderSettings? = nil,
        channelOfRecord: ChannelOfRecord? = nil,
        clarifications: [ClarificationQuestion] = [],
        deliberationEndsAt: Date? = nil,
        soleKnowledgeTag: SoleKnowledgeTag? = nil,
        scopeExtras: [ScopeExtra] = [],
        deferredCount: Int = 0,
        pledgeBadge: PledgeBadge? = nil,
        pactBadge: PactBadge? = nil
    ) {
        self.id = id
        self.title = title
        self.project = project
        self.ownerID = ownerID
        self.estimatedHours = estimatedHours
        self.dueDate = dueDate
        self.outcome = outcome
        self.createdAt = createdAt
        self.updatedAt = updatedAt ?? createdAt
        self.estimateFlags = estimateFlags
        self.deadlineFlags = deadlineFlags
        self.resolution = resolution
        self.deadlineReminder = deadlineReminder
        self.channelOfRecord = channelOfRecord
        self.clarifications = clarifications
        self.deliberationEndsAt = deliberationEndsAt
        self.soleKnowledgeTag = soleKnowledgeTag
        self.scopeExtras = scopeExtras
        self.deferredCount = deferredCount
        self.pledgeBadge = pledgeBadge
        self.pactBadge = pactBadge
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        title = try c.decode(String.self, forKey: .title)
        project = try c.decode(String.self, forKey: .project)
        ownerID = try c.decodeIfPresent(UUID.self, forKey: .ownerID)
        estimatedHours = try c.decode(Double.self, forKey: .estimatedHours)
        dueDate = try c.decode(Date.self, forKey: .dueDate)
        outcome = try c.decode(String.self, forKey: .outcome)
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        updatedAt = try c.decodeIfPresent(Date.self, forKey: .updatedAt) ?? createdAt
        estimateFlags = try c.decodeIfPresent(Int.self, forKey: .estimateFlags) ?? 0
        deadlineFlags = try c.decodeIfPresent(Int.self, forKey: .deadlineFlags) ?? 0
        resolution = try c.decodeIfPresent(Resolution.self, forKey: .resolution)
        deadlineReminder = try c.decodeIfPresent(DeadlineReminderSettings.self, forKey: .deadlineReminder)
        channelOfRecord = try c.decodeIfPresent(ChannelOfRecord.self, forKey: .channelOfRecord)
        clarifications = try c.decodeIfPresent([ClarificationQuestion].self, forKey: .clarifications) ?? []
        deliberationEndsAt = try c.decodeIfPresent(Date.self, forKey: .deliberationEndsAt)
        soleKnowledgeTag = try c.decodeIfPresent(SoleKnowledgeTag.self, forKey: .soleKnowledgeTag)
        scopeExtras = try c.decodeIfPresent([ScopeExtra].self, forKey: .scopeExtras) ?? []
        deferredCount = try c.decodeIfPresent(Int.self, forKey: .deferredCount) ?? 0
        pledgeBadge = try c.decodeIfPresent(PledgeBadge.self, forKey: .pledgeBadge)
        pactBadge = try c.decodeIfPresent(PactBadge.self, forKey: .pactBadge)
    }

    /// Questions still waiting for an answer — the commitment is Pending clarification.
    var openClarifications: [ClarificationQuestion] {
        clarifications.filter { !$0.isAnswered }
    }

    /// Any open clarifying question keeps the row asking, in a lighter tone.
    var hasOpenClarification: Bool { !openClarifications.isEmpty }

    /// Work that lives in exactly one head: tagged, with only one capable name.
    /// The board badges it; the Knowledge Map lists it as a fragile dependency.
    var isSinglePointOfKnowledge: Bool {
        soleKnowledgeTag?.isSinglePointOfKnowledge == true
    }

    /// The quiet 'and also' extras still attached to the scope — the creeping
    /// part. Under a letter-of-the-agreement lock these surface and can be struck.
    var unstruckScopeExtras: [ScopeExtra] {
        scopeExtras.filter { !$0.isStruck }
    }

    /// True while the commitment is inside its 48-hour deliberation window —
    /// on the board, but not yet in the arithmetic.
    var isUnderDeliberation: Bool {
        guard let endsAt = deliberationEndsAt else { return false }
        return Date() < endsAt
    }

    /// Time left in the deliberation window, e.g. "1d 4h" or "3h 20m".
    var deliberationCountdown: String? {
        guard let endsAt = deliberationEndsAt else { return nil }
        let remaining = endsAt.timeIntervalSinceNow
        guard remaining > 0 else { return nil }
        let minutes = Int(ceil(remaining / 60))
        let days = minutes / (24 * 60)
        let hours = (minutes % (24 * 60)) / 60
        let mins = minutes % 60
        if days > 0 { return "\(days)d \(hours)h" }
        if hours > 0 { return "\(hours)h \(mins)m" }
        return "\(mins)m"
    }

    /// Deferred commitments return to the board when their target week arrives.
    var isActiveThisWeek: Bool {
        guard let res = resolution else { return true }
        switch res.type {
        case .dropped:
            return false
        case .deferred:
            guard let target = res.targetWeekStart else { return false }
            return WeekClock.weekStart() >= WeekClock.weekStart(from: target)
        case .reduced:
            return true
        }
    }

    /// Parked in the deferral pile: deferred to a week that hasn't arrived yet.
    /// The pile keeps "later" visible so it can still become a decision.
    var isParkedInDeferralPile: Bool {
        guard let res = resolution, res.type == .deferred,
              let target = res.targetWeekStart else { return false }
        return WeekClock.weekStart() < WeekClock.weekStart(from: target)
    }
/// Hours the team took back with this decision. Decisions inside the
    /// deliberation window reclaim nothing — those hours never counted.
    var hoursReclaimed: Double {
        guard let res = resolution else { return 0 }
        if res.duringDeliberation { return 0 }
        switch res.type {
        case .dropped: return estimatedHours
        case .deferred: return estimatedHours
        case .reduced:
            guard let previous = res.previousHours, let new = res.newHours else { return 0 }
            return max(0, previous - new)
        }
    }
}

/// One snapshot per week, recorded the first time the board is opened that week.
struct WeekRecord: Codable, Hashable {
    var weekStart: Date
    var debtAtStart: Double
}

/// A logged meeting: a tax on the week's capacity, counted against available hours.
/// Team-based only — no individual attribution, ever.
struct MeetingEntry: Identifiable, Codable, Hashable {
    enum Kind: String, Codable {
        case held
        case canceled
        case shortened
    }

    var id = UUID()
    var name: String
    var hours: Double
    var headCount: Int
    var kind: Kind = .held
    /// For shortened meetings: the scheduled length before the cut.
    var originalHours: Double?
    var loggedAt: Date = Date()

    private enum CodingKeys: String, CodingKey {
        case id, name, hours, headCount, kind, originalHours, loggedAt
    }

    init(
        id: UUID = UUID(),
        name: String,
        hours: Double,
        headCount: Int,
        kind: Kind = .held,
        originalHours: Double? = nil,
        loggedAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.hours = hours
        self.headCount = headCount
        self.kind = kind
        self.originalHours = originalHours
        self.loggedAt = loggedAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try c.decode(String.self, forKey: .name)
        hours = try c.decode(Double.self, forKey: .hours)
        headCount = try c.decode(Int.self, forKey: .headCount)
        kind = try c.decodeIfPresent(Kind.self, forKey: .kind) ?? .held
        originalHours = try c.decodeIfPresent(Double.self, forKey: .originalHours)
        loggedAt = try c.decodeIfPresent(Date.self, forKey: .loggedAt) ?? Date()
    }

    /// Hours the meeting consumes from the team's week: duration × head count.
    var taxHours: Double {
        switch kind {
        case .held, .shortened: return hours * Double(headCount)
        case .canceled: return 0
        }
    }

    /// Hours given back by a cancellation or a shortening.
    var hoursReturned: Double {
        switch kind {
        case .held: return 0
        case .canceled: return hours * Double(headCount)
        case .shortened: return max(0, (originalHours ?? hours) - hours) * Double(headCount)
        }
    }
}

/// Recurring coordination, cleanup, and emotional labor that was never in the plan.
/// Team-based totals only — no individual attribution, ever.
struct InvisibleWorkEntry: Identifiable, Codable, Hashable {
    enum Category: String, Codable, CaseIterable, Identifiable {
        case coordination
        case cleanup
        case emotionalLabor
        case other

        var id: String { rawValue }

        var displayName: String {
            switch self {
            case .coordination: return "Coordination"
            case .cleanup: return "Cleanup"
            case .emotionalLabor: return "Emotional labor"
            case .other: return "Other"
            }
        }

        var icon: String {
            switch self {
            case .coordination: return "arrow.triangle.branch"
            case .cleanup: return "paintbrush"
            case .emotionalLabor: return "heart"
            case .other: return "ellipsis"
            }
        }
    }

    var id = UUID()
    var category: Category
    var weeklyHours: Double
    var startedAt: Date
    var loggedAt: Date = Date()

    private enum CodingKeys: String, CodingKey {
        case id, category, weeklyHours, startedAt, loggedAt
    }

    init(id: UUID = UUID(), category: Category, weeklyHours: Double, startedAt: Date, loggedAt: Date = Date()) {
        self.id = id
        self.category = category
        self.weeklyHours = weeklyHours
        self.startedAt = startedAt
        self.loggedAt = loggedAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        category = try c.decode(Category.self, forKey: .category)
        weeklyHours = try c.decode(Double.self, forKey: .weeklyHours)
        startedAt = try c.decode(Date.self, forKey: .startedAt)
        loggedAt = try c.decodeIfPresent(Date.self, forKey: .loggedAt) ?? Date()
    }
}

/// Cadence for an entry's optional reminder that keeps stopped work stopped.
/// Off by default, chosen per entry by the team itself.
enum ReminderCadence: String, Codable, CaseIterable, Identifiable {
    case weekly
    case monthly

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .weekly: return "Weekly"
        case .monthly: return "Monthly"
        }
    }
}

/// An entry on the team's not-doing list: work the team explicitly stopped,
/// so it doesn't quietly return to the plan.
struct NotDoingEntry: Identifiable, Codable, Hashable {
    var id = UUID()
    var title: String
    var project: String
    var stoppedByMemberID: UUID?
    var stoppedAt: Date = Date()
    var reason: String
    var hoursReturned: Double?
    var lastCheckedStillGone: Date?
    /// Set when the entry was created from a dropped commitment.
    var sourceCommitmentID: UUID?
    /// The optional gentle reminder cadence for this entry — off by default.
    var reminderCadence: ReminderCadence?
    /// Set when the team silenced the reminder for good with one tap.
    var reminderSilenced: Bool = false

    private enum CodingKeys: String, CodingKey {
        case id, title, project, stoppedByMemberID, stoppedAt, reason
        case hoursReturned, lastCheckedStillGone, sourceCommitmentID
        case reminderCadence, reminderSilenced
    }

    init(
        id: UUID = UUID(),
        title: String,
        project: String,
        stoppedByMemberID: UUID? = nil,
        stoppedAt: Date = Date(),
        reason: String,
        hoursReturned: Double? = nil,
        lastCheckedStillGone: Date? = nil,
        sourceCommitmentID: UUID? = nil,
        reminderCadence: ReminderCadence? = nil,
        reminderSilenced: Bool = false
    ) {
        self.id = id
        self.title = title
        self.project = project
        self.stoppedByMemberID = stoppedByMemberID
        self.stoppedAt = stoppedAt
        self.reason = reason
        self.hoursReturned = hoursReturned
        self.lastCheckedStillGone = lastCheckedStillGone
        self.sourceCommitmentID = sourceCommitmentID
        self.reminderCadence = reminderCadence
        self.reminderSilenced = reminderSilenced
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        title = try c.decode(String.self, forKey: .title)
        project = try c.decode(String.self, forKey: .project)
        stoppedByMemberID = try c.decodeIfPresent(UUID.self, forKey: .stoppedByMemberID)
        stoppedAt = try c.decodeIfPresent(Date.self, forKey: .stoppedAt) ?? Date()
        reason = try c.decode(String.self, forKey: .reason)
        hoursReturned = try c.decodeIfPresent(Double.self, forKey: .hoursReturned)
        lastCheckedStillGone = try c.decodeIfPresent(Date.self, forKey: .lastCheckedStillGone)
        sourceCommitmentID = try c.decodeIfPresent(UUID.self, forKey: .sourceCommitmentID)
        reminderCadence = try c.decodeIfPresent(ReminderCadence.self, forKey: .reminderCadence)
        reminderSilenced = try c.decodeIfPresent(Bool.self, forKey: .reminderSilenced) ?? false
    }

    /// The gentle copy the reminder shows: when it was dropped, and the point.
    var reminderMessage: String {
        "This was dropped on \(stoppedAt.formatted(.dateTime.month().day())). It stays dropped."
    }
}

/// A saved starting point for recurring work: task name, project, rough effort,
/// and expected outcome — deliberately no owner and no due date. Those are the
/// only two things a member fills in when starting a commitment from a template.
struct CommitmentTemplate: Identifiable, Codable, Hashable {
    var id = UUID()
    var title: String
    var project: String
    var hours: Double
    var outcome: String?
    var createdAt: Date = Date()

    private enum CodingKeys: String, CodingKey {
        case id, title, project, hours, outcome, createdAt
    }

    init(id: UUID = UUID(), title: String, project: String, hours: Double, outcome: String?, createdAt: Date = Date()) {
        self.id = id
        self.title = title
        self.project = project
        self.hours = hours
        self.outcome = outcome
        self.createdAt = createdAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        title = try c.decode(String.self, forKey: .title)
        project = try c.decode(String.self, forKey: .project)
        hours = try c.decode(Double.self, forKey: .hours)
        outcome = try c.decodeIfPresent(String.self, forKey: .outcome)
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
    }
}

/// One weekly check-in on a team agreement: 'Did we hold this?'
struct AgreementCheckIn: Codable, Hashable {
    enum Answer: String, Codable {
        case held
        case mostly
        case missed

        var displayName: String {
            switch self {
            case .held: return "Yes"
            case .mostly: return "Mostly"
            case .missed: return "No"
            }
        }

        var color: Color {
            switch self {
            case .held: return .green
            case .mostly: return .orange
            case .missed: return .overload
            }
        }
    }

    var weekStart: Date
    var answer: Answer
    var loggedAt: Date = Date()

    private enum CodingKeys: String, CodingKey {
        case weekStart, answer, loggedAt
    }

    init(weekStart: Date, answer: Answer, loggedAt: Date = Date()) {
        self.weekStart = weekStart
        self.answer = answer
        self.loggedAt = loggedAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        weekStart = try c.decode(Date.self, forKey: .weekStart)
        answer = try c.decode(Answer.self, forKey: .answer)
        loggedAt = try c.decodeIfPresent(Date.self, forKey: .loggedAt) ?? Date()
    }
}

/// A shared team rule for what the team will no longer absorb, with the team's
/// agreed action and a weekly check-in history. Team-owned only — nothing is
/// sent to management, now or ever.
struct Agreement: Identifiable, Codable, Hashable {
    var id = UUID()
    var text: String
    var agreedAction: String?
    var adoptedAt: Date = Date()
    var checkIns: [AgreementCheckIn] = []
    /// When the agreement's scope locked to the letter of its text — set
    /// automatically by the second consecutive 'No' check-in, cleared by
    /// the team's one-tap unlock.
    var letterLockedAt: Date?

    private enum CodingKeys: String, CodingKey {
        case id, text, agreedAction, adoptedAt, checkIns, letterLockedAt
    }

    init(id: UUID = UUID(), text: String, agreedAction: String? = nil, adoptedAt: Date = Date(), checkIns: [AgreementCheckIn] = [], letterLockedAt: Date? = nil) {
        self.id = id
        self.text = text
        self.agreedAction = agreedAction
        self.adoptedAt = adoptedAt
        self.checkIns = checkIns
        self.letterLockedAt = letterLockedAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        text = try c.decode(String.self, forKey: .text)
        agreedAction = try c.decodeIfPresent(String.self, forKey: .agreedAction)
        adoptedAt = try c.decodeIfPresent(Date.self, forKey: .adoptedAt) ?? Date()
        checkIns = try c.decodeIfPresent([AgreementCheckIn].self, forKey: .checkIns) ?? []
        letterLockedAt = try c.decodeIfPresent(Date.self, forKey: .letterLockedAt)
    }

    /// Locked to the letter: two consecutive 'No' check-ins did that.
    var isLetterLocked: Bool { letterLockedAt != nil }
}

/// A recorded unlocking of a letter-of-the-agreement lock, filed in the
/// resolution log alongside the team's decisions.
struct LetterUnlockRecord: Identifiable, Codable, Hashable {
    var id = UUID()
    var agreementText: String
    var unlockedAt: Date = Date()

    private enum CodingKeys: String, CodingKey {
        case id, agreementText, unlockedAt
    }

    init(id: UUID = UUID(), agreementText: String, unlockedAt: Date = Date()) {
        self.id = id
        self.agreementText = agreementText
        self.unlockedAt = unlockedAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        agreementText = try c.decode(String.self, forKey: .agreementText)
        unlockedAt = try c.decodeIfPresent(Date.self, forKey: .unlockedAt) ?? Date()
    }
}

/// A ceremonial second copy of a team decision, filed in the resolution log
/// when the compliance-copies toggle is on. It carries the same hours as the
/// original so the totals stay honest — the extra paperwork is purely
/// decorative bureaucracy, addressed to an invented distribution list.
struct ComplianceCopyRecord: Identifiable, Codable, Hashable {
    var id = UUID()
    var commitmentTitle: String
    var decisionType: ResolutionType
    var hours: Double
    var distributionList: String
    var filedAt: Date = Date()

    /// The invented recipients. Nothing is ever actually sent anywhere.
    static let distributionLists = [
        "the audit that does not exist",
        "the steering committee we formed last week",
        "the compliance office of one",
        "the quarterly review nobody scheduled",
        "the process improvement committee (disbanded)",
        "the governance council of record"
    ]

    private enum CodingKeys: String, CodingKey {
        case id, commitmentTitle, decisionType, hours, distributionList, filedAt
    }

    init(id: UUID = UUID(), commitmentTitle: String, decisionType: ResolutionType, hours: Double, distributionList: String, filedAt: Date = Date()) {
        self.id = id
        self.commitmentTitle = commitmentTitle
        self.decisionType = decisionType
        self.hours = hours
        self.distributionList = distributionList
        self.filedAt = filedAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        commitmentTitle = try c.decode(String.self, forKey: .commitmentTitle)
        decisionType = try c.decode(ResolutionType.self, forKey: .decisionType)
        hours = try c.decodeIfPresent(Double.self, forKey: .hours) ?? 0
        distributionList = try c.decodeIfPresent(String.self, forKey: .distributionList) ?? "the audit that does not exist"
        filedAt = try c.decodeIfPresent(Date.self, forKey: .filedAt) ?? Date()
    }
}

/// Team-level achievements that reward reducing Commitment Debt, never doing more.
enum AchievementType: String, Codable, CaseIterable, Identifiable {
    case scopeCreepContained
    case deadlineMeetsReality
    case oneInOneOut
    case withinPaidHours
    case meetingCanceled

    var id: String { rawValue }

    var title: String {
        switch self {
        case .scopeCreepContained: return "Scope Creep Contained"
        case .deadlineMeetsReality: return "Deadline Meets Reality"
        case .oneInOneOut: return "One In, One Out"
        case .withinPaidHours: return "Within Paid Hours"
        case .meetingCanceled: return "Meeting Canceled"
        }
    }

    var achievementDescription: String {
        switch self {
        case .scopeCreepContained: return "Reduced a commitment before taking it on."
        case .deadlineMeetsReality: return "Deferred work that did not fit the week."
        case .oneInOneOut: return "A new commitment replaced an existing one."
        case .withinPaidHours: return "The week's plan fit stated capacity."
        case .meetingCanceled: return "Canceled or shortened a meeting and logged the hours returned."
        }
    }

    var icon: String {
        switch self {
        case .scopeCreepContained: return "arrow.down.right.and.arrow.up.left"
        case .deadlineMeetsReality: return "calendar.badge.checkmark"
        case .oneInOneOut: return "arrow.left.arrow.right"
        case .withinPaidHours: return "checkmark.seal"
        case .meetingCanceled: return "clock.badge.checkmark"
        }
    }
}

struct EarnedAchievement: Codable, Hashable, Identifiable {
    var type: AchievementType
    var date: Date

    var id: String { type.rawValue }
}

// MARK: - Customizable fake metrics

/// The real team data a fake corporate metric is fed by. Every feed is collective:
/// no individual performance scores, ever.
enum FakeMetricFeed: String, Codable, CaseIterable, Identifiable {
    case hoursReclaimed
    case notDoingEntries
    case agreementsHeld
    case clarificationsRequested
    case knowledgeShared
    case collectiveActions

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .hoursReclaimed: return "Hours reclaimed"
        case .notDoingEntries: return "Not-doing entries"
        case .agreementsHeld: return "Agreements held"
        case .clarificationsRequested: return "Clarifications requested"
        case .knowledgeShared: return "Knowledge shared"
        case .collectiveActions: return "Collective actions"
        }
    }

    var feedDescription: String {
        switch self {
        case .hoursReclaimed: return "Hours taken back by drops, defers, and de-scopes."
        case .notDoingEntries: return "Work on the team's not-doing list."
        case .agreementsHeld: return "Agreements checked 'held' this week."
        case .clarificationsRequested: return "Clarifying questions logged before touching the work."
        case .knowledgeShared: return "Single points of knowledge cleared by adding a second capable name."
        case .collectiveActions: return "Pledges signed, censuses answered, decisions confirmed together, and commitments declined under a pledge badge — counted across live circle sessions. Actions only, never individuals."
        }
    }

    var icon: String {
        switch self {
        case .hoursReclaimed: return "arrow.down.circle"
        case .notDoingEntries: return "list.slash"
        case .agreementsHeld: return "handshake"
        case .clarificationsRequested: return "questionmark.bubble"
        case .knowledgeShared: return "person.2"
        case .collectiveActions: return "hand.raised.fill"
        }
    }
}

/// A fake corporate metric authored by the team: a name, the real team data that
/// feeds it, and an optional tagline. Pure decoration — it measures nothing,
/// rewards no one individually, and never leaves the team space.
struct FakeMetric: Identifiable, Codable, Hashable {
    var id = UUID()
    var name: String
    var feed: FakeMetricFeed
    var tagline: String?
    var createdAt: Date = Date()

    /// The built-in metrics shown until the team authors its own. Nothing is required.
    static let defaults: [FakeMetric] = [
        FakeMetric(
            name: "Hours Returned to Humanity",
            feed: .hoursReclaimed,
            tagline: "Arithmetic the plan pretended didn't exist."
        ),
        FakeMetric(
            name: "Unnecessary Deliverables Avoided",
            feed: .notDoingEntries,
            tagline: "Work the team stopped on purpose."
        ),
        FakeMetric(
            name: "Heroics Prevented",
            feed: .agreementsHeld,
            tagline: "Rules held, overtime averted on paper."
        ),
        FakeMetric(
            name: "Collective Actions This Session",
            feed: .collectiveActions,
            tagline: "Management has no metric for this."
        )
    ]

    private enum CodingKeys: String, CodingKey {
        case id, name, feed, tagline, createdAt
    }

    init(id: UUID = UUID(), name: String, feed: FakeMetricFeed, tagline: String? = nil, createdAt: Date = Date()) {
        self.id = id
        self.name = name
        self.feed = feed
        self.tagline = tagline
        self.createdAt = createdAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try c.decode(String.self, forKey: .name)
        feed = try c.decode(FakeMetricFeed.self, forKey: .feed)
        tagline = try c.decodeIfPresent(String.self, forKey: .tagline)
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
    }
}

extension Color {
    static let overload = Color(red: 0.86, green: 0.33, blue: 0.27)
}

enum WeekClock {
    static func weekStart(from date: Date = Date()) -> Date {
        var calendar = Calendar.current
        calendar.firstWeekday = 2 // Monday
        let components = calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: date)
        return calendar.date(from: components) ?? date
    }

    static func weekEnd(from date: Date = Date()) -> Date {
        Calendar.current.date(byAdding: .day, value: 6, to: weekStart(from: date)) ?? date
    }

    static func daysUntil(_ date: Date, from: Date = Date()) -> Int {
        let calendar = Calendar.current
        let startOfToday = calendar.startOfDay(for: from)
        let startOfDue = calendar.startOfDay(for: date)
        return calendar.dateComponents([.day], from: startOfToday, to: startOfDue).day ?? 0
    }

    static func daysOnBoard(since date: Date, from: Date = Date()) -> Int {
        let calendar = Calendar.current
        let start = calendar.startOfDay(for: date)
        let now = calendar.startOfDay(for: from)
        return max(0, calendar.dateComponents([.day], from: start, to: now).day ?? 0)
    }
}