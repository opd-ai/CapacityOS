//
//  CircleChat.swift
//  Untitled2
//

import SwiftUI

/// The circle's live room: short messages, a one-question poll with
/// tap-to-vote, solidarity pledges, an anonymous one-question census, and
/// team decision cards confirmed together. Everything here is live-only —
/// messages are delivered to connected members and kept in memory until the
/// circle is done. There is no file sharing, no archive, and nothing stored
/// server-side.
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
    @State private var pendingAttach: CircleConnectionEngine.CircleLiveMessage?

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
                    Button("Done") { dismiss() }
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
        .sheet(item: $pendingAttach) { message in
            PledgeAttachSheet(store: store, links: links, circleID: circleID, message: message)
                .presentationDetents([.medium])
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
        case .text: return ""
        }
    }

    private var headerIcon: String {
        switch message.kind {
        case .poll: return "chart.bar"
        case .decision: return "checkmark.seal"
        case .pledge: return "hand.raised.fill"
        case .census: return "checkmark.square"
        case .text: return ""
        }
    }

    private var bubbleBackground: Color {
        if message.kind == .decision || message.kind == .pledge || message.kind == .census { return Color.indigo.opacity(0.08) }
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