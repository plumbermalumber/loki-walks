import Foundation

/// Your Supabase project's address and public "anon" key.
/// Find both in Supabase: Project Settings → API. The anon key is meant to live in apps;
/// the database's security rules (supabase/schema.sql) are what keep data private.
enum SupabaseConfig {
    static let urlString = ""
    static let anonKey = ""

    static var url: URL? { URL(string: urlString) }
    static var isSet: Bool { !urlString.isEmpty && !anonKey.isEmpty && url != nil }
}
