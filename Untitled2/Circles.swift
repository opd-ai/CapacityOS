//
//  Circles.swift
//  Untitled2
//

import SwiftUI
import CryptoKit
import CoreImage.CIFilterBuiltins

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

/// A small, team-owned circle. No employer accounts, no manager roles, no
/// company directory — just people and their own devices.
struct CircleSpace: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var name: String
    /// The member's temporary display name inside this circle.
    var displayName: String
    var createdAt: Date = Date()
    /// Live member count. Circles start with exactly one member: you.
    var memberCount: Int = 1
    var keyPair: CircleKeyPair
    /// The circle's one live invite. Issuing a new one consumes the old.
    var activeInvite: CircleInvite?

    init(name: String, displayName: String) {
        self.name = name
        self.displayName = displayName
        self.keyPair = CircleKeyPair()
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
        let envelope = InvitePayloadEnvelope(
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

    private struct InvitePayloadEnvelope: Codable {
        let token: String
        let circleID: UUID
        let publicKey: String
        let expiresAt: Date
    }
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
    @State private var showCreate = false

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
                                CircleCard(circle: circle, store: store)
                            }
                        }                    }

                    createButton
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
}

// MARK: - Circle card

private struct CircleCard: View {
    let circle: CircleSpace
    @ObservedObject var store: CapacityStore
    @State private var showInvite = false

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
    }

    private var memberLine: String {
        circle.memberCount == 1
            ? "1 member — just you, for now"
            : "\(circle.memberCount) members"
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
