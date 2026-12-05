import Foundation
import CryptoKit
import Observation
import SwiftData
import Supabase

/// Sitter passes: lend one dog to a sitter's LOKI for a set time.
///
/// - The sitter gets that dog only (profile, health, vet, vaccines, routine), never the owner's other dogs.
/// - Whatever the sitter logs for the dog comes straight back to the owner.
/// - When the pass ends, the sitter's iPhone sends one last update, then removes the dog by itself.
/// - Same privacy as household sharing: encrypted on the phone, the key travels only in the link.
@MainActor
@Observable
final class PassSync {
    static let shared = PassSync()

    enum Role: String, Codable { case owner, sitter }

    struct Pass: Codable, Identifiable, Hashable {
        var householdID: UUID
        var joinCode: String
        var key: Data
        var dogID: UUID
        var dogName: String
        var endsAt: Date
        var role: Role
        /// Owner side: the sitter has opened the pass at least once.
        var sitterJoined: Bool? = nil
        /// Passes made together (several dogs, one stay) share this, so they're handed over as one.
        var group: UUID? = nil
        var id: UUID { householdID }
        var isOver: Bool { endsAt <= .now }
    }

    private(set) var passes: [Pass] = []
    /// A one-time message, like "Biscuit went home".
    var notice: String?
    var problem: String?
    private(set) var isSyncing = false

    @ObservationIgnored private var fingerprints: [String: [String: String]] = [:]
    @ObservationIgnored private var pending: Task<Void, Never>?
    private static let keychainAccount = "passes"

    private init() {
        if let data = Keychain.load(account: Self.keychainAccount),
           let saved = try? JSONDecoder().decode([Pass].self, from: data) {
            passes = saved
        }
        fingerprints = (try? JSONDecoder().decode([String: [String: String]].self,
                                                  from: Data(contentsOf: Self.fingerprintsURL))) ?? [:]
    }

    func lent(_ dogID: UUID) -> Pass? { passes.first { $0.role == .owner && $0.dogID == dogID && !$0.isOver } }
    func visiting(_ dogID: UUID) -> Pass? { passes.first { $0.role == .sitter && $0.dogID == dogID } }

    // MARK: Owner

    /// Lends several dogs for the same stay: one pass each (so each dog stays private to its own pass),
    /// handed over together with one link. Returns the passes made.
    func lend(_ dogs: [Dog], until: Date) async -> [Pass] {
        let group = UUID()
        var made: [Pass] = []
        for dog in dogs {
            guard var pass = await makePass(dog, until: until) else { break }
            pass.group = group
            if let i = passes.firstIndex(where: { $0.id == pass.id }) { passes[i].group = group }
            made.append(pass)
        }
        save()
        if !made.isEmpty {
            await syncNow()
            problem = nil
        }
        return made
    }

    /// Every pass made in the same go as this one.
    func together(_ pass: Pass) -> [Pass] {
        guard let group = pass.group else { return [pass] }
        let all = passes.filter { $0.group == group && $0.role == .owner }
        return all.isEmpty ? [pass] : all
    }

    /// Creates a pass for one dog until a set time.
    private func makePass(_ dog: Dog, until: Date) async -> Pass? {
        let sync = HouseholdSync.shared
        guard let client = sync.client else { problem = "Sharing isn't switched on in this version yet."; return nil }
        do {
            try await sync.signIn()
            struct Params: Encodable { let display_name: String; let ends: Date }
            struct Created: Decodable { let id: UUID; let join_code: String }
            let key = SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) }
            let rows: [Created] = try await client.rpc("create_pass", params: Params(
                display_name: HouseholdSync.sealName(UserDefaults.standard.string(forKey: "walkerName") ?? "", key),
                ends: until)).execute().value
            guard let created = rows.first else { throw HouseholdSync.SyncError.server }
            let pass = Pass(householdID: created.id, joinCode: created.join_code, key: key, dogID: dog.id,
                            dogName: dog.name, endsAt: until, role: .owner)
            passes.removeAll { $0.role == .owner && $0.dogID == dog.id }
            passes.append(pass)
            save()
            return pass
        } catch {
            problem = "Couldn't make the pass. Check your internet connection. If it keeps failing, run the newest update file in Supabase (see the README)."
            return nil
        }
    }

    /// lokiwalks://pass?h=…&c=…&d=<dog>&n=<name>&u=<ends>#k=<key>. The key never reaches a server.
    /// Several dogs: h, c, d and n repeat once per dog, and the keys are joined with dots.
    func link(_ pass: Pass) -> URL? { link([pass]) }

    func link(_ group: [Pass]) -> URL? {
        guard let first = group.first else { return nil }
        var parts = URLComponents()
        parts.scheme = "lokiwalks"
        parts.host = "pass"
        var items: [URLQueryItem] = []
        for pass in group {
            items.append(URLQueryItem(name: "h", value: pass.householdID.uuidString))
            items.append(URLQueryItem(name: "c", value: pass.joinCode))
            items.append(URLQueryItem(name: "d", value: pass.dogID.uuidString))
            items.append(URLQueryItem(name: "n", value: pass.dogName))
        }
        items.append(URLQueryItem(name: "u", value: String(Int(first.endsAt.timeIntervalSince1970))))
        parts.queryItems = items
        parts.fragment = "k=" + group.map { HouseholdSync.base64URL($0.key) }.joined(separator: ".")
        return parts.url
    }

    /// The dogs' names in a pass link, for the "Accept this pass?" question.
    static func names(in url: URL) -> [String] {
        URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?
            .filter { $0.name == "n" }.compactMap(\.value) ?? []
    }

    /// Changes when the dog comes home. Ending now sends the sitter's last logs back, then the dog leaves their phone.
    func change(_ pass: Pass, endsAt: Date) async {
        let sync = HouseholdSync.shared
        guard let client = sync.client else { return }
        do {
            try await sync.signIn()
            struct Params: Encodable { let h: UUID; let ends: Date }
            try await client.rpc("set_pass_end", params: Params(h: pass.householdID, ends: endsAt)).execute()
            if let i = passes.firstIndex(where: { $0.id == pass.id }) { passes[i].endsAt = endsAt }
            save()
        } catch {
            problem = "Couldn't change the pass. Check your internet connection and try again."
        }
    }

    // MARK: Sitter

    /// Opens a pass link on the sitter's iPhone: the dogs move in until the end time.
    @discardableResult
    func accept(_ url: URL) async -> Bool {
        guard url.scheme == "lokiwalks", url.host == "pass",
              let parts = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let items = parts.queryItems,
              let u = items.first(where: { $0.name == "u" })?.value.flatMap(TimeInterval.init),
              let fragment = parts.fragment, fragment.hasPrefix("k=") else {
            problem = "That pass link doesn't look right. Ask for a new one."
            return false
        }
        let hs = items.filter { $0.name == "h" }.map { $0.value.flatMap(UUID.init(uuidString:)) }
        let cs = items.filter { $0.name == "c" }.map(\.value)
        let ds = items.filter { $0.name == "d" }.map { $0.value.flatMap(UUID.init(uuidString:)) }
        let ns = items.filter { $0.name == "n" }.map(\.value)
        let keys = fragment.dropFirst(2).split(separator: ".").map { HouseholdSync.data(base64URL: String($0)) }
        let count = hs.count
        guard count > 0, count <= 20, cs.count == count, ds.count == count, keys.count == count else {
            problem = "That pass link doesn't look right. Ask for a new one."
            return false
        }
        var welcomed: [String] = []
        for i in 0..<count {
            guard let h = hs[i], let c = cs[i], let d = ds[i], let key = keys[i], key.count == 32 else {
                problem = "That pass link doesn't look right. Ask for a new one."
                return false
            }
            let name = (i < ns.count ? ns[i] : nil) ?? "Your guest"
            guard await acceptOne(h: h, c: c, d: d, name: name, ends: u, key: key) else { break }
            welcomed.append(name)
        }
        guard !welcomed.isEmpty else { return false }
        let who = DogNames.label(welcomed)
        let until = Date(timeIntervalSince1970: u).formatted(date: .abbreviated, time: .shortened)
        notice = "\(who) \(welcomed.count == 1 ? "is" : "are") staying with you until \(until). Everything you log goes back to their owner."
        if welcomed.count == count { problem = nil }
        return true
    }

    private func acceptOne(h: UUID, c: String, d: UUID, name: String, ends u: TimeInterval, key: Data) async -> Bool {
        let sync = HouseholdSync.shared
        if DataController.shared.dogs().contains(where: { $0.id == d && !$0.isVisiting }) {
            problem = "\(name) is already one of your dogs on this iPhone."
            return false
        }
        do {
            try await sync.signIn()
            guard try await sync.joinOnServer(h, code: c, name: HouseholdSync.sealName(UserDefaults.standard.string(forKey: "walkerName") ?? "", key)) else {
                problem = "That pass has ended or isn't valid anymore."
                return false
            }
            let pass = Pass(householdID: h, joinCode: c, key: key, dogID: d, dogName: name,
                            endsAt: Date(timeIntervalSince1970: u), role: .sitter)
            passes.removeAll { $0.householdID == h }
            passes.append(pass)
            save()
            await syncNow()
            return true
        } catch {
            problem = "Couldn't open the pass. Check your internet connection and try again."
            return false
        }
    }

    /// The sitter is done early: send everything back first, then the dog leaves this iPhone.
    func sendHome(_ pass: Pass) async {
        await finish(pass, pushFirst: true)
    }

    // MARK: Syncing

    func scheduleSync() {
        guard !passes.isEmpty else { return }
        pending?.cancel()
        pending = Task {
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            await syncNow()
        }
    }

    func syncNow() async {
        let sync = HouseholdSync.shared
        guard let client = sync.client, !passes.isEmpty, !isSyncing else { return }
        isSyncing = true
        defer { isSyncing = false }
        do { try await sync.signIn() } catch { return }
        for pass in passes {
            do {
                try await syncPass(pass, client)
            } catch {
                problem = "A pass didn't sync. It'll try again next time LOKI opens."
            }
        }
    }

    private struct PassRow: Decodable { let ends_at: Date? }

    private func syncPass(_ pass: Pass, _ client: SupabaseClient) async throws {
        let key = SymmetricKey(data: pass.key)
        // The server's end time wins (the owner may have changed it or ended early).
        // A network error throws (and the pass is kept); an empty answer means the pass is gone or we're out.
        let info: [PassRow] = try await client.from("households").select("ends_at")
            .eq("id", value: pass.householdID.uuidString).execute().value
        switch pass.role {
        case .owner:
            guard let row = info.first else { drop(pass); return }
            if let ends = row.ends_at { update(pass) { $0.endsAt = ends } }
            // The sitter opened it, then left (sent the dog home early): end the pass here too.
            struct Who: Decodable { let user_id: UUID }
            let people: [Who] = try await client.from("household_members").select("user_id")
                .eq("household_id", value: pass.householdID.uuidString).execute().value
            if people.count > 1, pass.sitterJoined != true { update(pass) { $0.sitterJoined = true } }
            if people.count <= 1, pass.sitterJoined == true, !pass.isOver {
                struct Params: Encodable { let h: UUID; let ends: Date }
                try await client.rpc("set_pass_end", params: Params(h: pass.householdID, ends: .now)).execute()
                update(pass) { $0.endsAt = .now }
                notice = "\(pass.dogName)'s sitter sent them home. Everything they logged is in your log."
            }
            let pulled = try await pull(pass, client, key, kinds: ["activity", "weight"])
            try await push(pass, client, key, payloads: ownerPayloads(pass))
            if pulled { DataController.shared.save() }
            // A couple of days after it ends, once the sitter's last logs are in, clean up the server.
            if pass.endsAt.addingTimeInterval(2 * 86_400) < .now {
                _ = try? await client.rpc("close_household", params: ["h": pass.householdID]).execute()
                drop(pass)
            }
        case .sitter:
            let member = try await HouseholdSync.shared.isMember(pass.householdID)
            if info.isEmpty || !member {
                let back = try await HouseholdSync.shared.joinOnServer(pass.householdID, code: pass.joinCode, name: "")
                if !back { await finish(pass, pushFirst: false); return }
            }
            if let ends = info.first?.ends_at { update(pass) { $0.endsAt = ends } }
            let current = passes.first { $0.id == pass.id } ?? pass
            _ = try await pull(current, client, key, kinds: ["dog", "activity", "weight", "vaccine"])
            DataController.shared.markVisiting(current.dogID, until: current.endsAt, from: current.dogName)
            DataController.shared.save(fromSync: true)
            try await push(current, client, key, payloads: sitterPayloads(current))
            if current.isOver { await finish(current, pushFirst: false) }
        }
    }

    /// Ends a pass on the sitter's iPhone: optionally a last push, then the dog and its records leave.
    private func finish(_ pass: Pass, pushFirst: Bool) async {
        let sync = HouseholdSync.shared
        if pushFirst, let client = sync.client {
            try? await push(pass, client, SymmetricKey(data: pass.key), payloads: sitterPayloads(pass))
        }
        if let client = sync.client, let me = try? await client.auth.session.user.id {
            _ = try? await client.from("household_members").delete()
                .eq("household_id", value: pass.householdID.uuidString)
                .eq("user_id", value: me.uuidString).execute()
        }
        DataController.shared.removeVisitingDog(pass.dogID)
        drop(pass)
        notice = "\(pass.dogName) went home. Everything you logged was sent to their owner. Thanks for looking after them!"
    }

    // MARK: Records

    private func ownerPayloads(_ pass: Pass) -> [String: (kind: String, json: Data)] {
        let context = DataController.shared.context
        let encoder = JSONCoding.encoder
        let dogID = pass.dogID
        var out: [String: (kind: String, json: Data)] = [:]
        if let dog = try? context.fetch(FetchDescriptor<Dog>(predicate: #Predicate { $0.id == dogID })).first,
           let json = try? encoder.encode(DogPayload(dog)) {
            out[dog.id.uuidString] = ("dog", json)
        }
        // The last 60 days are plenty for the sitter to see the routine. Anything already sent stays
        // included, so older walks never look "deleted" to the sitter as time passes.
        let since = Date.now.addingTimeInterval(-60 * 86_400)
        let sent = fingerprints[pass.id.uuidString] ?? [:]
        for a in (try? context.fetch(FetchDescriptor<Activity>())) ?? []
        where a.dogIDs.contains(dogID) && (a.start >= since || sent[a.id.uuidString] != nil) {
            if let json = try? encoder.encode(a.record) { out[a.id.uuidString] = ("activity", json) }
        }
        for w in (try? context.fetch(FetchDescriptor<WeightEntry>())) ?? [] where w.dogID == dogID {
            if let json = try? encoder.encode(WeightPayload(w)) { out[w.id.uuidString] = ("weight", json) }
        }
        for v in (try? context.fetch(FetchDescriptor<Vaccine>())) ?? [] where v.dogID == dogID {
            if let json = try? encoder.encode(VaccinePayload(v)) { out[v.id.uuidString] = ("vaccine", json) }
        }
        return out
    }

    /// The sitter sends back only what happens with the visiting dog: walks, play, bathroom, weigh-ins.
    private func sitterPayloads(_ pass: Pass) -> [String: (kind: String, json: Data)] {
        let context = DataController.shared.context
        let encoder = JSONCoding.encoder
        let dogID = pass.dogID
        var out: [String: (kind: String, json: Data)] = [:]
        let mine = Set(DataController.shared.dogs().filter { !$0.isVisiting }.map(\.id))
        for a in (try? context.fetch(FetchDescriptor<Activity>())) ?? [] where a.dogIDs.contains(dogID) {
            // The sitter's own dogs are left off, so they stay private.
            var record = a.record
            record.dogIDs = record.dogIDs.filter { !mine.contains($0) }
            if let json = try? encoder.encode(record) { out[a.id.uuidString] = ("activity", json) }
        }
        for w in (try? context.fetch(FetchDescriptor<WeightEntry>())) ?? [] where w.dogID == dogID {
            if let json = try? encoder.encode(WeightPayload(w)) { out[w.id.uuidString] = ("weight", json) }
        }
        return out
    }

    private func push(_ pass: Pass, _ client: SupabaseClient, _ key: SymmetricKey,
                      payloads: [String: (kind: String, json: Data)]) async throws {
        var prints = fingerprints[pass.id.uuidString] ?? [:]
        var rows: [HouseholdSync.RecordRow] = []
        for (id, item) in payloads {
            let print = HouseholdSync.fingerprint(item.json)
            guard prints[id] != print else { continue }
            rows.append(.init(id: UUID(uuidString: id) ?? UUID(), household_id: pass.householdID, kind: item.kind,
                              payload: try HouseholdSync.seal(item.json, key), deleted: false))
            prints[id] = print
        }
        // Deleted here since last time (a mistaken log, say): tell the other side.
        for id in prints.keys where payloads[id] == nil && prints[id] != "deleted" && prints[id] != "theirs" {
            rows.append(.init(id: UUID(uuidString: id) ?? UUID(), household_id: pass.householdID, kind: "deleted",
                              payload: try HouseholdSync.seal(Data("{}".utf8), key), deleted: true))
            prints[id] = "deleted"
        }
        for start in stride(from: 0, to: rows.count, by: 200) {
            let chunk = Array(rows[start..<min(start + 200, rows.count)])
            try await client.from("records").upsert(chunk, onConflict: "id").execute()
        }
        fingerprints[pass.id.uuidString] = prints
        saveFingerprints()
    }

    /// Returns true if anything new arrived.
    private func pull(_ pass: Pass, _ client: SupabaseClient, _ key: SymmetricKey, kinds: Set<String>) async throws -> Bool {
        let stampKey = "pass.lastPull.\(pass.id.uuidString)"
        var since = UserDefaults.standard.string(forKey: stampKey) ?? "1970-01-01T00:00:00Z"
        var prints = fingerprints[pass.id.uuidString] ?? [:]
        var changed = false
        for _ in 0..<50 {
            let rows: [HouseholdSync.RecordRow] = try await client.from("records").select()
                .eq("household_id", value: pass.householdID.uuidString)
                .gt("updated_at", value: since)
                .order("updated_at")
                .limit(500)
                .execute().value
            for row in rows {
                let id = row.id.uuidString
                defer { if let stamp = row.updated_at { since = stamp } }
                if row.deleted {
                    // Only remove records about this dog.
                    if prints[id] != nil { DataController.shared.deleteRemote(id: row.id); changed = true }
                    prints[id] = "deleted"
                } else if kinds.contains(row.kind), let json = try? HouseholdSync.open(row.payload, key) {
                    DataController.shared.applyRemote(kind: row.kind, json: json)
                    if pass.role == .sitter && (row.kind == "dog" || row.kind == "vaccine") {
                        // The sitter never sends these back, so it must never send a deletion for them either
                        // (that would delete the owner's dog). Mark the dog as visiting right away so household sync skips it.
                        prints[id] = "theirs"
                        if row.kind == "dog" { DataController.shared.markVisiting(pass.dogID, until: pass.endsAt, from: pass.dogName) }
                    } else {
                        prints[id] = HouseholdSync.fingerprint(json)
                    }
                    changed = true
                } else if prints[id] == nil {
                    // Something this side doesn't take (like the sitter editing the profile): never echo or delete it.
                    prints[id] = "theirs"
                }
            }
            if rows.count < 500 { break }
        }
        UserDefaults.standard.set(since, forKey: stampKey)
        fingerprints[pass.id.uuidString] = prints
        saveFingerprints()
        return changed
    }

    // MARK: Storage

    private func update(_ pass: Pass, _ change: (inout Pass) -> Void) {
        guard let i = passes.firstIndex(where: { $0.id == pass.id }) else { return }
        change(&passes[i])
        save()
    }

    private func drop(_ pass: Pass) {
        passes.removeAll { $0.id == pass.id }
        fingerprints[pass.id.uuidString] = nil
        UserDefaults.standard.removeObject(forKey: "pass.lastPull.\(pass.id.uuidString)")
        saveFingerprints()
        save()
    }

    private func save() {
        if let data = try? JSONEncoder().encode(passes) { Keychain.save(data, account: Self.keychainAccount) }
    }

    private static var fingerprintsURL: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("pass-fingerprints.json")
    }

    private func saveFingerprints() {
        try? FileManager.default.createDirectory(at: Self.fingerprintsURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? JSONEncoder().encode(fingerprints).write(to: Self.fingerprintsURL, options: .atomic)
    }
}

/// Every LOKI link goes through here: household invites and sitter passes.
@MainActor
enum InviteRouter {
    /// The question shown before an invite link does anything.
    static func title(for url: URL?) -> String {
        url?.host == "pass" ? "Accept this dog-sitting pass?" : "Join this household?"
    }

    static func confirm(for url: URL?) -> String {
        url?.host == "pass" ? "Accept" : "Join"
    }

    @MainActor
    static func message(for url: URL?) -> String {
        if let url, url.host == "pass" {
            let names = PassSync.names(in: url).map { String($0.prefix(30)) }
            let who = names.isEmpty ? "A dog" : DogNames.label(names)
            return "\(who) will stay on this iPhone until the pass ends, and what you log for them goes back to their owner. Only accept passes from people you know."
        }
        let already = HouseholdSync.shared.isSharing ? " This replaces the household you're in now." : ""
        return "Everyone in it will see your dogs, walks, weights and shots.\(already) Only join if this link came from someone you know."
    }

    @discardableResult
    static func open(_ url: URL) async -> Bool {
        if url.host == "pass" { return await PassSync.shared.accept(url) }
        return await HouseholdSync.shared.join(url, name: UserDefaults.standard.string(forKey: "walkerName") ?? "")
    }
}
