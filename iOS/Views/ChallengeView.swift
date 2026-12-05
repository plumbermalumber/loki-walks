import SwiftUI
import SwiftData

// MARK: - Questions

/// One question in the Daily challenge. The answer always comes from your own logs, worked out
/// on this iPhone. The AI (if it's on) only rewords the question to sound more fun; it never
/// decides what's right.
struct ChallengeQuestion: Identifiable {
    enum Answer {
        /// A time of day, like 7:40 AM.
        case time(Date)
        /// A number, with the unit shown next to it.
        case number(Double, unit: String, step: Double, range: ClosedRange<Double>)
        /// A calendar day, like March 14.
        case day(Date)
        /// Pick one.
        case choice([String], correct: Int)
    }

    let id: String
    var prompt: String
    let answer: Answer
    /// The plain fact, shown after answering: "Loki pooped at 7:42 AM yesterday."
    let fact: String
    /// How close counts. For a time, minutes. For a number, the amount either way. For a day, days.
    let exact: Double
    let close: Double
}

enum ChallengeGrade {
    case exact, close, miss
    var points: Int { self == .exact ? 2 : (self == .close ? 1 : 0) }
}

enum Challenge {
    static let perDay = 3

    /// Builds today's questions for a dog. The same three all day: the pick is seeded by the date.
    @MainActor
    static func questions(for dog: Dog, metric: Bool, on day: Date = .now) -> [ChallengeQuestion] {
        let data = DataController.shared
        let cal = Calendar.current
        let name = dog.name
        let records = data.records().filter { $0.dogIDs.contains(dog.id) }
        let todayStart = cal.startOfDay(for: day)
        let yesterdayStart = cal.date(byAdding: .day, value: -1, to: todayStart) ?? todayStart
        let weekStart = cal.date(byAdding: .day, value: -7, to: todayStart) ?? todayStart
        let yesterday = records.filter { $0.end >= yesterdayStart && $0.end < todayStart }
        let week = records.filter { $0.end >= weekStart && $0.end < day }
        var pool: [ChallengeQuestion] = []

        // What time was the poop yesterday?
        let poops = yesterday.filter { $0.bathroom == .poop }.sorted { $0.end < $1.end }
        if let poop = poops.first {
            let which = poops.count > 1 ? "first " : ""
            pool.append(ChallengeQuestion(
                id: "poopTime", prompt: "What time was \(name)'s \(which)poop yesterday?",
                answer: .time(poop.end),
                fact: "\(name)'s \(which)poop yesterday was at \(poop.end.formatted(date: .omitted, time: .shortened)).",
                exact: 15, close: 60))
        }
        // How many pees yesterday?
        let pees = yesterday.filter { $0.bathroom == .pee }.count
        if pees > 0 {
            pool.append(ChallengeQuestion(
                id: "peeCount", prompt: "How many times did \(name) pee yesterday?",
                answer: .number(Double(pees), unit: pees == 1 ? "pee" : "pees", step: 1, range: 0...20),
                fact: "\(name) peed \(pees) \(pees == 1 ? "time" : "times") yesterday.", exact: 0, close: 1))
        }
        // How many walks this week?
        let walks = week.filter { $0.kind == .walk || $0.kind == .jog }
        if walks.count >= 2 {
            let n = walks.count
            pool.append(ChallengeQuestion(
                id: "walkCount", prompt: "How many walks and jogs did \(name) go on in the last 7 days?",
                answer: .number(Double(n), unit: "outings", step: 1, range: 0...60),
                fact: "\(name) went on \(n) walks and jogs in the last 7 days.", exact: 0, close: max(1, Double(n) * 0.15)))
        }
        // Longest walk this week, in minutes.
        if let longest = walks.max(by: { $0.activeSeconds < $1.activeSeconds }), longest.minutes >= 5 {
            let m = Double(longest.minutes)
            pool.append(ChallengeQuestion(
                id: "longest", prompt: "How many minutes was \(name)'s longest walk this week?",
                answer: .number(m, unit: "min", step: 1, range: 0...240),
                fact: "The longest was \(longest.minutes) minutes, on \(longest.start.formatted(.dateTime.weekday(.wide))).",
                exact: 2, close: max(5, m * 0.25)))
        }
        // Distance yesterday.
        let meters = yesterday.filter { $0.kind.tracksDistance }.reduce(0) { $0 + $1.distanceMeters }
        if meters > 200 {
            let value = metric ? meters / 1000 : meters / 1609.344
            let rounded = (value * 10).rounded() / 10
            let unit = metric ? "km" : "mi"
            pool.append(ChallengeQuestion(
                id: "distance", prompt: "How far did \(name) walk yesterday, all together?",
                answer: .number(rounded, unit: unit, step: 0.1, range: 0...30),
                fact: "\(name) covered \(String(format: "%.1f", rounded)) \(unit) yesterday.", exact: 0.15, close: 0.6))
        }
        // Next shot.
        let shots = ((try? data.context.fetch(FetchDescriptor<Vaccine>())) ?? []).filter { $0.dogID == dog.id }
        if let next = shots.compactMap({ s in s.due.map { (s.name, $0) } }).filter({ $0.1 > day }).min(by: { $0.1 < $1.1 }) {
            pool.append(ChallengeQuestion(
                id: "vaccine", prompt: "When is \(name)'s next \(next.0) shot due?",
                answer: .day(next.1),
                fact: "\(next.0) is due \(next.1.formatted(date: .long, time: .omitted)).", exact: 3, close: 21))
        }
        // Next vet visit.
        if let visit = dog.nextVetVisit, visit > day {
            pool.append(ChallengeQuestion(
                id: "vet", prompt: "When is \(name)'s next vet visit?",
                answer: .day(visit),
                fact: "The next vet visit is \(visit.formatted(date: .long, time: .shortened)).", exact: 1, close: 10))
        }
        // Weight.
        if dog.weightLb > 0 {
            let value = metric ? dog.weightLb * 0.453592 : dog.weightLb
            let rounded = value.rounded()
            pool.append(ChallengeQuestion(
                id: "weight", prompt: "How much does \(name) weigh?",
                answer: .number(rounded, unit: metric ? "kg" : "lb", step: 1, range: 1...(metric ? 120 : 260)),
                fact: "\(name) weighs \(Format.weight(dog.weightLb, metric: metric)).",
                exact: max(1, rounded * 0.03), close: max(3, rounded * 0.12)))
        }
        // Most common mood this week.
        let moods = ((try? data.context.fetch(FetchDescriptor<MoodEntry>())) ?? [])
            .filter { $0.dogID == dog.id && $0.date >= weekStart }
        if moods.count >= 3 {
            let counts = Dictionary(grouping: moods, by: \.mood).mapValues(\.count)
            if let top = counts.max(by: { $0.value < $1.value })?.key {
                var rng = SeededRandom(seed: seed(day, dog.id, salt: 7))
                var options = Array(DogMood.allCases.filter { $0 != top }.shuffled(using: &rng).prefix(3)) + [top]
                options.shuffle(using: &rng)
                pool.append(ChallengeQuestion(
                    id: "mood", prompt: "Which mood did \(name) log most this week?",
                    answer: .choice(options.map { "\($0.emoji) \($0.title)" }, correct: options.firstIndex(of: top) ?? 0),
                    fact: "Mostly \(top.title.lowercased()) this week: \(counts[top] ?? 0) times.", exact: 0, close: 0))
            }
        }
        // Birthday.
        if let birthday = dog.birthday {
            pool.append(ChallengeQuestion(
                id: "birthday", prompt: "What day is \(name)'s birthday?",
                answer: .day(birthday),
                fact: "\(name)'s birthday is \(birthday.formatted(.dateTime.month(.wide).day())).", exact: 0, close: 3))
        }

        var rng = SeededRandom(seed: seed(day, dog.id))
        return Array(pool.shuffled(using: &rng).prefix(perDay))
    }

    static func grade(_ question: ChallengeQuestion, time: Date, number: Double, day: Date, choice: Int?) -> ChallengeGrade {
        func band(_ off: Double) -> ChallengeGrade {
            off <= question.exact ? .exact : (off <= question.close ? .close : .miss)
        }
        let cal = Calendar.current
        switch question.answer {
        case .time(let right):
            let a = cal.dateComponents([.hour, .minute], from: right)
            let b = cal.dateComponents([.hour, .minute], from: time)
            let minutes = abs(Double((a.hour ?? 0) * 60 + (a.minute ?? 0) - (b.hour ?? 0) * 60 - (b.minute ?? 0)))
            return band(min(minutes, 1440 - minutes))
        case .number(let right, _, _, _):
            return band(abs(right - number))
        case .day(let right):
            if question.id == "birthday" {
                // Only the month and day matter for a birthday, not the year.
                let r = cal.dateComponents([.month, .day], from: right)
                let pick = cal.dateComponents([.month, .day], from: day)
                if r == pick { return .exact }
                var c = r
                c.year = cal.component(.year, from: day)
                guard let same = cal.date(from: c) else { return .miss }
                return band(abs(cal.startOfDay(for: same).timeIntervalSince(cal.startOfDay(for: day))) / 86_400)
            }
            return band(abs(cal.startOfDay(for: right).timeIntervalSince(cal.startOfDay(for: day))) / 86_400)
        case .choice(_, let correct):
            return choice == correct ? .exact : .miss
        }
    }

    // MARK: Saved results

    static func key(_ dog: Dog, _ day: Date = .now) -> String {
        "challenge.\(dog.id.uuidString).\(Calendar.current.startOfDay(for: day).timeIntervalSince1970)"
    }

    static func score(for dog: Dog, on day: Date = .now) -> Int? {
        UserDefaults.standard.object(forKey: key(dog, day)) as? Int
    }

    static func save(_ score: Int, for dog: Dog) {
        UserDefaults.standard.set(score, forKey: key(dog))
    }

    /// Days in a row with a finished challenge, counting today if it's done.
    static func streak(for dog: Dog) -> Int {
        let cal = Calendar.current
        var day = cal.startOfDay(for: .now)
        if score(for: dog, on: day) == nil { day = cal.date(byAdding: .day, value: -1, to: day) ?? day }
        var count = 0
        while score(for: dog, on: day) != nil, count < 999 {
            count += 1
            day = cal.date(byAdding: .day, value: -1, to: day) ?? day
        }
        return count
    }

    /// A stable number from the date and the dog, so the questions don't change through the day.
    private static func seed(_ day: Date, _ id: UUID, salt: UInt64 = 0) -> UInt64 {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: day)
        var value = UInt64((c.year ?? 0) * 10_000 + (c.month ?? 0) * 100 + (c.day ?? 0)) &+ salt
        for byte in id.uuidString.utf8 { value = value &* 31 &+ UInt64(byte) }
        return value
    }
}

/// A random number generator that gives the same sequence for the same seed.
struct SeededRandom: RandomNumberGenerator {
    private var state: UInt64
    init(seed: UInt64) { state = seed == 0 ? 0x9E37_79B9_7F4A_7C15 : seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

// MARK: - Screen

struct ChallengeView: View {
    let dog: Dog
    @Environment(\.dismiss) private var dismiss
    @AppStorage(Units.key) private var metric = false
    @AppStorage(LocalAI.enabledKey) private var aiEnabled = false

    @State private var questions: [ChallengeQuestion] = []
    @State private var index = 0
    @State private var grades: [ChallengeGrade] = []
    @State private var current: ChallengeGrade?
    @State private var reworded = false
    @State private var loading = true

    // The answer being put together.
    @State private var time = Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: .now) ?? .now
    @State private var number: Double = 0
    @State private var day = Date()
    @State private var choice: Int?

    /// Set when today's challenge was already played: straight to the score.
    @State private var savedScore: Int?
    /// Badges this challenge just unlocked, shown with the score.
    @State private var newBadges: [Badge] = []
    @State private var finished = false
    /// The full reward screen, one badge at a time, like after a walk.
    @State private var rewardQueue: [Badge] = []
    @AppStorage(DogArt.animateKey) private var animatePhotos = true

    private var total: Int { savedScore ?? grades.reduce(0) { $0 + $1.points } }

    var body: some View {
        ZStack {
            GlowBackground(colors: [.lokiLilac, .lokiSky, .lokiMint])
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    header
                    if loading {
                        ProgressView().frame(maxWidth: .infinity).padding(.top, 40)
                    } else if questions.isEmpty {
                        emptyState
                    } else if finished {
                        results
                    } else {
                        questionCard(questions[index])
                    }
                }
                .padding(20)
            }
        }
        .navigationTitle("Daily challenge")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() }.fontWeight(.bold) }
        }
        .sensoryFeedback(trigger: current) { _, grade in
            switch grade {
            case .exact: return .success
            case .close: return .impact(weight: .medium)
            case .miss: return .warning
            case nil: return nil
            }
        }
        .task { await load() }
        .fullScreenCover(isPresented: Binding(get: { !rewardQueue.isEmpty }, set: { if !$0 { rewardQueue = [] } })) {
            if let badge = rewardQueue.first {
                let art = rewardArt
                RewardScreen(badge: badge, dogName: dog.name, art: art.image, artIsCutout: art.cutout) {
                    withAnimation { _ = rewardQueue.removeFirst() }
                }
                .id(badge)
                .transition(.opacity)
            }
        }
    }

    private var rewardArt: (image: Image?, cutout: Bool) {
        guard let photo = dog.photo else { return (nil, false) }
        if animatePhotos, let lifted = DogArt.shared.cutout(for: dog) { return (Image(uiImage: lifted), true) }
        return (UIImage(data: photo).map { Image(uiImage: $0) }, false)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("How well do you know \(dog.name)?").font(.title2.weight(.heavy))
                Spacer()
            }
            HStack(spacing: 8) {
                if !questions.isEmpty {
                    Text("Question \(min(index + 1, questions.count)) of \(questions.count)")
                        .font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                }
                Spacer()
                if reworded { AIBadge() }
            }
            Text("Every answer comes from your own logs. Get it exactly for 2 points, or in the ballpark for 1.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Not enough to ask about yet", systemImage: "questionmark.bubble")
                .font(.headline)
            Text("Log a few walks and potty breaks, or add a birthday, weight or vaccine to \(dog.name)'s profile. Questions show up as soon as there's something to ask about.")
                .font(.subheadline).foregroundStyle(.secondary)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 24)
    }

    // MARK: A question

    private func questionCard(_ q: ChallengeQuestion) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(q.prompt)
                .font(.title3.weight(.bold))
                .fixedSize(horizontal: false, vertical: true)
                .id(q.id)
                .transition(.opacity)

            answerInput(q)
                .disabled(current != nil)

            if let current {
                feedback(current, q)
                Button(index + 1 < questions.count ? "Next question" : "See my score") { advance() }
                    .buttonStyle(TintedButtonStyle(tint: .lokiLilac))
            } else {
                Button("Check") { check(q) }
                    .buttonStyle(TintedButtonStyle(tint: .lokiMint))
                    .disabled(isChoice(q) && choice == nil)
            }
        }
        .padding(18)
        .glassCard(radius: 26)
        .animation(.spring(response: 0.45, dampingFraction: 0.85), value: current)
    }

    @ViewBuilder
    private func answerInput(_ q: ChallengeQuestion) -> some View {
        switch q.answer {
        case .time:
            DatePicker("Time", selection: $time, displayedComponents: .hourAndMinute)
                .datePickerStyle(.wheel)
                .labelsHidden()
                .frame(maxWidth: .infinity)
        case .number(_, let unit, let step, let range):
            VStack(spacing: 10) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(step < 1 ? String(format: "%.1f", number) : "\(Int(number))")
                        .font(.system(size: 56, weight: .heavy, design: .rounded))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                    Text(unit).font(.title3.weight(.semibold)).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                HStack(spacing: 14) {
                    nudge("minus", -step, range)
                    Slider(value: $number, in: range, step: step)
                        .tint(.lokiMint)
                    nudge("plus", step, range)
                }
            }
        case .day:
            DatePicker("Day", selection: $day, displayedComponents: .date)
                .datePickerStyle(.graphical)
                .labelsHidden()
                .tint(.lokiMint)
        case .choice(let options, let correct):
            VStack(spacing: 10) {
                ForEach(options.indices, id: \.self) { i in
                    Button { choice = i } label: {
                        HStack {
                            Text(options[i]).font(.headline)
                            Spacer()
                            if current != nil, i == correct {
                                Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.lokiMint)
                            } else if choice == i {
                                Image(systemName: "circle.inset.filled").foregroundStyle(Color.lokiLilac)
                            }
                        }
                        .padding(14)
                        .background(Color.white.opacity(choice == i ? 0.14 : 0.06),
                                    in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func nudge(_ symbol: String, _ amount: Double, _ range: ClosedRange<Double>) -> some View {
        Button {
            withAnimation(.snappy) { number = min(range.upperBound, max(range.lowerBound, number + amount)) }
        } label: {
            Image(systemName: symbol)
                .font(.headline.weight(.bold))
                .frame(width: 44, height: 44)
                .glassOrb(tint: .lokiMint)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(symbol == "plus" ? "More" : "Less")
    }

    private func feedback(_ grade: ChallengeGrade, _ q: ChallengeQuestion) -> some View {
        let (title, symbol, tint): (String, String, Color) = {
            switch grade {
            case .exact: return ([ "Spot on!", "Nailed it.", "Exactly right." ].randomElement()!, "star.fill", .lokiButter)
            case .close: return ([ "In the ballpark!", "Close enough.", "Very close." ].randomElement()!, "hand.thumbsup.fill", .lokiMint)
            case .miss: return ([ "Not quite.", "Good guess, though.", "Nope, but now you know." ].randomElement()!, "lightbulb.fill", .lokiPeach)
            }
        }()
        return VStack(alignment: .leading, spacing: 6) {
            Label(title + (grade.points > 0 ? "  +\(grade.points)" : ""), systemImage: symbol)
                .font(.headline).foregroundStyle(tint)
            Text(q.fact).font(.subheadline)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }

    // MARK: Results

    private var results: some View {
        let best = questions.count * 2
        let line: String = {
            switch Double(total) / Double(max(best, 1)) {
            case 1...: return "Perfect. \(dog.name) would be proud (and would like a treat)."
            case 0.66...: return "You really know \(dog.name)."
            case 0.33...: return "Not bad. \(dog.name) is a mystery sometimes."
            default: return "\(dog.name) has some secrets. Try again tomorrow."
            }
        }()
        let streak = Challenge.streak(for: dog)
        return VStack(spacing: 14) {
            Text("\(total) / \(best)")
                .font(.system(size: 64, weight: .heavy, design: .rounded))
                .foregroundStyle(LinearGradient(colors: [.lokiMint, .lokiSky], startPoint: .leading, endPoint: .trailing))
            Text(line).font(.headline).multilineTextAlignment(.center)
            if streak > 1 {
                Label("\(streak) days in a row", systemImage: "flame.fill")
                    .font(.subheadline.weight(.bold)).foregroundStyle(Color.lokiPeach)
            }
            if !newBadges.isEmpty {
                VStack(spacing: 10) {
                    Text(newBadges.count == 1 ? "New badge!" : "\(newBadges.count) new badges!")
                        .font(.caption.weight(.bold)).tracking(1.2).foregroundStyle(.secondary)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 16) {
                            ForEach(newBadges) { badge in
                                VStack(spacing: 6) {
                                    BadgeIcon(badge: badge, earned: true, size: 70)
                                    Text(badge.title).font(.caption.weight(.bold)).multilineTextAlignment(.center)
                                        .frame(width: 96)
                                    Text(badge.line).font(.caption2).foregroundStyle(.secondary)
                                        .multilineTextAlignment(.center).frame(width: 110)
                                }
                            }
                        }
                        .padding(.horizontal, 4)
                    }
                    .noTabSwipe()
                }
                .transition(.scale.combined(with: .opacity))
            }
            Text("New questions tomorrow.").font(.caption).foregroundStyle(.secondary)
            Button("Done") { dismiss() }
                .buttonStyle(TintedButtonStyle(tint: .lokiMint))
        }
        .padding(20)
        .frame(maxWidth: .infinity)
        .glassCard(radius: 26)
    }

    // MARK: Work

    private func load() async {
        var list = Challenge.questions(for: dog, metric: metric)
        // Already played today: straight to the score.
        if let done = Challenge.score(for: dog), !list.isEmpty {
            questions = list
            savedScore = done
            finished = true
            loading = false
            return
        }
        if aiEnabled && LocalAI.isReady {
            for i in list.indices {
                if let fresh = try? await LocalAI.reword(question: list[i].prompt, mustKeep: dog.name), fresh != list[i].prompt {
                    list[i].prompt = fresh
                    reworded = true
                }
            }
        }
        questions = list
        if let first = list.first { prepare(first) }
        withAnimation { loading = false }
    }

    private func isChoice(_ q: ChallengeQuestion) -> Bool {
        if case .choice = q.answer { return true }
        return false
    }

    /// Starts each answer somewhere neutral, never on the right answer.
    private func prepare(_ q: ChallengeQuestion) {
        current = nil
        choice = nil
        switch q.answer {
        case .time:
            time = Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: .now) ?? .now
        case .number(let right, _, let step, let range):
            // The middle of the scale, moved away if that happens to be close to the answer.
            var start = ((range.lowerBound + range.upperBound) / 2 / step).rounded() * step
            if abs(start - right) <= q.close + step {
                let up = right + q.close + step * 3
                start = up <= range.upperBound ? up : max(range.lowerBound, right - q.close - step * 3)
            }
            number = start
        case .day:
            day = .now
        case .choice:
            break
        }
    }

    private func check(_ q: ChallengeQuestion) {
        let grade = Challenge.grade(q, time: time, number: number, day: day, choice: choice)
        withAnimation { current = grade }
        grades.append(grade)
        if grades.count == questions.count { finishChallenge() }
    }

    /// Saves today's score and history, and works out any badges it just unlocked.
    private func finishChallenge() {
        let data = DataController.shared
        let records = data.records().filter { $0.dogIDs.contains(dog.id) }
        let before = Set(data.allEarned(for: dog, records: records).keys)
        Challenge.save(total, for: dog)
        var points: [String: Int] = [:]
        for (q, grade) in zip(questions, grades) { points[q.id] = grade.points }
        ChallengeHistory.add(ChallengeResult(dogID: dog.id, day: Calendar.current.startOfDay(for: .now), at: .now, points: points))
        let after = data.allEarned(for: dog, records: records)
        newBadges = Badge.allCases.filter { after[$0] != nil && !before.contains($0) }
    }

    private func advance() {
        guard index + 1 < questions.count else {
            withAnimation { finished = true }
            // Each badge it unlocked gets the full reward screen.
            rewardQueue = newBadges
            return
        }
        withAnimation {
            index += 1
            prepare(questions[index])
        }
    }
}

/// The Today button: "Daily challenge", or today's score once it's played.
struct ChallengeButtonLabel: View {
    let dog: Dog
    @State private var score: Int?

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: score == nil ? "questionmark.bubble.fill" : "checkmark.seal.fill")
            Text(score.map { "Daily challenge · \($0) points" } ?? "Daily challenge")
        }
        .onAppear { score = Challenge.score(for: dog) }
        .onChange(of: dog.id) { _, _ in score = Challenge.score(for: dog) }
    }
}
