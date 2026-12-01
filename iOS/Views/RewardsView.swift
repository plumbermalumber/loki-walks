import SwiftUI
import SwiftData

struct RewardsView: View {
    @Query(sort: \Dog.createdAt) private var dogs: [Dog]
    @Query private var activities: [Activity]
    @AppStorage(Selection.key) private var selectedID = ""
    @State private var selected: Badge = .firstMile
    @State private var flicker = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var dog: Dog? { currentDog(dogs, selectedID: selectedID) }

    private var records: [ActivityRecord] {
        guard let dog else { return [] }
        return activities.filter { $0.dogIDs.contains(dog.id) }.map(\.record)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                GlowBackground(colors: [.lokiButter, .lokiLilac, .lokiMint])
                ScrollView {
                    if let dog {
                        let earned = RewardEngine.earned(in: records, goal: dog.goalMinutes, birthday: dog.birthday)
                        let streak = RewardEngine.currentStreak(in: records, goal: dog.goalMinutes)
                        VStack(alignment: .leading, spacing: 14) {
                            streakCard(streak: streak)
                            badgesCard(earned: earned)
                            Text("Badges only count things LOKI measures. No pressure to overdo it: each day's goal counts once.")
                                .font(.caption).foregroundStyle(.secondary)
                                .padding(.horizontal, 4)
                        }
                        .padding(20)
                    }
                }
            }
            .navigationTitle(dog.map { "\($0.name)'s rewards" } ?? "Rewards")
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
            VStack(alignment: .leading, spacing: 4) {
                Text("\(streak) day streak").font(.title2.weight(.heavy))
                Text(streak == 0 ? "Hit today's goal to start one." : "Don't break the chain (or the leash).")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(16)
        .glassCard()
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func badgeCell(_ badge: Badge, earned: [Badge: Date]) -> some View {
        let got = earned[badge] != nil
        Button { withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) { selected = badge } } label: {
            VStack(spacing: 6) {
                Image(systemName: badge.symbol)
                    .font(.title3)
                    .foregroundStyle(got ? badge.color : Color.secondary)
                    .frame(width: 60, height: 60)
                    .background(got ? badge.color.opacity(0.18) : Color.white.opacity(0.04), in: Circle())
                    .overlay(Circle().strokeBorder(got ? badge.color.opacity(0.5) : Color.white.opacity(0.2),
                                                   style: StrokeStyle(lineWidth: 1.5, dash: got ? [] : [4, 3])))
                    .scaleEffect(selected == badge ? 1.1 : 1)
                    .shadow(color: selected == badge && got ? badge.color.opacity(0.5) : .clear, radius: 10)
                Text(badge.title).font(.caption2.weight(.semibold)).multilineTextAlignment(.center)
                    .foregroundStyle(got ? Color.primary : Color.secondary)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(badge.title), \(got ? "earned" : "locked")")
    }

    private func badgesCard(earned: [Badge: Date]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Badges").font(.headline)
                Spacer()
                Text("\(earned.count) of \(Badge.allCases.count)").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 3), spacing: 14) {
                ForEach(Badge.allCases.filter { !$0.isSpecialDay }) { badge in
                    badgeCell(badge, earned: earned)
                }
            }
            Text("Special days").font(.subheadline.weight(.bold)).padding(.top, 6)
            Text("One day a year each. Miss it, and it's back next year.")
                .font(.caption).foregroundStyle(.secondary)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 3), spacing: 14) {
                ForEach(Badge.allCases.filter { $0.isSpecialDay }) { badge in
                    badgeCell(badge, earned: earned)
                }
            }
            let got = earned[selected]
            VStack(alignment: .leading, spacing: 4) {
                Text(selected.title).font(.subheadline.weight(.heavy)).foregroundStyle(got != nil ? selected.color : Color.primary)
                if let got {
                    Text("Earned \(got.formatted(date: .abbreviated, time: .omitted)). \(selected.line)").font(.caption)
                } else {
                    Text("Locked. \(selected.howToEarn)").font(.caption)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background((got != nil ? selected.color : Color.white).opacity(0.08), in: RoundedRectangle(cornerRadius: 14))
            .id(selected)
            .transition(.opacity.combined(with: .move(edge: .bottom)))
        }
        .padding(16)
        .glassCard()
    }
}
