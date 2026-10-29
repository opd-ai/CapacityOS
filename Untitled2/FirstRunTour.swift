//
//  FirstRunTour.swift
//  Untitled2
//
//  Shown once, on the very first launch, before team setup. One tap on Skip
//  and it is never shown again. No accounts, no data collection, no employers.
//

import SwiftUI

// MARK: - Tour card model

private struct TourCard {
    let icon: String
    let title: String
    let body: String
}

// MARK: - First-run tour

struct FirstRunTourView: View {
    /// Called when the tour ends — via Skip or the final card — and it will
    /// never appear again.
    var onFinish: () -> Void

    @State private var page = 0

    private let cards: [TourCard] = [
        TourCard(
            icon: "gauge.with.needle",
            title: "The board that adds it up",
            body: "Hours available, hours committed, and the difference. We call the difference Commitment Debt. It is arithmetic, not motivation."
        ),
        TourCard(
            icon: "list.slash",
            title: "Stop work on purpose",
            body: "The not-doing list keeps dropped work dropped. Stopping things is the most productive thing a team can do — this makes it official."
        ),
        TourCard(
            icon: "hand.raised",
            title: "Rules with teeth",
            body: "Agreements are the no-new-work rules. Once a week they ask a single question: did we hold this? It is the only KPI here with a soul."
        ),
        TourCard(
            icon: "key",
            title: "Circles, no bosses",
            body: "Circles are team-owned with no manager role. Keys are generated on your phone; messages go phone-to-phone."
        )
    ]

    private var isLastCard: Bool { page == cards.count - 1 }

    var body: some View {
        ZStack {
            Color(.systemGroupedBackground)
                .ignoresSafeArea()

            VStack(spacing: 0) {
                HStack {
                    Spacer()
                    Button("Skip") {
                        onFinish()
                    }
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 24)
                .padding(.top, 12)

                TabView(selection: $page) {
                    ForEach(cards.indices, id: \.self) { index in
                        TourCardView(card: cards[index])
                            .tag(index)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .always))
                .indexViewStyle(.page(backgroundDisplayMode: .always))

                Button {
                    if isLastCard {
                        onFinish()
                    } else {
                        withAnimation(.snappy) {
                            page += 1
                        }
                    }
                } label: {
                    Text(isLastCard ? "Set up the team" : "Continue")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(Color.indigo)
                        .foregroundStyle(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 24)
                .padding(.bottom, 28)
            }
        }
    }
}

// MARK: - Single card

private struct TourCardView: View {
    let card: TourCard

    var body: some View {
        VStack(spacing: 28) {
            Image(systemName: card.icon)
                .font(.system(size: 64, weight: .light))
                .foregroundStyle(.indigo)
                .frame(width: 140, height: 140)
                .background(Color.indigo.opacity(0.10))
                .clipShape(RoundedRectangle(cornerRadius: 32))

            Text(card.title)
                .font(.title.bold())
                .multilineTextAlignment(.center)

            Text(card.body)
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
        }
        .padding(.horizontal, 24)
    }
}

#Preview {
    FirstRunTourView(onFinish: {})
}
