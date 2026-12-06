import SwiftUI
import CloudKit
import PhotosUI
import UserNotifications

/// Settings, built as glass cards on a plain scroll view (no list), so it scrolls freely
/// and opens as its own sheet from any page.
struct SettingsView: View {
    @State private var samples: [Dog] = []
    var showsDone = false
    @Environment(\.dismiss) private var dismiss
    @AppStorage(Units.key) private var metric = false
    @AppStorage("walkerName") private var walkerName = ""
    @AppStorage(LocalAI.enabledKey) private var aiEnabled = false
    @AppStorage(BathroomForecast.showKey) private var pottyForecast = false
    @AppStorage(FunnyLines.key) private var funnyLines = true
    @AppStorage(WalkWeather.aiKey) private var weatherAI = true
    @AppStorage(WalkWeather.alertsKey) private var weatherAlerts = true
    @AppStorage(Breeder.key) private var breeder = false
    @State private var watchStatus: WatchLauncher.Status?
    @State private var cloud: CloudCheck.Status = .checking
    @AppStorage(AirPodsPresses.key) private var airPodsPresses = false
    @AppStorage(HeadGestures.key) private var headGestures = false
    @State private var weatherResult: String?
    @State private var checkingWeather = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                // AI comes first and in plain words: it's the switch people most want to find.
                card("AI helpers", "sparkles", tint: .lokiLilac) {
                    Toggle(isOn: $aiEnabled.animation()) {
                        Text("Use on-device AI").font(.headline)
                    }
                    .tint(.lokiLilac)
                    Text(aiEnabled
                         ? "On. \(LocalAI.statusText) The LOKI tab lets you ask about your dog's data. It runs only on this iPhone, nothing is uploaded, and nothing it suggests is saved until you check it."
                         : "Off. LOKI never uses AI unless you turn this on. While it's off, the LOKI tab and every AI button are hidden.")
                        .font(.caption).foregroundStyle(.secondary)
                    if aiEnabled {
                        Toggle(isOn: $pottyForecast) {
                            Text("Guess the next pee and poop").font(.subheadline.weight(.semibold))
                        }
                        .tint(.lokiLilac)
                        Text("Shows an estimate on Today's bathroom card, from your dog's last two weeks. Off by default.")
                            .font(.caption).foregroundStyle(.secondary)
                        Toggle(isOn: $weatherAI) {
                            Text("Weather heads up on walks").font(.subheadline.weight(.semibold))
                        }
                        .tint(.lokiLilac)
                        Text("On the iPhone's live screen, one line about the next hour, written from Apple Weather's forecast. Labeled AI.")
                            .font(.caption).foregroundStyle(.secondary)
                        Toggle(isOn: $funnyLines) {
                            Text("Fresh funny lines").font(.subheadline.weight(.semibold))
                        }
                        .tint(.lokiLilac)
                        .onChange(of: funnyLines) { _, _ in PhoneSync.shared.pushSnapshot() }
                        Text("New silly lines under Walk, Jog, Play, Pee & Poop and Mood on the watch, written about once a day.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    NavigationLink { PromiseView(focusAI: true) } label: {
                        linkRow("How AI works in LOKI", "info.circle")
                    }
                    .buttonStyle(.plain)
                }

                // Who you are and how numbers show, together.
                card("You", "person.fill", tint: .lokiSky) {
                    TextField("Your name (optional)", text: $walkerName)
                        .textContentType(.givenName)
                        .submitLabel(.done)
                        .onSubmit { Keyboard.dismiss() }
                        .padding(.horizontal, 12).padding(.vertical, 10)
                        .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    GlassSegmented(options: [false, true], selection: $metric,
                                   title: { $0 ? "Kilometers, kilograms" : "Miles, pounds" })
                        .accessibilityLabel("Distance and weight")
                    Text("Your name shows on walks you log, so the household knows who took the dog out.")
                        .font(.caption).foregroundStyle(.secondary)
                }

                card("Weather on walks", "cloud.sun.rain.fill", tint: .lokiSky) {
                    Toggle(isOn: $weatherAlerts) {
                        Text("Rain and storm alerts").font(.headline)
                    }
                    .tint(.lokiSky)
                    Text("A heads up on your iPhone and watch if rain or a storm is here or on its way. Uses the location you already allowed for walks.")
                        .font(.caption).foregroundStyle(.secondary)
                    Button {
                        checkingWeather = true
                        Task {
                            weatherResult = await WeatherCheck.shared.run()
                            checkingWeather = false
                        }
                    } label: {
                        Label(checkingWeather ? "Checking…" : "Check weather now", systemImage: "cloud.sun.fill")
                            .font(.subheadline.weight(.bold))
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(Color.lokiSky)
                    .disabled(checkingWeather)
                    if let weatherResult {
                        Text(weatherResult).font(.caption).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Link(destination: WalkWeather.legalURL) {
                        Text("\u{F8FF} Weather · Data sources").font(.caption.weight(.semibold))
                    }
                    .tint(.lokiSky)
                }

                card("AirPods on walks", "airpods", tint: .lokiLilac) {
                    Toggle(isOn: $airPodsPresses) {
                        Text("Press to log").font(.headline)
                    }
                    .tint(.lokiLilac)
                    Text("During a walk, press an AirPods stem once to log a pee, twice for a poop. LOKI says it back. It can't work while music or a podcast plays, since the presses go to that app then. Works with most wired and Bluetooth headphones too.")
                        .font(.caption).foregroundStyle(.secondary)
                    Divider().opacity(0.3)
                    Toggle(isOn: $headGestures) {
                        HStack(spacing: 6) {
                            Text("Nod or shake").font(.headline)
                            Text("BETA")
                                .font(.caption2.weight(.heavy)).tracking(1)
                                .padding(.horizontal, 6).padding(.vertical, 2)
                                .background(Color.lokiLilac.opacity(0.25), in: Capsule())
                        }
                    }
                    .tint(.lokiLilac)
                    .onChange(of: headGestures) { _, on in
                        if on { HeadGestures.shared.askPermission() } else { HeadGestures.shared.stop() }
                    }
                    Text("Works with music playing. During a walk, nod twice to log a pee, shake your head twice for a poop. Make each one quick and clear. LOKI says it back so you know it worked. Needs AirPods Pro, AirPods Max, AirPods (3rd generation) or newer. Motion data stays on this iPhone. It's new, so it may now and then mistake a head turn for a shake.")
                        .font(.caption).foregroundStyle(.secondary)
                }

                card("More", "slider.horizontal.3", tint: .lokiGold) {
                    NavigationLink { NotificationSettingsView() } label: { linkRow("Notifications", "bell.badge.fill") }
                        .buttonStyle(.plain)
                    NavigationLink { ChimeSettingsView() } label: { linkRow("Activity timer and voice", "timer") }
                        .buttonStyle(.plain)
                    NavigationLink { HouseholdView() } label: { linkRow("Household sharing", "person.2.fill") }
                        .buttonStyle(.plain)
                    NavigationLink { AppearanceView() } label: { linkRow("Appearance", "paintpalette.fill") }
                        .buttonStyle(.plain)
                    NavigationLink { MakeItYoursView() } label: { linkRow("Make it yours", "character.cursor.ibeam") }
                        .buttonStyle(.plain)
                    NavigationLink { AccessibilitySettingsView() } label: { linkRow("Accessibility", "accessibility") }
                        .buttonStyle(.plain)
                }

                // Two optional extras in one place.
                card("Extras", "wand.and.stars", tint: .lokiPeach) {
                    Toggle(isOn: $breeder.animation()) {
                        Text("Breeder mode").font(.headline)
                    }
                    .tint(.lokiPeach)
                    Text(breeder
                         ? "On. Each profile has a Family card: pick the mom and dad, and puppies fold out under their parents on the Dogs tab."
                         : "Link puppies to their parents and send a puppy's card to its new owner.")
                        .font(.caption).foregroundStyle(.secondary)
                    Divider().opacity(0.3)
                    if !samples.isEmpty {
                        Button(role: .destructive) {
                            SampleDog.removeAll()
                            samples = []
                        } label: {
                            Label(samples.count == 1 ? "Remove \(samples[0].name), the sample dog" : "Remove the \(samples.count) sample dogs",
                                  systemImage: "trash")
                                .font(.subheadline.weight(.semibold))
                        }
                    } else {
                        Button {
                            SampleDog.add()
                            samples = SampleDog.all()
                        } label: {
                            Label("Add a sample dog", systemImage: "plus.circle.fill")
                                .font(.subheadline.weight(.semibold))
                        }
                        Button {
                            SampleDog.addLitter()
                            samples = SampleDog.all()
                            breeder = true
                        } label: {
                            Label("Try breeder mode with a sample litter", systemImage: "pawprint.circle.fill")
                                .font(.subheadline.weight(.semibold))
                        }
                    }
                    Text("Made-up dogs with history, to try things out. The litter is a mom, a dad and four puppies, and it turns breeder mode on. Removing them leaves your own dogs untouched.")
                        .font(.caption).foregroundStyle(.secondary)
                }

                card("Apple Watch", "applewatch", tint: .lokiMint) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(watchStatus?.summary ?? "Checking...").font(.subheadline)
                        Spacer(minLength: 8)
                        Button("Check again") { watchStatus = WatchLauncher.status() }
                            .font(.subheadline.weight(.semibold))
                    }
                    Text("Not on your watch? Open the Watch app on your iPhone, find LOKI under Available Apps, and tap Install.")
                        .font(.caption).foregroundStyle(.secondary)
                    NavigationLink { WatchOrderView() } label: { linkRow("Watch screens order", "list.bullet") }
                    NavigationLink { FlickLabResultsView() } label: { linkRow("Flick lab recordings", "hand.raised.fingers.spread") }
                }

                // Settings holds the switches. Everything to read (help, privacy, AI, about) lives in Help.
                card("iCloud backup", "icloud.fill", tint: .lokiMint) {
                    point(cloud.text, cloud == .on ? "checkmark.icloud.fill" : "exclamationmark.icloud.fill")
                        .foregroundStyle(cloud == .on || cloud == .checking ? Color.primary : Color.lokiCoral)
                }

                NavigationLink { SupportView() } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "questionmark.bubble.fill").font(.title3).foregroundStyle(Color.lokiSky)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Help, privacy and about").font(.headline)
                            Text("Siri, feedback, your data, how AI works, and how LOKI was made")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right").font(.subheadline.weight(.bold)).foregroundStyle(.secondary)
                    }
                    .padding(16)
                    .glassCard()
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Text("LOKI \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "") (\(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? ""))")
                    .font(.caption).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
            }
            .padding(16)
            .padding(.bottom, 30)
        }
        .background(GlowBackground(colors: [.lokiSky, .lokiMint, .lokiLilac]))
        .onAppear { samples = SampleDog.all() }
        .task { cloud = await CloudCheck.status() }
        .navigationTitle("Settings")
        .scrollDismissesKeyboard(.interactively)
        // Closing Settings with the keyboard up takes the keyboard with it.
        .onDisappear { Keyboard.dismiss() }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if showsDone {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() }.fontWeight(.bold) }
            }
        }
        .onChange(of: metric) { _, _ in PhoneSync.shared.pushSnapshot() }
        .task { watchStatus = WatchLauncher.status() }
    }

    private func card<Content: View>(_ title: String, _ symbol: String, tint: Color, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(title, systemImage: symbol).font(.headline).foregroundStyle(tint)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .glassCard(radius: 24)
    }

    private func linkRow(_ title: String, _ symbol: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).frame(width: 24).foregroundStyle(.secondary)
            Text(title)
            Spacer()
            Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
    }

    private func point(_ text: String, _ symbol: String) -> some View {
        Label(text, systemImage: symbol).font(.subheadline)
    }
}

/// Whether LOKI's data is really being backed up to the person's iCloud.
enum CloudCheck {
    enum Status { case checking, on, signedOut, restricted, off }

    @MainActor
    static func status() async -> Status {
        guard DataController.shared.iCloudSync else { return .off }
        let container = CKContainer(identifier: "iCloud.com.plumbermalumber.lokiwalks")
        switch try? await container.accountStatus() {
        case .available: return .on
        case .noAccount: return .signedOut
        case .restricted: return .restricted
        default: return .off
        }
    }
}

extension CloudCheck.Status {
    var text: String {
        switch self {
        case .checking: return "Checking iCloud backup..."
        case .on: return "Backed up to your iCloud. If this iPhone is lost or LOKI is deleted, sign in on a new iPhone and everything comes back."
        case .signedOut: return "Not backed up. Sign in to iCloud in the Settings app, or a lost phone means lost history."
        case .restricted: return "iCloud is limited on this iPhone (Screen Time or a work profile), so LOKI can't back up."
        case .off: return "Not backed up to iCloud right now. In the Settings app, tap your name, iCloud, and make sure iCloud Drive is on."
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
    @AppStorage(Reminders.moodTimesKey) private var moodTimes = 2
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
                .glassRows()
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
            .glassRows()
            Section {
                ForEach([Reminders.Kind.bathroom, .mood, .vaccines, .birthdays]) { kind in
                    toggle(kind)
                    if kind == .mood, toggles[.mood] == true {
                        Stepper(moodTimes == 1 ? "Once a day" : "\(moodTimes) times a day", value: $moodTimes, in: 1...3)
                    }
                }
            } header: {
                Text("Health and special days")
            } footer: {
                Text("Never before 8 AM or after 9 PM. Turn off any you don't want. When your iPhone is locked and you're wearing your Apple Watch, every LOKI notification shows up on the watch instead.")
            }
            .glassRows()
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
        .onChange(of: moodTimes) { _, _ in Reminders.reschedule() }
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
    /// Opens straight at "How LOKI was made".
    var focusMade = false

    var body: some View {
        ScrollViewReader { proxy in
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
                    "Your data stays yours: no accounts, no ads, no tracking, nothing sold. AI inside LOKI is optional and runs on your iPhone. The details are in Help, under Privacy and AI."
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
                // Plain about how the app itself was built. Separate from the optional AI helpers inside LOKI.
                madeTogether
                    .id("made")
                Text("LOKI \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")")
                    .font(.caption).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
            }
            .padding(20)
        }
        .onAppear {
            guard focusMade else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { withAnimation { proxy.scrollTo("made", anchor: .top) } }
        }
        }
        .background(GlowBackground(colors: [.lokiMint, .lokiSky, .lokiLilac]))
        .navigationTitle(focusMade ? "How LOKI was made" : "About")
        .navigationBarTitleDisplayMode(.inline)
    }

    /// Who did what, told as the conversation it was. Honest about the AI, without the fine print feel.
    private var madeTogether: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Made by a person and an AI", systemImage: "person.2.wave.2.fill")
                .font(.headline).foregroundStyle(Color.lokiMint)
            Text("Like a good walk: one of you knows where you're headed, the other sniffs out everything along the way, and you both get somewhere better than either would alone.")
                .font(.subheadline.italic())
            HStack(alignment: .top, spacing: 10) {
                madeColumn("The person", "person.fill", .lokiGold, [
                    "Had the idea, and the dog",
                    "Decided every feature, screen and word",
                    "Tested every build on a real iPhone and watch",
                    "Said \"not quite\" until it was right",
                    "Set the privacy rules, approved every security change"
                ])
                madeColumn("The AI", "sparkles", .lokiLilac, [
                    "Wrote every line of the code",
                    "Suggested ideas, wording and fixes",
                    "Looked up how things should work",
                    "Flagged security risks to decide on",
                    "Rebuilt it, again and again"
                ])
            }
            Text("Together: a long back and forth, over 50 test builds so far. The AI is Claude, made by Anthropic. The person isn't a programmer, so problems are found by testing, not by reading code. Spot one? Tell us in Help.")
                .font(.caption).foregroundStyle(.secondary)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard()
    }

    private func madeColumn(_ title: String, _ symbol: String, _ tint: Color, _ lines: [String]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(title, systemImage: symbol).font(.subheadline.weight(.heavy)).foregroundStyle(tint)
            ForEach(lines, id: \.self) { line in
                Text(line).font(.caption).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background(tint.opacity(0.08), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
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
                Text("Your photo is darkened a little toward the bottom so everything stays readable. Your theme and photo show on your Apple Watch too. Nothing is uploaded.")
                    .font(.caption).foregroundStyle(.secondary)

                VStack(alignment: .leading, spacing: 8) {
                    Toggle("Animate dog photos", isOn: $animatePhotos)
                        .font(.headline)
                    Text("Your dog hops out of their photo on their profile page and in badges. LOKI finds your dog in the photo the same way Photos does when you touch and hold a picture. It happens on this iPhone, nothing is uploaded, and nothing is made up: it's your real photo.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                .padding(16)
                .glassCard()

                TabBarSettingsCard()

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

            }
            .padding(20)
        }
        .background(GlowBackground(colors: [.lokiMint, .lokiSky, .lokiLilac]))
        .navigationTitle("Appearance")
        // The watch follows the theme, and gets a small copy of your photo.
        .onChange(of: themeRaw) { _, _ in
            PhoneSync.shared.pushSnapshot()
            PhoneSync.shared.sendBackgroundIfNeeded()
        }
        .onChange(of: photoItem) { _, item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self),
                   let small = DogEditView.shrink(data, maxSide: 1600) {
                    await MainActor.run {
                        BackgroundPhoto.save(small)
                        withAnimation(.easeInOut(duration: 0.4)) { themeRaw = AppTheme.photo.rawValue }
                        // Already on the photo theme, so onChange won't fire: send the new one here.
                        PhoneSync.shared.sendBackgroundIfNeeded()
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
            .glassRows()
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
            .glassRows()
            .font(.subheadline)
        }
        .scrollContentBackground(.hidden)
        .background(GlowBackground(colors: [.lokiSky, .lokiMint, .lokiLilac]))
        .navigationTitle("Accessibility")
    }
}
