//
//  RecapShare.swift
//  Untitled2
//
//  The weekly recap can leave the phone on the team's terms:
//  a preview of exactly what will be shared, then the standard
//  share sheet — as clean text or as an image. Nothing else.
//

import SwiftUI
import UIKit

// MARK: - Share sheet (preview first, standard share sheet second)

struct RecapShareSheet: View {
    @ObservedObject var store: CapacityStore
    @Environment(\.dismiss) private var dismiss

    @State private var format: RecapShareFormat = .text
    @State private var showActivity = false

    enum RecapShareFormat: String, CaseIterable, Identifiable {
        case text
        case image

        var id: String { rawValue }

        var label: String {
            switch self {
            case .text: return "Text"
            case .image: return "Image"
            }
        }

        var icon: String {
            switch self {
            case .text: return "doc.plaintext"
            case .image: return "photo"
            }
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    formatPicker
                    previewSection
                    shareButton
                    Text("Everything above is exactly what leaves the phone. No accounts, no uploads, no recipients pre-filled — and nothing the team has not already read on this screen.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 4)
                }
                .padding(.horizontal)
                .padding(.bottom, 24)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Share Recap")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            .sheet(isPresented: $showActivity) {
                ActivityView(items: activityItems)
                    .ignoresSafeArea()
            }
        }
    }

    // MARK: Format picker

    private var formatPicker: some View {
        Picker("Format", selection: $format) {
            ForEach(RecapShareFormat.allCases) { format in
                Label(format.label, systemImage: format.icon)
                    .tag(format)
            }
        }
        .pickerStyle(.segmented)
        .padding(.horizontal, 4)
    }

    // MARK: Preview — everything shared is shown first

    @ViewBuilder
    private var previewSection: some View {
        switch format {
        case .text:
            VStack(alignment: .leading, spacing: 8) {
                Text("EXACTLY WHAT WILL BE SHARED")
                    .font(.caption2.weight(.semibold))
                    .kerning(0.6)
                    .foregroundStyle(.secondary)

                Text(recapShareText)
                    .font(.footnote)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(.secondarySystemGroupedBackground))
            .clipShape(RoundedRectangle(cornerRadius: 20))
            .shadow(color: .black.opacity(0.05), radius: 8, y: 3)

        case .image:
            VStack(alignment: .leading, spacing: 8) {
                Text("EXACTLY WHAT WILL BE SHARED")
                    .font(.caption2.weight(.semibold))
                    .kerning(0.6)
                    .foregroundStyle(.secondary)

                if let image = renderedImage {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                        .shadow(color: .black.opacity(0.08), radius: 10, y: 4)
                } else {
                    Text("The image could not be rendered. Try the text format instead.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 4)
        }
    }

    private var shareButton: some View {
        Button {
            showActivity = true
        } label: {
            Label("Share", systemImage: "square.and.arrow.up")
                .font(.body.weight(.semibold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
        }
        .buttonStyle(.borderedProminent)
        .padding(.horizontal, 4)
    }

    // MARK: Share payload

    private var activityItems: [Any] {
        switch format {
        case .text:
            return [recapShareText]
        case .image:
            var items: [Any] = []
            if let image = renderedImage {
                items.append(image)
            }
            items.append("Weekly recap — \(store.teamName)")
            return items
        }
    }

    @MainActor
    private var renderedImage: UIImage? {
        let renderer = ImageRenderer(content: RecapShareCardView(store: store))
        renderer.scale = 3
        renderer.proposedSize = ProposedViewSize(width: 390, height: nil)
        return renderer.uiImage
    }

    // MARK: Text rendering of the recap

    private var recapShareText: String {
        var lines: [String] = []

        lines.append("WEEKLY RECAP — \(store.teamName)")
        lines.append(weekLabel)
        lines.append("")

        lines.append("HEADLINE")
        lines.append("- Debt reduced this week: \(store.debtReducedThisWeek > 0 ? "-\(fmt(store.debtReducedThisWeek))h" : "0h")")
        lines.append("- Removed or changed: \(store.decisionsThisWeek.count)")
        lines.append(store.isOverCapacity
            ? "- Remaining overload: +\(fmt(max(0, store.commitmentDebt)))h"
            : "- On plan: 0h. Nobody did anything heroic. Keep it that way.")
        lines.append("")

        lines.append("COMMITMENT DEBT")
        lines.append(debtSummaryLine)
        lines.append("")

        lines.append("WHAT CHANGED")
        if store.decisionsThisWeek.isEmpty {
            lines.append("Nothing was removed or changed this week. The plan simply continued, unchanged, into the weekend.")
        } else {
            for change in store.decisionsThisWeek {
                let reclaimed = change.hoursReclaimed > 0 ? " (\(fmt(change.hoursReclaimed))h reclaimed)" : ""
                lines.append("- \(typeLabel(change)) — \(change.title)\(reclaimed)")
            }
        }
        lines.append("")

        lines.append("CLOSING NOTE")
        lines.append(closingLine)
        lines.append("")
        lines.append("Prepared for \(store.teamName). It stays with the team.")

        return lines.joined(separator: "\n")
    }

    private var debtSummaryLine: String {
        let thisWeek = max(0, store.commitmentDebt)
        if let lastWeekRaw = store.lastWeekDebt {
            let lastWeek = max(0, lastWeekRaw)
            if lastWeek - thisWeek > 0.05 {
                return "Debt down \(fmt(lastWeek - thisWeek))h from last week. The team keeps receipts."
            }
            if thisWeek - lastWeek > 0.05 {
                return "Debt up \(fmt(thisWeek - lastWeek))h from last week. The plan grew again."
            }
            return "Debt level week over week. A stalemate, in writing."
        }
        return "First full week on the board. The history begins now."
    }

    private var closingLine: String {
        if !store.isOverCapacity {
            return "The plan fits within paid hours. Nobody did anything heroic. Keep it that way."
        }
        if store.debtUnchangedFromLastWeek {
            return "Debt unchanged again. The team has entered its assigned-tasks-only era. Management will notice at the next all-hands."
        }
        return "You planned \(fmt(store.committedHours)) hours into \(fmt(store.availableHours)). The plan was the problem."
    }

    private func typeLabel(_ commitment: Commitment) -> String {
        switch commitment.resolution?.type {
        case .dropped: return "Dropped"
        case .deferred: return "Deferred"
        case .reduced: return "Reduced"
        case nil: return "Changed"
        }
    }

    private var weekLabel: String {
        let calendar = Calendar.current
        let start = calendar.dateInterval(of: .weekOfYear, for: Date())?.start ?? Date()
        return "Week of \(start.formatted(date: .abbreviated, time: .omitted))"
    }

    private func fmt(_ value: Double) -> String {
        value.truncatingRemainder(dividingBy: 1) == 0
            ? String(Int(value))
            : String(format: "%.1f", value)
    }
}

// MARK: - The rendered report card (image format)

struct RecapShareCardView: View {
    @ObservedObject var store: CapacityStore

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            header
            headlineStats
            debtBlock
            changesBlock
            closingBlock
            footer
        }
        .padding(24)
        .frame(width: 390, alignment: .leading)
        .background(Color(.systemBackground))
        .environment(\.colorScheme, .light)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("WEEKLY RECAP")
                .font(.caption.weight(.bold))
                .kerning(1.2)
                .foregroundStyle(.indigo)
            Text(store.teamName)
                .font(.title2.weight(.bold))
            Text(weekLabel)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var headlineStats: some View {
        HStack(spacing: 10) {
            shareStat(value: store.debtReducedThisWeek > 0 ? "−\(fmt(store.debtReducedThisWeek))h" : "0h",
                      label: "Debt Reduced",
                      color: store.debtReducedThisWeek > 0 ? .green : .secondary)
            shareStat(value: "\(store.decisionsThisWeek.count)",
                      label: "Removed or Changed",
                      color: .indigo)
            shareStat(value: store.isOverCapacity ? "+\(fmt(max(0, store.commitmentDebt)))h" : "0h",
                      label: store.isOverCapacity ? "Overload Left" : "On Plan",
                      color: store.isOverCapacity ? .overload : .green)
        }
    }

    private var debtBlock: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("COMMITMENT DEBT")
                .font(.caption2.weight(.bold))
                .kerning(0.8)
                .foregroundStyle(.secondary)
            Text(debtSummaryLine)
                .font(.footnote)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }

    private var changesBlock: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("WHAT CHANGED")
                .font(.caption2.weight(.bold))
                .kerning(0.8)
                .foregroundStyle(.secondary)

            if store.decisionsThisWeek.isEmpty {
                Text("Nothing was removed or changed this week. The plan simply continued, unchanged, into the weekend.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(store.decisionsThisWeek) { change in
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: changeIcon(change))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(changeColor(change))
                            .frame(width: 20)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(change.title)
                                .font(.footnote.weight(.medium))
                                .lineLimit(1)
                            Text(typeLabel(change).uppercased())
                                .font(.caption2.weight(.bold))
                                .kerning(0.6)
                                .foregroundStyle(changeColor(change))
                        }
                        Spacer()
                        if change.hoursReclaimed > 0 {
                            Text("−\(fmt(change.hoursReclaimed))h")
                                .font(.footnote.weight(.semibold).monospacedDigit())
                                .foregroundStyle(.green)
                        }
                    }
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }

    private var closingBlock: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("CLOSING NOTE")
                .font(.caption2.weight(.bold))
                .kerning(0.8)
                .foregroundStyle(.secondary)
            Text(closingLine)
                .font(.body.weight(.medium))
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var footer: some View {
        Text("Prepared for \(store.teamName). It stays with the team.")
            .font(.caption2)
            .foregroundStyle(.secondary)
    }

    // MARK: Helpers (same copy as the on-screen recap)

    private var debtSummaryLine: String {
        let thisWeek = max(0, store.commitmentDebt)
        if let lastWeekRaw = store.lastWeekDebt {
            let lastWeek = max(0, lastWeekRaw)
            if lastWeek - thisWeek > 0.05 {
                return "Debt down \(fmt(lastWeek - thisWeek))h from last week. The team keeps receipts."
            }
            if thisWeek - lastWeek > 0.05 {
                return "Debt up \(fmt(thisWeek - lastWeek))h from last week. The plan grew again."
            }
            return "Debt level week over week. A stalemate, in writing."
        }
        return "First full week on the board. The history begins now."
    }

    private var closingLine: String {
        if !store.isOverCapacity {
            return "The plan fits within paid hours. Nobody did anything heroic. Keep it that way."
        }
        if store.debtUnchangedFromLastWeek {
            return "Debt unchanged again. The team has entered its assigned-tasks-only era. Management will notice at the next all-hands."
        }
        return "You planned \(fmt(store.committedHours)) hours into \(fmt(store.availableHours)). The plan was the problem."
    }

    private func typeLabel(_ commitment: Commitment) -> String {
        switch commitment.resolution?.type {
        case .dropped: return "Dropped"
        case .deferred: return "Deferred"
        case .reduced: return "Reduced"
        case nil: return "Changed"
        }
    }

    private func changeIcon(_ commitment: Commitment) -> String {
        switch commitment.resolution?.type {
        case .dropped: return "xmark.circle"
        case .deferred: return "calendar.badge.clock"
        case .reduced: return "slider.horizontal.3"
        case nil: return "questionmark.circle"
        }
    }

    private func changeColor(_ commitment: Commitment) -> Color {
        switch commitment.resolution?.type {
        case .dropped: return .overload
        case .deferred: return .indigo
        case .reduced: return .green
        case nil: return .secondary
        }
    }

    private func shareStat(value: String, label: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(value)
                .font(.headline.monospacedDigit())
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(label)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(2)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private var weekLabel: String {
        let calendar = Calendar.current
        let start = calendar.dateInterval(of: .weekOfYear, for: Date())?.start ?? Date()
        return "Week of \(start.formatted(date: .abbreviated, time: .omitted))"
    }

    private func fmt(_ value: Double) -> String {
        value.truncatingRemainder(dividingBy: 1) == 0
            ? String(Int(value))
            : String(format: "%.1f", value)
    }
}

// MARK: - Standard share sheet

struct ActivityView: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}