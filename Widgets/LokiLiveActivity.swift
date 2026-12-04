import ActivityKit
import SwiftUI
import WidgetKit
import AppIntents

@main
struct LokiWidgets: WidgetBundle {
    var body: some Widget {
        LokiLiveActivity()
        PottyWidget()
        MoodWidget()
        AllInOneWidget()
    }
}

/// The lock screen banner and Dynamic Island during a walk on the iPhone,
/// with the timer counting up, like Apple's workouts.
struct LokiLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: LokiWalkAttributes.self) { context in
            LockScreenView(context: context)
                .activityBackgroundTint(Color.black.opacity(0.8))
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            let tint = Self.tint(context.attributes.kind)
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label(context.attributes.kindTitle, systemImage: context.attributes.symbol)
                        .font(.headline)
                        .foregroundStyle(tint)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text(timerInterval: context.attributes.start...Date.distantFuture, countsDown: false)
                        .font(.title3.weight(.heavy))
                        .monospacedDigit()
                        .multilineTextAlignment(.trailing)
                        .frame(maxWidth: 90)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(spacing: 8) {
                        HStack {
                            Text(context.attributes.dogName).font(.subheadline.weight(.semibold))
                            Spacer()
                            Text(context.state.paused ? "Paused" : context.state.distanceText)
                                .font(.subheadline.weight(.bold)).monospacedDigit()
                        }
                        PottyButtons(state: context.state)
                    }
                }
            } compactLeading: {
                Image(systemName: context.attributes.symbol).foregroundStyle(tint)
            } compactTrailing: {
                Text(timerInterval: context.attributes.start...Date.distantFuture, countsDown: false)
                    .monospacedDigit()
                    .frame(maxWidth: 52)
                    .foregroundStyle(tint)
            } minimal: {
                Image(systemName: context.attributes.symbol).foregroundStyle(tint)
            }
            .keylineTint(tint)
        }
    }

    static func tint(_ kind: String) -> Color {
        switch kind {
        case "jog": return Color(red: 1, green: 0.75, blue: 0.54)
        case "play": return Color(red: 0.62, green: 0.8, blue: 1)
        default: return Color(red: 0.56, green: 0.89, blue: 0.75)
        }
    }
}

private struct LockScreenView: View {
    let context: ActivityViewContext<LokiWalkAttributes>

    var body: some View {
        let tint = LokiLiveActivity.tint(context.attributes.kind)
        VStack(spacing: 12) {
        HStack(spacing: 14) {
            Image(systemName: context.attributes.symbol)
                .font(.title2.weight(.semibold))
                .foregroundStyle(tint)
                .frame(width: 48, height: 48)
                .background(tint.opacity(0.18), in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text("\(context.attributes.kindTitle) · \(context.attributes.dogName)")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(tint)
                Text(timerInterval: context.attributes.start...Date.distantFuture, countsDown: false)
                    .font(.system(size: 34, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.white)
            }
            Spacer()
            if context.state.paused {
                Text("Paused")
                    .font(.headline.weight(.bold))
                    .foregroundStyle(tint)
            } else if !context.state.distanceText.isEmpty {
                Text(context.state.distanceText)
                    .font(.title3.weight(.bold))
                    .monospacedDigit()
                    .foregroundStyle(.white)
            }
        }
        PottyButtons(state: context.state)
        }
        .padding(16)
    }
}

/// Two buttons that log a pee or poop without unlocking the phone. Shows how many so far.
private struct PottyButtons: View {
    let state: LokiWalkAttributes.ContentState
    private let lilac = Color(red: 0.82, green: 0.74, blue: 1)

    var body: some View {
        if state.lastLogged.isEmpty {
            HStack(spacing: 10) {
                button("pee", "Pee", "drop.fill", state.pees)
                button("poop", "Poop", "circle.fill", state.poops)
            }
        } else {
            // A few seconds of "Pee logged ✓" right after a tap, so you know it worked.
            Label(state.lastLogged, systemImage: "checkmark.circle.fill")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(.black)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .background(Color(red: 0.56, green: 0.89, blue: 0.75), in: Capsule())
                .transition(.scale.combined(with: .opacity))
        }
    }

    private func button(_ type: String, _ title: String, _ symbol: String, _ count: Int) -> some View {
        Button(intent: LiveBathroomIntent(type: type)) {
            HStack(spacing: 6) {
                Image(systemName: symbol).font(.subheadline.weight(.bold))
                Text(count > 0 ? "\(title) · \(count)" : title).font(.subheadline.weight(.bold))
            }
            .foregroundStyle(lilac)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .background(lilac.opacity(0.18), in: Capsule())
        }
        .buttonStyle(.plain)
    }
}
