//
//  QuietHours.swift
//  Untitled2
//

import SwiftUI

/// The board protects the evening. A personal, on-device quiet-hours window:
/// during it the board shows a soft indigo banner and dims its own
/// add-commitment action. One tap lifts the guardrail for ten minutes —
/// 'Just flagging it' — which logs nothing. Never enforced on anyone else.
enum QuietHours {
    static let liftDuration: TimeInterval = 600

    /// Whether `now` falls in the configured window. Windows may cross
    /// midnight (18:00–08:00); a zero-length window guards nothing.
    static func isInWindow(startSeconds: Double, endSeconds: Double, now: Date = Date()) -> Bool {
        let calendar = Calendar.current
        let minutes = calendar.component(.hour, from: now) * 60
            + calendar.component(.minute, from: now)
        let start = Int(startSeconds) / 60
        let end = Int(endSeconds) / 60
        if start == end { return false }
        return start < end
            ? (minutes >= start && minutes < end)
            : (minutes >= start || minutes < end)
    }

    // MARK: DatePicker plumbing (window times are stored as seconds since midnight)

    static func date(fromSeconds seconds: Double) -> Date {
        let calendar = Calendar.current
        var components = calendar.dateComponents([.year, .month, .day], from: Date())
        components.hour = Int(seconds) / 3600
        components.minute = (Int(seconds) % 3600) / 60
        return calendar.date(from: components) ?? Date()
    }

    static func seconds(from date: Date) -> Double {
        let components = Calendar.current.dateComponents([.hour, .minute], from: date)
        return Double((components.hour ?? 0) * 3600 + (components.minute ?? 0) * 60)
    }

    static func timeLabel(fromSeconds seconds: Double) -> String {
        date(fromSeconds: seconds).formatted(
            .dateTime.hour(.defaultDigits(amPM: .abbreviated)).minute()
        )
    }
}

/// The soft indigo banner on the board. During the window it reads dry; once
/// lifted, it says so and for how long. Gone outside the window entirely.
struct QuietHoursBanner: View {
    let windowLabel: String
    let liftedMinutesLeft: Int?
    let onLift: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "moon.stars")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(.indigo)
                .frame(width: 30, height: 30)
                .background(Circle().fill(Color.indigo.opacity(0.12)))

            VStack(alignment: .leading, spacing: 3) {
                Text("QUIET HOURS · \(windowLabel)")
                    .font(.caption.weight(.bold))
                    .kerning(0.8)
                    .foregroundStyle(.indigo)

                Text(liftedMinutesLeft == nil
                     ? "Quiet hours. The plan can wait until morning."
                     : "Quiet hours lifted for \(liftedMinutesLeft!) min. Flagged, not logged.")
                    .font(.footnote)
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)

                if liftedMinutesLeft == nil {
                    Button(action: onLift) {
                        Text("Just flagging it")
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 6)
                    }
                    .background(Capsule().fill(Color.indigo.opacity(0.14)))
                    .foregroundStyle(.indigo)
                    .buttonStyle(.plain)
                    .accessibilityHint("Lifts quiet hours for ten minutes. Logs nothing.")
                }
            }

            Spacer(minLength: 0)
        }
        .padding(14)
        .background(Color.indigo.opacity(0.07))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .accessibilityElement(children: .combine)
    }
}
