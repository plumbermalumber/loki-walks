import SwiftUI
import SwiftData
#if canImport(FoundationModels)
import FoundationModels
#endif

/// Something the person asked LOKI to save. Never saved until they tap Save.
struct ChatAction: Equatable {
    enum Kind: String { case weight, mood, pee, poop, walk, allergy, medication, condition }
    let kind: Kind
    let number: Double
    let text: String
    let dogID: UUID
    let dogName: String

    var summary: String {
        switch kind {
        case .weight: return "Weight: \(String(format: "%.1f", number)) lb for \(dogName)"
        case .mood: return "Mood: \(text) for \(dogName)"
        case .pee: return "A pee for \(dogName), now"
        case .poop: return "A poop for \(dogName), now"
        case .walk: return "A \(Int(number)) minute walk for \(dogName), ending now"
        case .allergy: return "Add allergy for \(dogName): \(text)"
        case .medication: return "Add medication for \(dogName): \(text)"
        case .condition: return "Add health note for \(dogName): \(text)"
        }
    }

    @MainActor
    func save() {
        let data = DataController.shared
        switch kind {
        case .weight: data.logWeight(number, dogID: dogID)
        case .mood: data.logMood(DogMood(rawValue: text.lowercased()) ?? .calm, dogIDs: [dogID])
        case .pee: data.logBathroom(.pee, dogIDs: [dogID])
        case .poop: data.logBathroom(.poop, dogIDs: [dogID])
        case .walk:
            let end = Date()
            _ = data.finish(ActivityRecord(dogIDs: [dogID], kind: .walk, start: end.addingTimeInterval(-number * 60), end: end,
                                           activeSeconds: number * 60, source: .manual))
        case .allergy, .medication, .condition:
            guard let dog = data.dogs().first(where: { $0.id == dogID }) else { return }
            func add(_ old: String) -> String { old.isEmpty ? text : old + ", " + text }
            if kind == .allergy { dog.allergies = add(dog.allergies) }
            if kind == .medication { dog.medications = add(dog.medications) }
            if kind == .condition { dog.conditions = add(dog.conditions) }
            data.save()
        }
    }
}

#if canImport(FoundationModels)
@available(iOS 26.0, *)
@Generable
struct ChatTurn {
    @Guide(description: "Your answer to the owner, using only the facts given. For a question: warm, plain and short, one to four sentences. For a report, summary or note to send someone: write it in full with short labeled sections.")
    var reply: String
    @Guide(description: "Something to save, only when the owner clearly asks to log, add or record it. Otherwise none.",
           .anyOf(["none", "weight", "mood", "pee", "poop", "walk", "allergy", "medication", "condition"]))
    var action: String
    @Guide(description: "For weight, the number the owner said. For walk, the minutes. Otherwise 0.")
    var number: Double
    @Guide(description: "For weight, lb or kg as the owner said (lb if not said). For mood: happy, playful, calm, tired, anxious, grumpy or unwell. For allergy, medication or condition: the short text to add. Otherwise empty.")
    var text: String
}
#endif

/// Talks with the owner about their dog's own data, on this iPhone only.
enum LokiChatBrain {
    /// Everything LOKI knows about the dog, in short plain lines. Kept small so the on-device model can read it all.
    @MainActor
    static func facts(for dog: Dog, metric: Bool) -> String {
        let data = DataController.shared
        let cal = Calendar.current
        let records = data.records().filter { $0.dogIDs.contains(dog.id) }
        var lines: [String] = []
        let age = dog.birthday.map { cal.dateComponents([.year, .month], from: $0, to: .now) }
        lines.append("Dog: \(dog.name). Breed: \(dog.breed.isEmpty ? "not set" : dog.breed). Sex: \(dog.sex.isEmpty ? "not set" : dog.sex)."
                     + (age.map { " Age: \($0.year ?? 0) years \($0.month ?? 0) months." } ?? ""))
        lines.append("Profile weight: \(Format.weight(dog.weightLb, metric: metric)). Daily activity goal: \(dog.goalMinutes) minutes.")
        if !dog.allergies.isEmpty { lines.append("Allergies: \(dog.allergies)") }
        if !dog.medications.isEmpty { lines.append("Medications: \(dog.medications)") }
        if !dog.conditions.isEmpty { lines.append("Health notes: \(dog.conditions)") }
        if !dog.behavior.isEmpty { lines.append("Behavior: \(dog.behavior.prefix(200))") }
        let feeding = dog.feedingSummary
        if !feeding.isEmpty { lines.append("Feeding: \(feeding)") }
        if !dog.vetName.isEmpty { lines.append("Vet: \(dog.vetName) \(dog.vetPhone)") }

        // Activity, last 7 days.
        let week = (0..<7).reversed().map { back -> String in
            let day = cal.date(byAdding: .day, value: -back, to: .now) ?? .now
            return "\(day.formatted(.dateTime.weekday(.abbreviated))) \(RewardEngine.minutes(on: day, in: records))"
        }
        lines.append("Active minutes, last 7 days: \(week.joined(separator: ", ")).")
        let timed = records.filter { $0.kind.isTimed }.sorted { $0.end > $1.end }
        if let last = timed.first {
            lines.append("Last outing: \(last.kind.title.lowercased()), \(last.minutes) min, \(Format.ago(last.end).lowercased())"
                         + (last.distanceMeters > 0 ? ", \(Format.distance(last.distanceMeters, metric: metric))" : "") + ".")
        }
        let monthAgo = cal.date(byAdding: .day, value: -30, to: .now) ?? .now
        let month = timed.filter { $0.end >= monthAgo }
        lines.append("Last 30 days: \(month.count) outings, \(month.reduce(0) { $0 + $1.minutes }) minutes, \(Format.distance(month.reduce(0) { $0 + $1.distanceMeters }, metric: metric)).")

        // Bathroom.
        let potty = records.filter { $0.kind == .bathroom }
        for type in [BathroomType.pee, .poop] {
            let mine = potty.filter { $0.bathroom == type }
            let today = mine.filter { cal.isDateInToday($0.end) }.count
            let last = mine.map(\.end).max()
            lines.append("\(type.title): \(today) today" + (last.map { ", last \(Format.ago($0).lowercased())" } ?? ", none logged") + ".")
        }

        // Weight history.
        let weights = data.weights(for: dog.id).sorted { $0.date > $1.date }.prefix(6)
        if !weights.isEmpty {
            lines.append("Weigh-ins: " + weights.map { "\($0.date.formatted(date: .abbreviated, time: .omitted)) \(Format.weight($0.pounds, metric: metric))" }.joined(separator: "; ") + ".")
        }

        // Moods, last 14 days.
        let moods = data.moods().filter { $0.dogID == dog.id && $0.date >= (cal.date(byAdding: .day, value: -14, to: .now) ?? .now) }
        if !moods.isEmpty {
            lines.append("Moods, last 2 weeks (newest first): " + moods.prefix(12).map { "\($0.date.formatted(.dateTime.month(.abbreviated).day())) \($0.mood.rawValue)" }.joined(separator: ", ") + ".")
        }

        // Vaccines.
        let shots = data.vaccines(for: dog.id)
        if !shots.isEmpty {
            lines.append("Vaccines: " + shots.map { shot in
                "\(shot.name) given \(shot.given.formatted(date: .abbreviated, time: .omitted))"
                    + (shot.due.map { ", due \($0.formatted(date: .abbreviated, time: .omitted))\(shot.isOverdue ? " (overdue)" : "")" } ?? "")
            }.joined(separator: "; ") + ".")
        }

        // Vet records, with the start of their notes.
        let visits = ((try? data.context.fetch(FetchDescriptor<VetRecord>(sortBy: [SortDescriptor(\.date, order: .reverse)]))) ?? [])
            .filter { $0.dogID == dog.id }.prefix(3)
        for visit in visits {
            let notes = visit.notes.replacingOccurrences(of: "\n", with: " ").prefix(220)
            lines.append("Vet record: \(visit.title) on \(visit.date.formatted(date: .abbreviated, time: .omitted))" + (notes.isEmpty ? "." : ". Notes: \(notes)"))
        }

        // Streak, badges and goals.
        let streak = RewardEngine.currentStreak(in: records, goal: dog.goalMinutes)
        let badges = RewardEngine.earned(in: records, goal: dog.goalMinutes, birthday: dog.birthday).count
        lines.append("Goal streak: \(streak) days. Badges earned: \(badges) of \(Badge.allCases.count).")
        let goals = [("walk", dog.walkGoalMinutes), ("jog", dog.jogGoalMinutes), ("play", dog.playGoalMinutes)].filter { $0.1 > 0 }
        if !goals.isEmpty { lines.append("Per-activity goals: " + goals.map { "\($0.0) \($0.1) min" }.joined(separator: ", ") + ".") }
        if dog.peeGoal > 0 || dog.poopGoal > 0 { lines.append("Daily bathroom goals: \(dog.peeGoal) pees, \(dog.poopGoal) poops.") }

        // Recent outings, one per line.
        for outing in timed.prefix(8) {
            lines.append("Outing: \(outing.end.formatted(.dateTime.month(.abbreviated).day().hour().minute())) \(outing.kind.title.lowercased()) \(outing.minutes) min"
                         + (outing.distanceMeters > 0 ? ", \(Format.distance(outing.distanceMeters, metric: metric))" : "")
                         + (outing.walker.map { ", with \($0)" } ?? "") + ".")
        }

        // Bathroom pattern and 2-week averages.
        let twoWeeks = cal.date(byAdding: .day, value: -14, to: .now) ?? .now
        for type in [BathroomType.pee, .poop] {
            let times = potty.filter { $0.bathroom == type }.map(\.end)
            let recent = times.filter { $0 >= twoWeeks }.count
            if recent > 0 { lines.append("\(type.title)s in the last 2 weeks: \(recent), about \(String(format: "%.1f", Double(recent) / 14)) a day.") }
            if let pattern = BathroomPattern.make(times, type: type) {
                lines.append("Usual time between \(type.title.lowercased())s: \(BathroomPattern.hours(pattern.typical)).")
            }
            if let forecast = BathroomForecast.make(times, type: type) {
                lines.append("Estimated next \(type.title.lowercased()): \(forecast.nextText) (an estimate from the usual gap, not a certainty).")
                if !forecast.hoursText.isEmpty {
                    lines.append("Usual \(type.title.lowercased()) times of day: \(forecast.hoursText).")
                }
            }
        }

        // Mood mix, last 30 days.
        let monthMoods = data.moods().filter { $0.dogID == dog.id && $0.date >= monthAgo }
        if !monthMoods.isEmpty {
            let mix = Dictionary(grouping: monthMoods, by: \.mood).mapValues(\.count).sorted { $0.value > $1.value }
            lines.append("Mood mix, last 30 days: " + mix.map { "\($0.key.rawValue) \($0.value)" }.joined(separator: ", ") + ".")
        }

        // Contacts and stays.
        if !dog.emergencyVetName.isEmpty { lines.append("Emergency vet: \(dog.emergencyVetName) \(dog.emergencyVetPhone)") }
        if !dog.backupName.isEmpty { lines.append("Backup contact: \(dog.backupName) \(dog.backupPhone)") }
        if !dog.microchip.isEmpty { lines.append("Microchip: \(dog.microchip)") }
        if let until = dog.visitingUntil {
            lines.append("Staying with the owner as a sitter until \(until.formatted(date: .abbreviated, time: .omitted)), from \(dog.visitingFrom).")
        }
        return lines.joined(separator: "\n")
    }

    struct Answer {
        let reply: String
        let action: ChatAction?
    }

    /// One answer. A fresh session each time, with the latest data and the last few messages,
    /// so the facts are never stale and long chats never run out of room.
    static func ask(_ question: String, history: [(fromOwner: Bool, text: String)], facts: String,
                    dogID: UUID, dogName: String, metric: Bool) async throws -> Answer {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *), LocalAI.isAvailable {
            let session = LanguageModelSession(instructions: """
                You are LOKI, a friendly helper inside a dog activity app. You talk with the owner about their own dog, \(dogName).
                Use only the facts below. If the answer isn't in the facts, say you don't have that logged yet.
                Never invent numbers or dates. Describe only what the logs show, like counts, times, changes and patterns.
                Never diagnose, never name a possible illness or cause, never suggest treatments, medicines or doses,
                and never say whether something is normal or serious. For any health worry, say to ask their vet.
                Keep answers short and kind, with a little warmth. When asked for a report, summary or note for a vet,
                sitter or family member, write it in full with short labeled sections, ready to send. Units: \(metric ? "kilograms and kilometers" : "pounds and miles").
                Today is \(Date.now.formatted(date: .complete, time: .shortened)).
                Only set an action when the owner clearly asks you to log, add or save something.

                Facts:
                \(facts)
                """)
            // Earlier messages are trimmed so a long report never crowds out the facts.
            let recent = history.suffix(6).map { ($0.fromOwner ? "Owner: " : "LOKI: ") + String($0.text.prefix(300)) }.joined(separator: "\n")
            let prompt = recent.isEmpty ? "Owner: \(question)" : "Conversation so far:\n\(recent)\n\nOwner: \(question)"
            let turn: ChatTurn
            do {
                turn = try await session.respond(to: prompt, generating: ChatTurn.self).content
            } catch where !history.isEmpty {
                // Too much to read at once: try again with just the question.
                return try await ask(question, history: [], facts: facts, dogID: dogID, dogName: dogName, metric: metric)
            }
            return Answer(reply: turn.reply, action: action(from: turn, dogID: dogID, dogName: dogName))
        }
        #endif
        throw LocalAI.Failure.unavailable
    }

    #if canImport(FoundationModels)
    @available(iOS 26.0, *)
    private static func action(from turn: ChatTurn, dogID: UUID, dogName: String) -> ChatAction? {
        guard let kind = ChatAction.Kind(rawValue: turn.action) else { return nil }
        var number = turn.number
        let text = turn.text.trimmingCharacters(in: .whitespacesAndNewlines)
        switch kind {
        case .weight:
            guard number > 0 else { return nil }
            if text.lowercased().hasPrefix("kg") { number /= 0.453592 }
        case .walk:
            guard number > 0, number <= 600 else { return nil }
        case .mood:
            guard DogMood(rawValue: text.lowercased()) != nil else { return nil }
        case .allergy, .medication, .condition:
            guard !text.isEmpty else { return nil }
        case .pee, .poop: break
        }
        return ChatAction(kind: kind, number: number, text: text, dogID: dogID, dogName: dogName)
    }
    #endif
}

private struct ChatMessage: Identifiable, Equatable {
    let id = UUID()
    let fromOwner: Bool
    var text: String
    var action: ChatAction?
    var actionState: ActionState = .pending

    enum ActionState { case pending, saved, skipped }
}

/// The LOKI tab: ask about your dog's own data, or ask LOKI to log something. Shown only with AI on.
struct LokiChatView: View {
    @Query(sort: \Dog.createdAt) private var dogs: [Dog]
    @AppStorage(Selection.key) private var selectedID = ""
    @AppStorage(Units.key) private var metric = false
    @AppStorage(TabBarPrefs.styleKey) private var barStyle = "apple"
    @State private var messages: [ChatMessage] = []
    @State private var input = ""
    @State private var thinking = false
    @FocusState private var typing: Bool

    private var dog: Dog? { currentDog(dogs, selectedID: selectedID) }

    private var suggestions: [String] {
        let name = dog?.name ?? "my dog"
        return ["How was \(name)'s week?",
                "When did \(name) last poop?",
                "Is \(name) due for any vaccines?",
                "How has \(name)'s mood been?",
                "Log \(name)'s weight as 62 lb",
                "Write a health report for the vet",
                "Write a care note for a sitter"]
    }

    var body: some View {
        NavigationStack {
            ZStack {
                GlowBackground(colors: [.lokiLilac, .lokiSky, .lokiMint])
                VStack(spacing: 0) {
                    PageTopBar {
                        if dogs.count > 1 {
                            Menu {
                                ForEach(dogs) { d in
                                    Button { selectedID = d.id.uuidString } label: {
                                        if d.id == dog?.id { Label(d.name, systemImage: "checkmark") } else { Text(d.name) }
                                    }
                                }
                            } label: {
                                HStack(spacing: 6) {
                                    PageTitle(text: "Ask about \(dog?.name ?? "")")
                                    Image(systemName: "chevron.down").font(.headline.weight(.bold)).foregroundStyle(.secondary)
                                }
                            }
                            .buttonStyle(.plain)
                        } else {
                            PageTitle(text: "Ask LOKI")
                        }
                    } trailing: {
                        if !messages.isEmpty {
                            Button { withAnimation { messages = [] } } label: {
                                Image(systemName: "arrow.counterclockwise").font(.body.weight(.semibold))
                                    .frame(width: 42, height: 42)
                            }
                            .buttonStyle(.plain)
                            .glassOrb()
                            .accessibilityLabel("Start over")
                        }
                    }
                    .padding(.horizontal, 20)

                    ScrollViewReader { proxy in
                        ScrollView {
                            VStack(alignment: .leading, spacing: 12) {
                                if !LocalAI.isAvailable {
                                    Label(LocalAI.statusText, systemImage: "exclamationmark.circle")
                                        .font(.subheadline)
                                        .padding(16)
                                        .glassCard(radius: 20)
                                }
                                if messages.isEmpty { welcome }
                                ForEach($messages) { $message in
                                    bubble($message).id(message.id)
                                }
                                if thinking {
                                    HStack(spacing: 8) {
                                        ProgressView()
                                        Text("Thinking on this iPhone...").font(.subheadline).foregroundStyle(.secondary)
                                    }
                                    .id("thinking")
                                }
                            }
                            .padding(.horizontal, 20)
                            .padding(.vertical, 12)
                        }
                        .scrollDismissesKeyboard(.interactively)
                        .onChange(of: messages.count) { _, _ in
                            withAnimation { proxy.scrollTo(messages.last?.id, anchor: .bottom) }
                        }
                        .onChange(of: thinking) { _, on in if on { withAnimation { proxy.scrollTo("thinking", anchor: .bottom) } } }
                    }

                    inputBar
                        // With the right-side tab bar, keep the box above it so Send is never covered.
                        // While typing, the bar is behind the keyboard, so no extra room is needed.
                        .padding(.bottom, barStyle == "loki" && !typing ? 62 : 0)
                }
            }
            .toolbar(.hidden, for: .navigationBar)
        }
    }

    private var welcome: some View {
        VStack(alignment: .leading, spacing: 14) {
            Image(systemName: "sparkles").font(.system(size: 34, weight: .semibold)).foregroundStyle(Color.lokiLilac)
            Text("Ask about \(dog?.name ?? "your dog")").font(.title2.weight(.heavy))
            Text("LOKI can read everything you've logged: walks, pee and poop, moods, weight, vaccines and the profile. It can also log things for you, and always asks before saving.")
                .font(.subheadline).foregroundStyle(.secondary)
            FlowChips(items: suggestions) { send($0) }
            Text("Runs only on this iPhone. Nothing is uploaded. AI can be wrong, so check anything important, and ask your vet about health.")
                .font(.caption).foregroundStyle(.secondary)
        }
        .padding(18)
        .glassCard(radius: 24)
    }

    @ViewBuilder
    private func bubble(_ message: Binding<ChatMessage>) -> some View {
        let m = message.wrappedValue
        if m.fromOwner {
            HStack {
                Spacer(minLength: 50)
                Text(m.text)
                    .font(.body)
                    .foregroundStyle(Color.black.opacity(0.85))
                    .padding(.horizontal, 14).padding(.vertical, 10)
                    .background(Color.lokiMint, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
        } else {
            VStack(alignment: .leading, spacing: 8) {
                Label("LOKI · on-device AI", systemImage: "sparkles").font(.caption.weight(.bold)).foregroundStyle(Color.lokiLilac)
                Text(m.text).font(.body).textSelection(.enabled)
                if let action = m.action { actionCard(action, state: message.actionState) }
                ShareLink(item: m.text) {
                    Label("Share", systemImage: "square.and.arrow.up").font(.caption.weight(.semibold))
                }
                .tint(Color.lokiLilac)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassCard(radius: 20)
            .padding(.trailing, 30)
        }
    }

    private func actionCard(_ action: ChatAction, state: Binding<ChatMessage.ActionState>) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(action.summary, systemImage: "square.and.arrow.down").font(.subheadline.weight(.semibold))
            switch state.wrappedValue {
            case .pending:
                HStack(spacing: 10) {
                    Button {
                        action.save()
                        withAnimation { state.wrappedValue = .saved }
                    } label: {
                        Text("Save").font(.subheadline.weight(.bold)).frame(maxWidth: .infinity).padding(.vertical, 10)
                            .foregroundStyle(Color.black.opacity(0.85))
                            .background(Color.lokiMint, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    Button {
                        withAnimation { state.wrappedValue = .skipped }
                    } label: {
                        Text("No thanks").font(.subheadline.weight(.bold)).frame(maxWidth: .infinity).padding(.vertical, 10)
                            .background(Color.white.opacity(0.1), in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            case .saved:
                Label("Saved", systemImage: "checkmark.circle.fill").font(.subheadline.weight(.bold)).foregroundStyle(Color.lokiMint)
            case .skipped:
                Text("Not saved.").font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .padding(12)
        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .sensoryFeedback(.success, trigger: state.wrappedValue == .saved)
    }

    private var inputBar: some View {
        VStack(spacing: 6) {
        // Where the answers come from, right where you ask.
        Label("On-device AI. Private, nothing leaves this iPhone.", systemImage: "lock.fill")
            .font(.caption2.weight(.semibold))
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity)
        HStack(spacing: 10) {
            TextField("Ask about \(dog?.name ?? "your dog")...", text: $input, axis: .vertical)
                .lineLimit(1...4)
                .focused($typing)
                .submitLabel(.send)
                .onSubmit { send(input) }
                .padding(.horizontal, 14).padding(.vertical, 10)
                .glassCard(radius: 22)
            if typing {
                Button { typing = false } label: {
                    Image(systemName: "keyboard.chevron.compact.down").font(.headline)
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(.plain)
                .glassOrb()
                .accessibilityLabel("Hide keyboard")
                .transition(.scale.combined(with: .opacity))
            }
            Button { send(input) } label: {
                Image(systemName: "arrow.up").font(.headline.weight(.bold))
                    .foregroundStyle(Color.black.opacity(0.85))
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(Color.lokiMint))
            }
            .buttonStyle(.plain)
            .disabled(input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || thinking)
            .opacity(input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? 0.5 : 1)
            .accessibilityLabel("Send")
        }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .animation(.snappy, value: typing)
    }

    private func send(_ raw: String) {
        let question = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !question.isEmpty, !thinking, let dog else { return }
        let history = messages.map { (fromOwner: $0.fromOwner, text: $0.text) }
        withAnimation { messages.append(ChatMessage(fromOwner: true, text: question)) }
        input = ""
        thinking = true
        let facts = LokiChatBrain.facts(for: dog, metric: metric)
        Task {
            do {
                let dogID = dog.id, dogName = dog.name
                let answer = try await LokiChatBrain.ask(question, history: history, facts: facts,
                                                         dogID: dogID, dogName: dogName, metric: metric)
                withAnimation { messages.append(ChatMessage(fromOwner: false, text: answer.reply, action: answer.action)) }
            } catch {
                withAnimation {
                    messages.append(ChatMessage(fromOwner: false, text: "Sorry, I couldn't answer that just now. \(LocalAI.isAvailable ? "Try asking a little differently." : LocalAI.statusText)"))
                }
            }
            thinking = false
        }
    }
}

/// Suggestion chips that wrap onto new lines.
private struct FlowChips: View {
    let items: [String]
    let onTap: (String) -> Void

    var body: some View {
        FlowLayout(spacing: 8) {
            ForEach(items, id: \.self) { item in
                Button { onTap(item) } label: {
                    Text(item).font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 12).padding(.vertical, 8)
                        .background(Color.white.opacity(0.08), in: Capsule())
                        .overlay(Capsule().strokeBorder(Color.lokiLilac.opacity(0.35)))
                }
                .buttonStyle(.plain)
            }
        }
    }
}

private struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 320
        var x: CGFloat = 0, y: CGFloat = 0, row: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x + size.width > width, x > 0 { x = 0; y += row + spacing; row = 0 }
            x += size.width + spacing
            row = max(row, size.height)
        }
        return CGSize(width: width, height: y + row)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, row: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x + size.width > bounds.maxX, x > bounds.minX { x = bounds.minX; y += row + spacing; row = 0 }
            view.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            row = max(row, size.height)
        }
    }
}
