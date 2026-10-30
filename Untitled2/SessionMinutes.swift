//
//  SessionMinutes.swift
//  Untitled2
//

import SwiftUI

// MARK: - Session minutes snapshot (in-memory only, nothing persisted)

/// A read-only record of what a live circle did while connected. The snapshot
/// is built the moment the member leaves the chat and lives only in memory
/// while the sheet is open — the app writes none of it anywhere.
struct SessionMinutesSnapshot: Identifiable {
    let id = UUID()
    let circleName: String
    /// The display name of the member leaving — the closing census is posed in their voice.
    let senderName: String
    let durationText: String
    let totalActions: Int
    let items: [Item]

    struct Item: Identifiable {
        let id = UUID()
        let iconName: String
        let title: String
        let detail: String
    }

    /// Built from the live feed at the moment of leaving: each pledge with its
    /// signature count, each census with its aggregate, each decision confirmed
    /// together, each pact with its check-in count. Aggregate counts only —
    /// the minutes never name anyone.
    static func build(circle: CircleSpace, links: CircleConnectionEngine, circleID: UUID, liveSince: Date) -> SessionMinutesSnapshot {
        let minutes = max(1, Int(Date().timeIntervalSince(liveSince) / 60))
        let durationText = minutes < 60
            ? "Connected for \(minutes) min."
            : String(format: "Connected for %.1f h.", Double(minutes) / 60)

        var items: [Item] = []
        for message in links.feed(for: circleID) {
            switch message.kind {
            case .pledge where !message.confirms.isEmpty:
                let online = links.pledgeOnlineCount(circleID: circleID)
                let detail = online > 0
                    ? "Signed by \(message.confirms.count) of \(online)."
                    : "Signed by \(message.confirms.count)."
                items.append(.init(iconName: "hand.raised.fill", title: message.text, detail: detail))
            case .census where !message.votes.isEmpty:
                let online = links.onlineCount(circleID: circleID)
                let detail = online > 0
                    ? "\(message.votes.count) of \(online). The math is the message."
                    : "\(message.votes.count) answered. The math is the message."
                items.append(.init(iconName: "checkmark.square", title: message.text, detail: detail))
            case .decision where !message.confirms.isEmpty:
                let everyone = links.decisionFullyConfirmed(messageID: message.id, circleID: circleID)
                let detail = everyone ? "Everyone online agreed." : "Confirmed by \(message.confirms.count)."
                items.append(.init(iconName: "checkmark.seal.fill", title: message.text, detail: detail))
            case .pact where !message.pactCheckins.isEmpty:
                items.append(.init(
                    iconName: "calendar.badge.exclamationmark",
                    title: message.text,
                    detail: "\(message.pactCheckins.count) holding the line today. The line holds back."
                ))
            default:
                break
            }
        }

        return SessionMinutesSnapshot(
            circleName: circle.name,
            senderName: circle.displayName,
            durationText: durationText,
            totalActions: links.solidarityActions(circleID: circleID),
            items: items
        )
    }

    /// The dry closing line, drawn once from the session's output.
    var closingLine: String {
        guard totalActions > 0 else {
            return "Nothing collective happened. The circle mostly agreed to agree."
        }
        let lines = [
            "Minutes adjourned. No action items, by design.",
            "Logged, then immediately forgotten. As intended.",
            "A productive session by the only metric that matters: less work.",
            "The circle did what committees can't: declined politely."
        ]
        return lines[totalActions % lines.count]
    }

    /// The whole summary as clean text for the team's own notes. `closingCensusLine`
    /// folds the live closing-census tally into the headline before copying.
    func plainText(closingCensusLine: String? = nil) -> String {
        var lines = [
            "Session Minutes — \(circleName)",
            durationText,
            ""
        ]
        if let closingCensusLine {
            lines.append("Closing census: \(closingCensusLine)")
        }
        lines.append("Collective actions: \(totalActions). Management has no metric for this.")
        lines.append("")
        if items.isEmpty {
            lines.append("Nothing collective happened. The circle mostly agreed to agree.")
        } else {
            for item in items {
                lines.append("• \(item.title) — \(item.detail)")
            }
        }
        lines.append("")
        lines.append(closingLine)
        lines.append("")
        lines.append("The minutes stay on this phone. Nobody else ever gets them.")
        return lines.joined(separator: "\n")
    }
}

// MARK: - The read-only sheet

/// Session Minutes: a tidy report of what the circle did while connected.
/// Read-only, in-memory only — one tap copies the whole summary as clean text.
struct SessionMinutesSheet: View {
    let snapshot: SessionMinutesSnapshot
    @ObservedObject var links: CircleConnectionEngine
    let circleID: UUID
    var onDone: () -> Void

    @State private var copied = false
    @Environment(\.dismiss) private var dismiss

    private var isSessionLive: Bool {
        let state = links.state(for: circleID)
        return state == .direct || state == .relayed
    }

    private var hasSentClosingCensus: Bool {
        links.closingCensus(circleID: circleID) != nil
    }

    /// The live tally of the session's closing census, if one was posed.
    /// Aggregates only — never who answered what.
    private var closingCensusLine: String? {
        guard let census = links.closingCensus(circleID: circleID) else { return nil }
        if census.votes.isEmpty {
            return "The vote is open. Adjournment is also an answer."
        }
        let returning = census.votes.values.filter { $0 == "Yes" }.count
        let online = links.onlineCount(circleID: circleID)
        if online > 0 {
            return "\(returning) of \(online) plan to return. The circle, adjourned."
        }
        return returning == 1
            ? "1 person plans to return. The circle, adjourned."
            : "\(returning) people plan to return. The circle, adjourned."
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    headerCard
                    closingCensusCard
                    itemsCard
                    Text("The minutes stay on this phone. Copy them if the team wants them. Nobody else ever gets them.")
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    Button {
                        UIPasteboard.general.string = snapshot.plainText(closingCensusLine: closingCensusLine)
                        copied = true
                    } label: {
                        Label(copied ? "Copied." : "Copy minutes", systemImage: copied ? "checkmark" : "doc.on.doc")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(Color.indigo)
                            .foregroundStyle(.white)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                    .buttonStyle(.plain)

                    Button {
                        dismiss()
                        onDone()
                    } label: {
                        Text("Done")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(Color(.systemGray5))
                            .foregroundStyle(.primary)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                    .buttonStyle(.plain)
                }
                .padding(16)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Session Minutes")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    /// The closing census: one tap poses the week's last question to everyone
    /// still connected, and the tally answers live — aggregates only, nothing
    /// persisted. It vanishes with the session like everything else here.
    @ViewBuilder
    private var closingCensusCard: some View {
        if hasSentClosingCensus || isSessionLive {
            VStack(alignment: .leading, spacing: 10) {
                if let line = closingCensusLine {
                    Label(line, systemImage: "checkmark.square")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.indigo)
                } else {
                    Button {
                        links.sendClosingCensus(circleID: circleID, senderName: snapshot.senderName)
                    } label: {
                        Label("Same time next week? Ask the circle.", systemImage: "checkmark.square")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(Color.indigo.opacity(0.12))
                            .foregroundStyle(Color.indigo)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Ask the circle: Same time next week?")
                    .accessibilityHint("Poses a one-tap census to every connected member.")

                    Text("One tap poses it to everyone still connected. Answers are counts only — nobody sees who answered what. Nothing is kept after tonight.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(.secondarySystemGroupedBackground))
            .clipShape(RoundedRectangle(cornerRadius: 16))
        }
    }

    private var headerCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(snapshot.circleName)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            Text(snapshot.durationText)
                .font(.subheadline)
            Label(
                "Collective actions: \(snapshot.totalActions). Management has no metric for this.",
                systemImage: "hand.raised.fill"
            )
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.indigo)
            if let line = closingCensusLine {
                Label(line, systemImage: "checkmark.square")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.indigo)
            }
            Text(snapshot.closingLine)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    @ViewBuilder
    private var itemsCard: some View {
        if snapshot.items.isEmpty {
            VStack(spacing: 8) {
                Image(systemName: "bubble.left.and.text.bubble.right")
                    .font(.system(size: 28))
                    .foregroundStyle(.secondary)
                Text("Nothing collective happened. The circle mostly agreed to agree.")
                    .font(.subheadline.weight(.semibold))
                    .multilineTextAlignment(.center)
            }
            .padding(20)
            .frame(maxWidth: .infinity)
            .background(Color(.secondarySystemGroupedBackground))
            .clipShape(RoundedRectangle(cornerRadius: 16))
        } else {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(snapshot.items) { item in
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: item.iconName)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.indigo)
                            .frame(width: 22)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.title)
                                .font(.subheadline.weight(.semibold))
                            Text(item.detail)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 10)
                    if item.id != snapshot.items.last?.id {
                        Divider()
                    }
                }
            }
            .padding(.horizontal, 14)
            .background(Color(.secondarySystemGroupedBackground))
            .clipShape(RoundedRectangle(cornerRadius: 16))
        }
    }
}
