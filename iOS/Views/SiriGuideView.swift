import SwiftUI
import SwiftData
import AppIntents

/// A plain how-to for talking to LOKI through Siri, with the dog's real name in the examples.
struct SiriGuideView: View {
    @Query(sort: \Dog.createdAt) private var dogs: [Dog]

    private var name: String { dogs.first?.name ?? "Loki" }

    private var groups: [(title: String, symbol: String, tint: Color, lines: [String])] {
        [
            ("Walks", "figure.walk", .lokiMint, [
                "Walk \(name) with LOKI",
                "Take \(name) out with LOKI",
                "End the walk in LOKI",
                "We're home in LOKI"
            ]),
            ("Pee and poop", "drop.fill", .lokiGold, [
                "Log a LOKI pee",
                "Log a LOKI poop",
                "\(name) peed in LOKI",
                "\(name) pooped in LOKI"
            ]),
            ("Play and jogs", "tennisball.fill", .lokiPeach, [
                "Log a LOKI play",
                "Play with \(name) in LOKI",
                "Start a LOKI jog"
            ]),
            ("Mood", "heart.fill", .lokiCoral, [
                "Log a happy mood in LOKI",
                "My dog seems tired in LOKI",
                "Log \(name) mood in LOKI",
                "Log mood in LOKI"
            ]),
            ("Questions", "questionmark.bubble.fill", .lokiSky, [
                "When did my dog last pee in LOKI",
                "LOKI last poop"
            ])
        ]
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Hands free with Siri").font(.title2.weight(.heavy))
                    Text("Leash in one hand, bag in the other? Just say \"Hey Siri\" or \"Siri\", then one of these. Works on iPhone, Apple Watch and AirPods. Nothing to set up.")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
                .glassCard(radius: 22)

                ForEach(Array(groups.enumerated()), id: \.offset) { _, group in
                    VStack(alignment: .leading, spacing: 10) {
                        Label(group.title, systemImage: group.symbol)
                            .font(.headline).foregroundStyle(group.tint)
                        ForEach(group.lines, id: \.self) { line in
                            HStack(alignment: .top, spacing: 8) {
                                Image(systemName: "mic.fill").font(.caption).foregroundStyle(.secondary).padding(.top, 3)
                                Text("\u{201C}\(line)\u{201D}").font(.body.weight(.medium))
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
                    .glassCard(radius: 22)
                }

                VStack(alignment: .leading, spacing: 8) {
                    Label("Just \"Siri, log a pee\"", systemImage: "wand.and.stars")
                        .font(.headline).foregroundStyle(Color.lokiGold)
                    Text("Apple makes every app phrase include the app's name. To skip it, make your own shortcut once:")
                    Text("1. Open the Shortcuts app and tap +.")
                    Text("2. Search LOKI, pick Log a bathroom break, and set Type to pee.")
                    Text("3. Name the shortcut \"Log a pee\".")
                    Text("Now \"Siri, log a pee\" works on your iPhone and Apple Watch. Do the same for \"Log a poop\".")
                    Text("On a walk you can also Double Tap for a pee, or flick your wrist twice for a poop (turn flicks on in the watch app's dog menu).")
                        .foregroundStyle(.secondary)
                }
                .font(.subheadline)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
                .glassCard(radius: 22)

                VStack(alignment: .leading, spacing: 8) {
                    Label("Tips", systemImage: "lightbulb.fill").font(.headline).foregroundStyle(Color.lokiLilac)
                    Text("Say it your way. Siri understands lots of versions, like \"log a pee in LOKI\" or \"LOKI pee\".")
                    Text("Use your dog's name. Siri learns every dog you add. With one dog, you can skip the name.")
                    Text("Siri always says what it logged, so you know it worked. Made a mistake? Delete it on the Today page.")
                    Text("Siri must be on: iPhone Settings, then Apple Intelligence & Siri.")
                }
                .font(.subheadline)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
                .glassCard(radius: 22)

                VStack(alignment: .leading, spacing: 8) {
                    Text("Want a button instead? Add any of these to the Shortcuts app, your Home Screen or the Action button.")
                        .font(.subheadline).foregroundStyle(.secondary)
                    ShortcutsLink()
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
                .glassCard(radius: 22)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .background(GlowBackground(colors: [.lokiSky, .lokiMint, .lokiLilac]))
        .navigationTitle("Siri")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
    }
}
