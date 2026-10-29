//
//  Circles.swift
//  Untitled2
//

import SwiftUI
import CryptoKit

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

    init(name: String, displayName: String) {
        self.name = name
        self.displayName = displayName
        self.keyPair = CircleKeyPair()
    }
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
                                CircleCard(circle: circle)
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
    }

    private var memberLine: String {
        circle.memberCount == 1
            ? "1 member — just you, for now"
            : "\(circle.memberCount) members"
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
