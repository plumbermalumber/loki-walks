import Foundation

/// Your Supabase project's address and publishable key (the newer name for the anon key).
/// Find them in Supabase: Settings → API Keys, and Integrations → Data API. This key is meant to live in apps;
/// the database's security rules (supabase/schema.sql) are what keep data private.
enum SupabaseConfig {
    static let urlString = "https://hqyssgsytzegwylradcl.supabase.co"
    static let anonKey = "sb_publishable_DgzUaCgbvsqx-RxFWfd4eQ_V289K3q8"

    static var url: URL? { URL(string: urlString) }
    static var isSet: Bool { !urlString.isEmpty && !anonKey.isEmpty && url != nil }
}
