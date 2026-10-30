//
//  CircleChat.swift
//  Untitled2
//

import SwiftUI

/// The circle's live room: short messages, a one-question poll with
/// tap-to-vote, solidarity pledges, an anonymous one-question census, shared
/// refusal pacts with a clock, and team decision cards confirmed together.
/// Everything here is live-only — messages are delivered to connected members
/// and kept in memory until the circle is done. There is no file sharing, no
/// archive, and nothing stored server-side.
struct CircleChatView: View {
    @ObservedObject var store: CapacityStore
    @ObservedObject var links: CircleConnectionEngine
    let circle: CircleSpace
    @Environment(\.dismiss) private var dismiss

    @State private var draft = ""
    @State private var showPollComposer = false
    @State private var showDecisionComposer = false
    @State private var showPledgeComposer = false
    @State private var showCensusComposer = false
    @State private var showPactComposer = false
    @State private var pendingAttach: CircleConnectionEngine.CircleLiveMessage?
    @State private var pendingPactAttach: CircleConnectionEngine.CircleLiveMessage?
    @State private var minutes: SessionMinutesSnapshot?
    @State private var sawLiveSession = false
    @State private var liveSince: Date?

    private var circleID: UUID { circle.id }
    private var messages: [CircleConnectionEngine.CircleLiveMessage] {
        links.feed(for: circleID)
    }
    private var state: CircleLinkState { links.state(for: circleID) }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                stateBanner

                if messages.isEmpty {
                    emptyFeed
                } else {
                    feed
                }

                composer
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle(circle.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Done") { finishSession() }
                }
            }
            .onAppear {
                // The circle may already be live when the chat opens.
                if isLive && !sawLiveSession {
                    sawLiveSession = true
                    liveSince = Date()
                }
            }
            .onChange(of: state) { _, _ in
                if isLive && !sawLiveSession {
                    sawLiveSession = true
                    liveSince = Date()
                }
            }
        }
        .sheet(isPresented: $showPollComposer) {
            PollComposer { question, options in
                links.sendPoll(question: question, options: options, circleID: circleID, senderName: circle.displayName)
            }
            .presentationDetents([.medium])
        }
        .sheet(isPresented: $showDecisionComposer) {
            DecisionComposer { text in
                links.sendDecision(text, circleID: circleID, senderName: circle.displayName)
            }
            .presentationDetents([.medium])
        }
        .sheet(isPresented: $showPledgeComposer) {
            PledgeComposer { text in
                links.sendPledge(text, circleID: circleID, senderName: circle.displayName)
            }
            .presentationDetents([.medium])
        }
        .sheet(isPresented: $showCensusComposer) {
            CensusComposer { question in
                links.sendCensus(question: question, circleID: circleID, senderName: circle.displayName)
            }
            .presentationDetents([.medium])
        }
        .sheet(isPresented: $showPactComposer) {
            PactComposer { text, weekday in
                links.sendPact(text, weekday: weekday, circleID: circleID, senderName: circle.displayName)
            }
            .presentationDetents([.medium])
        }
        .sheet(item: $pendingAttach) { message in
            PledgeAttachSheet(store: store, links: links, circleID: circleID, message: message)
                .presentationDetents([.medium])
        }
        .sheet(item: $pendingPactAttach) { message in
            PactAttachSheet(store: store, links: links, circleID: circleID, message: message)
                .presentationDetents([.medium])
        }
        .sheet(item: $minutes) { snapshot in
            SessionMinutesSheet(snapshot: snapshot, links: links, circleID: circleID) {
                // The minutes were read; now the circle is left for good.
                dismiss()
            }
        }
    }

    /// Leaving a circle that was live offers its Session Minutes — a read-only
    /// record of collective action while connected. Nothing is persisted: the
    /// snapshot is built in memory at this instant and dies with the sheet.
    private func finishSession() {
        if sawLiveSession {
            minutes = SessionMinutesSnapshot.build(
                circle: circle,
                links: links,
                circleID: circleID,
                liveSince: liveSince ?? Date()
            )
        } else {
            dismiss()
        }
    }

    // MARK: Sections

    private var stateBanner: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(state == .direct ? Color.green : (state == .relayed ? Color.orange : Color.secondary))
                .frame(width: 8, height: 8)
            Text(state.label)
                .font(.caption.weight(.semibold))
            Spacer()
            solidarityMeter
            if !messages.isEmpty {
                Text("\(messages.count) live")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(Color(.secondarySystemGroupedBackground))
    }

    /// The circle-wide solidarity index: collective action only — pledges signed,
    /// censuses answered, decisions confirmed together, commitments declined under
    /// a pledge badge. Nobody is named; the circle level is the only level it has.
    private var solidarityMeter: some View {
        HStack(spacing: 5) {
            Image(systemName: "hand.raised.fill")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(isLive ? Color.indigo : Color.secondary)
            Text(solidarityLine)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(isLive ? Color.indigo : Color.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .accessibilityLabel(solidarityLine)
    }

    private var isLive: Bool {
        state == .direct || state == .relayed
    }

    /// While members are connected the header shows collective progress; when the
    /// circle is empty of people it declines to report, politely.
    private var solidarityLine: String {
        guard isLive else { return "Solidarity: pending. Some organizing requires people." }
        let percent = min(99, links.solidarityActions(circleID: circleID) * 9)
        return "Solidarity: \(percent)%. Rising."
    }

    private var emptyFeed: some View {
        ScrollView {
            VStack(spacing: 14) {
                emptyState
                pledgeInvite
            }
            .padding(.vertical, 10)
        }
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Image(systemName: "bubble.left.and.bubble.right")
                .font(.system(size: 34))
                .foregroundStyle(.secondary)
            Text("High-priority alignment session. No calendar invite required.")
                .font(.subheadline.weight(.semibold))
                .multilineTextAlignment(.center)
            Text("Messages appear only while the circle is live. Nothing is kept — no archive, no history, no file sharing.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(24)
        .frame(maxWidth: .infinity)
    }

    /// The dry invitation that stands in until the circle signs something together.
    private var pledgeInvite: some View {
        VStack(spacing: 10) {
            Image(systemName: "hand.raised")
                .font(.system(size: 28))
                .foregroundStyle(.indigo)
            Text("No pledges. Very individual-contributor of us.")
                .font(.subheadline.weight(.semibold))
                .multilineTextAlignment(.center)
            Button {
                showPledgeComposer = true
            } label: {
                Text("Propose one")
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .background(Color.indigo)
                    .foregroundStyle(.white)
                    .clipShape(Capsule())
            }
            .buttonStyle(.plain)
            Text("A pledge is a refusal the whole circle signs. Live only — it vanishes with the session.")
                .font(.caption2)
                .foregroundStyle(.tertiary)
                .multilineTextAlignment(.center)
        }
        .padding(20)
        .frame(maxWidth: .infinity)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .padding(.horizontal, 16)
    }

    private var feed: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 10) {
                    ForEach(messages) { message in
                        MessageBubble(
                            message: message,
                            mine: links.selfPeerID(for: circleID) == message.senderPeerID,
                            fullyConfirmed: links.decisionFullyConfirmed(messageID: message.id, circleID: circleID)
                        ) {
                            switch message.kind {
                            case .poll:
                                PollOptions(
                                    message: message,
                                    myVote: links.selfPeerID(for: circleID).flatMap { message.votes[$0] }
                                ) { choice in
                                    links.vote(messageID: message.id, choice: choice, circleID: circleID)
                                }
                            case .decision:
                                decisionControls(message)
                            case .pledge:
                                pledgeControls(message)
                            case .census:
                                CensusOptionsView(
                                    message: message,
                                    myAnswer: links.selfPeerID(for: circleID).flatMap { message.votes[$0] },
                                    online: links.onlineCount(circleID: circleID)
                                ) { choice in
                                    links.vote(messageID: message.id, choice: choice, circleID: circleID)
                                }
                            case .pact:
                                PactControlsView(
                                    message: message,
                                    links: links,
                                    circleID: circleID,
                                    circleName: circle.name,
                                    isLive: isLive,
                                    onCheckin: {
                                        links.togglePactCheckin(messageID: message.id, circleID: circleID)
                                    },
                                    onAttach: { pendingPactAttach = message }
                                )
                            case .text:
                                EmptyView()
                            }
                        }
                        .id(message.id)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            .onChange(of: messages.count) { _, _ in
                if let last = messages.last {
                    withAnimation(.easeOut(duration: 0.2)) {
                        proxy.scrollTo(last.id, anchor: .bottom)
                    }
                }
            }
            .onAppear {
                if let last = messages.last {
                    proxy.scrollTo(last.id, anchor: .bottom)
                }
            }
        }
    }

    private func decisionControls(_ message: CircleConnectionEngine.CircleLiveMessage) -> some View {
        let me = links.selfPeerID(for: circleID)
        let confirmed = me.map { message.confirms.contains($0) } ?? false
        return Group {
            if confirmed || links.decisionFullyConfirmed(messageID: message.id, circleID: circleID) {
                Label(
                    links.decisionFullyConfirmed(messageID: message.id, circleID: circleID)
                        ? "Everyone online agreed" : "Confirmed",
                    systemImage: "checkmark.seal.fill"
                )
                .font(.caption.weight(.semibold))
                .foregroundStyle(.green)
            } else {
                Button {
                    links.confirmDecision(messageID: message.id, circleID: circleID)
                } label: {
                    Text("Confirm")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Color.indigo)
                        .foregroundStyle(.white)
                        .clipShape(Capsule())
                }
            }
        }
    }

    /// The pledge card's controls: the live signature count, the same-tap
    /// sign/unsign button, and — once a majority has signed — the attach action.
    @ViewBuilder
    private func pledgeControls(_ message: CircleConnectionEngine.CircleLiveMessage) -> some View {
        let me = links.selfPeerID(for: circleID)
        let signed = me.map { message.confirms.contains($0) } ?? false
        let count = message.confirms.count
        let online = links.pledgeOnlineCount(circleID: circleID)

        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "hand.raised.fill")
                    .font(.caption.weight(.semibold))
                Text("Signed by \(count) of \(online).")
                    .font(.caption.weight(.semibold))
            }
            .foregroundStyle(count > 0 ? Color.indigo : Color.secondary)

            Text("Quorum: everyone who showed up.")
                .font(.caption2)
                .foregroundStyle(.secondary)

            if me == nil {
                Label("Connect the circle to sign.", systemImage: "wifi.slash")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            } else {
                HStack(spacing: 8) {
                    Button {
                        links.togglePledgeSignature(messageID: message.id, circleID: circleID)
                    } label: {
                        Text(signed ? "Unsign" : "Sign")
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(signed ? Color(.systemGray5) : Color.indigo)
                            .foregroundStyle(signed ? Color.primary : Color.white)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(signed ? "Unsign this pledge" : "Sign this pledge")

                    if links.pledgeHasMajority(messageID: message.id, circleID: circleID) {
                        Button {
                            pendingAttach = message
                        } label: {
                            Label("Attach to board", systemImage: "paperclip")
                                .font(.caption.weight(.semibold))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(Color.indigo.opacity(0.12))
                                .foregroundStyle(Color.indigo)
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private var composer: some View {
        HStack(spacing: 10) {
            Menu {
                Button {
                    showPledgeComposer = true
                } label: {
                    Label("Propose a solidarity pledge", systemImage: "hand.raised")
                }
                Button {
                    showCensusComposer = true
                } label: {
                    Label("Run a solidarity census", systemImage: "checkmark.square")
                }
                Button {
                    showPactComposer = true
                } label: {
                    Label("Schedule a shared refusal", systemImage: "calendar.badge.exclamationmark")
                }
                Button {
                    showPollComposer = true
                } label: {
                    Label("Raise a poll", systemImage: "chart.bar")
                }
                Button {
                    showDecisionComposer = true
                } label: {
                    Label("Raise a team decision", systemImage: "checkmark.seal")
                }
            } label: {
                Image(systemName: "plus.circle")
                    .font(.title3)
                    .foregroundStyle(.indigo)
            }

            TextField("Message the circle…", text: $draft)
                .textFieldStyle(.roundedBorder)
                .submitLabel(.send)
                .onSubmit(sendDraft)

            Button(action: sendDraft) {
                Image(systemName: "arrow.up.circle.fill")
                    .font(.title2)
                    .foregroundStyle(draft.trimmingCharacters(in: .whitespaces).isEmpty ? Color.secondary : Color.indigo)
            }
            .disabled(draft.trimmingCharacters(in: .whitespaces).isEmpty)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(Color(.secondarySystemGroupedBackground))
    }

    private func sendDraft() {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        // The attempt is made either way: if nobody is online, the message
        // appears in the feed marked as not delivered — nothing is stored.
        links.sendText(text, circleID: circleID, senderName: circle.displayName)
        draft = ""
    }
}

// MARK: - Message bubble

private struct MessageBubble<Controls: View>: View {
    let message: CircleConnectionEngine.CircleLiveMessage
    let mine: Bool
    let fullyConfirmed: Bool
    @ViewBuilder var controls: Controls

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(mine ? "You" : message.senderName)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Text(message.sentAt, style: .time)
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }

            if message.kind == .text {
                Text(message.text)
                    .font(.subheadline)
            } else {
                header
                Text(message.text)
                    .font(.subheadline.weight(.semibold))
                controls
            }

            if case .undelivered = message.delivery {
                Label("Not delivered. Nobody from the circle is online.", systemImage: "wifi.slash")
                    .font(.caption2)
                    .foregroundStyle(.orange)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(bubbleBackground)
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }

    private var header: some View {
        Label(headerTitle, systemImage: headerIcon)
            .font(.caption2.weight(.semibold))
            .foregroundStyle(.indigo)
    }

    private var headerTitle: String {
        switch message.kind {
        case .poll: return "Poll"
        case .decision: return "Team decision"
        case .pledge: return "Solidarity pledge"
        case .census: return "Solidarity census"
        case .pact: return "Shared refusal"
        case .text: return ""
        }
    }

    private var headerIcon: String {
        switch message.kind {
        case .poll: return "chart.bar"
        case .decision: return "checkmark.seal"
        case .pledge: return "hand.raised.fill"
        case .census: return "checkmark.square"
        case .pact: return "calendar.badge.exclamationmark"
        case .text: return ""
        }
    }

    private var bubbleBackground: Color {
        if message.kind == .decision || message.kind == .pledge || message.kind == .census || message.kind == .pact { return Color.indigo.opacity(0.08) }
        if message.kind == .poll { return Color(.tertiarySystemGroupedBackground) }
        return mine ? Color.indigo.opacity(0.12) : Color(.tertiarySystemGroupedBackground)
    }
}

// MARK: - Poll options

private struct PollOptions: View {
    let message: CircleConnectionEngine.CircleLiveMessage
    let myVote: String?
    let onVote: (String) -> Void

    var body: some View {
        VStack(spacing: 6) {
            ForEach(message.options, id: \.self) { option in
                Button {
                    onVote(option)
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: myVote == option ? "largecircle.fill.circle" : "circle")
                            .font(.footnote)
                            .foregroundStyle(myVote == option ? Color.indigo : Color.secondary)
                        Text(option)
                            .font(.footnote)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Text("\(votes(for: option))")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(myVote == option ? Color.indigo.opacity(0.1) : Color(.systemBackground))
                    .clipShape(RoundedRectangle(cornerRadius: 9))
                }
                .buttonStyle(.plain)
            }
            if message.votes.isEmpty {
                Text("Tap an option to vote. Votes are live and fade with the circle.")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
        }
    }

    private func votes(for option: String) -> Int {
        message.votes.values.filter { $0 == option }.count
    }
}

// MARK: - Poll composer

private struct PollComposer: View {
    var onRaise: (String, [String]) -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var question = ""
    @State private var options: [String] = ["", ""]

    var body: some View {
        NavigationStack {
            Form {
                Section("One question") {
                    TextField("The question, in one line", text: $question)
                }
                Section("Options") {
                    ForEach($options.indices, id: \.self) { index in
                        TextField("Option \(index + 1)", text: $options[index])
                    }
                    if options.count < 4 {
                        Button("Add option") { options.append("") }
                    }
                }
            }
            .navigationTitle("Raise a poll")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Raise") {
                        onRaise(question, options)
                        dismiss()
                    }
                    .disabled(!isValid)
                }
            }
        }
    }

    private var isValid: Bool {
        !question.trimmingCharacters(in: .whitespaces).isEmpty
            && options.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }.count >= 2
    }
}

// MARK: - Decision composer

private struct DecisionComposer: View {
    var onRaise: (String) -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var text = ""

    private let suggestions = [
        "Defer this task",
        "No new work without removing something"
    ]

    var body: some View {
        NavigationStack {
            Form {
                Section("The decision") {
                    TextField("What the circle confirms together", text: $text)
                }
                Section("Starters") {
                    ForEach(suggestions, id: \.self) { suggestion in
                        Button(suggestion) { text = suggestion }
                    }
                }
                PlaybookSection(lines: PlaybookContent.decisionShaped) { text = $0 }
                Section {
                    Text("Every member online gets a confirm button. Nothing is recorded outside the circle.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Raise a team decision")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Raise") {
                        onRaise(text)
                        dismiss()
                    }
                    .disabled(text.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }
}

// MARK: - Pledge composer

private struct PledgeComposer: View {
    var onPropose: (String) -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var text = ""

    private let starters = [
        "Nobody takes the weekend release. No exceptions.",
        "No new commitments until the overdue three are done.",
        "After 6 p.m., replies wait until morning."
    ]

    var body: some View {
        NavigationStack {
            Form {
                Section("The refusal") {
                    TextField("What nobody takes on — together", text: $text, axis: .vertical)
                        .lineLimit(2...4)
                }
                Section("Starters") {
                    ForEach(starters, id: \.self) { starter in
                        Button(starter) { text = starter }
                    }
                }
                PlaybookSection(lines: PlaybookContent.collectiveRefusals) { text = $0 }
                Section {
                    Text("Every member online signs with one tap. The pledge lives only while the circle does — nothing is recorded outside it.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Propose a pledge")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Propose") {
                        onPropose(text)
                        dismiss()
                    }
                    .disabled(text.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }
}

// MARK: - Pledge attachment (majority-signed pledges only)

private struct PledgeAttachSheet: View {
    @ObservedObject var store: CapacityStore
    let links: CircleConnectionEngine
    let circleID: UUID
    let message: CircleConnectionEngine.CircleLiveMessage
    @Environment(\.dismiss) private var dismiss

    private var boardCommitments: [Commitment] {
        store.commitments.filter { $0.isActiveThisWeek }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text(message.text)
                        .font(.subheadline.weight(.semibold))
                } header: {
                    Label("The pledge", systemImage: "hand.raised")
                } footer: {
                    Text("On the board, the badge reads: Declined under circle pledge. Signed by \(message.confirms.count) \(message.confirms.count == 1 ? "person" : "people").")
                }
                Section("Pick the commitment it stiffens") {
                    ForEach(boardCommitments) { commitment in
                        Button {
                            store.attachPledgeBadge(
                                PledgeBadge(text: message.text, signedCount: message.confirms.count),
                                to: commitment.id
                            )
                            // A stiffened no is collective action: the index counts it.
                            links.notePledgeBadgeAttached(circleID: circleID)
                            dismiss()
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(commitment.title)
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(.primary)
                                Text("\(store.formatHours(commitment.estimatedHours))h · \(commitment.project)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    if boardCommitments.isEmpty {
                        Text("Nothing on the board to stiffen. The week is already lighter.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle("Attach to board")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
    }
}

// MARK: - Pact attachment (quorum-held pact days only)

/// The pact's version of the pledge badge: pick the commitment today's
/// 'Held the line' stiffens. The pact lives only in the session; the note
/// rides the board like the pledge badge does.
private struct PactAttachSheet: View {
    @ObservedObject var store: CapacityStore
    let links: CircleConnectionEngine
    let circleID: UUID
    let message: CircleConnectionEngine.CircleLiveMessage
    @Environment(\.dismiss) private var dismiss

    private var heldCount: Int {
        message.pactCheckins.values.filter { Calendar.current.isDateInToday($0) }.count
    }

    private var weekday: Int { message.weekday ?? 1 }

    private var weekdayName: String {
        Calendar.current.weekdaySymbols[(weekday - 1) % 7]
    }

    private var boardCommitments: [Commitment] {
        store.commitments.filter { $0.isActiveThisWeek }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text(message.text)
                        .font(.subheadline.weight(.semibold))
                } header: {
                    Label("The pact", systemImage: "calendar.badge.exclamationmark")
                } footer: {
                    Text("On the board, the note reads: Declined \(weekdayName) under a pact held by \(heldCount) \(heldCount == 1 ? "person" : "people").")
                }
                Section("Pick the commitment it stiffens") {
                    ForEach(boardCommitments) { commitment in
                        Button {
                            store.attachPactBadge(
                                PactBadge(text: message.text, heldCount: heldCount, weekday: weekday),
                                to: commitment.id
                            )
                            dismiss()
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(commitment.title)
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(.primary)
                                Text("\(store.formatHours(commitment.estimatedHours))h · \(commitment.project)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    if boardCommitments.isEmpty {
                        Text("Nothing on the board to stiffen. The week is already lighter.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle("Attach to board")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
    }
}

// MARK: - Solidarity census card (aggregate counts only, never who answered)

private struct CensusOptionsView: View {
    let message: CircleConnectionEngine.CircleLiveMessage
    let myAnswer: String?
    let online: Int
    let onAnswer: (String) -> Void

    private var respondents: Int { message.votes.count }

    var body: some View {
        VStack(spacing: 6) {
            ForEach(message.options, id: \.self) { option in
                Button {
                    onAnswer(option)
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: myAnswer == option ? "largecircle.fill.circle" : "circle")
                            .font(.footnote)
                            .foregroundStyle(myAnswer == option ? Color.indigo : Color.secondary)
                        Text(option)
                            .font(.footnote)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Text("\(count(for: option))")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(myAnswer == option ? Color.indigo.opacity(0.1) : Color(.systemBackground))
                    .clipShape(RoundedRectangle(cornerRadius: 9))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Answer \(option)")
            }

            if respondents == 0 {
                Text("The census is open. Answering is anonymous. Skipping is also an answer.")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            } else {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.square")
                        .font(.caption2.weight(.semibold))
                    Text("\(respondents) of \(online). The math is the message.")
                        .font(.caption.weight(.semibold))
                }
                .foregroundStyle(.indigo)
            }

            Text("Counts only — nobody sees who answered what.")
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
    }

    private func count(for option: String) -> Int {
        message.votes.values.filter { $0 == option }.count
    }
}

// MARK: - Census composer

private struct CensusComposer: View {
    var onStart: (String) -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var question = ""

    private let starters = [
        "Did you work unpaid hours this week?",
        "Did you take your full lunch break this week?",
        "Did you log off on time every day this week?"
    ]

    var body: some View {
        NavigationStack {
            Form {
                Section("The question") {
                    TextField("One question, answered Yes or No", text: $question)
                }
                Section("Starters") {
                    ForEach(starters, id: \.self) { starter in
                        Button(starter) { question = starter }
                    }
                }
                Section {
                    Text("Members answer with one tap. Only aggregate counts are ever shown — never who answered what. The census lives only while the circle does.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Run a census")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Run") {
                        onStart(question)
                        dismiss()
                    }
                    .disabled(question.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }
}

// MARK: - Shared refusal pact card (aggregate counts only, a clock attached)

/// The pact card: the refusal, its weekday, a live countdown while the circle
/// is connected, a one-tap "I'm holding it today" check-in with an aggregate
/// count only — and, when a pact day passes with nobody holding the line, the
/// circle says so once. Nothing is named and nothing is persisted.
private struct PactControlsView: View {
    let message: CircleConnectionEngine.CircleLiveMessage
    @ObservedObject var links: CircleConnectionEngine
    let circleID: UUID
    let circleName: String
    let isLive: Bool
    let onCheckin: () -> Void
    let onAttach: () -> Void

    @State private var now = Date()
    @State private var saidInSpirit = false

    private let clock = Timer.publish(every: 30, on: .main, in: .common).autoconnect()

    private var weekday: Int? { message.weekday }
    private var weekdayName: String? {
        guard let weekday else { return nil }
        return Calendar.current.weekdaySymbols[(weekday - 1) % 7]
    }
    private var isPactDay: Bool {
        guard let weekday else { return false }
        return Calendar.current.isDateInToday(now) && Calendar.current.component(.weekday, from: now) == weekday
    }
    private var myCheckin: Bool {
        guard let me = links.selfPeerID(for: circleID) else { return false }
        guard let held = message.pactCheckins[me] else { return false }
        return Calendar.current.isDateInToday(held)
    }
    private var todaysCheckins: Int {
        message.pactCheckins.values.filter { Calendar.current.isDateInToday($0) }.count
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let weekdayName {
                Label("Every \(weekdayName)", systemImage: "calendar")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }

            if isLive, let weekday, !isPactDay, let next = links.nextPactOccurrence(weekday: weekday, now: now) {
                Label {
                    Text("Next: ") + Text(next, format: .dateTime.weekday().month().day().hour().minute())
                } icon: {
                    Image(systemName: "calendar.badge.clock")
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(.indigo)
            }

            if isLive && isPactDay {
                if let me = links.selfPeerID(for: circleID) {
                    Button {
                        onCheckin()
                    } label: {
                        Text(myCheckin ? "Holding the line" : "I'm holding it today")
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(myCheckin ? Color.indigo : Color(.systemGray5))
                            .foregroundStyle(myCheckin ? Color.white : Color.primary)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(myCheckin ? "You are holding the line today" : "Check in: I'm holding it today")
                } else {
                    Label("Connect the circle to hold the line.", systemImage: "wifi.slash")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                HStack(spacing: 6) {
                    Image(systemName: "hand.raised.fill")
                        .font(.caption2.weight(.semibold))
                    Text(todaysCheckins > 0
                         ? "\(todaysCheckins) holding the line today. The line holds back."
                         : "Nobody's holding the line yet today.")
                        .font(.caption.weight(.semibold))
                }
                .foregroundStyle(todaysCheckins > 0 ? Color.indigo : Color.secondary)

                // A held day with quorum stiffens the board: the note rides
                // the same badge flow as the pledge.
                if links.pactQuorumReached(messageID: message.id, circleID: circleID) {
                    Button {
                        onAttach()
                    } label: {
                        Label("Attach to board", systemImage: "paperclip")
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(Color.indigo.opacity(0.12))
                            .foregroundStyle(Color.indigo)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Attach held pact to board")
                    .accessibilityHint("Stamps a 'Held the line' note on a matching commitment.")
                }
            } else if !isLive {
                Text("The countdown runs while the circle is connected.")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }

            if saidInSpirit {
                Label("The pact held. In spirit.", systemImage: "moon.zzz")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }

            if let weekday {
                PactReminderRow(
                    circleID: circleID,
                    circleName: circleName,
                    pactText: message.text,
                    weekday: weekday
                )
            }

            Text("Hands only — the pact counts check-ins, never names.")
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
        .onAppear { observe() }
        .onReceive(clock) { date in
            now = date
            observe()
        }
    }

    /// When a pact day passes with zero check-ins, the circle says so — once.
    private func observe() {
        guard let weekday else { return }
        links.observePact(
            messageID: message.id,
            weekday: weekday,
            createdAt: message.sentAt,
            checkins: message.pactCheckins
        )
        if links.pactHeldInSpirit(messageID: message.id) {
            saidInSpirit = true
        }
    }
}

// MARK: - Pact-day reminder toggle (one toggle, per pact, on this phone only)

/// The polite morning-of knock: off by default, one toggle per pact. Local
/// notifications only — nothing synced, nothing leaves the device. Silencing
/// is the same toggle.
private struct PactReminderRow: View {
    @ObservedObject private var scheduler = PactReminderScheduler.shared
    let circleID: UUID
    let circleName: String
    let pactText: String
    let weekday: Int

    private var binding: Binding<Bool> {
        Binding(
            get: { scheduler.isOn(circleID: circleID, weekday: weekday, pactText: pactText) },
            set: { newValue in
                Task { @MainActor in
                    _ = await scheduler.setEnabled(
                        newValue,
                        circleID: circleID,
                        circleName: circleName,
                        pactText: pactText,
                        weekday: weekday
                    )
                }
            }
        )
    }

    var body: some View {
        Toggle(isOn: binding) {
            VStack(alignment: .leading, spacing: 2) {
                Label("Pact-day reminder", systemImage: "bell")
                    .font(.caption.weight(.semibold))
                Text("Mornings on \(name)s at 8:30, on this phone only. Tapping the knock opens this circle's chat.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .tint(.indigo)
        .accessibilityLabel("Pact-day reminder")
        .accessibilityHint("Mornings on \(name)s at 8:30, local only.")
    }

    private var name: String {
        Calendar.current.weekdaySymbols[(weekday - 1) % 7]
    }
}

// MARK: - Pact composer

private struct PactComposer: View {
    var onSchedule: (String, Int) -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var text = ""
    @State private var weekday = 4 // Wednesday

    private let starters: [(String, Int)] = [
        ("No meetings Wednesday.", 4),
        ("Log off at 5 on Fridays.", 6),
        ("No Slack after 6 on Thursdays.", 5)
    ]

    var body: some View {
        NavigationStack {
            Form {
                Section("The refusal") {
                    TextField("What the circle refuses, every week", text: $text, axis: .vertical)
                        .lineLimit(1...3)
                }
                Section("Every") {
                    Picker("Day of the week", selection: $weekday) {
                        ForEach(1..<8, id: \.self) { day in
                            Text(Calendar.current.weekdaySymbols[day - 1]).tag(day)
                        }
                    }
                    .pickerStyle(.menu)
                }
                Section("Starters") {
                    ForEach(starters, id: \.0) { starter, day in
                        Button(starter) {
                            text = starter
                            weekday = day
                        }
                    }
                }
                PlaybookSection(lines: PlaybookContent.collectiveRefusals) { text = $0 }
                Section {
                    Text("Live-only, like the chat: the pact lives while the circle does. The circle counts check-ins, never names. If a pact day passes with nobody holding the line, the circle says so — once, dryly.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Schedule a pact")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Schedule") {
                        onSchedule(text, weekday)
                        dismiss()
                    }
                    .disabled(text.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }
}

// MARK: - Playbook suggestions in composers

/// The playbook feeding the room: guide lines that match the composer's form,
/// one tap to pre-fill. Sits after the composer's own starters and appears
/// only when the guide has lines to offer. Nothing new is stored.
private struct PlaybookSection: View {
    let lines: [PlaybookLine]
    let onSelect: (String) -> Void

    var body: some View {
        if !lines.isEmpty {
            Section {
                ForEach(lines) { line in
                    Button(line.text) { onSelect(line.text) }
                }
            } header: {
                Label("From the playbook", systemImage: "book.closed")
            } footer: {
                Text("One tap to pre-fill. Support material, not a script — use the lines you already mean.")
            }
        }
    }
}
