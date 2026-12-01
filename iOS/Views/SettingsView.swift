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

            Section("Privacy") {
                Label("Everything stays on your iPhone and Apple Watch.", systemImage: "lock.fill")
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
}
