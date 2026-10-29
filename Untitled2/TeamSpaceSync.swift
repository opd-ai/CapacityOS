//
//  TeamSpaceSync.swift
//  Untitled2
//
//  The team's space syncs through the user's own iCloud (CloudKit private
//  database), so a new phone picks the team up mid-week. Conflicts resolve
//  last-writer-wins per commitment with no silent data loss. Circles — their
//  keys and chats — never ride this: they stay on-device.
//

import Foundation
import CloudKit
import UIKit

@MainActor
final class TeamSpaceSync: ObservableObject {
    enum SyncStatus: Equatable {
        case idle
        case syncing
        case synced(Date)
        case unavailable(String)
        case failed(String)
    }

    @Published private(set) var status: SyncStatus = .idle

    private weak var store: CapacityStore?
    private let container = CKContainer(identifier: "iCloud.com.organizationName.Untitled2")
    private var database: CKDatabase { container.privateCloudDatabase }
    private var lastRemoteChangeTag: String?
    private var pushTask: Task<Void, Never>?

    private static let recordType = "TeamSpaceDocument"
    private static let recordName = "team-space"

    init() {}

    /// Wires the engine to its store once the store is fully initialized.
    /// Registers the foreground sync observer.
    func configure(store: CapacityStore) {
        self.store = store
        // Sync whenever the app comes back to the foreground.
        NotificationCenter.default.addObserver(
            forName: UIApplication.willEnterForegroundNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                await self?.syncNow()
            }
        }
    }

    // MARK: - Public surface

    /// The board changed: push the team space soon (debounced).
    func storeDidChange() {
        guard store?.isSetUp == true else { return }
        pushTask?.cancel()
        pushTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            guard !Task.isCancelled else { return }
            await self?.syncNow()
        }
    }

    /// Pull remote changes, merge, and push. Runs on launch, foreground,
    /// and after local changes.
    func syncNow() async {
        guard let store else { return }
        status = .syncing
        do {
            let account = try await container.accountStatus()
            guard account == .available else {
                status = .unavailable(accountMessage(account))
                return
            }
            await pullMergeAndPush(store: store)
        } catch {
            status = .failed("iCloud sync hit a problem. Nothing was lost — the team space is safe on this device.")
        }
    }

    var statusLine: String {
        switch status {
        case .idle:
            return "Syncs automatically through your iCloud. No accounts, nothing to configure."
        case .syncing:
            return "Syncing…"
        case .synced(let date):
            return "Last synced \(date.formatted(date: .abbreviated, time: .shortened))."
        case .unavailable(let message):
            return message
        case .failed(let message):
            return message
        }
    }

    // MARK: - CloudKit round trip

    private func pullMergeAndPush(store: CapacityStore) async {
        let recordID = CKRecord.ID(recordName: Self.recordName)
        let remoteRecord = try? await database.record(for: recordID)
        let localDoc = store.syncDocument()

        guard let remote = remoteRecord else {
            // Nothing in the cloud yet: plant the local space there if there is one.
            if localDoc.isSetUp {
                await upload(doc: localDoc, existing: nil)
                status = .synced(Date())
            } else {
                status = .idle
            }
            return
        }

        // Remote unchanged since our last pull: local edits push as-is.
        if remote.recordChangeTag == lastRemoteChangeTag {
            if localDoc.isSetUp {
                await upload(doc: localDoc, existing: remote)
                status = .synced(Date())
            } else {
                status = .idle
            }
            return
        }

        lastRemoteChangeTag = remote.recordChangeTag

        guard let payload = remote["payload"] as? Data,
              let remoteDoc = try? JSONDecoder().decode(SyncDocument.self, from: payload)
        else {
            // Unreadable remote: keep the local space intact and push it.
            if localDoc.isSetUp {
                await upload(doc: localDoc, existing: remote)
                status = .synced(Date())
            } else {
                status = .idle
            }
            return
        }

        if !localDoc.isSetUp {
            // A new phone: restore the team's space mid-week.
            store.applySyncDocument(remoteDoc)
        } else {
            let merged = Self.mergeSyncDocuments(local: localDoc, remote: remoteDoc)
            store.applySyncDocument(merged)
            // The applied merge re-triggers a debounced push of the merged document.
        }
        status = .synced(Date())
    }

    private func upload(doc: SyncDocument, existing: CKRecord?) async {
        do {
            let record = existing ?? CKRecord(recordType: Self.recordType, recordID: CKRecord.ID(recordName: Self.recordName))
            record["payload"] = try JSONEncoder().encode(doc)
            record["lastModified"] = doc.lastModified as NSDate
            let saved = try await database.save(record)
            lastRemoteChangeTag = saved.recordChangeTag
        } catch {
            // Someone else saved since we fetched: merge their version in, then retry once.
            if let ckError = error as? CKError,
               ckError.code == .serverRecordChanged,
               let serverRecord = ckError.userInfo[CKRecordChangedErrorServerRecordKey] as? CKRecord,
               let data = serverRecord["payload"] as? Data,
               let serverDoc = try? JSONDecoder().decode(SyncDocument.self, from: data) {
                let merged = Self.mergeSyncDocuments(local: doc, remote: serverDoc)
                store?.applySyncDocument(merged)
                serverRecord["payload"] = try? JSONEncoder().encode(merged)
                serverRecord["lastModified"] = merged.lastModified as NSDate
                if let retried = try? await database.save(serverRecord) {
                    lastRemoteChangeTag = retried.recordChangeTag
                }
            } else {
                status = .failed("iCloud sync hit a problem. Nothing was lost — the team space is safe on this device.")
            }
        }
    }

    private func accountMessage(_ account: CKAccountStatus) -> String {
        switch account {
        case .noAccount:
            return "No iCloud account is signed in on this device. The team space stays here and nothing is lost. Sign in to iCloud in Settings to sync."
        case .restricted:
            return "iCloud is restricted on this device. The team space stays here and nothing is lost."
        case .couldNotDetermine:
            return "iCloud availability could not be determined. The team space stays here and nothing is lost."
        case .temporarilyUnavailable:
            return "iCloud is temporarily unavailable. The team space stays here and nothing is lost."
        default:
            return "iCloud is not available. The team space stays here and nothing is lost."
        }
    }

    // MARK: - The synced document

    /// Everything the team space syncs. Deliberately no circles (their keys
    /// stay on-device) and no meeting logs or invisible-work entries.
    struct SyncDocument: Codable {
        var teamName: String
        var members: [TeamMember]
        var commitments: [Commitment]
        var isSetUp: Bool
        var achievements: [EarnedAchievement]
        var weekRecords: [WeekRecord]
        var notDoingEntries: [NotDoingEntry]
        var agreements: [Agreement]
        var customMetrics: [FakeMetric]
        var templates: [CommitmentTemplate]
        var lastModified: Date
    }

    /// Merge two team-space documents. Conflicts resolve last-writer-wins
    /// per commitment (by updatedAt); collections union by id, so nothing
    /// is silently lost.
    static func mergeSyncDocuments(local: SyncDocument, remote: SyncDocument) -> SyncDocument {
        var out = local
        let remoteNewer = remote.lastModified > local.lastModified

        // Team name: last writer wins.
        out.teamName = remoteNewer ? remote.teamName : local.teamName
        out.isSetUp = local.isSetUp || remote.isSetUp

        // Commitments: last-writer-wins per commitment.
        var byID = Dictionary(uniqueKeysWithValues: local.commitments.map { ($0.id, $0) })
        for remoteCommitment in remote.commitments {
            if let existing = byID[remoteCommitment.id] {
                if remoteCommitment.updatedAt > existing.updatedAt {
                    byID[remoteCommitment.id] = remoteCommitment
                }
            } else {
                byID[remoteCommitment.id] = remoteCommitment
            }
        }
        out.commitments = Array(byID.values)

        // Members: union by id.
        var members = local.members
        for remoteMember in remote.members where !members.contains(where: { $0.id == remoteMember.id }) {
            members.append(remoteMember)
        }
        out.members = members

        // Agreements: union by id; weekly check-ins merged per week, newest wins.
        var agreements = local.agreements
        for remoteAgreement in remote.agreements {
            if let index = agreements.firstIndex(where: { $0.id == remoteAgreement.id }) {
                var agreement = agreements[index]
                for remoteCheckIn in remoteAgreement.checkIns {
                    if let checkInIndex = agreement.checkIns.firstIndex(where: { $0.weekStart == remoteCheckIn.weekStart }) {
                        if remoteCheckIn.loggedAt > agreement.checkIns[checkInIndex].loggedAt {
                            agreement.checkIns[checkInIndex] = remoteCheckIn
                        }
                    } else {
                        agreement.checkIns.append(remoteCheckIn)
                    }
                }
                agreements[index] = agreement
            } else {
                agreements.append(remoteAgreement)
            }
        }
        out.agreements = agreements

        // Not-doing list: union by id; the newest 'Still gone?' check wins.
        var entries = local.notDoingEntries
        for remoteEntry in remote.notDoingEntries {
            if let index = entries.firstIndex(where: { $0.id == remoteEntry.id }) {
                if let remoteChecked = remoteEntry.lastCheckedStillGone,
                   (entries[index].lastCheckedStillGone ?? .distantPast) < remoteChecked {
                    entries[index].lastCheckedStillGone = remoteChecked
                }
            } else {
                entries.append(remoteEntry)
            }
        }
        out.notDoingEntries = entries

        // Templates: union by id.
        var templates = local.templates
        for remoteTemplate in remote.templates where !templates.contains(where: { $0.id == remoteTemplate.id }) {
            templates.append(remoteTemplate)
        }
        out.templates = templates

        // Weekly history: one record per week; the newest document wins on a duplicate.
        var weeks = Dictionary(uniqueKeysWithValues: local.weekRecords.map { ($0.weekStart, $0) })
        for remoteWeek in remote.weekRecords {
            weeks[remoteWeek.weekStart] = remoteNewer ? remoteWeek : (weeks[remoteWeek.weekStart] ?? remoteWeek)
        }
        out.weekRecords = weeks.values.sorted(by: { $0.weekStart < $1.weekStart })

        // Achievements: union by type.
        var achievements = local.achievements
        for remoteAchievement in remote.achievements where !achievements.contains(where: { $0.type == remoteAchievement.type }) {
            achievements.append(remoteAchievement)
        }
        out.achievements = achievements

        // Fake metrics: union by id.
        var metrics = local.customMetrics
        for remoteMetric in remote.customMetrics where !metrics.contains(where: { $0.id == remoteMetric.id }) {
            metrics.append(remoteMetric)
        }
        out.customMetrics = metrics

        out.lastModified = Date()
        return out
    }
}