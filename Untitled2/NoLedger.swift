//
//  NoLedger.swift
//  Untitled2
//

import SwiftUI
import LocalAuthentication

// MARK: - Model

/// One entry in the private no ledger: a no you personally held. Warm by
/// design — it records what you declined and what it gave back. It never
/// scores, never ranks, never nags, and everything here lives on this device
/// only: never shared, never synced, never seen by anyone else.
struct NoLedgerEntry: Identifiable, Codable, Hashable {
    enum Kind: String, Codable {
        /// A commitment dropped under a circle's pledge badge or held-pact note.
        case badgeStiffenedDrop
        /// A playbook line copied for your own use.
        case playbookCopy
        /// A pact's 'I'm holding it today' check-in you marked.
        case loggingOffCheckin
        /// A refusal written in yourself — it never touched the board.
        case manualNo
    }

    /// How a held no sat with you afterward — four warm words, never a score.
    /// It journals back; it never advises, averages, or ranks.
    enum Feeling: String, Codable, CaseIterable, Hashable {
        case relieved
        case guiltyThenFine
        case ambivalent
        case absolutelyRight

        var label: String {
            switch self {
            case .relieved: return "Relieved."
            case .guiltyThenFine: return "Guilty, then fine."
            case .ambivalent: return "Ambivalent."
            case .absolutelyRight: return "Absolutely right."
            }
        }
    }

    var id = UUID()
    let kind: Kind
    let title: String
    let detail: String
    let hours: Double
    let recordedAt: Date
    var feeling: Feeling? = nil

    var icon: String {
        switch kind {
        case .badgeStiffenedDrop: return "hand.raised"
        case .playbookCopy: return "doc.on.doc"
        case .loggingOffCheckin: return "moon.stars"
        case .manualNo: return "pencil"
        }
    }
}

// MARK: - Store (device-local only)

/// The ledger's storage: its own key on this device, entirely outside the team
/// space. Nothing here rides iCloud sync, and nothing is ever shown to anyone
/// but the person holding the phone.
final class NoLedgerStore: ObservableObject {
    static let shared = NoLedgerStore()

    @Published private(set) var entries: [NoLedgerEntry] = []

    private static let storageKey = "capacityos.noledger.v1"
    private static let pinsKey = "capacityos.noledger.pins.v1"
    private let calendar = Calendar.current

    private init() {
        if let data = UserDefaults.standard.data(forKey: Self.storageKey),
           let decoded = try? JSONDecoder().decode([NoLedgerEntry].self, from: data) {
            entries = decoded
        }
        if let pinData = UserDefaults.standard.data(forKey: Self.pinsKey),
           let decoded = try? JSONDecoder().decode([UUID].self, from: pinData) {
            pinnedIDs = decoded
        }
        prunePins()
    }

    // MARK: Recording

    /// A commitment the circle declined together — a pledge badge or a held
    /// pact's note stiffened the no. The badge's own line is the entry's detail.
    func recordBadgeDrop(title: String, badgeLine: String, hours: Double) {
        append(NoLedgerEntry(
            kind: .badgeStiffenedDrop,
            title: title,
            detail: badgeLine,
            hours: max(0, hours),
            recordedAt: Date()
        ))
    }

    /// A playbook line copied for your own notes. Copying the same line again
    /// the same day is the same no — it is not counted twice.
    func recordPlaybookCopy(_ line: String) {
        guard !entries.contains(where: {
            $0.kind == .playbookCopy && $0.title == line && calendar.isDateInToday($0.recordedAt)
        }) else { return }
        append(NoLedgerEntry(
            kind: .playbookCopy,
            title: line,
            detail: "Copied from the playbook.",
            hours: 0,
            recordedAt: Date()
        ))
    }

    /// A pact's 'I'm holding it today' check-in you marked. One entry per pact
    /// per day, however many times the toggle flips.
    func recordLoggingOffCheckin(pactText: String) {
        guard !entries.contains(where: {
            $0.kind == .loggingOffCheckin && $0.title == pactText && calendar.isDateInToday($0.recordedAt)
        }) else { return }
        append(NoLedgerEntry(
            kind: .loggingOffCheckin,
            title: pactText,
            detail: "You marked: holding the line today.",
            hours: 0,
            recordedAt: Date()
        ))
    }

    /// A no written in yourself — a refusal that never touched a commitment.
    /// It counts exactly like every other no you held, on this device only.
    func recordManualNo(_ text: String, hours: Double?) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        append(NoLedgerEntry(
            kind: .manualNo,
            title: trimmed,
            detail: "Logged by you, not the board.",
            hours: max(0, hours ?? 0),
            recordedAt: Date()
        ))
    }

    // MARK: Reading

    /// The given week's entries, newest first.
    func entries(forWeekStart week: Date) -> [NoLedgerEntry] {
        let current = WeekClock.weekStart(from: week)
        return entries
            .filter { WeekClock.weekStart(from: $0.recordedAt) == current }
            .sorted { $0.recordedAt > $1.recordedAt }
    }

    // MARK: Pins

    /// The noes you want to see first, in pin order — purely where your eye
    /// lands, never a ranking. Stored on this device only, like the notebook.
    @Published private(set) var pinnedIDs: [UUID] = []

    func isPinned(_ entry: NoLedgerEntry) -> Bool {
        pinnedIDs.contains(entry.id)
    }

    /// One swipe pins; the same swipe unpins.
    func togglePin(_ entry: NoLedgerEntry) {
        if let index = pinnedIDs.firstIndex(of: entry.id) {
            pinnedIDs.remove(at: index)
        } else {
            pinnedIDs.insert(entry.id, at: 0)
        }
        prunePins()
        persistPins()
    }

    private func prunePins() {
        let live = Set(entries.map(\.id))
        pinnedIDs.removeAll { !live.contains($0) }
    }

    private func persistPins() {
        if let data = try? JSONEncoder().encode(pinnedIDs) {
            UserDefaults.standard.set(data, forKey: Self.pinsKey)
        }
    }

    // MARK: Corrections

    /// One tap journals back: how the no sat with you. Tapping the same
    /// word again takes the tag off. Nothing is scored or summed from it.
    func setFeeling(_ feeling: NoLedgerEntry.Feeling?, on entry: NoLedgerEntry) {
        guard let index = entries.firstIndex(where: { $0.id == entry.id }) else { return }
        entries[index].feeling = feeling
        persist()
    }

    /// The tag currently sitting on an entry, read from the live store.
    func feeling(for entry: NoLedgerEntry) -> NoLedgerEntry.Feeling? {
        entries.first(where: { $0.id == entry.id })?.feeling
    }

    /// A mistake leaves the notebook the same way it came in.
    func remove(_ entry: NoLedgerEntry) {
        entries.removeAll { $0.id == entry.id }
        prunePins()
        persistPins()
        persist()
    }

    // MARK: Persistence

    private func append(_ entry: NoLedgerEntry) {
        entries.append(entry)
        // The ledger stays a notebook, not an archive: the oldest entries
        // quietly retire once it grows past a season's worth.
        if entries.count > 400 {
            entries.removeFirst(entries.count - 300)
            prunePins()
            persistPins()
        }
        persist()
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(entries) {
            UserDefaults.standard.set(data, forKey: Self.storageKey)
        }
    }
}

// MARK: - View

/// A private record of the noes you held this week — warm, never scoring.
/// Its own door: with 'Lock this notebook' on, the contents sit behind
/// Face ID (with the device passcode as backup) until you tap to open it.
struct NoLedgerView: View {
    @ObservedObject var store: CapacityStore
    @ObservedObject private var ledger = NoLedgerStore.shared

    /// The lock choice lives on this device only, like everything else here.
    @AppStorage("capacityos.noledger.lockEnabled") private var lockEnabled = false
    /// Session-only: the notebook locks again on the next visit.
    @State private var isUnlocked = false
    @State private var authFailed = false

    @State private var draftText = ""
    @State private var draftHours = ""
    /// The entry the tag swipe is currently asking about, if any.
    @State private var tagTarget: NoLedgerEntry? = nil
    @State private var showingFeelingPicker = false

    private var isLocked: Bool { lockEnabled && !isUnlocked }
    private var weekEntries: [NoLedgerEntry] { ledger.entries(forWeekStart: Date()) }
    /// The week's entries minus the pinned ones — a pinned no appears once,
    /// up top. Pinning never changes what anything counts.
    private var weekEntryList: [NoLedgerEntry] {
        weekEntries.filter { !ledger.isPinned($0) }
    }
    /// Pinned noes, newest pin first — from this week and any earlier one.
    private var pinnedEntries: [NoLedgerEntry] {
        let byID = Dictionary(uniqueKeysWithValues: ledger.entries.map { ($0.id, $0) })
        return ledger.pinnedIDs.compactMap { byID[$0] }
    }
    private var hoursReclaimed: Double { weekEntries.reduce(0) { $0 + $1.hours } }
    private var draftTextIsValid: Bool {
        !draftText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
    private var draftHoursValue: Double? {
        let trimmed = draftHours.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty,
              let value = Double(trimmed.replacingOccurrences(of: ",", with: ".")),
              value > 0 else { return nil }
        return value
    }

    var body: some View {
        NavigationStack {
            List {
                if isLocked {
                    Section {
                        lockCardContent
                    }
                } else {
                    if !pinnedEntries.isEmpty {
                        pinnedSection
                    }
                    weekSection
                    if !weekEntryList.isEmpty {
                        entriesSection
                    }
                    composerSection
                    if !ledger.entries.isEmpty {
                        historySection
                    }
                    lockSection
                }
            }
            .tint(.indigo)
            .navigationTitle("No Ledger")
            .navigationBarTitleDisplayMode(.inline)
            // Turning the lock on shuts the door immediately — the notebook
            // only opens on a face (or a passcode), never on a toggle.
            .onChange(of: lockEnabled) { _, enabled in
                if enabled { isUnlocked = false }
            }
            // One swipe asks how it felt; the four warm words answer.
            .confirmationDialog(
                "How did it feel?",
                isPresented: $showingFeelingPicker,
                titleVisibility: .visible
            ) {
                ForEach(NoLedgerEntry.Feeling.allCases, id: \.self) { feeling in
                    Button(feeling.label) {
                        guard let target = tagTarget else { return }
                        // Tapping the word already on the entry takes it off.
                        ledger.setFeeling(
                            ledger.feeling(for: target) == feeling ? nil : feeling,
                            on: target
                        )
                        tagTarget = nil
                    }
                }
            } message: {
                Text(tagTarget?.title ?? "")
            }
        }
    }

    // MARK: Sections

    private var weekSection: some View {
        Section {
            if weekEntries.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "notebook")
                        .font(.system(size: 30))
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                    Text("A clean week. Or a quiet one. Both count.")
                        .font(.subheadline.weight(.semibold))
                        .multilineTextAlignment(.center)
                    Text("The ledger only notes noes you actually held. There is nothing to score and nothing to catch up on.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 24)
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Nos held: \(weekEntries.count). Energy reclaimed: \(store.formatHours(hoursReclaimed))h.")
                        .font(.title3.weight(.semibold))
                    if weekEntries.count >= 5 {
                        Text("A fortysomething of refusals. Management has no form for this.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 4)
            }
        } header: {
            Text("This week")
        }
    }

    /// A gather above the week, never a ranking. Pin by one swipe; the
    /// other asks how it felt.
    private var pinnedSection: some View {
        Section("Pinned") {
            ForEach(pinnedEntries) { entry in
                entryRow(entry)
                    .swipeActions(edge: .leading, allowsFullSwipe: false) {
                        tagButton(entry)
                        pinButton(entry)
                    }
                    .swipeActions(edge: .trailing) {
                        deleteButton(entry)
                    }
            }
        }
    }

    /// Swipe left on a row to take it back out — for noes added by mistake.
    private var entriesSection: some View {
        Section("This week's entries") {
            ForEach(weekEntryList) { entry in
                entryRow(entry)
                    .swipeActions(edge: .leading, allowsFullSwipe: false) {
                        tagButton(entry)
                        pinButton(entry)
                    }
                    .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                        deleteButton(entry)
                    }
            }
        }
    }

    /// Opens the four warm words. Never advice, never a score — a journal.
    private func tagButton(_ entry: NoLedgerEntry) -> some View {
        Button {
            tagTarget = entry
            showingFeelingPicker = true
        } label: {
            Label("Tag how it felt", systemImage: "heart")
        }
        .tint(.pink)
    }

    /// One swipe pins; the same swipe unpins.
    private func pinButton(_ entry: NoLedgerEntry) -> some View {
        Button {
            ledger.togglePin(entry)
        } label: {
            Label(
                ledger.isPinned(entry) ? "Unpin" : "Pin",
                systemImage: ledger.isPinned(entry) ? "pin.slash" : "pin.fill"
            )
        }
        .tint(.indigo)
    }

    private func deleteButton(_ entry: NoLedgerEntry) -> some View {
        Button(role: .destructive) {
            ledger.remove(entry)
        } label: {
            Label("Remove", systemImage: "trash")
        }
    }

    private func entryRow(_ entry: NoLedgerEntry) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: entry.icon)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.indigo)
                .frame(width: 30, height: 30)
                .background(Circle().fill(Color.indigo.opacity(0.12)))

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) {
                    Text(entry.title)
                        .font(.subheadline.weight(.medium))
                        .fixedSize(horizontal: false, vertical: true)
                    if ledger.isPinned(entry) {
                        Image(systemName: "pin.fill")
                            .font(.caption2)
                            .foregroundStyle(.indigo)
                            .accessibilityLabel("Pinned")
                    }
                }
                Text(entry.detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if let feeling = entry.feeling {
                    // A small caption chip: how the no sat with you.
                    HStack(spacing: 4) {
                        Image(systemName: "heart.fill")
                            .font(.caption2)
                        Text(feeling.label)
                            .font(.caption2.weight(.semibold))
                    }
                    .foregroundStyle(.pink)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(Color.pink.opacity(0.10), in: Capsule())
                }
                HStack(spacing: 6) {
                    if entry.hours > 0 {
                        Text("\(store.formatHours(entry.hours))h reclaimed")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.indigo)
                    }
                    Text(entry.recordedAt.formatted(.dateTime.month().day()))
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.tertiary)
                }
            }
        }
        .padding(.vertical, 4)
    }

    /// Not every no happens on the board — this one is written in yourself.
    private var composerSection: some View {
        Section {
            TextField("What did you decline?", text: $draftText, axis: .vertical)
            HStack {
                TextField("0", text: $draftHours)
                    .keyboardType(.decimalPad)
                    .frame(width: 60)
                Text("hours it would have taken (optional)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Button {
                addManualNo()
            } label: {
                Label("Add it to the notebook", systemImage: "pencil")
                    .font(.subheadline.weight(.semibold))
            }
            .disabled(!draftTextIsValid)
        } header: {
            Text("Add a no")
        } footer: {
            Text("In your own words, with the hours if you know them. It lands here alongside the automatic ones, and here only.")
        }
    }

    private func addManualNo() {
        ledger.recordManualNo(draftText, hours: draftHoursValue)
        draftText = ""
        draftHours = ""
    }

    /// The long view: every week the notebook remembers.
    private var historySection: some View {
        Section {
            NavigationLink {
                LedgerHistoryView(store: store)
            } label: {
                Label("Ledger History", systemImage: "chart.xyaxis.line")
                    .font(.subheadline.weight(.semibold))
            }
        }
    }

    /// Off by default, one toggle. Visible only from inside the notebook —
    /// a stranger at the lock screen gets no such handle.
    private var lockSection: some View {
        Section {
            Toggle(isOn: $lockEnabled) {
                Label("Lock this notebook", systemImage: "lock")
                    .font(.subheadline.weight(.semibold))
            }
        } header: {
            Text("Privacy")
        } footer: {
            Text("Guarded by Face ID, with the device passcode as backup. Off by default. Everything here lives on this phone only — never shared, never synced, never seen by anyone else. Not even the team.")
        }
    }

    /// The door itself: a lock card with a one-tap unlock. Nothing from the
    /// ledger is visible behind it.
    private var lockCardContent: some View {
        VStack(spacing: 12) {
            Image(systemName: "lock.notebook")
                .font(.system(size: 30))
                .foregroundStyle(.indigo)
                .accessibilityHidden(true)
            Text("Locked.")
                .font(.subheadline.weight(.semibold))
            Text("The notebook is behind Face ID. It is in no hurry, and neither is the phone.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button {
                unlock()
            } label: {
                Label("Unlock", systemImage: "faceid")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(Color.indigo.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
            }
            .buttonStyle(.plain)
            .tint(.indigo)
            if authFailed {
                Text("The phone didn't recognize you. It will. Tap again.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 16)
    }

    /// Face ID, falling back to the device passcode — Apple's own flow,
    /// never an app-built gate. No usable biometry or passcode on this
    /// device means the notebook simply stays open.
    private func unlock() {
        let context = LAContext()
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: nil) else {
            isUnlocked = true
            return
        }
        context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "Open your private no ledger.") { success, _ in
            DispatchQueue.main.async {
                authFailed = !success
                if success { isUnlocked = true }
            }
        }
    }
}


// MARK: - Ledger History

/// The no ledger's long view: every week the notebook remembers, drawn as a
/// season of noes held. Quiet weeks count; nothing here pressures.
struct LedgerHistoryView: View {
    @ObservedObject var store: CapacityStore
    @ObservedObject private var ledger = NoLedgerStore.shared
    @Environment(\.dismiss) private var dismiss

    private struct WeekSummary: Identifiable {
        let weekStart: Date
        let isCurrent: Bool
        let count: Int
        let hours: Double

        var id: Date { weekStart }
        var isQuiet: Bool { count == 0 }
    }

    /// Every week from the oldest recorded no through this one — gaps become
    /// quiet weeks, never zeros.
    private var allWeeks: [WeekSummary] {
        let current = WeekClock.weekStart(from: Date())
        guard let oldest = ledger.entries.map(\.recordedAt).min()
        else { return [] }
        let oldestWeek = WeekClock.weekStart(from: oldest)

        var summaries: [WeekSummary] = []
        var week = oldestWeek
        while week <= current {
            let weekEntries = ledger.entries(forWeekStart: week)
            summaries.append(WeekSummary(
                weekStart: week,
                isCurrent: week == current,
                count: weekEntries.count,
                hours: weekEntries.reduce(0) { $0 + $1.hours }
            ))
            week = Calendar.current.date(byAdding: .weekOfYear, value: 1, to: week) ?? current
        }
        return summaries
    }

    private var shownWeeks: [WeekSummary] {
        let weeks = allWeeks
        return weeks.count > 26 ? Array(weeks.suffix(26)) : weeks
    }

    /// Weeks that fell off the front of the notebook's season.
    private var hasRetiredWeeks: Bool { allWeeks.count > 26 }

    private var totalNos: Int { ledger.entries.count }
    private var totalHours: Double { ledger.entries.reduce(0) { $0 + $1.hours } }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    if ledger.entries.isEmpty {
                        emptyState
                    } else {
                        summaryCard
                        weeksCard
                    }
                    thisWeekButton
                    privacyNote
                }
                .padding(.horizontal)
                .padding(.bottom, 24)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Ledger History")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    // MARK: Sections

    private var summaryCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("All weeks", systemImage: "chart.xyaxis.line")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.indigo)
            Text("Nos held: \(totalNos). Energy reclaimed: \(store.formatHours(totalHours))h.")
                .font(.title3.weight(.semibold))
            Text("Weeks with nothing recorded count as quiet weeks. A quiet week is not a zero.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .shadow(color: .black.opacity(0.04), radius: 6, y: 2)
    }

    private var weeksCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            if hasRetiredWeeks {
                Text("Older weeks have retired. The notebook keeps a season, not an archive.")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
            ForEach(Array(shownWeeks.enumerated()), id: \.element.id) { index, week in
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: week.isQuiet ? "moon.stars" : "hand.raised")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(week.isQuiet ? Color.secondary : Color.indigo)
                        .frame(width: 30, height: 30)
                        .background(Circle().fill((week.isQuiet ? Color.secondary : Color.indigo).opacity(0.12)))

                    VStack(alignment: .leading, spacing: 3) {
                        Text(week.isCurrent ? "This week" : "Week of \(week.weekStart.formatted(.dateTime.month().day()))")
                            .font(.subheadline.weight(.medium))
                        if week.isQuiet {
                            Text("A quiet week. It counts.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        } else {
                            Text("Nos held: \(week.count) · \(store.formatHours(week.hours))h reclaimed")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            if week.count >= 5 {
                                Text("A fortysomething of refusals. Management has no form for this.")
                                    .font(.caption2)
                                    .foregroundStyle(.indigo)
                            }
                            // How the week's noes sat with you afterward —
                            // shown where they happened, never summed.
                            let tagged = ledger.entries(forWeekStart: week.weekStart)
                                .filter { $0.feeling != nil }
                            ForEach(tagged) { entry in
                                HStack(spacing: 5) {
                                    Image(systemName: "heart.fill")
                                        .font(.caption2)
                                        .foregroundStyle(.pink)
                                    Text("\(entry.title) — \(entry.feeling?.label ?? "")")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                            }
                        }
                    }
                }
                if index != shownWeeks.count - 1 {
                    Divider()
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .shadow(color: .black.opacity(0.04), radius: 6, y: 2)
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Image(systemName: "chart.xyaxis.line")
                .font(.system(size: 30))
                .foregroundStyle(.secondary)
            Text("Nothing recorded yet.")
                .font(.subheadline.weight(.semibold))
            Text("The history begins with the first no. Until then, the notebook stays open and unhurried.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 36)
        .padding(.horizontal, 16)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .shadow(color: .black.opacity(0.04), radius: 6, y: 2)
    }

    /// A quiet way back to the current week's notebook.
    private var thisWeekButton: some View {
        Button {
            dismiss()
        } label: {
            HStack {
                Label("This week", systemImage: "notebook")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.indigo)
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(14)
            .background(Color(.secondarySystemGroupedBackground))
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .shadow(color: .black.opacity(0.04), radius: 6, y: 2)
        }
        .buttonStyle(.plain)
    }

    private var privacyNote: some View {
        Text("Everything here lives on this phone only — never shared, never synced, never seen by anyone else. Not even the team.")
            .font(.caption2)
            .foregroundStyle(.tertiary)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 8)
    }
}
