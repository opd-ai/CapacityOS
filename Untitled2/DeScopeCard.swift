//
//  DeScopeCard.swift
//  Untitled2
//

import SwiftUI

/// Drafts the smaller deliverable for an oversized task. Rule-based, stable across launches,
/// and always aimed at the oversized plan — never at the people.
enum DeScopeEngine {
    static let templates = [
        "Instead of the full report: the three numbers that matter.",
        "Instead of the finished deck: one slide and a decision.",
        "Instead of the complete rollout: a pilot with five people.",
        "Instead of the polished version: the version that answers the actual question.",
        "Instead of the whole plan: the part with the real deadline.",
    ]

    /// A stable pick per commitment, so the same card drafts the same line every time.
    static func suggestedDeliverable(for commitment: Commitment) -> String {
        let seed = commitment.title.utf8.reduce(0) { $0 &+ Int($1) }
        return templates[seed % templates.count]
    }

    /// Roughly half the original estimate, snapped down to half hours.
    static func suggestedHours(for commitment: Commitment) -> Double {
        max(0.5, (commitment.estimatedHours / 2).roundedToHalf())
    }
}

private extension Double {
    func roundedToHalf() -> Double {
        (self * 2).rounded(.down) / 2
    }
}

struct DeScopeCardView: View {
    @ObservedObject var store: CapacityStore
    let commitmentID: UUID
    @Environment(\.dismiss) private var dismiss

    @State private var deliverable = ""
    @State private var newHours = 0.0

    private var commitment: Commitment? {
        store.commitments.first { $0.id == commitmentID }
    }

    var body: some View {
        NavigationStack {
            Group {
                if let commitment {
                    ScrollView {
                        VStack(spacing: 20) {
                            originalCard(commitment)
                            draftCard(commitment)
                            adoptSection(commitment)
                        }
                        .padding(.horizontal)
                        .padding(.bottom, 24)
                    }
                    .background(Color(.systemGroupedBackground))
                    .onAppear {
                        deliverable = DeScopeEngine.suggestedDeliverable(for: commitment)
                        newHours = DeScopeEngine.suggestedHours(for: commitment)
                    }
                } else {
                    Text("This commitment is no longer on the board.")
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("De-scope Card")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .presentationDetents([.large])
    }

    // MARK: - Original scope

    private func originalCard(_ commitment: Commitment) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("THE OVERSIZED PLAN")
                .font(.caption2.weight(.semibold))
                .kerning(0.6)
                .foregroundStyle(.secondary)

            Text(commitment.title)
                .font(.title3.weight(.semibold))

            HStack(spacing: 8) {
                DetailPill(
                    icon: "clock",
                    text: "\(formatHours(commitment.estimatedHours))h",
                    color: .overload
                )
                DetailPill(icon: "folder", text: commitment.project, color: .indigo)
            }

            if !commitment.outcome.isEmpty {
                Text("“\(commitment.outcome)”")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .shadow(color: .black.opacity(0.05), radius: 8, y: 3)
    }

    // MARK: - The draft

    private func draftCard(_ commitment: Commitment) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("THE SMALLER DELIVERABLE")
                .font(.caption2.weight(.semibold))
                .kerning(0.6)
                .foregroundStyle(.secondary)

            TextEditor(text: $deliverable)
                .font(.subheadline)
                .frame(minHeight: 90)
                .scrollContentBackground(.hidden)
                .padding(8)
                .background(Color(.tertiarySystemFill))
                .clipShape(RoundedRectangle(cornerRadius: 12))

            Text("The rewritten deliverable. Edit freely — it stays in the team space.")
                .font(.caption)
                .foregroundStyle(.secondary)

            HStack {
                Text("New Estimate")
                    .font(.subheadline)
                Spacer()
                Stepper(value: $newHours, in: 0.5...(commitment.estimatedHours - 0.5), step: 0.5) {
                    Text("\(formatHours(newHours)) h")
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
                .fixedSize()
            }
            .padding(12)
            .background(Color.indigo.opacity(0.06))
            .clipShape(RoundedRectangle(cornerRadius: 12))

            HStack(spacing: 8) {
                DetailPill(icon: "folder", text: "Same project: \(commitment.project)", color: .indigo)
                DetailPill(
                    icon: "arrow.down.circle",
                    text: "Returns \(formatHours(max(0, commitment.estimatedHours - newHours)))h to the week",
                    color: .green
                )
            }

            Text("No new process was created to manage this reduction.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 20))
    }

    // MARK: - Adopt

    private func adoptSection(_ commitment: Commitment) -> some View {
        VStack(spacing: 10) {
            Button {
                adopt(commitment)
            } label: {
                Text("Adopt De-scope")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
            }
            .buttonStyle(.borderedProminent)
            .tint(.indigo)
            .disabled(!canAdopt(commitment))

            Text("The full version remains a figment of the original plan.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private func canAdopt(_ commitment: Commitment) -> Bool {
        guard store.isOverCapacity, newHours < commitment.estimatedHours else { return false }
        return !deliverable.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func adopt(_ commitment: Commitment) {
        store.adoptDeScope(
            commitmentID: commitment.id,
            newHours: newHours,
            newOutcome: deliverable.trimmingCharacters(in: .whitespacesAndNewlines)
        )
        dismiss()
    }

    private func formatHours(_ value: Double) -> String {
        value.truncatingRemainder(dividingBy: 1) == 0
            ? String(Int(value))
            : String(format: "%.1f", value)
    }
}