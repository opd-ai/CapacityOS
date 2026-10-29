//
//  FakeMetrics.swift
//  Untitled2
//

import SwiftUI

// MARK: - Synergy meter

/// A corporate-metrics decoration that rises as the team collectively declines work:
/// drops, defers, de-scopes, and agreements held. It measures nothing and rewards
/// no one individually — the team level is the only level it has.
struct SynergyMeterCard: View {
    @ObservedObject var store: CapacityStore

    private var percent: Int { store.synergyPercent }

    private var headline: (value: String, status: String, statusColor: Color) {
        if percent == 0 {
            return ("0%", "awaiting its first decline", .secondary)
        }
        if store.synergyIsClimbing {
            return ("\(percent)%", "and climbing", .green)
        }
        return ("\(percent)%", "holding steady", .secondary)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Image(systemName: "gauge.with.needle")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.indigo)
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(Color.indigo.opacity(0.12)))

                VStack(alignment: .leading, spacing: 1) {
                    Text("SYNERGY METER")
                        .font(.caption.weight(.bold))
                        .kerning(0.8)
                        .foregroundStyle(.secondary)
                    Text("a team metric that only knows one direction")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                Spacer(minLength: 8)

                HStack(spacing: 3) {
                    ForEach(0..<3, id: \.self) { index in
                        let filled = percent >= (index + 1) * 30
                        Image(systemName: filled ? "star.fill" : "star")
                            .font(.caption2)
                            .foregroundStyle(filled ? .yellow : Color.secondary.opacity(0.4))
                    }
                }
            }

            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text("Synergy:")
                    .font(.footnote.weight(.medium))
                Text(headline.value)
                    .font(.system(size: 32, weight: .bold, design: .monospaced))
                    .foregroundStyle(.indigo)
                Text(headline.status)
                    .font(.footnote)
                    .foregroundStyle(headline.statusColor)
            }

            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.indigo.opacity(0.12))
                    Capsule()
                        .fill(Color.indigo)
                        .frame(width: max(6, proxy.size.width * Double(percent) / 100))
                }
            }
            .frame(height: 10)
            .animation(.spring(response: 0.5, dampingFraction: 0.8), value: percent)

            Text("Fed by drops, defers, de-scopes, and agreements held this week. It has never gone down. That is not an oversight.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .shadow(color: .black.opacity(0.04), radius: 6, y: 2)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Heroics alert

/// A deadpan warning when the plan depends on unpaid overtime: committed hours far
/// exceeding stated capacity while overdue work is still outstanding. The alert
/// targets the plan, never the people.
struct HeroicsAlertCard: View {
    @ObservedObject var store: CapacityStore

    private var message: String {
        let debt = store.commitmentDebt
        let debtText = debt.truncatingRemainder(dividingBy: 1) == 0
            ? String(Int(debt))
            : String(format: "%.1f", debt)
        let count = store.overdueCommitments.count
        return "The plan depends on unpaid overtime. Committed hours exceed stated capacity by \(debtText)h, and \(count) overdue \(count == 1 ? "item is" : "items are") still waiting. Heroics are now load-bearing."
    }

    var body: some View {
        if store.heroicsDetected {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "exclamationmark.triangle")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Color.overload)
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(Color.overload.opacity(0.12)))

                VStack(alignment: .leading, spacing: 3) {
                    Text("HEROICS DETECTED")
                        .font(.caption.weight(.bold))
                        .kerning(0.8)
                        .foregroundStyle(Color.overload)
                    Text(message)
                        .font(.footnote)
                        .foregroundStyle(.primary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 0)
            }
            .padding(14)
            .background(Color(.secondarySystemGroupedBackground))
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .shadow(color: .black.opacity(0.04), radius: 6, y: 2)
            .accessibilityElement(children: .combine)
        }
    }
}