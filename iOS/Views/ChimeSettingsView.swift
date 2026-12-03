import SwiftUI
import UserNotifications

/// Settings for the walk timer chime: when, how often, and how it sounds.
struct ChimeSettingsView: View {
    @State private var settings = ChimeSettings.load()
    @State private var custom = false
    @State private var testSent = false
    @State private var blocked = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("A gentle nudge").font(.title2.weight(.heavy))
                    Text("A soft chime and tap during a walk, jog or play time, so you know when it's been long enough. Works on iPhone and Apple Watch.")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
                .glassCard(radius: 22)

                card("When", "timer", tint: .lokiMint) {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
                        chip("Off", selected: settings.minutes == 0 && !custom) { custom = false; settings.minutes = 0 }
                        ForEach([5, 10, 15, 20, 30, 45], id: \.self) { m in
                            chip("\(m) min", selected: settings.minutes == m && !custom) { custom = false; settings.minutes = m }
                        }
                        chip("Custom", selected: custom) {
                            custom = true
                            if settings.minutes == 0 { settings.minutes = 25 }
                        }
                    }
                    if custom {
                        Stepper("\(settings.minutes) minutes", value: $settings.minutes, in: 1...180)
                            .font(.subheadline.weight(.semibold))
                    }
                    if settings.minutes > 0 {
                        GlassSegmented(options: [false, true], selection: $settings.repeats,
                                       title: { $0 ? "Every \(settings.minutes) min" : "Just once" })
                    }
                }

                if settings.minutes > 0 {
                    card("For", "pawprint.fill", tint: .lokiPeach) {
                        Toggle("Walks", isOn: $settings.walks)
                        Toggle("Jogs", isOn: $settings.jogs)
                        Toggle("Play time", isOn: $settings.play)
                    }

                    card("How it feels", "bell.fill", tint: .lokiLilac) {
                        Toggle("Chime", isOn: $settings.sound)
                        Toggle("Tap", isOn: $settings.vibrate)
                        Text("LOKI uses each device's own settings, so it's never louder than you expect. On iPhone it sounds and vibrates like your other notifications, and the silent switch makes it a tap only. On Apple Watch, silent mode makes it a tap only.")
                            .font(.caption).foregroundStyle(.secondary)
                        if !settings.sound && !settings.vibrate {
                            Text("With both off, you'll only see a quiet banner.")
                                .font(.caption.weight(.semibold)).foregroundStyle(Color.lokiCoral)
                        }
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Button {
                            Task { await test() }
                        } label: {
                            Label(testSent ? "Coming in 5 seconds..." : "Try it", systemImage: "play.circle.fill")
                                .font(.headline)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                        }
                        .buttonStyle(.plain)
                        .glassCard(radius: 18)
                        .disabled(testSent)
                        Text(blocked ? "Notifications are off for LOKI. Turn them on in the Settings app, under Notifications, LOKI." :
                                "Lock your iPhone after tapping to hear it the way it'll sound on a walk.")
                            .font(.caption).foregroundStyle(blocked ? Color.lokiCoral : .secondary)
                    }
                }
            }
            .padding(16)
            .padding(.bottom, 30)
            .animation(.snappy, value: settings.minutes)
            .animation(.snappy, value: custom)
        }
        .background(GlowBackground(colors: [.lokiMint, .lokiLilac, .lokiSky]))
        .navigationTitle("Walk timer chime")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .onAppear { custom = settings.minutes > 0 && !ChimeSettings.presets.prefix(6).contains(settings.minutes) }
        .onChange(of: settings) { _, value in
            value.save()
            PhoneSync.shared.pushSnapshot()
        }
        .sensoryFeedback(.selection, trigger: settings.minutes)
    }

    private func test() async {
        let center = UNUserNotificationCenter.current()
        var status = await center.notificationSettings().authorizationStatus
        if status == .notDetermined {
            _ = try? await center.requestAuthorization(options: [.alert, .sound, .badge])
            status = await center.notificationSettings().authorizationStatus
        }
        guard status == .authorized || status == .provisional else { blocked = true; return }
        let content = UNMutableNotificationContent()
        content.title = "\(settings.minutes) minutes"
        content.body = "This is how the chime feels. Nice and easy."
        content.sound = settings.sound ? .default : nil
        content.threadIdentifier = "chime"
        try? await center.add(UNNotificationRequest(identifier: "chime.test",
                                         content: content,
                                         trigger: UNTimeIntervalNotificationTrigger(timeInterval: 5, repeats: false)))
        testSent = true
        try? await Task.sleep(for: .seconds(6))
        testSent = false
    }

    private func chip(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline.weight(.bold))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .foregroundStyle(selected ? Color.black.opacity(0.8) : Color.primary)
                .background(selected ? Color.lokiMint : Color.white.opacity(0.07),
                            in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func card<Content: View>(_ title: String, _ symbol: String, tint: Color,
                                     @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(title, systemImage: symbol).font(.headline).foregroundStyle(tint)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .glassCard(radius: 22)
    }
}
