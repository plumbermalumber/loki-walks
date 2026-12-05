import SwiftUI
import SwiftData

struct RewardsView: View {
    @Query(sort: \Dog.createdAt) private var dogs: [Dog]
    @Query private var activities: [Activity]
    @AppStorage(Selection.key) private var selectedID = ""
    @State private var selected: Badge = .firstMile
    @State private var flicker = false
    @State private var detail: Badge?
    @State private var bounce = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(DogArt.animateKey) private var animatePhotos = true
    @AppStorage(AppTheme.key) private var themeRaw = AppTheme.loki.rawValue
    private var theme: AppTheme { AppTheme(rawValue: themeRaw) ?? .loki }

    private var dog: Dog? { currentDog(dogs, selectedID: selectedID) }

    private var records: [ActivityRecord] {
        guard let dog else { return [] }
        return activities.filter { $0.dogIDs.contains(dog.id) }.map(\.record)
    }

    var body: some View {
        // Opened from the streak card on Today.
        Group {
            ZStack {
                GlowBackground(colors: [.lokiButter, .lokiLilac, .lokiMint])
                ScrollView {
                    if let dog {
                        let earned = DataController.shared.allEarned(for: dog, records: records)
                        let streak = RewardEngine.currentStreak(in: records, goal: dog.goalMinutes)
                        VStack(alignment: .leading, spacing: 14) {
                            streakCard(streak: streak)
                            badgesCard(earned: earned, art: art)
                            Text("Badges only count things LOKI measures. No pressure to overdo it: each day's goal counts once.")
                                .font(.caption).foregroundStyle(.secondary)
                                .padding(.horizontal, 4)
                        }
                        .padding(20)
                    }
                }
            }
            .navigationTitle(dog.map { "\($0.name)'s rewards" } ?? "Rewards")
            .toolbar(.visible, for: .navigationBar)
            // Leaving the tab closes any open badge bubble so it can't float over another page.
            .onDisappear { detail = nil }
            // Earned badges give a little hop each time the page opens.
            .onAppear { DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { bounce.toggle() } }
        }
    }

    private func streakCard(streak: Int) -> some View {
        HStack(spacing: 14) {
            Image(systemName: "flame.fill")
                .font(.title2)
                .foregroundStyle(Color.lokiPeach)
                .frame(width: 52, height: 52)
                .background(Color.lokiPeach.opacity(0.16), in: Circle())
                .scaleEffect(flicker ? 1.08 : 1, anchor: .bottom)
                .rotationEffect(.degrees(flicker ? -3 : 0), anchor: .bottom)
                .onAppear {
                    guard !reduceMotion else { return }
                    withAnimation(.easeInOut(duration: 1.2).repeatForever(autoreverses: true)) { flicker = true }
                }
                .accessibilityHidden(true)
            let words = StreakText.headline(streak)
            VStack(alignment: .leading, spacing: 4) {
                Text("\(words.big) streak")
                    .font(.title2.weight(.heavy))
                    .contentTransition(.numericText())
                if let small = words.small {
                    Text(small).font(.caption.weight(.semibold)).foregroundStyle(Color.lokiPeach)
                }
                Text(streak == 0 ? "Hit today's goal to start one." : "Don't break the chain (or the leash).")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(16)
        .glassCard()
        .accessibilityElement(children: .combine)
    }

    /// The dog's photo for the badges: lifted out of the photo when it can be, else the round photo.
    private var art: (image: Image?, cutout: Bool) {
        guard let dog, let photo = dog.photo else { return (nil, false) }
        if animatePhotos, let lifted = DogArt.shared.cutout(for: dog) { return (Image(uiImage: lifted), true) }
        return (UIImage(data: photo).map { Image(uiImage: $0) }, false)
    }

    @ViewBuilder
    private func badgeCell(_ badge: Badge, earned: [Badge: Date], art: (image: Image?, cutout: Bool)) -> some View {
        let got = earned[badge] != nil
        let index = Badge.allCases.firstIndex(of: badge) ?? 0
        Button {
            withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) { selected = badge }
            detail = badge
        } label: {
            VStack(spacing: 6) {
                BadgeIcon(badge: badge, earned: got, size: 66, lively: false, art: art.image, artIsCutout: art.cutout,
                          color: badge.themeColor(in: theme))
                    // Earned badges catch the light now and then, each at its own moment.
                    .overlay { if got { BadgeShine(delay: Double(index % 9) * 0.5).clipShape(Circle()) } }
                    .keyframeAnimator(initialValue: 0.0, trigger: bounce) { view, y in
                        view.offset(y: got ? y : 0)
                    } keyframes: { _ in
                        KeyframeTrack {
                            LinearKeyframe(0, duration: 0.05 + Double(index % 12) * 0.04)
                            SpringKeyframe(-10, duration: 0.18)
                            SpringKeyframe(0, duration: 0.35, spring: .bouncy)
                        }
                    }
                    .scaleEffect(selected == badge ? 1.1 : 1)
                    .shadow(color: selected == badge && got ? badge.themeColor(in: theme).opacity(0.5) : .clear, radius: 10)
                Text(badge.title).font(.caption2.weight(.semibold)).multilineTextAlignment(.center)
                    .foregroundStyle(got ? Color.primary : Color.secondary)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(badge.title), \(got ? "earned" : "locked")")
        // A small bubble pointing at the badge, not a full-screen card.
        .popover(isPresented: Binding(get: { detail == badge }, set: { if !$0 { detail = nil } })) {
            BadgeBubble(badge: badge, earnedOn: earned[badge], art: art.image, artIsCutout: art.cutout,
                        color: badge.themeColor(in: theme))
                .presentationCompactAdaptation(.popover)
        }
    }

    /// Three badges per row, laid out all at once. A lazy grid kept guessing the page's height while
    /// you scrolled, which made the page jump back up before you reached the bottom.
    private func badgeGrid(_ badges: [Badge], earned: [Badge: Date], art: (image: Image?, cutout: Bool)) -> some View {
        let rows = stride(from: 0, to: badges.count, by: 3).map { Array(badges[$0..<min($0 + 3, badges.count)]) }
        return VStack(spacing: 14) {
            ForEach(rows, id: \.self) { row in
                HStack(alignment: .top, spacing: 8) {
                    ForEach(row) { badge in
                        badgeCell(badge, earned: earned, art: art)
                            .frame(maxWidth: .infinity)
                    }
                    ForEach(0..<(3 - row.count), id: \.self) { _ in
                        Color.clear.frame(maxWidth: .infinity, maxHeight: 1)
                    }
                }
            }
        }
    }

    private func badgesCard(earned: [Badge: Date], art: (image: Image?, cutout: Bool)) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Badges").font(.headline)
                Text("Tap one").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Text("\(earned.count) of \(Badge.allCases.count)").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            }
            badgeGrid(Badge.allCases.filter { !$0.isSpecialDay && !$0.isChallenge }, earned: earned, art: art)
            Text("Daily challenge").font(.subheadline.weight(.bold)).padding(.top, 6)
            Text("Earned by playing the Daily challenge on Today. Close answers count too.")
                .font(.caption).foregroundStyle(.secondary)
            badgeGrid(Badge.allCases.filter { $0.isChallenge }, earned: earned, art: art)
            Text("Special days").font(.subheadline.weight(.bold)).padding(.top, 6)
            Text("One day a year each. Miss it, and it's back next year.")
                .font(.caption).foregroundStyle(.secondary)
            badgeGrid(Badge.allCases.filter { $0.isSpecialDay }, earned: earned, art: art)
        }
        .padding(16)
        .glassCard()
    }
}
