import Foundation

/// The public URL of one Storage object, built without a Supabase client.
///
/// `client.storage.from(bucket).getPublicURL(path:)` is the usual way, and it
/// is what the upload paths use. But the place that needs this most is
/// ``Media/init(row:)`` — a synchronous, non-isolated row-to-model mapping
/// with no client to hand, called from four services and from every preview.
/// Threading a client through it would change every call site in order to
/// build a string whose shape is fixed and public.
///
/// So: the shape, in one place, derived from the same `Info.plist` value the
/// client is built from. Read directly rather than through
/// ``AppConfig/load()``, which calls `preconditionFailure` when the key is
/// missing — right for the app's one boot, wrong for a cover. A missing value
/// returns nil here and the provider's own `cover_url` is used instead.
///
/// Mirrors web/lib/storage.ts (rule 17).
enum StoragePublicURL {
    /// The project's base URL, or nil when the bundle has no Supabase
    /// configuration (a bare test host, an unconfigured checkout).
    private static let base: URL? = {
        guard let string = Bundle.main.infoDictionary?["SUPABASE_URL"] as? String else {
            return nil
        }
        return URL(string: string)
    }()

    /// The public URL for `path` in `bucket`, or nil if either the path is
    /// empty or there is no configured project to resolve it against.
    static func forObject(bucket: String, path: String) -> URL? {
        guard !path.isEmpty, let base else { return nil }
        return url(base: base, bucket: bucket, path: path)
    }

    /// The pure half, so a test can pin the shape without a bundle.
    ///
    /// Appended one component at a time: `appending(path:)` escapes what it
    /// is given, and the separators here are structural — the first one is
    /// what the bucket's policy splits the uploader's folder on — so a path
    /// handed over whole would arrive with its slashes encoded and the check
    /// would never match.
    static func url(base: URL, bucket: String, path: String) -> URL {
        var resolved = base.appending(path: "storage/v1/object/public")
        resolved.append(path: bucket)
        for component in path.split(separator: "/", omittingEmptySubsequences: true) {
            resolved.append(path: String(component))
        }
        return resolved
    }
}
