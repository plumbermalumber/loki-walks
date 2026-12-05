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

/// The lock screen banner and Dynamic Island during a walk: a glowing badge for the activity,
/// a big rounded timer, one dry line of wit, and Pee and Poop buttons you can tap without unlocking.
struct LokiLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: LokiWalkAttributes.self) { context in
            LockScreenView(context: context)
                .activityBackgroundTint(Color.black.opacity(0.82))
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            let tint = Self.tint(context.attributes.kind)
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    HStack(spacing: 10) {
                        GlyphBadge(symbol: context.attributes.symbol, tint: tint, size: 40)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(context.attributes.kindTitle)
                                .font(.system(.headline, design: .rounded).weight(.bold))
                                .foregroundStyle(tint)
                            Text(context.attributes.dogName)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.white.opacity(0.7))
                                .lineLimit(1)
                        }
                    }
                    .padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    VStack(alignment: .trailing, spacing: 1) {
                        Text(timerInterval: context.attributes.start...Date.distantFuture, countsDown: false)
                            .font(.system(size: 26, weight: .heavy, design: .rounded))
                            .monospacedDigit()
                            .multilineTextAlignment(.trailing)
                            .frame(maxWidth: 100, alignment: .trailing)
                        Text(context.state.paused ? "Paused" : context.state.distanceText)
                            .font(.system(.caption, design: .rounded).weight(.bold))
                            .monospacedDigit()
                            .foregroundStyle(context.state.paused ? tint : .white.opacity(0.7))
                    }
                    .padding(.trailing, 4)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(spacing: 8) {
                        if !context.attributes.tagline.isEmpty {
                            Text(context.attributes.tagline)
                                .font(.system(.caption, design: .rounded).italic())
                                .foregroundStyle(.white.opacity(0.55))
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 4)
                        }
                        PottyButtons(state: context.state, tint: tint)
                    }
                }
            } compactLeading: {
                GlyphBadge(symbol: context.attributes.symbol, tint: tint, size: 24)
            } compactTrailing: {
                Text(timerInterval: context.attributes.start...Date.distantFuture, countsDown: false)
                    .font(.system(.body, design: .rounded).weight(.semibold))
                    .monospacedDigit()
                    .frame(maxWidth: 54)
                    .foregroundStyle(tint)
            } minimal: {
                GlyphBadge(symbol: context.attributes.symbol, tint: tint, size: 24)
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

/// The activity's symbol in a softly glowing tinted circle.
private struct GlyphBadge: View {
    let symbol: String
    let tint: Color
    let size: CGFloat

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.5, weight: .bold))
            .foregroundStyle(tint)
            .frame(width: size, height: size)
            .background(
                Circle().fill(RadialGradient(colors: [tint.opacity(0.35), tint.opacity(0.1)],
                                             center: .center, startRadius: 0, endRadius: size * 0.6))
            )
            .overlay(Circle().strokeBorder(tint.opacity(0.45), lineWidth: 1))
    }
}

private struct LockScreenView: View {
    let context: ActivityViewContext<LokiWalkAttributes>

    var body: some View {
        let tint = LokiLiveActivity.tint(context.attributes.kind)
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 14) {
                GlyphBadge(symbol: context.attributes.symbol, tint: tint, size: 50)
                VStack(alignment: .leading, spacing: 0) {
                    Text("\(context.attributes.kindTitle) · \(context.attributes.dogName)")
                        .font(.system(.subheadline, design: .rounded).weight(.bold))
                        .foregroundStyle(tint)
                        .lineLimit(1)
                    Text(timerInterval: context.attributes.start...Date.distantFuture, countsDown: false)
                        .font(.system(size: 36, weight: .heavy, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                }
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 2) {
                    if context.state.paused {
                        Text("Paused")
                            .font(.system(.headline, design: .rounded).weight(.bold))
                            .foregroundStyle(tint)
                    } else if !context.state.distanceText.isEmpty {
                        Text(context.state.distanceText)
                            .font(.system(.title3, design: .rounded).weight(.bold))
                            .monospacedDigit()
                            .foregroundStyle(.white)
                    }
                }
            }
            if !context.attributes.tagline.isEmpty {
                Text(context.attributes.tagline)
                    .font(.system(.caption, design: .rounded).italic())
                    .foregroundStyle(.white.opacity(0.55))
            }
            PottyButtons(state: context.state, tint: tint)
        }
        .padding(16)
    }
}

/// Two buttons that log a pee or poop without unlocking the phone, with a count once there is one.
private struct PottyButtons: View {
    let state: LokiWalkAttributes.ContentState
    let tint: Color

    var body: some View {
        if state.lastLogged.isEmpty {
            HStack(spacing: 10) {
                button("pee", "Pee", state.pees)
                button("poop", "Poop", state.poops)
            }
        } else {
            // A few seconds of "Pee logged" right after a tap, so you know it worked.
            Label(state.lastLogged, systemImage: "checkmark.circle.fill")
                .font(.system(.subheadline, design: .rounded).weight(.bold))
                .foregroundStyle(.black)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 9)
                .background(tint, in: Capsule())
                .transition(.scale.combined(with: .opacity))
        }
    }

    private func button(_ type: String, _ title: String, _ count: Int) -> some View {
        Button(intent: LiveBathroomIntent(type: type)) {
            HStack(spacing: 6) {
                PottyGlyph(symbol: type, size: 14, color: tint)
                Text(title).font(.system(.subheadline, design: .rounded).weight(.bold))
                if count > 0 {
                    Text("\(count)")
                        .font(.system(.caption, design: .rounded).weight(.heavy))
                        .monospacedDigit()
                        .padding(.horizontal, 6).padding(.vertical, 1)
                        .background(.white.opacity(0.18), in: Capsule())
                }
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 9)
            .background(.white.opacity(0.12), in: Capsule())
            .overlay(Capsule().strokeBorder(.white.opacity(0.15), lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}
