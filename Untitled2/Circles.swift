//
//  Circles.swift
//  Untitled2
//

import SwiftUI
import CryptoKit
import CoreImage.CIFilterBuiltins
import AVFoundation

// MARK: - Cryptographic setup (generated entirely on-device)

/// A circle's keypair. The private key is kept on this device and is never
/// shareable; only the public key material would ever leave it.
struct CircleKeyPair: Codable, Hashable {
    var privateKeyData: Data
    var publicKeyData: Data

    init() {
        let privateKey = Curve25519.Signing.PrivateKey()
        privateKeyData = privateKey.rawRepresentation
        publicKeyData = privateKey.publicKey.rawRepresentation
    }

    /// A short, checkable fingerprint of the public key — the only part of
    /// the circle's cryptography that would ever be shared.
    var fingerprint: String {
        SHA256.hash(data: publicKeyData)
            .prefix(8)
            .map { String(format: "%02X", $0) }
            .joined(separator: " ")
    }
}

// MARK: - Model

/// Someone inside a circle, known only by a temporary display name.
struct CircleMember: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var displayName: String
    var status: Status = .pending
    var joinedAt: Date = Date()

    enum Status: String, Codable {
        case pending
        case approved
    }
}

/// A small, team-owned circle. No employer accounts, no manager roles, no
/// company directory — just people and their own devices.
struct CircleSpace: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var name: String
    /// The member's temporary display name inside this circle.
    var displayName: String
    var createdAt: Date = Date()
    /// Approved member count. Circles start with exactly one member: you.
    var memberCount: Int = 1
    var keyPair: CircleKeyPair
    /// The circle's one live invite. Issuing a new one consumes the old.
    var activeInvite: CircleInvite?
    /// Everyone inside the circle. New joiners stay pending until an
    /// existing member approves them.
    var members: [CircleMember]
    /// The circle's own signaling endpoint — a WebSocket URL that brokers
    /// connection setup only. The app ships with none; nobody hosts one for you.
    var signalingURL: String?
    /// Optional encrypted relay fallback when a network blocks direct
    /// connections. Off by default, enabled per circle.
    var relayEnabled: Bool

    init(name: String, displayName: String) {
        self.name = name
        self.displayName = displayName
        self.keyPair = CircleKeyPair()
        self.members = [CircleMember(displayName: displayName, status: .approved)]
        self.relayEnabled = false
    }

    var approvedMembers: [CircleMember] { members.filter { $0.status == .approved } }
    var pendingMembers: [CircleMember] { members.filter { $0.status == .pending } }

    private enum CodingKeys: String, CodingKey {
        case id, name, displayName, createdAt, memberCount, keyPair, activeInvite, members, signalingURL, relayEnabled
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try c.decode(String.self, forKey: .name)
        displayName = try c.decode(String.self, forKey: .displayName)
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        memberCount = try c.decodeIfPresent(Int.self, forKey: .memberCount) ?? 1
        keyPair = try c.decode(CircleKeyPair.self, forKey: .keyPair)
        activeInvite = try c.decodeIfPresent(CircleInvite.self, forKey: .activeInvite)
        // Circles created before members were tracked carry just their founder.
        members = try c.decodeIfPresent([CircleMember].self, forKey: .members)
            ?? [CircleMember(displayName: displayName, status: .approved)]
        signalingURL = try c.decodeIfPresent(String.self, forKey: .signalingURL)
        relayEnabled = try c.decodeIfPresent(Bool.self, forKey: .relayEnabled) ?? false
    }
}

// MARK: - Expiring invites

/// A single-use invitation to a circle. It expires after a short period, and
/// issuing a new one consumes the old — so only one live invite exists per
/// circle. The payload carries only the token and the circle's public
/// cryptographic setup, never names, employer details, or message history.
struct CircleInvite: Codable, Hashable {
    let token: String
    let circleID: UUID
    let createdAt: Date

    /// How long an invite stays valid.
    static let lifetime: TimeInterval = 15 * 60

    init(for circleID: UUID) {
        self.token = CircleInvite.generateToken()
        self.circleID = circleID
        self.createdAt = Date()
    }

    var expiresAt: Date {
        createdAt.addingTimeInterval(Self.lifetime)
    }

    func isValid(at date: Date = Date()) -> Bool {
        date < expiresAt
    }

    /// A fresh single-use token: 128 random bits, base64-encoded.
    private static func generateToken() -> String {
        SymmetricKey(size: .bits128).withUnsafeBytes {
            Data($0).base64EncodedString()
        }
    }

    /// The QR payload: only the expiring token and the circle's public key.
    func payload(publicKeyData: Data) -> String {
        let envelope = InvitePayload(
            token: token,
            circleID: circleID,
            publicKey: publicKeyData.base64EncodedString(),
            expiresAt: expiresAt
        )
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(envelope),
              let string = String(data: data, encoding: .utf8)
        else { return "" }
        return string
    }
}

/// What a scanned QR code decodes to: only the expiring invite token and the
/// circle's public cryptographic setup — never names, employer details, or
/// message history.
struct InvitePayload: Codable {
    let token: String
    let circleID: UUID
    let publicKey: String
    let expiresAt: Date

    static func parse(_ string: String) -> InvitePayload? {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(InvitePayload.self, from: Data(string.utf8))
    }
}

/// How a scan-to-join attempt ended.
enum CircleJoinOutcome {
    case success
    case unknownCircle
    case invalidToken
    case expiredToken
}

// MARK: - QR rendering (on-device, Core Image)

private func qrCodeImage(for string: String) -> UIImage? {
    let filter = CIFilter.qrCodeGenerator()
    filter.message = Data(string.utf8)
    filter.correctionLevel = "M"
    guard let output = filter.outputImage else { return nil }
    let scaled = output.transformed(by: CGAffineTransform(scaleX: 10, y: 10))
    guard let cgImage = CIContext().createCGImage(scaled, from: scaled.extent) else { return nil }
    return UIImage(cgImage: cgImage)
}

// MARK: - Circles home

struct CirclesHomeView: View {
    @ObservedObject var store: CapacityStore
    @ObservedObject private var links = CircleConnectionEngine.shared
    /// A pact-day reminder was tapped: this circle's chat opens right away.
    @Binding var pendingChatCircleID: UUID?
    @State private var deepLinkChat: CircleSpace?
    @State private var showCreate = false
    @State private var showScanner = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    ownershipCard

                    if store.circles.isEmpty {
                        emptyState
                    } else {
                        VStack(spacing: 12) {
                            ForEach(store.circles) { circle in
                                CircleCard(circle: circle, store: store, links: links)
                            }
                        }
                    }

                    createButton
                    scanButton
                }
                .padding(.horizontal)
                .padding(.bottom, 24)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Circles")
            .navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $showCreate) {
                CreateCircleView(store: store)
            }
            .fullScreenCover(isPresented: $showScanner) {
                InviteScannerView(store: store)
            }
            .sheet(item: $deepLinkChat) { circle in
                CircleChatView(store: store, links: links, circle: circle)
                    .presentationDetents([.large])
            }
            .onAppear {
                openPendingChat()
                // Another member closed the circle: this device destroys its
                // session state and forgets the circle. Nothing is stored.
                guard links.onCircleClosed == nil else { return }
                links.onCircleClosed = { [weak links] circleID in
                    links?.disconnect(circleID: circleID)
                    PactReminderScheduler.shared.cancelAll(forCircleID: circleID)
                    store.removeCircle(circleID: circleID)
                }
            }
            .onChange(of: pendingChatCircleID) { _, _ in
                openPendingChat()
            }
        }
    }

    /// Opens a tapped pact-day reminder's circle chat, if the circle is still
    /// on this device. Either way, the pending tap is consumed.
    private func openPendingChat() {
        guard let circleID = pendingChatCircleID else { return }
        pendingChatCircleID = nil
        if let circle = store.circles.first(where: { $0.id == circleID }) {
            deepLinkChat = circle
        }
    }

    // MARK: Sections

    private var ownershipCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Team-owned, fully.", systemImage: "key")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.indigo)
            Text("No employer accounts. No manager roles. No company directory. A circle belongs to the people in it — and this one includes you.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .shadow(color: .black.opacity(0.04), radius: 6, y: 2)
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Image(systemName: "key")
                .font(.title2)
                .foregroundStyle(.secondary)
            Text("No circles yet.")
                .font(.subheadline.weight(.medium))
            Text("A circle is a small team that owns itself. Yours starts with you and a keypair generated on this device. Everything else is optional.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 32)
        .padding(.horizontal, 16)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .shadow(color: .black.opacity(0.04), radius: 6, y: 2)
    }

    private var createButton: some View {
        Button {
            showCreate = true
        } label: {
            Label("Create a circle", systemImage: "plus")
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(Color.indigo)
                .foregroundStyle(.white)
                .clipShape(RoundedRectangle(cornerRadius: 14))
        }
        .padding(.top, 4)
    }

    private var scanButton: some View {
        Button {
            showScanner = true
        } label: {
            Label("Scan an invite to join", systemImage: "qrcode.viewfinder")
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 11)
                .background(Color.indigo.opacity(0.12))
                .foregroundStyle(.indigo)
                .clipShape(RoundedRectangle(cornerRadius: 14))
        }
    }
}

// MARK: - Circle card

private struct CircleCard: View {
    let circle: CircleSpace
    @ObservedObject var store: CapacityStore
    @ObservedObject var links: CircleConnectionEngine
    @State private var showInvite = false
    @State private var showConnection = false
    @State private var showChat = false
    @State private var memberToRemove: CircleMember?
    @State private var confirmLeave = false
    @State private var confirmClose = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Image(systemName: "key.fill")
                    .font(.subheadline)
                    .foregroundStyle(.indigo)
                    .frame(width: 36, height: 36)
                    .background(Color.indigo.opacity(0.12))
                    .clipShape(Circle())

                VStack(alignment: .leading, spacing: 2) {
                    Text(circle.name)
                        .font(.subheadline.weight(.semibold))
                    Text(memberLine)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()
            }

            HStack(spacing: 8) {
                Button {
                    showChat = true
                } label: {
                    Label("Chat", systemImage: "bubble.left.and.bubble.right")
                        .font(.caption.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(Color.indigo)
                        .foregroundStyle(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                }
                .buttonStyle(.plain)

                Button {
                    showInvite = true
                } label: {
                    Label(inviteButtonTitle, systemImage: "qrcode")
                        .font(.caption.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(Color.indigo.opacity(0.12))
                        .foregroundStyle(.indigo)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                }
                .buttonStyle(.plain)
            }

            connectionRow

            memberList

            membershipControls

            VStack(alignment: .leading, spacing: 4) {
                Text("You appear as “\(circle.displayName)”")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                HStack(spacing: 6) {
                    Image(systemName: "fingerprint")
                        .font(.caption2)
                        .foregroundStyle(.indigo)
                    Text("Key fingerprint \(circle.keyPair.fingerprint)")
                        .font(.caption2.monospaced())
                        .foregroundStyle(.secondary)
                }
                Text("The private key stays on this device. Only the public key is ever shared.")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .shadow(color: .black.opacity(0.04), radius: 6, y: 2)
        .sheet(isPresented: $showInvite) {
            CircleInviteView(store: store, circleID: circle.id)
        }
        .sheet(isPresented: $showConnection) {
            CircleConnectionView(store: store, links: links, circleID: circle.id)
        }
        .sheet(isPresented: $showChat) {
            CircleChatView(store: store, links: links, circle: circle)
                .presentationDetents([.large])
        }
        .confirmationDialog(
            "Remove \(memberToRemove?.displayName ?? "")?",
            isPresented: Binding(
                get: { memberToRemove != nil },
                set: { if !$0 { memberToRemove = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Remove", role: .destructive) {
                if let member = memberToRemove {
                    store.removeCircleMember(circleID: circle.id, memberID: member.id)
                }
                memberToRemove = nil
            }
            Button("Cancel", role: .cancel) { memberToRemove = nil }
        } message: {
            Text("They will no longer receive anything from this circle.")
        }
        .confirmationDialog("Leave this circle?", isPresented: $confirmLeave, titleVisibility: .visible) {
            Button("Leave circle", role: .destructive) {
                links.disconnect(circleID: circle.id)
                PactReminderScheduler.shared.cancelAll(forCircleID: circle.id)
                store.removeCircle(circleID: circle.id)
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("You will no longer receive anything from this circle.")
        }
        .confirmationDialog("Close this circle?", isPresented: $confirmClose, titleVisibility: .visible) {
            Button("Close circle", role: .destructive) {
                links.announceClose(circleID: circle.id)
                PactReminderScheduler.shared.cancelAll(forCircleID: circle.id)
                store.removeCircle(circleID: circle.id)
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This ends the circle for everyone in it. Every device destroys the session — there is no undo.")
        }
    }

    /// The live link state, shown as a tappable row: 'Direct' vs 'Relayed —
    /// encrypted, but not direct' vs not connected.
    private var connectionRow: some View {
        Button {
            showConnection = true
        } label: {
            HStack(spacing: 8) {
                Image(systemName: connectionIcon)
                    .font(.caption)
                    .foregroundStyle(connectionColor)
                Text(links.state(for: circle.id).label)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(connectionColor)
                Spacer()
                Image(systemName: "antenna.radiowaves.left.and.right")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(connectionColor.opacity(0.1))
            .clipShape(RoundedRectangle(cornerRadius: 10))
        }
        .buttonStyle(.plain)
    }

    private var connectionIcon: String {
        switch links.state(for: circle.id) {
        case .direct: return "link"
        case .relayed: return "lock.shield"
        case .connecting: return "ellipsis"
        case .offline: return "circle.slash"
        }
    }

    private var connectionColor: Color {
        switch links.state(for: circle.id) {
        case .direct: return .indigo
        case .relayed: return .orange
        default: return .secondary
        }
    }

    private var memberLine: String {
        circle.memberCount == 1
            ? "1 member — just you, for now"
            : "\(circle.memberCount) members"
    }

    private var memberList: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Members")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

            ForEach(circle.members) { member in
                HStack(spacing: 10) {
                    Image(systemName: member.status == .approved ? "person.fill" : "person.fill.questionmark")
                        .font(.caption)
                        .foregroundStyle(member.status == .approved ? .indigo : .secondary)
                        .frame(width: 24, height: 24)
                        .background((member.status == .approved ? Color.indigo : Color.secondary).opacity(0.12))
                        .clipShape(Circle())

                    Text(member.displayName)
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)

                    if member.displayName == circle.displayName {
                        Text("You")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.secondary.opacity(0.12))
                            .clipShape(Capsule())
                    }

                    Spacer()

                    if member.status == .pending {
                        Button {
                            store.approveMember(circleID: circle.id, memberID: member.id)
                        } label: {
                            Text("Approve")
                                .font(.caption.weight(.semibold))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(Color.indigo)
                                .foregroundStyle(.white)
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }

                    if member.displayName != circle.displayName {
                        Button {
                            memberToRemove = member
                        } label: {
                            Image(systemName: "minus.circle")
                                .font(.body)
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                if member.status == .pending {
                    Text("Waiting for an existing member to approve them.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .padding(.leading, 34)
                }
            }

            Text("Display names only. A circle has no directory and no roles.")
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
    }

    /// Membership control. No administrator role exists — any member can
    /// remove someone, leave at any time, or close the circle entirely.
    private var membershipControls: some View {
        VStack(spacing: 8) {
            Button {
                confirmLeave = true
            } label: {
                Label("Leave circle", systemImage: "rectangle.portrait.and.arrow.right")
                    .font(.caption.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background(Color.secondary.opacity(0.12))
                    .foregroundStyle(.primary)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
            }
            .buttonStyle(.plain)

            Button {
                confirmClose = true
            } label: {
                Label("Close circle", systemImage: "xmark.circle")
                    .font(.caption.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background(Color.red.opacity(0.1))
                    .foregroundStyle(.red)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
            }
            .buttonStyle(.plain)

            Text("No administrator exists. Any member can remove someone, leave at any time, or close the circle for everyone.")
                .font(.caption2)
                .foregroundStyle(.tertiary)
                .multilineTextAlignment(.leading)
        }
    }

    private var inviteButtonTitle: String {
        let hasLiveInvite = circle.activeInvite?.isValid() == true
        return hasLiveInvite ? "Show live invite" : "Issue invite"
    }
}

// MARK: - Invite screen

private struct CircleInviteView: View {
    @ObservedObject var store: CapacityStore
    let circleID: UUID

    @Environment(\.dismiss) private var dismiss

    private var circle: CircleSpace? {
        store.circles.first { $0.id == circleID }
    }

    private var liveInvite: CircleInvite? {
        guard let invite = circle?.activeInvite, invite.isValid() else { return nil }
        return invite
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    if let invite = liveInvite, let circle {
                        inviteCard(invite: invite, circle: circle)
                        transparencyCard
                    } else {
                        noLiveInviteCard
                    }

                    issueButton
                }
                .padding(.horizontal)
                .padding(.bottom, 24)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Invite")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    // MARK: Sections

    private func inviteCard(invite: CircleInvite, circle: CircleSpace) -> some View {
        VStack(spacing: 14) {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                Text(countdownText(for: invite, at: context.date))
                    .font(.caption.weight(.semibold).monospacedDigit())
                    .foregroundStyle(.indigo)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(Color.indigo.opacity(0.12)))
            }

            Group {
                if let qrImage = qrCodeImage(for: invite.payload(publicKeyData: circle.keyPair.publicKeyData)) {
                    Image(uiImage: qrImage)
                        .interpolation(.none)
                        .resizable()
                        .scaledToFit()
                } else {
                    Image(systemName: "qrcode")
                        .font(.system(size: 96))
                        .foregroundStyle(.secondary)
                }
            }
            .frame(width: 232, height: 232)
            .padding(12)
            .background(Color.white)
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .shadow(color: .black.opacity(0.06), radius: 6, y: 2)

            Text("One scan uses this invite. Once it's used, it's gone — issue a new one for the next person.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(14)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .shadow(color: .black.opacity(0.04), radius: 6, y: 2)
    }

    private var transparencyCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Yes, it can be screenshotted.", systemImage: "camera.viewfinder")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.indigo)
            Text("Anyone can screenshot or forward this invite. That's exactly why it expires in 15 minutes, works only once, and every new member still has to be approved.")
                .font(.caption)
                .foregroundStyle(.secondary)
            Text("The QR code carries only the expiring token and the circle's public key. No names, no employer details, no message history.")
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .shadow(color: .black.opacity(0.04), radius: 6, y: 2)
    }

    private var noLiveInviteCard: some View {
        VStack(spacing: 10) {
            Image(systemName: "qrcode.slash")
                .font(.title2)
                .foregroundStyle(.secondary)
            Text("No live invite.")
                .font(.subheadline.weight(.medium))
            Text("The last invite was used, replaced, or it expired. Issue a new one — the old token is consumed either way.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 32)
        .padding(.horizontal, 16)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .shadow(color: .black.opacity(0.04), radius: 6, y: 2)
    }

    private var issueButton: some View {
        Button {
            store.issueInvite(for: circleID)
        } label: {
            Text(liveInvite == nil ? "Issue a new invite" : "Issue a new invite (consumes this one)")
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(Color.indigo)
                .foregroundStyle(.white)
                .clipShape(RoundedRectangle(cornerRadius: 14))
        }
        .padding(.top, 4)
    }

    // MARK: Countdown

    private func countdownText(for invite: CircleInvite, at date: Date) -> String {
        let remaining = max(0, invite.expiresAt.timeIntervalSince(date))
        let minutes = Int(remaining) / 60
        let seconds = Int(remaining) % 60
        return String(format: "Expires in %02d:%02d", minutes, seconds)
    }
}

// MARK: - Create circle

private struct CreateCircleView: View {
    @ObservedObject var store: CapacityStore
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var displayName = ""

    private var canCreate: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !displayName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("e.g. The Overcommitted", text: $name)
                } header: {
                    Text("Circle name")
                }

                Section {
                    TextField("e.g. Assigned-Tasks-Only Era", text: $displayName)
                } header: {
                    Text("Your display name")
                } footer: {
                    Text("A temporary display name only. No real names or employer details — they're not collected here, and they're not wanted.")
                }

                Section {
                    Button {
                        store.createCircle(name: name, displayName: displayName)
                        dismiss()
                    } label: {
                        Text("Create circle")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                    }
                    .disabled(!canCreate)
                    .listRowBackground(Color.indigo)
                    .tint(.white)
                } footer: {
                    Text("The circle's keys are generated on this device the moment you create it. The private one stays here.")
                }
            }
            .navigationTitle("New Circle")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

// MARK: - Scan-to-join (camera used only for reading invite codes)

/// Owns the capture session for scanning a circle's invite QR in person.
final class InviteScannerModel: NSObject, ObservableObject, AVCaptureMetadataOutputObjectsDelegate {
    let session = AVCaptureSession()
    @Published var scannedPayload: String?
    @Published var accessDenied = false

    private let metadataOutput = AVCaptureMetadataOutput()
    private let sessionQueue = DispatchQueue(label: "circleinvite.scanner")
    private var isConfigured = false

    func start() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            configureAndStart()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                DispatchQueue.main.async {
                    guard granted else {
                        self?.accessDenied = true
                        return
                    }
                    self?.configureAndStart()
                }
            }
        default:
            accessDenied = true
        }
    }

    func stop() {
        sessionQueue.async { [weak self] in
            self?.session.stopRunning()
        }
    }

    private func configureAndStart() {
        sessionQueue.async { [weak self] in
            guard let self, !self.isConfigured else { return }
            self.isConfigured = true
            guard let device = AVCaptureDevice.default(for: .video),
                  let input = try? AVCaptureDeviceInput(device: device)
            else {
                DispatchQueue.main.async { self.accessDenied = true }
                return
            }
            self.session.beginConfiguration()
            if self.session.canAddInput(input) { self.session.addInput(input) }
            if self.session.canAddOutput(self.metadataOutput) {
                self.session.addOutput(self.metadataOutput)
                self.metadataOutput.setMetadataObjectsDelegate(self, queue: .main)
                self.metadataOutput.metadataObjectTypes = [.qr]
            }
            self.session.commitConfiguration()
            self.session.startRunning()
        }
    }

    func metadataOutput(
        _ output: AVCaptureMetadataOutput,
        didOutput metadataObjects: [AVMetadataObject],
        from connection: AVCaptureConnection
    ) {
        guard scannedPayload == nil,
              let object = metadataObjects.compactMap({ $0 as? AVMetadataMachineReadableCodeObject }).first(where: { $0.type == .qr }),
              let value = object.stringValue
        else { return }
        scannedPayload = value
        stop()
    }
}

private struct InviteScannerPreview: UIViewRepresentable {
    let model: InviteScannerModel

    final class PreviewUIView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
        override func layoutSubviews() {
            super.layoutSubviews()
            previewLayer.frame = bounds
        }
    }

    func makeUIView(context: Context) -> PreviewUIView {
        let view = PreviewUIView()
        view.previewLayer.session = model.session
        view.previewLayer.videoGravity = .resizeAspectFill
        view.backgroundColor = .black
        return view
    }

    func updateUIView(_ uiView: PreviewUIView, context: Context) {}
}

private struct InviteScannerView: View {
    @ObservedObject var store: CapacityStore
    @StateObject private var model = InviteScannerModel()
    @State private var scanned: ScannedInvite?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            InviteScannerPreview(model: model)
                .ignoresSafeArea()

            if model.accessDenied {
                deniedCard
            } else {
                overlay
            }
        }
        .sheet(item: $scanned) { scanned in
            JoinCircleView(store: store, payloadString: scanned.payload) { joined in
                self.scanned = nil
                if joined {
                    dismiss()
                } else {
                    model.scannedPayload = nil
                    model.start()
                }
            }
        }
        .onChange(of: model.scannedPayload) { _, newValue in
            guard let payload = newValue else { return }
            scanned = ScannedInvite(payload: payload)
        }
        .onAppear { model.start() }
        .onDisappear { model.stop() }
    }

    private var overlay: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Scan the invite")
                        .font(.headline)
                        .foregroundStyle(.white)
                    Text("Point the camera at a circle's invite QR.")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.8))
                }
                Spacer()
                Button("Cancel") { dismiss() }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
            }
            .padding(20)
            .background(
                LinearGradient(colors: [.black.opacity(0.7), .clear], startPoint: .top, endPoint: .bottom)
                    .ignoresSafeArea(edges: .top)
            )

            Spacer()

            RoundedRectangle(cornerRadius: 24)
                .stroke(Color.white, lineWidth: 2)
                .frame(width: 250, height: 250)

            Spacer()

            Text("The camera is used only for scanning invite codes.")
                .font(.caption)
                .foregroundStyle(.white.opacity(0.75))
                .padding(.bottom, 32)
        }
        .ignoresSafeArea(edges: .bottom)
    }

    private var deniedCard: some View {
        VStack(spacing: 10) {
            Image(systemName: "video.slash")
                .font(.title)
                .foregroundStyle(.white.opacity(0.8))
            Text("Camera access is off.")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.white)
            Text("Scanning an invite happens in person. Turn camera access on in Settings — it's used only for reading invite codes.")
                .font(.caption)
                .foregroundStyle(.white.opacity(0.7))
                .multilineTextAlignment(.center)
            Button {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            } label: {
                Text("Open Settings")
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Color.white.opacity(0.2))
                    .foregroundStyle(.white)
                    .clipShape(Capsule())
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black)
        .ignoresSafeArea()
    }
}

/// A scanned payload as an Identifiable, so it can drive a sheet.
private struct ScannedInvite: Identifiable {
    let id = UUID()
    let payload: String
}

private struct JoinCircleView: View {
    @ObservedObject var store: CapacityStore
    let payloadString: String
    let onCompletion: (Bool) -> Void

    @State private var displayName = ""
    @State private var outcome: CircleJoinOutcome?
    @State private var attemptedToken: String?
    @Environment(\.dismiss) private var dismiss

    private var payload: InvitePayload? { InvitePayload.parse(payloadString) }

    private var circle: CircleSpace? {
        guard let payload else { return nil }
        return store.circles.first { $0.id == payload.circleID }
    }

    var body: some View {
        NavigationStack {
            Form {
                if payload == nil {
                    Section {
                        Label("That wasn't a circle invite.", systemImage: "qrcode.slash")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.secondary)
                    } footer: {
                        Text("Circle invites carry only a token and a public key. Whatever this was, it wasn't one.")
                    }
                } else if circle == nil {
                    Section {
                        Label("This circle isn't on this device yet.", systemImage: "circle.dashed")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.secondary)
                    } footer: {
                        Text("The invite is real, but this device can't see the circle yet. Device-to-device connections arrive next — the invite expires before that matters.")
                    }
                } else if outcome == .success {
                    Section {
                        VStack(spacing: 8) {
                            Image(systemName: "person.crop.circle.badge.checkmark")
                                .font(.title2)
                                .foregroundStyle(.indigo)
                            Text("You're in — pending.")
                                .font(.subheadline.weight(.semibold))
                            Text("You appear as “\(trimmedDisplayName)”. An existing member has to approve you before you're on the member list proper.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                    }
                } else if let circle {
                    joinForm(circle)
                }

                Section {
                    Button {
                        outcome == .success ? onCompletion(true) : join()
                    } label: {
                        Text(outcome == .success ? "Done" : "Ask to join")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                    }
                    .disabled(!canProceed)
                    .listRowBackground(Color.indigo)
                    .tint(.white)
                } footer: {
                    if outcome == .invalidToken {
                        Text("That token is spent or fake. Ask for a fresh invite.")
                    } else if outcome == .expiredToken {
                        Text("This invite expired. Ask for a fresh one — they only live for 15 minutes.")
                    }
                }
            }
            .navigationTitle("Join Circle")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { onCompletion(false) }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private var trimmedDisplayName: String {
        displayName.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var canProceed: Bool {
        if outcome == .success { return true }
        guard circle != nil else { return false }
        return !trimmedDisplayName.isEmpty
    }

    private func joinForm(_ circle: CircleSpace) -> some View {
        Group {
            Section {
                HStack(spacing: 10) {
                    Image(systemName: "key.fill")
                        .font(.caption)
                        .foregroundStyle(.indigo)
                        .frame(width: 28, height: 28)
                        .background(Color.indigo.opacity(0.12))
                        .clipShape(Circle())
                    VStack(alignment: .leading, spacing: 2) {
                        Text(circle.name)
                            .font(.subheadline.weight(.semibold))
                        Text("Key fingerprint \(circle.keyPair.fingerprint)")
                            .font(.caption2.monospaced())
                            .foregroundStyle(.secondary)
                    }
                }
            } header: {
                Text("You're joining")
            }

            Section {
                TextField("e.g. Assigned-Tasks-Only Era", text: $displayName)
            } header: {
                Text("Your display name")
            } footer: {
                Text("A temporary display name only. No real names or employer details — they're not collected here, and they're not wanted.")
            }
        }
    }

    private func join() {
        guard let payload else { return }
        outcome = store.joinCircle(
            circleID: payload.circleID,
            token: payload.token,
            displayName: displayName
        )
    }
}
// MARK: - Circle connection (WebRTC peers, own signaling endpoint, relay fallback)

/// Per-circle connection screen: the live link state, the circle's own
/// signaling endpoint setting, the optional encrypted relay fallback, and a
/// ping test that proves the link end to end.
private struct CircleConnectionView: View {
    @ObservedObject var store: CapacityStore
    @ObservedObject var links: CircleConnectionEngine
    let circleID: UUID

    @Environment(\.dismiss) private var dismiss
    @State private var endpointText = ""
    @State private var relayOn = false

    private var circle: CircleSpace? {
        store.circles.first { $0.id == circleID }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    if let circle {
                        statusCard(circle)
                        pingCard(circle)
                        endpointCard(circle)
                        relayCard(circle)
                    }
                }
                .padding(.horizontal)
                .padding(.bottom, 24)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Circle connection")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .onAppear(perform: loadSettings)
        }
    }

    private func loadSettings() {
        guard let circle else { return }
        if endpointText.isEmpty { endpointText = circle.signalingURL ?? "" }
        relayOn = circle.relayEnabled
    }

    // MARK: Sections

    private func statusCard(_ circle: CircleSpace) -> some View {
        let state = links.state(for: circle.id)
        return VStack(alignment: .leading, spacing: 8) {
            Label(state.label, systemImage: state == .direct ? "link" : (state == .relayed ? "lock.shield" : "circle.slash"))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(state == .direct ? .indigo : (state == .relayed ? .orange : .secondary))

            Text(stateExplanation(state))
                .font(.caption)
                .foregroundStyle(.secondary)

            if state != .offline, links.connectedPeerCount(for: circle.id) > 0 {
                Text("\(links.connectedPeerCount(for: circle.id)) circle member\(links.connectedPeerCount(for: circle.id) == 1 ? "" : "s") connected from their phone.")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }

            if state == .offline || state == .connecting {
                Button {
                    start(circle)
                } label: {
                    Text(state == .connecting ? "Reconnect" : "Connect")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(circle.signalingURL == nil ? Color.secondary.opacity(0.3) : Color.indigo)
                        .foregroundStyle(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                }
                .disabled(circle.signalingURL == nil)
            } else {
                Button {
                    links.disconnect(circleID: circle.id)
                } label: {
                    Text("Disconnect")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(Color.secondary.opacity(0.15))
                        .foregroundStyle(.primary)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .shadow(color: .black.opacity(0.04), radius: 6, y: 2)
    }

    private func stateExplanation(_ state: CircleLinkState) -> String {
        switch state {
        case .direct:
            return "Messages pass phone-to-phone. The signaling endpoint brokered the introduction and heard nothing since."
        case .relayed:
            return "The network blocked a direct path. Messages pass through the relay sealed — the relay only ever sees ciphertext between random peer ids."
        case .connecting:
            return "The signaling endpoint is introducing this device to the circle. If it can't get through and the relay is on, the fallback takes over."
        case .offline:
            return "Nobody from the circle is online. Connecting needs the circle's signaling endpoint configured below."
        }
    }

    private func pingCard(_ circle: CircleSpace) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Check the link", systemImage: "dot.radiowaves.left.and.right")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.indigo)

            if let summary = links.summaries[circle.id] {
                Text(summary)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                Text("Ping every connected member and see who answers — and whether the answer went direct or through the relay.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Button {
                links.sendPing(circleID: circle.id)
            } label: {
                Text("Send a ping")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
                    .background(Color.indigo.opacity(0.12))
                    .foregroundStyle(.indigo)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
            }
            .disabled(links.state(for: circle.id) == .offline)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .shadow(color: .black.opacity(0.04), radius: 6, y: 2)
    }

    private func endpointCard(_ circle: CircleSpace) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Signaling endpoint", systemImage: "antenna.radiowaves.left.and.right")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.indigo)

            TextField("wss://…", text: $endpointText)
                .font(.caption.monospaced())
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .padding(10)
                .background(Color(.tertiarySystemGroupedBackground))
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .onSubmit { saveEndpoint(circle) }

            Button("Save endpoint") { saveEndpoint(circle) }
                .font(.caption.weight(.semibold))

            Text("The app ships with none — nobody hosts one for you. It brokers connection setup only: random room and peer ids, SDP, and ephemeral keys. It never sees messages, names, or who is in the circle.")
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .shadow(color: .black.opacity(0.04), radius: 6, y: 2)
    }

    private func relayCard(_ circle: CircleSpace) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle(isOn: Binding(
                get: { relayOn },
                set: { newValue in
                    relayOn = newValue
                    links.disconnect(circleID: circle.id)
                    store.setRelayFallback(enabled: newValue, for: circle.id)
                }
            )) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Encrypted relay fallback")
                        .font(.subheadline.weight(.semibold))
                    Text("Off by default. Enabled per circle.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            .tint(.indigo)

            Text("When a network blocks direct connections and this is on, messages pass through the signaling relay sealed end-to-end — a key only the two devices can derive encrypts everything, and the relay state shows up as “Relayed — encrypted, but not direct.”")
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .shadow(color: .black.opacity(0.04), radius: 6, y: 2)
    }

    // MARK: Actions

    private func saveEndpoint(_ circle: CircleSpace) {
        links.disconnect(circleID: circle.id)
        store.setSignalingEndpoint(endpointText, for: circle.id)
        if let fresh = store.circles.first(where: { $0.id == circle.id }),
           fresh.signalingURL != nil {
            start(fresh)
        }
    }

    private func start(_ circle: CircleSpace) {
        links.connect(circle: circle)
    }
}