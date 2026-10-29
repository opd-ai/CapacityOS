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
    var estimateFlags: Int = 0
    var deadlineFlags: Int = 0
    var resolution: Resolution?

    private enum CodingKeys: String, CodingKey {
        case id, title, project, ownerID, estimatedHours, dueDate, outcome
        case createdAt, estimateFlags, deadlineFlags, resolution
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
        estimateFlags: Int = 0,
        deadlineFlags: Int = 0,
        resolution: Resolution? = nil
    ) {
        self.id = id
        self.title = title
        self.project = project
        self.ownerID = ownerID
        self.estimatedHours = estimatedHours
        self.dueDate = dueDate
        self.outcome = outcome
        self.createdAt = createdAt
        self.estimateFlags = estimateFlags
        self.deadlineFlags = deadlineFlags
        self.resolution = resolution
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
        estimateFlags = try c.decodeIfPresent(Int.self, forKey: .estimateFlags) ?? 0
        deadlineFlags = try c.decodeIfPresent(Int.self, forKey: .deadlineFlags) ?? 0
        resolution = try c.decodeIfPresent(Resolution.self, forKey: .resolution)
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
/// Hours the team took back with this decision.
    var hoursReclaimed: Double {
        guard let res = resolution else { return 0 }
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

    private enum CodingKeys: String, CodingKey {
        case id, title, project, stoppedByMemberID, stoppedAt, reason
        case hoursReturned, lastCheckedStillGone, sourceCommitmentID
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
        sourceCommitmentID: UUID? = nil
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
    }
}

/// Team-level achievements that reward reducing Commitment Debt, never doing more.
enum AchievementType: String, Codable, CaseIterable, Identifiable {
    case scopeCreepContained
    case deadlineMeetsReality
    case oneInOneOut
    case withinPaidHours

    var id: String { rawValue }

    var title: String {
        switch self {
        case .scopeCreepContained: return "Scope Creep Contained"
        case .deadlineMeetsReality: return "Deadline Meets Reality"
        case .oneInOneOut: return "One In, One Out"
        case .withinPaidHours: return "Within Paid Hours"
        }
    }

    var achievementDescription: String {
        switch self {
        case .scopeCreepContained: return "Reduced a commitment before taking it on."
        case .deadlineMeetsReality: return "Deferred work that did not fit the week."
        case .oneInOneOut: return "A new commitment replaced an existing one."
        case .withinPaidHours: return "The week's plan fit stated capacity."
        }
    }

    var icon: String {
        switch self {
        case .scopeCreepContained: return "arrow.down.right.and.arrow.up.left"
        case .deadlineMeetsReality: return "calendar.badge.checkmark"
        case .oneInOneOut: return "arrow.left.arrow.right"
        case .withinPaidHours: return "checkmark.seal"
        }
    }
}

struct EarnedAchievement: Codable, Hashable, Identifiable {
    var type: AchievementType
    var date: Date

    var id: String { type.rawValue }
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