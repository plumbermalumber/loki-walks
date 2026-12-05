import Foundation
import CryptoKit
import Observation
import SwiftData
import Supabase
import UserNotifications

/// Household sharing: two or more people see and add to the same dogs' data.
///
/// How it stays private:
/// - No accounts. Each phone signs in to the sync server anonymously.
/// - Every record is encrypted on the phone (AES-GCM, 256-bit) before it's sent.
/// - The key is created on the phone and travels only inside the invite link (after the #,
///   which never reaches a server). The server stores scrambled data it can't read.
/// - The format is plain JSON + standard AES-GCM, so a future Android app can read it too.
@MainActor
@Observable
final class HouseholdSync {
    static let shared = HouseholdSync()

    struct Membership: Codable {
        var householdID: UUID
        var joinCode: String
        var key: Data
    }

    struct Member: Decodable, Identifiable {
        let user_id: UUID
        /// Encrypted on the server. Opened with the household key after it's fetched.
        var display_name: String
        var id: UUID { user_id }
    }

    private(set) var membership: Membership?
    private(set) var members: [Member] = []
    private(set) var lastSynced: Date?
    private(set) var problem: String?
    private(set) var isSyncing = false

    var isConfigured: Bool { SupabaseConfig.isSet }
    var isSharing: Bool { membership != nil }

    private(set) var client: SupabaseClient?
    private var pending: Task<Void, Never>?
    private var rejoined = false
    private var applyingRemote = false

    /// What was last sent or received for each record (id → fingerprint), so only changes are sent.
    private var fingerprints: [String: String] = [:]
    private let lastPullKey = "household.lastPull"

    private init() {
        if let data = Keychain.load(), let saved = try? JSONDecoder().decode(Membership.self, from: data) {
            membership = saved
        }
        fingerprints = (try? JSONDecoder().decode([String: String].self, from: Data(contentsOf: Self.fingerprintsURL))) ?? [:]
        if let url = SupabaseConfig.url, SupabaseConfig.isSet {
            client = SupabaseClient(supabaseURL: url, supabaseKey: SupabaseConfig.anonKey)
        }
    }

    // MARK: Invite link

    /// lokiwalks://join?h=<household>&c=<code>#k=<key>. The key part never leaves the phones.
    var inviteURL: URL? {
        guard let membership else { return nil }
        var parts = URLComponents()
        parts.scheme = "lokiwalks"
        parts.host = "join"
        parts.queryItems = [URLQueryItem(name: "h", value: membership.householdID.uuidString),
                            URLQueryItem(name: "c", value: membership.joinCode)]
        parts.fragment = "k=" + Self.base64URL(membership.key)
        return parts.url
    }

    // MARK: Start, join, leave

    /// Who started this household. Only they can remove people.
    private(set) var startedBy: UUID?
    private(set) var myID: UUID?
    var canRemovePeople: Bool { startedBy != nil && startedBy == myID }

    func isMember(_ h: UUID) async throws -> Bool {
        guard let client else { throw SyncError.server }
        let me = try await client.auth.session.user.id
        struct Row: Decodable { let user_id: UUID }
        let rows: [Row] = try await client.from("household_members").select("user_id")
            .eq("household_id", value: h.uuidString).eq("user_id", value: me.uuidString).execute().value
        return !rows.isEmpty
    }

    /// Removes someone (for example after a breakup). Their phone stops getting updates right away,
    /// and old invite links stop working. What's already on their phone stays there.
    func remove(_ member: Member) async {
        guard let client, let membership else { return }
        do {
            struct Params: Encodable { let h: UUID; let member: UUID }
            let code: String = try await client.rpc("remove_member", params: Params(h: membership.householdID, member: member.user_id))
                .execute().value
            var updated = membership
            updated.joinCode = code
            self.membership = updated
            if let data = try? JSONEncoder().encode(updated) { Keychain.save(data) }
            members.removeAll { $0.user_id == member.user_id }
            problem = nil
        } catch {
            problem = Self.explain(error, doing: "Couldn't remove them.")
        }
    }

    func startSharing(name: String) async {
        guard let client else { return }
        do {
            try await signIn()
            struct Created: Decodable { let id: UUID; let join_code: String }
            let key = SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) }
            let rows: [Created] = try await client.rpc("create_household",
                params: ["display_name": Self.sealName(name, key)]).execute().value
            guard let created = rows.first else { throw SyncError.server }
            remember(Membership(householdID: created.id, joinCode: created.join_code, key: key))
            await syncNow()
        } catch {
            problem = Self.explain(error, doing: "Couldn't start sharing.")
        }
    }

    /// Handles an invite link opened on this iPhone. Returns true if it joined.
    @discardableResult
    func join(_ url: URL, name: String) async -> Bool {
        guard url.scheme == "lokiwalks", url.host == "join",
              let parts = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let h = parts.queryItems?.first(where: { $0.name == "h" })?.value.flatMap(UUID.init(uuidString:)),
              let c = parts.queryItems?.first(where: { $0.name == "c" })?.value,
              let fragment = parts.fragment, fragment.hasPrefix("k="),
              let key = Self.data(base64URL: String(fragment.dropFirst(2))), key.count == 32 else {
            problem = "That invite link doesn't look right. Ask for a new one."
            return false
        }
        do {
            try await signIn()
            guard try await joinOnServer(h, code: c, name: Self.sealName(name, key)) else {
                problem = "That invite isn't valid anymore. Ask for a new one."
                return false
            }
            remember(Membership(householdID: h, joinCode: c, key: key))
            await syncNow()
            return true
        } catch {
            problem = Self.explain(error, doing: "Couldn't join.")
            return false
        }
    }

    /// Stops sharing on this iPhone. Everything already here stays here.
    /// Stops sharing. If this iPhone started the household, it ends for everyone (the others
    /// get asked whether to keep this iPhone's dogs). `removeTheirDogs`: dogs that came from the
    /// others leave this iPhone too. This iPhone's own dogs always stay.
    func leave(removeTheirDogs: Bool) async {
        guard let client, let membership else { return }
        let household = membership.householdID
        if canRemovePeople {
            _ = try? await client.rpc("close_household", params: ["h": household]).execute()
        } else if let user = try? await client.auth.session.user.id {
            _ = try? await client.from("household_members").delete()
                .eq("household_id", value: household.uuidString)
                .eq("user_id", value: user.uuidString)
                .execute()
        }
        forget()
        if removeTheirDogs { DataController.shared.removeSharedDogs(from: household) }
    }

    /// Names of the dogs that came to this iPhone from the others in the household.
    var sharedInDogNames: [String] {
        guard let membership else { return [] }
        return DataController.shared.sharedDogs(from: membership.householdID).map(\.name)
    }

    /// Sharing ended from the other side (they stopped, or removed this iPhone): their dogs,
    /// waiting for "Remove or keep?" on this iPhone.
    var endedHousehold: (id: UUID, names: [String])?

    private func forget() {
        stopLive()
        liveWalkID = nil
        membership = nil
        members = []
        startedBy = nil
        Keychain.delete()
        fingerprints = [:]
        saveFingerprints()
        UserDefaults.standard.removeObject(forKey: lastPullKey)
        // A new household later starts with nothing shared until you pick again.
        for dog in DataController.shared.dogs() where dog.shareWithHousehold { dog.shareWithHousehold = false }
        DataController.shared.save(fromSync: true)
    }

    // MARK: Syncing

    /// Called after local changes. Waits a moment so a burst of edits goes out together.
    func scheduleSync() {
        guard isSharing, !applyingRemote else { return }
        pending?.cancel()
        pending = Task {
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            await syncNow()
        }
    }

    func syncNow() async {
        guard let client, let membership, !isSyncing else { return }
        isSyncing = true
        defer { isSyncing = false }
        do {
            try await signIn()
            // Still in? A new iPhone (or a fresh sign-in) rejoins automatically with the saved invite.
            // If that fails, someone removed this iPhone: stop quietly and say so.
            if !(try await isMember(membership.householdID)) {
                let back = try await joinOnServer(membership.householdID, code: membership.joinCode,
                                                  name: UserDefaults.standard.string(forKey: "walkerName") ?? "")
                if !back {
                    let household = membership.householdID
                    forget()
                    let names = DataController.shared.sharedDogs(from: household).map(\.name)
                    if names.isEmpty {
                        problem = "You're no longer in this household. Everything already on this iPhone stays here."
                    } else {
                        endedHousehold = (household, names)
                    }
                    return
                }
            }
            rejoined = true
            // Pick up a new invite code if people were removed.
            struct Home: Decodable { let join_code: String; let created_by: UUID }
            if let home: Home = try? await client.from("households").select("join_code, created_by")
                .eq("id", value: membership.householdID.uuidString).single().execute().value {
                startedBy = home.created_by
                if home.join_code != membership.joinCode {
                    var updated = membership
                    updated.joinCode = home.join_code
                    self.membership = updated
                    if let data = try? JSONEncoder().encode(updated) { Keychain.save(data) }
                }
            }
            myID = try? await client.auth.session.user.id
            let key = SymmetricKey(data: membership.key)
            try await pull(client, membership, key)
            try await push(client, membership, key)
            let fetched: [Member]? = try? await client.from("household_members").select("user_id, display_name")
                .eq("household_id", value: membership.householdID.uuidString).execute().value
            if let fetched {
                members = fetched.map { member in
                    var open = member
                    open.display_name = Self.openName(member.display_name, membership.key)
                    return open
                }
            }
            lastSynced = .now
            problem = nil
        } catch {
            problem = Self.explain(error, doing: "Sync didn't finish. It'll try again next time LOKI opens.")
        }
    }

    struct RecordRow: Codable {
        let id: UUID
        let household_id: UUID
        let kind: String
        let payload: String
        let deleted: Bool
        var updated_at: String?
    }

    private func push(_ client: SupabaseClient, _ membership: Membership, _ key: SymmetricKey) async throws {
        let local = localPayloads()
        var rows: [RecordRow] = []
        for (id, item) in local {
            let print = Self.fingerprint(item.json)
            guard fingerprints[id] != print else { continue }
            rows.append(RecordRow(id: UUID(uuidString: id) ?? UUID(), household_id: membership.householdID, kind: item.kind,
                                  payload: try Self.seal(item.json, key), deleted: false))
            fingerprints[id] = print
        }
        // Anything sent before that's gone now was deleted on this iPhone.
        for id in fingerprints.keys where local[id] == nil && fingerprints[id] != "deleted" {
            rows.append(RecordRow(id: UUID(uuidString: id) ?? UUID(), household_id: membership.householdID, kind: "deleted",
                                  payload: try Self.seal(Data("{}".utf8), key), deleted: true))
            fingerprints[id] = "deleted"
        }
        for start in stride(from: 0, to: rows.count, by: 200) {
            let chunk = Array(rows[start..<min(start + 200, rows.count)])
            try await client.from("records").upsert(chunk, onConflict: "id").execute()
        }
        saveFingerprints()
    }

    /// Brings in what the other phones changed. Returns how many changes came in.
    @discardableResult
    private func pull(_ client: SupabaseClient, _ membership: Membership, _ key: SymmetricKey) async throws -> Int {
        var applied = 0
        var since = UserDefaults.standard.string(forKey: lastPullKey) ?? "1970-01-01T00:00:00Z"
        applyingRemote = true
        defer { applyingRemote = false }
        for _ in 0..<50 {
            let rows: [RecordRow] = try await client.from("records").select()
                .eq("household_id", value: membership.householdID.uuidString)
                .gt("updated_at", value: since)
                .order("updated_at")
                .limit(500)
                .execute().value
            for row in rows {
                let id = row.id.uuidString
                if row.kind == Self.liveKind {
                    // A walk in progress on another phone: a heads up, never saved as data.
                    if let json = try? Self.open(row.payload, key) { announce(json, id: row.id) }
                    if let stamp = row.updated_at { since = stamp }
                    continue
                }
                if row.deleted {
                    // Skipped: this iPhone's own delete coming back, or something the others
                    // can't remove here (your own dogs, and anything about dogs you don't share).
                    if fingerprints[id] != "deleted" && DataController.shared.householdMayDelete(row.id) {
                        DataController.shared.deleteRemote(id: row.id)
                    }
                    fingerprints[id] = "deleted"
                } else if let json = try? Self.open(row.payload, key), fingerprints[id] != Self.fingerprint(json) {
                    DataController.shared.applyRemote(kind: row.kind, json: json, household: membership.householdID)
                    fingerprints[id] = Self.fingerprint(json)
                }
                if let stamp = row.updated_at { since = stamp }
                applied += 1
            }
            if rows.count < 500 { break }
        }
        UserDefaults.standard.set(since, forKey: lastPullKey)
        // Nothing new: skip the save, which would also refresh the watch, widgets and reminders.
        if applied > 0 { DataController.shared.save(fromSync: true) }
        return applied
    }

    /// A light check for the other phones' changes while LOKI is open: one small query that
    /// usually comes back empty. Nothing is sent (changes made here go out on their own, about
    /// 2 seconds after they happen). Returns how many changes came in.
    @discardableResult
    func pullNow() async -> Int {
        guard let client, let membership, !isSyncing else { return 0 }
        isSyncing = true
        defer { isSyncing = false }
        do {
            try await signIn()
            let count = try await pull(client, membership, SymmetricKey(data: membership.key))
            if count > 0 { lastSynced = .now }
            return count
        } catch {
            return 0
        }
    }

    /// Every shareable record on this iPhone, as JSON.
    private func localPayloads() -> [String: (kind: String, json: Data)] {
        let context = DataController.shared.context
        let encoder = JSONCoding.encoder
        var out: [String: (kind: String, json: Data)] = [:]
        // Only dogs you switched on (and dogs that came from the household) go out, with their
        // walks, weights and shots. Private dogs and sitter-pass visitors never do.
        let dogs = ((try? context.fetch(FetchDescriptor<Dog>())) ?? []).filter(\.inHousehold)
        let shared = Set(dogs.map(\.id))
        for dog in dogs {
            if let json = try? encoder.encode(DogPayload(dog)) { out[dog.id.uuidString] = ("dog", json) }
        }
        for activity in (try? context.fetch(FetchDescriptor<Activity>())) ?? [] where !shared.isDisjoint(with: activity.dogIDs) {
            if let json = try? encoder.encode(activity.record) { out[activity.id.uuidString] = ("activity", json) }
        }
        for weight in (try? context.fetch(FetchDescriptor<WeightEntry>())) ?? [] where shared.contains(weight.dogID) {
            if let json = try? encoder.encode(WeightPayload(weight)) { out[weight.id.uuidString] = ("weight", json) }
        }
        for shot in (try? context.fetch(FetchDescriptor<Vaccine>())) ?? [] where shared.contains(shot.dogID) {
            if let json = try? encoder.encode(VaccinePayload(shot)) { out[shot.id.uuidString] = ("vaccine", json) }
        }
        return out
    }

    // MARK: Live updates

    /// While LOKI is open, the server taps this iPhone on the shoulder the moment another phone
    /// in the household saves something, and the usual small "anything new?" check runs right
    /// away. The tap carries no data (and the data is encrypted anyway). Nothing runs while
    /// LOKI is in the background. If Realtime isn't switched on in Supabase, nothing breaks:
    /// the regular checks every 30 to 90 seconds carry on.
    private var liveTask: Task<Void, Never>?
    private var liveStopping: Task<Void, Never>?
    /// The server's taps are coming through, so the regular checks can ease right off.
    private(set) var liveConnected = false

    func startLive() {
        guard liveTask == nil, let client, let membership else { return }
        let household = membership.householdID.uuidString.lowercased()
        let previous = liveStopping
        liveTask = Task {
            // The last connection closes fully before a new one opens.
            await previous?.value
            do { try await signIn() } catch { return }
            guard !Task.isCancelled else { return }
            let channel = client.channel("household-\(household)")
            let changes = channel.postgresChange(AnyAction.self, schema: "public", table: "records",
                                                 filter: .eq("household_id", value: household))
            // If Realtime isn't switched on in Supabase, this fails quietly and the regular checks carry on.
            do { try await channel.subscribeWithError() } catch {
                await client.removeChannel(channel)
                return
            }
            liveConnected = true
            defer { liveConnected = false }
            for await _ in changes {
                // A burst of changes comes in as one check.
                try? await Task.sleep(for: .milliseconds(400))
                var waited = 0
                while isSyncing, waited < 30, !Task.isCancelled {
                    try? await Task.sleep(for: .milliseconds(500))
                    waited += 1
                }
                if Task.isCancelled { break }
                await pullNow()
            }
            await client.removeChannel(channel)
        }
    }

    /// LOKI went to the background (or sharing stopped): close the connection.
    func stopLive() {
        guard let task = liveTask else { return }
        task.cancel()
        liveStopping = task
        liveTask = nil
        liveConnected = false
    }

    // MARK: Walk in progress

    /// "Alex is out with Waffles": when a walk, jog or play starts on one phone (or its watch),
    /// the others in the household get a notice. Encrypted like everything else, and removed
    /// from the server when the walk ends. Not kept in anyone's history.
    nonisolated static let walkNoticeKey = "household.walkNotices"
    nonisolated static let liveKind = "live"
    nonisolated static let noticePrefix = "household.live."

    struct LiveWalk: Codable {
        let device: String
        let walker: String
        let dogs: String
        let kind: String
        let start: Date
    }

    private var liveWalkID: UUID?
    private var announced: Set<UUID> = []

    /// This iPhone's own random id, so it doesn't announce its own walks to itself.
    private static var deviceID: String {
        let key = "household.deviceID"
        if let saved = UserDefaults.standard.string(forKey: key) { return saved }
        let made = UUID().uuidString
        UserDefaults.standard.set(made, forKey: key)
        return made
    }

    func walkStarted(_ kind: ActivityKind, dogIDs: [UUID]?, dogs: String) {
        guard isSharing, kind != .bathroom else { return }
        // Only walks with a shared dog send a notice, and only shared dogs are named.
        let shared = DataController.shared.dogs().filter(\.inHousehold)
        let going: [Dog]
        if let dogIDs { going = shared.filter { dogIDs.contains($0.id) } } else { going = shared.filter { dogs.contains($0.name) } }
        guard !going.isEmpty else { return }
        let named = DogNames.label(going.map(\.name))
        if let old = liveWalkID { Task { await sendLive(old, nil) } }
        let id = UUID()
        liveWalkID = id
        let walk = LiveWalk(device: Self.deviceID, walker: UserDefaults.standard.string(forKey: "walkerName") ?? "",
                            dogs: named, kind: kind.rawValue, start: .now)
        Task { await sendLive(id, walk) }
    }

    func walkEnded() {
        guard let id = liveWalkID else { return }
        liveWalkID = nil
        Task { await sendLive(id, nil) }
    }

    private func sendLive(_ id: UUID, _ walk: LiveWalk?) async {
        guard let client, let membership else { return }
        do {
            try await signIn()
            let key = SymmetricKey(data: membership.key)
            let row: RecordRow
            if let walk {
                row = RecordRow(id: id, household_id: membership.householdID, kind: Self.liveKind,
                                payload: try Self.seal(try JSONCoding.encoder.encode(walk), key), deleted: false)
            } else {
                row = RecordRow(id: id, household_id: membership.householdID, kind: "deleted",
                                payload: try Self.seal(Data("{}".utf8), key), deleted: true)
            }
            try await client.from("records").upsert([row], onConflict: "id").execute()
        } catch {
            // No signal: the notice is skipped. The walk itself still syncs when it's saved.
        }
    }

    private func announce(_ json: Data, id: UUID) {
        guard UserDefaults.standard.object(forKey: Self.walkNoticeKey) as? Bool ?? true,
              !announced.contains(id),
              let walk = try? JSONCoding.decoder.decode(LiveWalk.self, from: json),
              walk.device != Self.deviceID,
              walk.start > Date().addingTimeInterval(-2 * 3600) else { return }
        announced.insert(id)
        let who = walk.walker.trimmingCharacters(in: .whitespaces).isEmpty ? "Someone" : walk.walker
        let what = ActivityKind(rawValue: walk.kind) ?? .walk
        let dogs = walk.dogs.trimmingCharacters(in: .whitespaces)
        let content = UNMutableNotificationContent()
        switch what {
        case .jog: content.title = dogs.isEmpty ? "\(who) went for a jog" : "\(who) took \(dogs) for a jog"
        case .play: content.title = dogs.isEmpty ? "\(who) started playtime" : "\(who) is playing with \(dogs)"
        default: content.title = dogs.isEmpty ? "\(who) went for a walk" : "\(who) took \(dogs) for a walk"
        }
        content.body = "Started just now. You'll see it in History when they're back."
        content.sound = .default
        content.threadIdentifier = "household"
        UNUserNotificationCenter.current().add(
            UNNotificationRequest(identifier: Self.noticePrefix + id.uuidString, content: content, trigger: nil))
    }

    // MARK: Helpers

    enum SyncError: Error { case server }

    /// Turns a failure into words that say what to fix, instead of always blaming the internet.
    /// The details go to the person only, never anywhere else.
    nonisolated static func explain(_ error: Error, doing: String) -> String {
        if !SupabaseConfig.isSet {
            return "\(doing) Sharing isn't set up in this build of LOKI."
        }
        if let url = error as? URLError {
            switch url.code {
            case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed:
                return "\(doing) This iPhone isn't online right now. Try again on Wi-Fi or cellular."
            case .timedOut, .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed:
                return "\(doing) The sharing server didn't answer. If you run LOKI's Supabase project, check that it isn't paused."
            default:
                break
            }
        }
        let text = (String(describing: error) + " " + error.localizedDescription).lowercased()
        if text.contains("anonymous") {
            return "\(doing) The sharing server has anonymous sign-ins turned off. In Supabase: Authentication, Sign In / Providers, turn on Anonymous sign-ins."
        }
        if text.contains("pgrst202") || text.contains("could not find the function") || text.contains("does not exist") {
            return "\(doing) The sharing server is missing a setup step. Run LOKI's Supabase files (schema, then updates 2 to 5) in the SQL Editor."
        }
        if text.contains("paused") || text.contains("project not found") {
            return "\(doing) The sharing server is paused. In Supabase, open the LOKI project and tap Restore."
        }
        if text.contains("rate limit") || text.contains("429") {
            return "\(doing) Too many tries in a row. Wait a minute and try again."
        }
        let detail = error.localizedDescription.trimmingCharacters(in: .whitespacesAndNewlines)
        return "\(doing) \(detail.isEmpty ? "Try again in a moment." : "Details: " + String(detail.prefix(160)))"
    }

    func signIn() async throws {
        guard let client else { throw SyncError.server }
        if (try? await client.auth.session) == nil {
            _ = try await client.auth.signInAnonymously()
        }
    }

    func joinOnServer(_ h: UUID, code: String, name: String) async throws -> Bool {
        guard let client else { throw SyncError.server }
        struct Params: Encodable { let h: UUID; let c: String; let display_name: String }
        return try await client.rpc("join_household", params: Params(h: h, c: code, display_name: name)).execute().value
    }

    private func remember(_ new: Membership) {
        membership = new
        rejoined = true
        if let data = try? JSONEncoder().encode(new) { Keychain.save(data) }
        startLive()
        fingerprints = [:]
        saveFingerprints()
        UserDefaults.standard.removeObject(forKey: lastPullKey)
    }

    private static var fingerprintsURL: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("household-fingerprints.json")
    }

    private func saveFingerprints() {
        try? FileManager.default.createDirectory(at: Self.fingerprintsURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? JSONEncoder().encode(fingerprints).write(to: Self.fingerprintsURL, options: .atomic)
    }

    static func fingerprint(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    static func seal(_ data: Data, _ key: SymmetricKey) throws -> String {
        guard let combined = try AES.GCM.seal(data, using: key).combined else { throw SyncError.server }
        return combined.base64EncodedString()
    }

    /// Names are encrypted with the household key too, so the server only ever sees scrambled text.
    static func sealName(_ name: String, _ key: Data) -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let sealed = try? seal(Data(trimmed.utf8), SymmetricKey(data: key)) else { return "" }
        return "enc:" + sealed
    }

    /// Opens a name from the server. Names saved by older versions weren't encrypted and are shown as they are.
    static func openName(_ text: String, _ key: Data) -> String {
        guard text.hasPrefix("enc:") else { return text }
        guard let data = try? open(String(text.dropFirst(4)), SymmetricKey(data: key)) else { return "" }
        return String(decoding: data, as: UTF8.self)
    }

    static func open(_ text: String, _ key: SymmetricKey) throws -> Data {
        guard let data = Data(base64Encoded: text) else { throw SyncError.server }
        return try AES.GCM.open(AES.GCM.SealedBox(combined: data), using: key)
    }

    static func base64URL(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    static func data(base64URL text: String) -> Data? {
        var s = text.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while s.count % 4 != 0 { s += "=" }
        return Data(base64Encoded: s)
    }
}

// MARK: Shared record formats (plain JSON, readable by any platform)

struct DogPayload: Codable {
    var id: UUID
    var name: String
    var breed: String
    var sizeRaw: String
    var weightLb: Double
    var color: String
    var birthday: Date?
    var goalMinutes: Int
    var createdAt: Date
    var photo: Data?
    var photoAddedAt: Date?
    var profileFilledAt: Date?
    var sex: String
    var neutered: Bool
    var microchip: String
    var conditions: String
    var allergies: String
    var medications: String
    var behavior: String
    var diet: String
    var vetName: String
    var vetPhone: String
    // Added in build 17. Optional so older records still read.
    var walkGoalMinutes: Int?
    var jogGoalMinutes: Int?
    var playGoalMinutes: Int?
    var peeGoal: Int?
    var poopGoal: Int?
    var emergencyVetName: String?
    var emergencyVetPhone: String?
    var backupName: String?
    var backupPhone: String?
    // Added in build 23: the feeding plan.
    var mealsPerDay: Int?
    var mealAmount: Double?
    var mealUnit: String?
    var foodName: String?
    var mealTimes: String?
    // Added in build 32: breeder mode's parent links.
    var parentIDsRaw: String?
    // Added in build 58: the behavior profile, for sitters.
    var behaviorProfile: String?

    init(_ d: Dog) {
        id = d.id; name = d.name; breed = d.breed; sizeRaw = d.sizeRaw; weightLb = d.weightLb; color = d.color
        birthday = d.birthday; goalMinutes = d.goalMinutes; createdAt = d.createdAt; photo = d.photo
        photoAddedAt = d.photoAddedAt; profileFilledAt = d.profileFilledAt; sex = d.sex; neutered = d.neutered
        microchip = d.microchip; conditions = d.conditions; allergies = d.allergies; medications = d.medications
        behavior = d.behavior; diet = d.diet; vetName = d.vetName; vetPhone = d.vetPhone
        // Left out (nil) when unset, so dogs that never use them keep the same fingerprint and don't re-upload.
        walkGoalMinutes = d.walkGoalMinutes == 0 ? nil : d.walkGoalMinutes
        jogGoalMinutes = d.jogGoalMinutes == 0 ? nil : d.jogGoalMinutes
        playGoalMinutes = d.playGoalMinutes == 0 ? nil : d.playGoalMinutes
        peeGoal = d.peeGoal == 0 ? nil : d.peeGoal
        poopGoal = d.poopGoal == 0 ? nil : d.poopGoal
        emergencyVetName = d.emergencyVetName.isEmpty ? nil : d.emergencyVetName
        emergencyVetPhone = d.emergencyVetPhone.isEmpty ? nil : d.emergencyVetPhone
        backupName = d.backupName.isEmpty ? nil : d.backupName
        backupPhone = d.backupPhone.isEmpty ? nil : d.backupPhone
        mealsPerDay = d.mealsPerDay == 0 ? nil : d.mealsPerDay
        mealAmount = d.mealAmount == 0 ? nil : d.mealAmount
        mealUnit = d.mealsPerDay == 0 ? nil : d.mealUnit
        foodName = d.foodName.isEmpty ? nil : d.foodName
        mealTimes = d.mealTimes.isEmpty ? nil : d.mealTimes
        parentIDsRaw = d.parentIDsRaw.isEmpty ? nil : d.parentIDsRaw
        behaviorProfile = d.behaviorRaw.isEmpty ? nil : d.behaviorRaw
    }

    func apply(to d: Dog) {
        d.name = name; d.breed = breed; d.sizeRaw = sizeRaw; d.weightLb = weightLb; d.color = color
        d.birthday = birthday; d.goalMinutes = goalMinutes; d.createdAt = createdAt; d.photo = photo
        d.photoAddedAt = photoAddedAt; d.profileFilledAt = profileFilledAt; d.sex = sex; d.neutered = neutered
        d.microchip = microchip; d.conditions = conditions; d.allergies = allergies; d.medications = medications
        d.behavior = behavior; d.diet = diet; d.vetName = vetName; d.vetPhone = vetPhone
        d.walkGoalMinutes = walkGoalMinutes ?? 0; d.jogGoalMinutes = jogGoalMinutes ?? 0
        d.playGoalMinutes = playGoalMinutes ?? 0; d.peeGoal = peeGoal ?? 0; d.poopGoal = poopGoal ?? 0
        d.emergencyVetName = emergencyVetName ?? ""; d.emergencyVetPhone = emergencyVetPhone ?? ""
        d.backupName = backupName ?? ""; d.backupPhone = backupPhone ?? ""
        d.mealsPerDay = mealsPerDay ?? 0; d.mealAmount = mealAmount ?? 0; d.mealUnit = mealUnit ?? "cup"
        d.foodName = foodName ?? ""; d.mealTimes = mealTimes ?? ""
        d.parentIDsRaw = parentIDsRaw ?? ""
        // Older apps don't send it: keep what's here rather than wipe it.
        if let behaviorProfile { d.behaviorRaw = behaviorProfile }
    }
}

struct WeightPayload: Codable {
    var id: UUID
    var dogID: UUID
    var date: Date
    var pounds: Double
    init(_ w: WeightEntry) { id = w.id; dogID = w.dogID; date = w.date; pounds = w.pounds }
}

struct VaccinePayload: Codable {
    var id: UUID
    var dogID: UUID
    var name: String
    var given: Date
    var due: Date?
    var note: String
    init(_ v: Vaccine) { id = v.id; dogID = v.dogID; name = v.name; given = v.given; due = v.due; note = v.note }
}
