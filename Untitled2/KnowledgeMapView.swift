//
//  KnowledgeMapView.swift
//  Untitled2
//
//  'Never pass on your skill; the work must live in one head.' The map is
//  where members tag commitments only they know how to execute, review every
//  fragile dependency, record the handover note it keeps suggesting, and
//  clear a tag by adding a second capable name. Team-level; stays in the
//  team space.
//

import SwiftUI

struct KnowledgeMapView: View {
    @ObservedObject var store: CapacityStore

    @State private var commitmentToTag: Commitment?
    @State private var memberToTag: TeamMember?

    /// Commitments tagged with exactly one capable head — the fragile ones.
    private var fragileDependencies: [Commitment] {
        store.activeCommitments.filter(\.isSinglePointOfKnowledge)
    }

    /// Commitments whose tag was cleared by adding a second capable name.
    private var sharedKnowledge: [Commitment] {
        store.activeCommitments.filter { $0.soleKnowledgeTag?.capableMemberIDs.count ?? 0 >= 2 }
    }

    private var taggableCommitments: [Commitment] {
        store.activeCommitments.filter { $0.soleKnowledgeTag == nil }
    }

    var body: some View {
        Form {
            taggingSection
            if fragileDependencies.isEmpty {
                emptyState
            } else {
                fragileSection
            }
            if !sharedKnowledge.isEmpty {
                sharedSection
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle("Knowledge Map")
        .navigationBarTitleDisplayMode(.inline)
    }

    // MARK: - Tagging

    private var taggingSection: some View {
        Section {
            Picker("Commitment", selection: $commitmentToTag) {
                Text("Pick work…").tag(Commitment?.none)
                ForEach(taggableCommitments) { commitment in
                    Text(commitment.title).tag(Commitment?.some(commitment))
                }
            }
            Picker("Lives in the head of", selection: $memberToTag) {
                Text("Pick a member…").tag(TeamMember?.none)
                ForEach(store.members) { member in
                    Text(member.name).tag(TeamMember?.some(member))
                }
            }
            Button("Tag it — it lives there alone") {
                guard let commitment = commitmentToTag, let member = memberToTag else { return }
                withAnimation {
                    store.tagSoleKnowledge(commitmentID: commitment.id, capableMemberID: member.id)
                }
                commitmentToTag = nil
                memberToTag = nil
            }
            .disabled(commitmentToTag == nil || memberToTag == nil)
        } header: {
            Text("Tag Work That Lives in One Head")
        } footer: {
            Text("Tag what only one member can execute. One name is fragile; adding a second capable name clears it — and feeds the fake metrics.")
        }
    }

    // MARK: - Fragile dependencies

    private var fragileSection: some View {
        Section {
            ForEach(fragileDependencies) { commitment in
                FragileDependencyRow(store: store, commitment: commitment)
            }
        } header: {
            Text("Fragile Dependencies")
        } footer: {
            Text("If that head takes leave, the work goes with it. Record a handover note — the map keeps suggesting it — or add a second capable name.")
        }
    }

    private var emptyState: some View {
        Section {
            VStack(spacing: 6) {
                Image(systemName: "person.crop.square.badge.checkmark")
                    .font(.title3)
                    .foregroundStyle(.secondary)
                Text("Nothing lives in a single head.")
                    .font(.subheadline.weight(.medium))
                    .multilineTextAlignment(.center)
                Text("Suspicious.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
        }
    }

    // MARK: - Knowledge, shared

    private var sharedSection: some View {
        Section {
            ForEach(sharedKnowledge) { commitment in
                SharedKnowledgeRow(store: store, commitment: commitment)
            }
        } header: {
            Text("Knowledge, Shared")
        } footer: {
            Text("Cleared by adding a second capable name. The fragility left; the fake metrics noticed.")
        }
    }
}

// MARK: - Rows

struct FragileDependencyRow: View {
    @ObservedObject var store: CapacityStore
    let commitment: Commitment

    @State private var handoverDraft = ""

    private var capableMember: TeamMember? {
        store.member(for: commitment.soleKnowledgeTag?.capableMemberIDs.first)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Text(capableMember?.initials ?? "?")
                    .font(.caption.weight(.bold))
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(Color.overload.opacity(0.12)))
                    .foregroundStyle(Color.overload)

                VStack(alignment: .leading, spacing: 2) {
                    Text(commitment.title)
                        .font(.subheadline.weight(.medium))
                    Text(commitment.project)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Menu {
                    ForEach(store.members.filter { $0.id != capableMember?.id }) { member in
                        Button(member.name) {
                            withAnimation {
                                store.addSecondCapableMember(member.id, for: commitment.id)
                            }
                        }
                    }
                    Divider()
                    Button(role: .destructive) {
                        withAnimation {
                            store.removeSoleKnowledgeTag(for: commitment.id)
                        }
                    } label: {
                        Label("Remove tag", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "person.badge.plus")
                        .font(.subheadline.weight(.semibold))
                        .frame(width: 30, height: 30)
                }
                .background(Circle().fill(Color(.tertiarySystemFill)))
                .foregroundStyle(.indigo)
                .accessibilityLabel("Add a second capable name")
                .accessibilityHint("Clears the single point of knowledge and feeds the team's fake metrics.")
            }

            Text("SINGLE POINT OF KNOWLEDGE")
                .font(.caption2.weight(.bold))
                .kerning(0.6)
                .foregroundStyle(Color.overload)
            Text("Lives in \(capableMember?.name ?? "one head"). That head has PTO in May.")
                .font(.caption)
                .foregroundStyle(.secondary)

            if let note = commitment.soleKnowledgeTag?.handoverNote {
                VStack(alignment: .leading, spacing: 2) {
                    Text("HANDOVER NOTE")
                        .font(.caption2.weight(.semibold))
                        .kerning(0.6)
                        .foregroundStyle(.secondary)
                    Text(note)
                        .font(.footnote)
                }
            } else {
                Text("No handover note. The head holds everything.")
                    .font(.caption)
                    .foregroundStyle(Color.overload)
            }

            HStack {
                TextField("Record a handover note…", text: $handoverDraft)
                    .font(.subheadline)
                    .onAppear {
                        handoverDraft = commitment.soleKnowledgeTag?.handoverNote ?? ""
                    }
                Button("Save") {
                    store.setHandoverNote(handoverDraft, for: commitment.id)
                }
                .disabled(handoverDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(.vertical, 4)
    }
}

struct SharedKnowledgeRow: View {
    @ObservedObject var store: CapacityStore
    let commitment: Commitment

    private var sharedNames: String {
        commitment.soleKnowledgeTag?.capableMemberIDs
            .compactMap { store.member(for: $0)?.name }
            .joined(separator: ", ") ?? ""
    }

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "person.2")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.indigo)
                .frame(width: 30, height: 30)
                .background(Circle().fill(Color.indigo.opacity(0.12)))

            VStack(alignment: .leading, spacing: 2) {
                Text(commitment.title)
                    .font(.subheadline)
                Text(sharedNames)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
    }
}