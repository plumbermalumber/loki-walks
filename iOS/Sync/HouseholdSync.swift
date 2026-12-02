import Foundation
import CryptoKit
import Observation
import SwiftData
import Supabase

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
        let display_name: String
        var id: UUID { user_id }
    }

    private(set) var membership: Membership?
    private(set) var members: [Member] = []
    private(set) var lastSynced: Date?
    private(set) var problem: String?
    private(set) var isSyncing = false

    var isConfigured: Bool { SupabaseConfig.isSet }
    var isSharing: Bool { membership != nil }

    private var client: SupabaseClient?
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

    func startSharing(name: String) async {
        guard let client else { return }
        do {
            try await signIn()
            struct Created: Decodable { let id: UUID; let join_code: String }
            let rows: [Created] = try await client.rpc("create_household", params: ["display_name": name]).execute().value
            guard let created = rows.first else { throw SyncError.server }
            let key = SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) }
            remember(Membership(householdID: created.id, joinCode: created.join_code, key: key))
            await syncNow()
        } catch {
            problem = "Couldn't start sharing. Check your internet connection and try again."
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
            guard try await joinOnServer(h, code: c, name: name) else {
                problem = "That invite isn't valid anymore. Ask for a new one."
                return false
            }
            remember(Membership(householdID: h, joinCode: c, key: key))
            await syncNow()
            return true
        } catch {
            problem = "Couldn't join. Check your internet connection and try again."
            return false
        }
    }

    /// Stops sharing on this iPhone. Everything already here stays here.
    func leave() async {
        guard let client, let membership else { return }
        if let user = try? await client.auth.session.user.id {
            _ = try? await client.from("household_members").delete()
                .eq("household_id", value: membership.householdID.uuidString)
                .eq("user_id", value: user.uuidString)
                .execute()
        }
        self.membership = nil
        members = []
        Keychain.delete()
        fingerprints = [:]
        saveFingerprints()
        UserDefaults.standard.removeObject(forKey: lastPullKey)
    }

    // MARK: Syncing

    /// Called after local changes. Waits a moment so a burst of edits goes out together.
    func scheduleSync() {
        guard isSharing, !applyingRemote else { return }
        pending?.cancel()
        pending = Task {
            try? await Task.sleep(for: .seconds(2))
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
            // A new iPhone (or a fresh sign-in) rejoins automatically with the saved invite.
            if !rejoined {
                _ = try await joinOnServer(membership.householdID, code: membership.joinCode,
                                           name: UserDefaults.standard.string(forKey: "walkerName") ?? "")
                rejoined = true
            }
            let key = SymmetricKey(data: membership.key)
            try await pull(client, membership, key)
            try await push(client, membership, key)
            members = (try? await client.from("household_members").select("user_id, display_name")
                .eq("household_id", value: membership.householdID.uuidString).execute().value) ?? members
            lastSynced = .now
            problem = nil
        } catch {
            problem = "Sync didn't finish. It'll try again next time LOKI opens."
        }
    }

    private struct RecordRow: Codable {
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

    private func pull(_ client: SupabaseClient, _ membership: Membership, _ key: SymmetricKey) async throws {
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
                if row.deleted {
                    DataController.shared.deleteRemote(id: row.id)
                    fingerprints[id] = "deleted"
                } else if let json = try? Self.open(row.payload, key) {
                    DataController.shared.applyRemote(kind: row.kind, json: json)
                    fingerprints[id] = Self.fingerprint(json)
                }
                if let stamp = row.updated_at { since = stamp }
            }
            if rows.count < 500 { break }
        }
        UserDefaults.standard.set(since, forKey: lastPullKey)
        DataController.shared.save(fromSync: true)
    }

    /// Every shareable record on this iPhone, as JSON.
    private func localPayloads() -> [String: (kind: String, json: Data)] {
        let context = DataController.shared.context
        let encoder = JSONCoding.encoder
        var out: [String: (kind: String, json: Data)] = [:]
        for dog in (try? context.fetch(FetchDescriptor<Dog>())) ?? [] {
            if let json = try? encoder.encode(DogPayload(dog)) { out[dog.id.uuidString] = ("dog", json) }
        }
        for activity in (try? context.fetch(FetchDescriptor<Activity>())) ?? [] {
            if let json = try? encoder.encode(activity.record) { out[activity.id.uuidString] = ("activity", json) }
        }
        for weight in (try? context.fetch(FetchDescriptor<WeightEntry>())) ?? [] {
            if let json = try? encoder.encode(WeightPayload(weight)) { out[weight.id.uuidString] = ("weight", json) }
        }
        for shot in (try? context.fetch(FetchDescriptor<Vaccine>())) ?? [] {
            if let json = try? encoder.encode(VaccinePayload(shot)) { out[shot.id.uuidString] = ("vaccine", json) }
        }
        return out
    }

    // MARK: Helpers

    private enum SyncError: Error { case server }

    private func signIn() async throws {
        guard let client else { throw SyncError.server }
        if (try? await client.auth.session) == nil {
            _ = try await client.auth.signInAnonymously()
        }
    }

    private func joinOnServer(_ h: UUID, code: String, name: String) async throws -> Bool {
        guard let client else { throw SyncError.server }
        struct Params: Encodable { let h: UUID; let c: String; let display_name: String }
        return try await client.rpc("join_household", params: Params(h: h, c: code, display_name: name)).execute().value
    }

    private func remember(_ new: Membership) {
        membership = new
        rejoined = true
        if let data = try? JSONEncoder().encode(new) { Keychain.save(data) }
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

    private static func fingerprint(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    private static func seal(_ data: Data, _ key: SymmetricKey) throws -> String {
        guard let combined = try AES.GCM.seal(data, using: key).combined else { throw SyncError.server }
        return combined.base64EncodedString()
    }

    private static func open(_ text: String, _ key: SymmetricKey) throws -> Data {
        guard let data = Data(base64Encoded: text) else { throw SyncError.server }
        return try AES.GCM.open(AES.GCM.SealedBox(combined: data), using: key)
    }

    private static func base64URL(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    private static func data(base64URL text: String) -> Data? {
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

    init(_ d: Dog) {
        id = d.id; name = d.name; breed = d.breed; sizeRaw = d.sizeRaw; weightLb = d.weightLb; color = d.color
        birthday = d.birthday; goalMinutes = d.goalMinutes; createdAt = d.createdAt; photo = d.photo
        photoAddedAt = d.photoAddedAt; profileFilledAt = d.profileFilledAt; sex = d.sex; neutered = d.neutered
        microchip = d.microchip; conditions = d.conditions; allergies = d.allergies; medications = d.medications
        behavior = d.behavior; diet = d.diet; vetName = d.vetName; vetPhone = d.vetPhone
    }

    func apply(to d: Dog) {
        d.name = name; d.breed = breed; d.sizeRaw = sizeRaw; d.weightLb = weightLb; d.color = color
        d.birthday = birthday; d.goalMinutes = goalMinutes; d.createdAt = createdAt; d.photo = photo
        d.photoAddedAt = photoAddedAt; d.profileFilledAt = profileFilledAt; d.sex = sex; d.neutered = neutered
        d.microchip = microchip; d.conditions = conditions; d.allergies = allergies; d.medications = medications
        d.behavior = behavior; d.diet = diet; d.vetName = vetName; d.vetPhone = vetPhone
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
