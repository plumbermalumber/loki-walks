import SwiftUI
import PhotosUI
import UserNotifications

struct SettingsView: View {
    @AppStorage(Units.key) private var metric = false
    @AppStorage("walkerName") private var walkerName = ""

    @State private var watchStatus = WatchLauncher.status()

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
                NavigationLink { NotificationSettingsView() } label: {
                    Label("Notifications", systemImage: "bell.badge.fill")
                }
                NavigationLink { HouseholdView() } label: {
                    Label("Household sharing", systemImage: "person.2.fill")
                }
                NavigationLink { AppearanceView() } label: {
                    Label("Appearance", systemImage: "paintpalette.fill")
                }
                NavigationLink { AccessibilitySettingsView() } label: {
                    Label("Accessibility", systemImage: "accessibility")
                }
                NavigationLink { AboutView() } label: {
                    Label("About LOKI", systemImage: "pawprint.circle.fill")
                }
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

            Section {
                NavigationLink { SupportView() } label: {
                    Label("Help, feedback and privacy", systemImage: "questionmark.bubble.fill")
                }
            }

            AISettingsSection()

            Section("About exercise goals") {
                Text(Disclaimers.exercise).font(.footnote).foregroundStyle(.secondary)
            }

            Section("Privacy") {
                Label("Your data stays on your devices and in your own private iCloud. If you share with your household, it's encrypted first, so we can't read it.", systemImage: "lock.fill")
                Label(DataController.shared.iCloudSync ? "iCloud sync is on. A new iPhone gets everything back." : "iCloud sync is off. Sign in to iCloud in the Settings app to back up LOKI.", systemImage: "icloud.fill")
                Label("No accounts, no servers, no ads, no tracking.", systemImage: "hand.raised.fill")
                Label("AI helpers are off unless you turn them on. When on, they run only on this iPhone. Nothing is uploaded.", systemImage: "sparkles")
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


/// Every notification type, each with its own switch.
struct NotificationSettingsView: View {
    @State private var toggles: [Reminders.Kind: Bool] = [:]
    @State private var dailyTime = Date()
    @AppStorage(Reminders.hoursKey) private var idleHours = 5
    @State private var blocked = false

    var body: some View {
        Form {
            if blocked {
                Section {
                    Text("Notifications are off for LOKI. Turn them on in the Settings app, under Notifications, LOKI.")
                        .font(.footnote).foregroundStyle(Color.lokiCoral)
                    Button("Open Settings") {
                        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                    }
                }
            }
            Section {
                ForEach([Reminders.Kind.daily, .goal, .streak, .idle, .weekly]) { kind in
                    toggle(kind)
                    if kind == .daily, toggles[.daily] == true {
                        DatePicker("Time", selection: $dailyTime, displayedComponents: .hourAndMinute)
                    }
                    if kind == .idle, toggles[.idle] == true {
                        Stepper("After \(idleHours) hours", value: $idleHours, in: 2...10)
                    }
                }
            } header: {
                Text("Walks")
            }
            Section {
                ForEach([Reminders.Kind.vaccines, .birthdays]) { kind in toggle(kind) }
            } header: {
                Text("Health and special days")
            } footer: {
                Text("Never before 8 AM or after 9 PM. Turn off any you don't want.")
            }
        }
        .scrollContentBackground(.hidden)
        .background(GlowBackground(colors: [.lokiButter, .lokiMint, .lokiSky]))
        .navigationTitle("Notifications")
        .onAppear {
            for kind in Reminders.Kind.allCases { toggles[kind] = Reminders.isOn(kind) }
            let minutes = Reminders.dailyMinutes
            dailyTime = Calendar.current.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: .now) ?? .now
            UNUserNotificationCenter.current().getNotificationSettings { settings in
                DispatchQueue.main.async { blocked = settings.authorizationStatus == .denied }
            }
        }
        .onChange(of: dailyTime) { _, time in
            let parts = Calendar.current.dateComponents([.hour, .minute], from: time)
            UserDefaults.standard.set((parts.hour ?? 17) * 60 + (parts.minute ?? 0), forKey: Reminders.dailyTimeKey)
            Reminders.reschedule()
        }
        .onChange(of: idleHours) { _, _ in Reminders.reschedule() }
    }

    private func toggle(_ kind: Reminders.Kind) -> some View {
        Toggle(isOn: Binding(
            get: { toggles[kind] ?? kind.defaultOn },
            set: { on in
                withAnimation { toggles[kind] = on }
                UserDefaults.standard.set(on, forKey: kind.key)
                Task {
                    if on { _ = await Reminders.requestPermission() }
                    await MainActor.run { Reminders.reschedule() }
                }
            })) {
            VStack(alignment: .leading, spacing: 2) {
                Text(kind.title)
                Text(kind.detail).font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}

/// What LOKI is, and why.
struct AboutView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Image(systemName: "pawprint.circle.fill")
                    .font(.system(size: 56))
                    .foregroundStyle(Color.lokiMint)
                    .frame(maxWidth: .infinity)
                    .accessibilityHidden(true)
                Text("Dogs deserve a health app too.")
                    .font(.title.weight(.heavy))
                Text("We count our own steps, track our sleep and keep our records ready for the doctor. LOKI does the same for the dog who's been walking beside you the whole time. It's a gentle motivator and an honest tracker: walks, play, bathroom breaks, weight, vaccines, all in one place, ready to share with the vet or the sitter.")
                    .font(.body)
                aboutCard("Honest by design", "lock.shield.fill", [
                    "Your data stays on your devices and in your own private iCloud. Household sharing is encrypted on your phone first, so LOKI can't read it.",
                    "No accounts, no ads, no tracking, nothing sold. Ever.",
                    "AI is optional and off unless you say yes. When it's on, it runs only on your iPhone with Apple Intelligence, it's labeled everywhere it appears, and nothing it suggests is saved until you check it."
                ])
                aboutCard("Grounded in evidence", "books.vertical.fill", [
                    "Goals are general starting points, not a prescription. There's no single proven amount of exercise for every dog.",
                    "Vaccine lists follow the AAHA Canine Vaccination Guidelines.",
                    "Badges never reward overdoing it. Each day's goal counts once."
                ])
                aboutCard("Built with care", "heart.fill", [
                    "Named after a very good dog.",
                    "Made to be simple, a little silly, and kind."
                ])
                Text("LOKI \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")")
                    .font(.caption).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
            }
            .padding(20)
        }
        .background(GlowBackground(colors: [.lokiMint, .lokiSky, .lokiLilac]))
        .navigationTitle("About")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func aboutCard(_ title: String, _ symbol: String, _ lines: [String]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(title, systemImage: symbol).font(.headline).foregroundStyle(Color.lokiMint)
            ForEach(lines, id: \.self) { line in
                HStack(alignment: .top, spacing: 8) {
                    Text("•").foregroundStyle(.secondary)
                    Text(line).font(.subheadline)
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard()
    }
}

/// Pick a color theme, or use your own photo as the background.
struct AppearanceView: View {
    @AppStorage(AppTheme.key) private var themeRaw = AppTheme.loki.rawValue
    @AppStorage(DogArt.animateKey) private var animatePhotos = true
    @AppStorage(TuckedButtons.key) private var compactButtons = false
    @AppStorage(TuckedButtons.leftKey) private var groupContacts = true
    @AppStorage(LiquidGlass.key) private var liquid = false
    @State private var photoItem: PhotosPickerItem?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Same LOKI style, different colors.")
                    .font(.subheadline).foregroundStyle(.secondary)
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 16) {
                    ForEach(AppTheme.allCases.filter { $0 != .photo }) { theme in
                        Button { withAnimation(.easeInOut(duration: 0.4)) { themeRaw = theme.rawValue } } label: {
                            swatch(theme)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(theme.title) theme")
                        .accessibilityAddTraits(themeRaw == theme.rawValue ? [.isSelected] : [])
                    }
                    PhotosPicker(selection: $photoItem, matching: .images) {
                        VStack(spacing: 8) {
                            ZStack {
                                Circle().fill(Color.white.opacity(0.08))
                                Image(systemName: "photo.on.rectangle.angled").font(.title2)
                            }
                            .frame(width: 72, height: 72)
                            .overlay(Circle().strokeBorder(themeRaw == AppTheme.photo.rawValue ? Color.lokiMint : Color.white.opacity(0.2),
                                                           lineWidth: themeRaw == AppTheme.photo.rawValue ? 3 : 1))
                            Text("Your photo").font(.caption.weight(.semibold))
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Use your own photo as the background")
                }
                Text("Your photo is blurred and darkened so everything stays readable. It stays on this iPhone.")
                    .font(.caption).foregroundStyle(.secondary)

                VStack(alignment: .leading, spacing: 8) {
                    Toggle("Animate dog photos", isOn: $animatePhotos)
                        .font(.headline)
                    Text("Your dog hops out of their photo on their profile page and in badges. LOKI finds your dog in the photo the same way Photos does when you touch and hold a picture. It happens on this iPhone, nothing is uploaded, and nothing is made up: it's your real photo.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                .padding(16)
                .glassCard()

                VStack(alignment: .leading, spacing: 8) {
                    Toggle("Liquid Glass", isOn: $liquid.animation(.easeInOut(duration: 0.4)))
                        .font(.headline)
                        .disabled(!LiquidGlass.supported)
                    Text(LiquidGlass.supported
                         ? "Cards, buttons and sliders turn into real glass that bends the colors behind it and wobbles under your finger. Sliders get a glass lens you can drag. The start screen melts away like glass."
                         : "Needs iOS 26 or later.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                .padding(16)
                .glassCard()

                VStack(alignment: .leading, spacing: 8) {
                    Text("Top buttons").font(.headline)
                    Toggle("Tuck buttons away", isOn: $compactButtons.animation())
                    Text("Keeps the top of each page clean. One button shows; tap it and the rest spring out. On Today it's your dog's photo: tap it again for the profile.")
                        .font(.caption).foregroundStyle(.secondary)
                    if compactButtons {
                        Toggle("Tuck the top-left button too", isOn: $groupContacts)
                        Text("Help on Today and Settings on Dogs join the group instead of sitting on the left.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                .padding(16)
                .glassCard()
            }
            .padding(20)
        }
        .background(GlowBackground(colors: [.lokiMint, .lokiSky, .lokiLilac]))
        .navigationTitle("Appearance")
        .onChange(of: photoItem) { _, item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self),
                   let small = DogEditView.shrink(data, maxSide: 1600) {
                    await MainActor.run {
                        BackgroundPhoto.save(small)
                        withAnimation(.easeInOut(duration: 0.4)) { themeRaw = AppTheme.photo.rawValue }
                    }
                }
            }
        }
    }

    private func swatch(_ theme: AppTheme) -> some View {
        let colors = theme.colors ?? [.lokiMint, .lokiSky, .lokiLilac]
        let selected = themeRaw == theme.rawValue
        return VStack(spacing: 8) {
            Circle()
                .fill(AngularGradient(colors: colors + [colors[0]], center: .center))
                .frame(width: 72, height: 72)
                .overlay(Circle().strokeBorder(selected ? Color.lokiMint : Color.white.opacity(0.2), lineWidth: selected ? 3 : 1))
                .scaleEffect(selected ? 1.06 : 1)
            Text(theme.title).font(.caption.weight(.semibold))
        }
    }
}

/// LOKI follows the iPhone's accessibility settings automatically. These are extras inside LOKI.
struct AccessibilitySettingsView: View {
    @AppStorage(AppTheme.calmKey) private var calm = false
    @AppStorage(AppTheme.outlinesKey) private var outlines = false
    @AppStorage(TabSwipe.enabledKey) private var tabSwipe = true

    var body: some View {
        Form {
            Section {
                Toggle(isOn: $calm) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Calmer screens")
                        Text("Stops the slowly moving background glow and tab animations.").font(.caption).foregroundStyle(.secondary)
                    }
                }
                Toggle(isOn: $outlines) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Stronger outlines")
                        Text("Clearer edges around cards and buttons.").font(.caption).foregroundStyle(.secondary)
                    }
                }
                Toggle(isOn: $tabSwipe) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Swipe between tabs")
                        Text("Swipe left or right anywhere to go to the next tab. Turn off if it gets in your way.").font(.caption).foregroundStyle(.secondary)
                    }
                }
            } header: {
                Text("In LOKI")
            }
            Section {
                Label("Text size follows your iPhone's text size", systemImage: "textformat.size")
                Label("VoiceOver reads every button, badge and chart", systemImage: "speaker.wave.2")
                Label("Reduce Motion turns animations off", systemImage: "figure.walk.motion")
                Label("Increase Contrast strengthens outlines", systemImage: "circle.lefthalf.filled")
                Label("Siri can start walks and log bathroom breaks", systemImage: "mic.fill")
                Button("Open iPhone Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                }
            } header: {
                Text("Works automatically")
            } footer: {
                Text("Missing something you need? We want LOKI to work for everyone.")
            }
            .font(.subheadline)
        }
        .scrollContentBackground(.hidden)
        .background(GlowBackground(colors: [.lokiSky, .lokiMint, .lokiLilac]))
        .navigationTitle("Accessibility")
    }
}
