//
//  QuietQuittingPlaybook.swift
//  Untitled2
//

import SwiftUI

// MARK: - Content

/// One ready-made refusal in the playbook. Written in the app's voice,
/// warm rather than mean — the target is always the plan, never the people.
struct PlaybookLine: Identifiable {
    let id = UUID()
    let category: PlaybookCategory
    let text: String
}

enum PlaybookCategory: String, CaseIterable, Identifiable {
    case meetings
    case deadlines
    case loggingOff
    case email

    var id: String { rawValue }

    var title: String {
        switch self {
        case .meetings: return "Declining meetings without agendas"
        case .deadlines: return "Pushing back deadlines"
        case .loggingOff: return "Logging off on time"
        case .email: return "Email, per-my-last-email tier"
        }
    }

    var icon: String {
        switch self {
        case .meetings: return "calendar.badge.exclamationmark"
        case .deadlines: return "clock.badge.exclamationmark"
        case .loggingOff: return "moon.stars"
        case .email: return "envelope"
        }
    }
}

enum PlaybookContent {
    /// The field guide. Every line is a no the team already endorses.
    static let lines: [PlaybookLine] = [
        // Meetings without agendas
        PlaybookLine(category: .meetings, text: "Happy to join once the invite has an agenda. Until then I'll assume it was an email — and I read emails."),
        PlaybookLine(category: .meetings, text: "No agenda, no attendance. Nothing personal — it's paperwork hygiene."),
        PlaybookLine(category: .meetings, text: "I'm going to sit this one out. If it could have been an email, it was."),
        PlaybookLine(category: .meetings, text: "I'll contribute asynchronously. My thoughts arrive in writing, where they can't be talked over."),
        PlaybookLine(category: .meetings, text: "Declining with confidence. Tentative declines don't exist, and this isn't one."),
        PlaybookLine(category: .meetings, text: "My calendar says this is a sync. My calendar and I have decided to decline."),

        // Pushing back deadlines
        PlaybookLine(category: .deadlines, text: "That deadline is the aspiration. The scope is the plan. Only one of them moves this week."),
        PlaybookLine(category: .deadlines, text: "I'm at capacity and the board knows it."),
        PlaybookLine(category: .deadlines, text: "I can take this on. What should move to make room for it?"),
        PlaybookLine(category: .deadlines, text: "Friday is doable if 'Friday' means next Friday. Otherwise I need a scope, not a pep talk."),
        PlaybookLine(category: .deadlines, text: "Moving the deadline by three days is cheaper than moving the quality bar. Just flagging the arithmetic."),
        PlaybookLine(category: .deadlines, text: "Realistic estimate: it takes what it takes. The optimistic version was invented during the kickoff."),

        // Logging off on time
        PlaybookLine(category: .loggingOff, text: "Logging off at 5. Everything urgent before 5 was equally urgent after 5, and equally non-urgent."),
        PlaybookLine(category: .loggingOff, text: "The work will still be there tomorrow. So will I — at 9, not 8:57."),
        PlaybookLine(category: .loggingOff, text: "My laptop has a curfew. It's called the hours I'm paid for."),
        PlaybookLine(category: .loggingOff, text: "Status: offline. Not 'busy' — offline. 'Busy' is how we got here."),
        PlaybookLine(category: .loggingOff, text: "I left at a reasonable hour. The reasonable hour was 5 p.m."),
        PlaybookLine(category: .loggingOff, text: "Tomorrow's me is better resourced than tonight's me. Tonight's me is going home."),

        // Email one-liners
        PlaybookLine(category: .email, text: "Per my last email: still yes to the question. Still no to doing it this week too."),
        PlaybookLine(category: .email, text: "Circling back one more time. After this, circling becomes hovering."),
        PlaybookLine(category: .email, text: "Gentle nudge. Not so gentle that it can be missed."),
        PlaybookLine(category: .email, text: "As mentioned below — kindly, but with the timestamp visible."),
        PlaybookLine(category: .email, text: "Bumping this back to the top of tomorrow's list, where it also was yesterday."),
        PlaybookLine(category: .email, text: "Per my last email, the deadline moved with the scope. Both moved. Neither moved toward me.")
    ]

    static func lines(in category: PlaybookCategory) -> [PlaybookLine] {
        lines.filter { $0.category == category }
    }
}

// MARK: - Composer suggestions

extension PlaybookContent {
    /// Collective-ready refusals — the form the pledge and pact composers take:
    /// guide lines that read naturally when the whole circle holds them together.
    static var collectiveRefusals: [PlaybookLine] {
        lines(in: .meetings) + lines(in: .loggingOff)
    }

    /// Decision-shaped lines — the form the decision composer takes: scope and
    /// deadline rules the circle can confirm together.
    static var decisionShaped: [PlaybookLine] {
        lines(in: .deadlines)
    }

    /// Lines that read as shared rules the team can adopt — the form the
    /// agreements composer takes.
    static var agreementShaped: [PlaybookLine] {
        lines(in: .meetings) + lines(in: .loggingOff)
    }
}

/// A suggestion drawn from the live board: the context, then the line to try.
struct BoardContextSuggestion: Identifiable {
    let id = UUID()
    let context: String
    let line: String
}

/// Live board context, turned into dry suggestions. The board has the facts;
/// the playbook just reads them out.
@MainActor
func boardContextSuggestions(for store: CapacityStore) -> [BoardContextSuggestion] {
    var suggestions: [BoardContextSuggestion] = []

    let overdueCount = store.commitments.filter { commitment in
        commitment.isActiveThisWeek && WeekClock.daysUntil(commitment.dueDate) < 0
    }.count
    if overdueCount > 0 {
        suggestions.append(BoardContextSuggestion(
            context: "Your board has \(overdueCount) overdue item\(overdueCount == 1 ? "" : "s"). Try:",
            line: "I'm at capacity and the board knows it."
        ))
    }

    if store.commitmentDebt > 0.001 {
        suggestions.append(BoardContextSuggestion(
            context: "Commitment Debt stands at \(store.formatHours(store.commitmentDebt))h. Try:",
            line: "That's not a stretch goal; it's arithmetic."
        ))
    }

    let parkedCount = store.deferredPile.count
    if parkedCount > 0 {
        suggestions.append(BoardContextSuggestion(
            context: "\(parkedCount) commitment\(parkedCount == 1 ? " is" : "s are") parked in the deferral pile. Try:",
            line: "We already said not this week. Twice."
        ))
    }

    if suggestions.isEmpty && store.commitmentDebt <= 0.001 {
        suggestions.append(BoardContextSuggestion(
            context: "The week fits within paid hours. Try:",
            line: "It's staying that way."
        ))
    }

    return suggestions
}

// MARK: - Playbook view

struct QuietQuittingPlaybookView: View {
    @ObservedObject var store: CapacityStore
    @ObservedObject private var links = CircleConnectionEngine.shared

    @State private var query = ""
    @State private var copiedLineText: String?
    @State private var sharing: ShareableLine?

    private var suggestions: [BoardContextSuggestion] {
        boardContextSuggestions(for: store)
    }

    private var isSearching: Bool {
        !query.trimmingCharacters(in: .whitespaces).isEmpty
    }

    /// Categories that survive the search — each keeps only its matching lines.
    private var visibleCategories: [(category: PlaybookCategory, lines: [PlaybookLine])] {
        let needle = query.lowercased()
        return PlaybookCategory.allCases.compactMap { category in
            let matched = isSearching
                ? PlaybookContent.lines(in: category).filter {
                    $0.text.lowercased().contains(needle) || category.title.lowercased().contains(needle)
                }
                : PlaybookContent.lines(in: category)
            return matched.isEmpty ? nil : (category, matched)
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    introCard
                    boardContextCard
                    searchField

                    if visibleCategories.isEmpty {
                        emptyState
                    } else {
                        ForEach(visibleCategories, id: \.category) { entry in
                            categoryCard(entry.category, lines: entry.lines)
                        }
                    }

                    closingNote
                }
                .padding(.horizontal)
                .padding(.bottom, 24)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Quiet Quitting Playbook")
            .navigationBarTitleDisplayMode(.inline)
            .sheet(item: $sharing) { item in
                ShareToCircleSheet(store: store, links: links, line: item.text)
                    .presentationDetents([.medium])
            }
        }
    }

    // MARK: Sections

    /// The framing the ticket asks for: support material, never a script.
    private var introCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("For noes the team already endorses", systemImage: "book.closed")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.indigo)
            Text("Ready-made refusals in this team's voice. Support material, not a script: use the lines you already mean. Never unsolicited advice, never a way to shame anyone.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .shadow(color: .black.opacity(0.04), radius: 6, y: 2)
    }

    private var boardContextCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("From your board", systemImage: "square.grid.2x2")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.indigo)

            ForEach(Array(suggestions.enumerated()), id: \.element.id) { index, suggestion in
                VStack(alignment: .leading, spacing: 5) {
                    Text(suggestion.context)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(suggestion.line)
                        .font(.subheadline.weight(.medium))
                        .fixedSize(horizontal: false, vertical: true)
                    lineActions(for: suggestion.line)
                }
                if index != suggestions.count - 1 {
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

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            TextField("Search the playbook", text: $query)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            if isSearching {
                Button {
                    query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Image(systemName: "book.closed")
                .font(.system(size: 30))
                .foregroundStyle(.secondary)
            Text("No lines for that. Improvise; you've been practicing.")
                .font(.subheadline.weight(.semibold))
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 36)
        .padding(.horizontal, 16)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .shadow(color: .black.opacity(0.04), radius: 6, y: 2)
    }

    private var closingNote: some View {
        Text("Nothing here leaves the phone by itself. A line travels only when you copy it or share it into a circle you belong to.")
            .font(.caption2)
            .foregroundStyle(.tertiary)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 8)
    }

    private func categoryCard(_ category: PlaybookCategory, lines: [PlaybookLine]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(category.title, systemImage: category.icon)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.indigo)

            ForEach(Array(lines.enumerated()), id: \.element.id) { index, line in
                VStack(alignment: .leading, spacing: 8) {
                    Text(line.text)
                        .font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                    lineActions(for: line.text)
                }
                if index != lines.count - 1 {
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

    // MARK: Line actions

    /// Copy in one tap, with brief feedback; share into a circle chat.
    private func lineActions(for text: String) -> some View {
        let isCopied = copiedLineText == text
        return HStack(spacing: 8) {
            Button {
                copyLine(text)
            } label: {
                Label(isCopied ? "Copied" : "Copy", systemImage: isCopied ? "checkmark" : "doc.on.doc")
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Color.indigo.opacity(0.12))
                    .foregroundStyle(.indigo)
                    .clipShape(Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isCopied ? "Copied" : "Copy line")

            Button {
                sharing = ShareableLine(text: text)
            } label: {
                Label("Share to circle", systemImage: "bubble.left.and.bubble.right")
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Color.indigo.opacity(0.12))
                    .foregroundStyle(.indigo)
                    .clipShape(Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Share line to a circle chat")

            Spacer()
        }
    }

    private func copyLine(_ text: String) {
        UIPasteboard.general.string = text
        // A copied line is a no in preparation — it lands in the private
        // no ledger, on this device only.
        NoLedgerStore.shared.recordPlaybookCopy(text)
        copiedLineText = text
        Task {
            try? await Task.sleep(nanoseconds: 1_200_000_000)
            if copiedLineText == text { copiedLineText = nil }
        }
    }
}

/// A line on its way into a share sheet — Identifiable so it can drive one.
struct ShareableLine: Identifiable {
    let id = UUID()
    let text: String
}

// MARK: - Share into circle chat

/// Picks a circle and drops the line into its live chat. The attempt is made
/// either way: if nobody is online, the line waits in the feed marked as
/// undelivered — the same semantics as typing it in the chat itself.
struct ShareToCircleSheet: View {
    @ObservedObject var store: CapacityStore
    @ObservedObject var links: CircleConnectionEngine
    let line: String

    @Environment(\.dismiss) private var dismiss
    @State private var sentTo: CircleSpace?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text(line)
                        .font(.subheadline.weight(.medium))
                } header: {
                    Label("The line", systemImage: "text.quote")
                }

                if let sent = sentTo {
                    Section {
                        Label(deliveryNote(for: sent), systemImage: "checkmark.circle")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.indigo)
                    } footer: {
                        Text("Live-only, like everything in the circle. Nothing is stored beyond the session.")
                    }
                }

                Section("Share into") {
                    ForEach(store.circles) { circle in
                        Button {
                            links.sendText(line, circleID: circle.id, senderName: circle.displayName)
                            sentTo = circle
                        } label: {
                            HStack(spacing: 10) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(circle.name)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(.primary)
                                    Text(links.state(for: circle.id).label)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Image(systemName: "arrow.up.circle")
                                    .font(.body)
                                    .foregroundStyle(.indigo)
                            }
                        }
                    }

                    if store.circles.isEmpty {
                        Text("No circles yet. Circle chats live in the Circles tab — start one there and bring the lines back.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle("Share to circle")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private func deliveryNote(for circle: CircleSpace) -> String {
        if links.state(for: circle.id) == .offline {
            return "Sent into \(circle.name). Nobody's online right now, so it shows as undelivered until the circle reconnects."
        }
        return "Sent into \(circle.name)."
    }
}