import SwiftUI

struct SettingsView: View {
    @AppStorage(Units.key) private var metric = false
    @AppStorage("walkerName") private var walkerName = ""
    @AppStorage(Reminders.enabledKey) private var remindersOn = false
    @AppStorage(Reminders.hoursKey) private var reminderHours = 5

    @State private var watchStatus = WatchLauncher.status()
    @State private var notificationsBlocked = false

    var body: some View {
        Form {
            Section("Units") {
                Picker("Distance and weight", selection: $metric) {
                    Text("Miles and pounds").tag(false)
                    Text("Kilometers and kilograms").tag(true)
                }
                .pickerStyle(.inline)
                .labelsHidden()
            }

            Section {
                TextField("Your name (optional)", text: $walkerName)
            } header: {
                Text("You")
            } footer: {
                Text("Shown on walks you log, so it's clear who took the dog out.")
            }

            Section {
                Toggle("Gentle reminders", isOn: $remindersOn)
                if remindersOn {
                    Stepper("Nudge after \(reminderHours) hours without an outing", value: $reminderHours, in: 2...10)
                }
                if notificationsBlocked {
                    Text("Notifications are off for LOKI. Turn them on in the Settings app, under Notifications.")
                        .font(.footnote).foregroundStyle(Color.lokiCoral)
                }
            } header: {
                Text("Reminders")
            } footer: {
                Text("At most two a day: one if it's been a while since the last outing, one at 6 PM if today's goal isn't met. Never before 8 AM or after 9 PM.")
            }

            Section {
                HStack {
                    Image(systemName: "applewatch")
                        .foregroundStyle(watchStatus.canStartOnWatch ? Color.lokiMint : Color.secondary)
                    Text(watchStatus.summary)
                }
                Button("Check again") { watchStatus = WatchLauncher.status() }
            } header: {
                Text("Apple Watch")
            } footer: {
                Text("If LOKI won't install on your watch, the watch has to be paired with your Mac in Xcode first. Turn off any VPN on the iPhone while pairing.")
            }

            if FeatureFlags.supportEnabled {
                Section {
                    supportLink("Contact support", systemImage: "envelope.fill", subject: "LOKI support")
                    supportLink("Report a bug", systemImage: "ladybug.fill", subject: "LOKI bug report")
                    supportLink("Suggest a feature", systemImage: "lightbulb.fill", subject: "LOKI feature idea")
                } header: {
                    Text("Help and feedback")
                } footer: {
                    Text("Opens an email. Nothing is sent unless you press send, and only what you write.")
                }
            }

            Section {
                Button { RecallSound.shared.play() } label: {
                    Label("Play recall sound", systemImage: "speaker.wave.2.fill")
                }
                NavigationLink { RecallGuideView() } label: {
                    Label("How to train your dog to come to it", systemImage: "graduationcap.fill")
                }
            } header: {
                Text("Recall sound")
            } footer: {
                Text("One consistent sound that means \"come back for a treat\". It's also on the iPhone's live walk screen. (A watch speaker isn't loud enough for it.)")
            }

            Section("About exercise goals") {
                Text(Disclaimers.exercise).font(.footnote).foregroundStyle(.secondary)
            }

            Section("Privacy") {
                Label("Your data stays on your devices and in your own private iCloud. We never see it.", systemImage: "lock.fill")
                Label(DataController.shared.iCloudSync ? "iCloud sync is on. A new iPhone gets everything back." : "iCloud sync is off. Sign in to iCloud in the Settings app to back up LOKI.", systemImage: "icloud.fill")
                Label("No accounts, no servers, no ads, no tracking.", systemImage: "hand.raised.fill")
                Label("No AI is used anywhere in LOKI.", systemImage: "sparkles")
                Label("Location is only used during a walk to measure distance.", systemImage: "location.fill")
            }
            .font(.subheadline)

            Section {
                Text("LOKI \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "") alpha")
                    .foregroundStyle(.secondary)
            }
        }
        .scrollContentBackground(.hidden)
        .background(GlowBackground(colors: [.lokiSky, .lokiMint, .lokiLilac]))
        .navigationTitle("Settings")
        .onChange(of: remindersOn) { _, on in
            Task {
                if on {
                    let allowed = await Reminders.requestPermission()
                    notificationsBlocked = !allowed
                }
                await MainActor.run { Reminders.reschedule() }
            }
        }
        .onChange(of: reminderHours) { _, _ in Reminders.reschedule() }
        .onChange(of: metric) { _, _ in PhoneSync.shared.pushSnapshot() }
        .onAppear { watchStatus = WatchLauncher.status() }
    }

    @ViewBuilder
    private func supportLink(_ title: String, systemImage: String, subject: String) -> some View {
        if let url = FeatureFlags.supportURL(subject: subject) {
            Link(destination: url) { Label(title, systemImage: systemImage) }
        }
    }
}

/// Switches for features that are built but not turned on yet.
enum FeatureFlags {
    /// Help and feedback (contact support, report a bug, suggest a feature).
    /// Off until there's a support address. Set `supportEmail` and flip this to true.
    static let supportEnabled = false
    static let supportEmail = ""

    static func supportURL(subject: String) -> URL? {
        guard !supportEmail.isEmpty else { return nil }
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        var parts = URLComponents()
        parts.scheme = "mailto"
        parts.path = supportEmail
        parts.queryItems = [URLQueryItem(name: "subject", value: "\(subject) (v\(version))")]
        return parts.url
    }
}

struct RecallGuideView: View {
    var body: some View {
        List {
            Section {
                ForEach(Array(RecallGuide.steps.enumerated()), id: \.offset) { index, step in
                    HStack(alignment: .top, spacing: 12) {
                        Text("\(index + 1)")
                            .font(.headline)
                            .foregroundStyle(Color.lokiSky)
                            .frame(width: 28, height: 28)
                            .background(Color.lokiSky.opacity(0.16), in: Circle())
                        Text(step).font(.subheadline)
                    }
                    .padding(.vertical, 4)
                }
            } footer: {
                Text(RecallGuide.caveat)
            }
            Section {
                Button { RecallSound.shared.play() } label: {
                    Label("Play the sound", systemImage: "speaker.wave.2.fill")
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(GlowBackground(colors: [.lokiSky, .lokiMint, .lokiLilac]))
        .navigationTitle("Recall training")
    }
}
