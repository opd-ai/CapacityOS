//
//  CircleChat.swift
//  Untitled2
//

import SwiftUI

/// The circle's live room: short messages, a one-question poll with
/// tap-to-vote, and team decision cards confirmed together. Everything here
/// is live-only — messages are delivered to connected members and kept in
/// memory until the circle is done. There is no file sharing, no archive,
/// and nothing stored server-side.
struct CircleChatView: View {
    @ObservedObject var store: CapacityStore
    @ObservedObject var links: CircleConnectionEngine
    let circle: CircleSpace
    @Environment(\.dismiss) private var dismiss

    @State private var draft = ""
    @State private var showPollComposer = false
    @State private var showDecisionComposer = false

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
                    emptyState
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
        .frame(maxWidth: .infinity, maxHeight: .infinity)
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

    private var composer: some View {
        HStack(spacing: 10) {
            Menu {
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
        Label(
            message.kind == .poll ? "Poll" : "Team decision",
            systemImage: message.kind == .poll ? "chart.bar" : "checkmark.seal"
        )
        .font(.caption2.weight(.semibold))
        .foregroundStyle(.indigo)
    }

    private var bubbleBackground: Color {
        if message.kind == .decision { return Color.indigo.opacity(0.08) }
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