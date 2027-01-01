import Foundation
import Supabase

/// Profile read + edit surface. Behind a protocol so view-models can be
/// unit-tested with a hand-rolled fake. Avatar upload (Supabase Storage) and
/// handle/username editing (uniqueness collision UX) land in follow-up PRs.
protocol ProfileServicing: Sendable {
    /// Fetch the profile row for `userID`. Throws when the row is missing
    /// (i.e. the auth user exists but the trigger that creates the
    /// matching `public.profiles` row hasn't run yet).
    func profile(for userID: UUID) async throws -> UserProfile

    /// Update editable fields on the profile row owned by `userID`. Both
    /// `displayName` and `bio` are nullable in the schema — pass `nil` to
    /// clear. RLS guarantees a user can only update their own row.
    func updateProfile(
        userID: UUID,
        displayName: String?,
        bio: String?
    ) async throws

    /// Follower / following counts, accepted-only. Goes through the
    /// `follow_counts` RPC (not a direct `follows` count) so a private
    /// account's counts stay visible to third parties even though the
    /// tightened `follows` SELECT policy hides its individual edges.
    func followCounts(for userID: UUID) async throws -> FollowCounts

    /// Flip the account between public and private
    /// (`20260626120000_private_accounts.sql`). A direct update — RLS
    /// (`profiles_update_own`) already restricts this to the caller's own
    /// row, no RPC needed.
    func updatePrivacy(userID: UUID, isPrivate: Bool) async throws

    /// Change the language the catalog is searched in.
    ///
    /// Stored `media` is untouched: this changes what you find, not what
    /// everyone else sees, because those rows are shared by every user.
    func updateLanguage(userID: UUID, language: AppLanguage) async throws

    /// Items the user saved for later (`action == .saved`). Pass a `kind`
    /// to scope the results to one media type; nil returns all kinds.
    func watchlist(for userID: UUID, kind: MediaKind?) async throws -> [LibraryItem]

    /// Items the user has consumed (`action IN ('logged','rated')`). Pass a
    /// `kind` to scope; nil returns all kinds.
    func collection(for userID: UUID, kind: MediaKind?) async throws -> [LibraryItem]

    /// Items the user is part-way through (`action = 'started'`). Its own
    /// action rather than a flag on `saved`, so the three shelves stay
    /// disjoint and nothing has to decide which of two columns to believe.
    func inProgress(for userID: UUID, kind: MediaKind?) async throws -> [LibraryItem]

    /// Delete a single post row (the user's own). RLS prevents deleting
    /// other users' posts server-side; the app only surfaces this action on
    /// the signed-in user's own library.
    func removeFromLibrary(postID: UUID) async throws

    /// Change the rating on a post you already have. Only touches action and
    /// rating; the caption and media stay as they were.
    func updateRating(postID: UUID, action: PostAction, rating: Double?) async throws

    /// Move a post one step along the library: Up Next → Now → Collection.
    ///
    /// Guarded on the action it moves *from*, not just the row id. A shelf
    /// rendered a minute ago may describe a row another device has since
    /// moved, and a write that matches nothing is better than one that
    /// demotes a finished log back to in-progress.
    ///
    /// Leaves the rating alone: somebody may have rated a thing while they
    /// were part-way through it, and finishing it is not a reason to forget
    /// what they said.
    func moveAction(postID: UUID, from: PostAction, to: PostAction) async throws

    /// Change the note on a post you already have.
    ///
    /// Captions were write-once: the composer set one and nothing could
    /// touch it afterwards. Only the caption — keeping it apart from the
    /// rating is what stops fixing a typo from moving `created_at`, since
    /// `posts_touch_on_state_change` fires on action and rating only.
    ///
    /// An empty note clears it rather than failing: `posts_caption_length`
    /// allows null, and removing a note you no longer want is an edit.
    /// Mirrors web's `updatePostCaption`.
    func updateCaption(postID: UUID, caption: String) async throws

    /// Rewrite a shelf's order. Sends every id rather than the moved pair,
    /// so one statement settles it and a drifted shelf comes back
    /// consistent. Mirrors web's `reorderLibrary`.
    func reorderLibrary(postIDs: [UUID]) async throws

    /// Upload a JPEG avatar to Storage (`avatars/<uid>/avatar.jpg`,
    /// replacing any previous one), point `profiles.avatar_url` at it, and
    /// return the public URL. Storage policies scope writes to the caller's
    /// own folder.
    func uploadAvatar(userID: UUID, jpegData: Data) async throws -> URL
}

/// Production implementation backed by the Supabase Postgrest client.
///
/// All throwing methods funnel third-party errors through
/// `AppError.from(_:)` so callers see a single semantic error type.
/// See ADR 0006.
struct ProfileService: ProfileServicing {
    let client: SupabaseClient

    func profile(for userID: UUID) async throws -> UserProfile {
        do {
            return try await client
                .from("profiles")
                .select()
                .eq("id", value: userID)
                .single()
                .execute()
                .value
        } catch {
            throw AppError.from(error)
        }
    }

    func updateProfile(
        userID: UUID,
        displayName: String?,
        bio: String?
    ) async throws {
        let payload = ProfileUpdate(displayName: displayName, bio: bio)
        do {
            try await client
                .from("profiles")
                .update(payload)
                .eq("id", value: userID)
                .execute()
        } catch {
            throw AppError.from(error)
        }
    }

    func uploadAvatar(userID: UUID, jpegData: Data) async throws -> URL {
        do {
            // Lowercased to match the folder-scoped Storage policy —
            // auth.uid()::text renders lowercase.
            let path = "\(userID.uuidString.lowercased())/avatar.jpg"
            try await client.storage
                .from("avatars")
                .upload(
                    path,
                    data: jpegData,
                    options: FileOptions(cacheControl: "3600", contentType: "image/jpeg", upsert: true)
                )
            let publicURL = try client.storage.from("avatars").getPublicURL(path: path)
            // Cache-busting version param: the path is stable across
            // re-uploads, and URLCache/AsyncImage would happily keep
            // serving the old picture without it.
            var components = URLComponents(url: publicURL, resolvingAgainstBaseURL: false)
            components?.queryItems = [
                URLQueryItem(name: "v", value: String(Int(Date().timeIntervalSince1970))),
            ]
            let url = components?.url ?? publicURL
            try await client
                .from("profiles")
                .update(["avatar_url": url.absoluteString])
                .eq("id", value: userID)
                .execute()
            return url
        } catch {
            throw AppError.from(error)
        }
    }

    func followCounts(for userID: UUID) async throws -> FollowCounts {
        do {
            let rows: [FollowCountsRow] = try await client
                .rpc("follow_counts", params: ["target": userID])
                .execute()
                .value
            guard let row = rows.first else { return .zero }
            return FollowCounts(followers: row.followers, following: row.following)
        } catch {
            throw AppError.from(error)
        }
    }

    func updatePrivacy(userID: UUID, isPrivate: Bool) async throws {
        do {
            try await client
                .from("profiles")
                .update(PrivacyUpdate(isPrivate: isPrivate))
                .eq("id", value: userID)
                .execute()
        } catch {
            throw AppError.from(error)
        }
    }

    func updateLanguage(userID: UUID, language: AppLanguage) async throws {
        do {
            try await client
                .from("profiles")
                .update(["language": language.rawValue])
                .eq("id", value: userID)
                .execute()
        } catch {
            throw AppError.from(error)
        }
    }

    func watchlist(for userID: UUID, kind: MediaKind?) async throws -> [LibraryItem] {
        try await libraryItems(for: userID, actions: [PostAction.saved.rawValue], kind: kind)
    }

    func collection(for userID: UUID, kind: MediaKind?) async throws -> [LibraryItem] {
        try await libraryItems(
            for: userID,
            actions: [PostAction.logged.rawValue, PostAction.rated.rawValue],
            kind: kind
        )
    }

    func inProgress(for userID: UUID, kind: MediaKind?) async throws -> [LibraryItem] {
        try await libraryItems(for: userID, actions: [PostAction.started.rawValue], kind: kind)
    }

    func updateRating(postID: UUID, action: PostAction, rating: Double?) async throws {
        do {
            try await client
                .from("posts")
                .update(RatingUpdatePayload(action: action, rating: rating))
                .eq("id", value: postID)
                .execute()
        } catch {
            throw AppError.from(error)
        }
    }

    func moveAction(postID: UUID, from: PostAction, to: PostAction) async throws {
        do {
            try await client
                .from("posts")
                .update(["action": to.rawValue])
                .eq("id", value: postID)
                .eq("action", value: from.rawValue)
                .execute()
        } catch {
            throw AppError.from(error)
        }
    }

    func updateCaption(postID: UUID, caption: String) async throws {
        let trimmed = caption.trimmingCharacters(in: .whitespacesAndNewlines)
        var value: String?
        if !trimmed.isEmpty {
            guard case let .valid(sanitised) = Sanitize.caption(caption) else {
                throw AppError.validation("Notes max out at 500 characters.")
            }
            value = sanitised
        }

        do {
            try await client
                .from("posts")
                .update(CaptionUpdatePayload(caption: value))
                .eq("id", value: postID)
                .execute()
        } catch {
            throw AppError.from(error)
        }
    }

    func reorderLibrary(postIDs: [UUID]) async throws {
        do {
            try await client
                .rpc("reorder_library_items", params: [
                    "_post_ids": AnyJSON.array(postIDs.map { .string($0.uuidString) }),
                ])
                .execute()
        } catch {
            throw AppError.from(error)
        }
    }

    func removeFromLibrary(postID: UUID) async throws {
        do {
            try await client
                .from("posts")
                .delete()
                .eq("id", value: postID)
                .execute()
        } catch {
            throw AppError.from(error)
        }
    }

    /// Shared library query: the author's posts with the given actions,
    /// joined with media, newest first, optionally scoped to one kind.
    private func libraryItems(
        for userID: UUID,
        actions: [String],
        kind: MediaKind?
    ) async throws -> [LibraryItem] {
        do {
            var query = client
                .from("posts")
                .select(LibraryItemRow.selectClause)
                .eq("author_id", value: userID)
                .in("action", values: actions)
            // Scope to one kind server-side instead of fetching every kind and
            // discarding most client-side. `media!inner` (see selectClause)
            // makes the join inner, so filtering the embedded `media.kind`
            // (a Postgres enum — pass a valid MediaKind.rawValue) restricts the
            // parent rows. Verified against the remote PostgREST API.
            if let kind {
                query = query.eq("media.kind", value: kind.rawValue)
            }
            // Curated first, then everything never placed, newest-first
            // among itself. Matches web's fetchCollection ordering exactly.
            let rows: [LibraryItemRow] = try await query
                .order("position", ascending: true, nullsFirst: false)
                .order("created_at", ascending: false)
                .execute()
                .value
            return rows.compactMap(LibraryItem.init(row:))
        } catch {
            throw AppError.from(error)
        }
    }
}

/// Wire-format row for the `watchlist` / `collection` queries. The PostgREST
/// `!inner` join embeds the matching `media` row as a nested object.
private struct LibraryItemRow: Decodable {
    let id: UUID
    let authorId: UUID
    let mediaId: UUID
    let action: String
    let rating: Double?
    let caption: String?
    let createdAt: Date
    /// So the collection wall can badge its favourites with a star without a
    /// second query. Mirrors web carrying `hallPosition` on every
    /// `LibraryItem` rather than only on the Favorites shelf.
    let hallPosition: Int?
    let media: MediaSchema.Row

    enum CodingKeys: String, CodingKey {
        case id, action, rating, caption, media
        case authorId = "author_id"
        case mediaId = "media_id"
        case createdAt = "created_at"
        case hallPosition = "hall_position"
    }

    static let selectClause =
        "id, author_id, media_id, action, rating, caption, created_at, hall_position, " +
        "media!inner(id, kind, title, year, primary_creator, cover_url, cover_path, external_id, " +
        "external_source, created_at)"
}

private extension LibraryItem {
    init?(row: LibraryItemRow) {
        guard let action = PostAction(rawValue: row.action),
              let media = Media(row: row.media)
        else { return nil }
        post = Post(
            id: row.id,
            authorID: row.authorId,
            mediaID: row.mediaId,
            action: action,
            rating: row.rating,
            caption: row.caption,
            createdAt: row.createdAt,
            hallPosition: row.hallPosition
        )
        self.media = media
    }
}

/// Wire-format payload for `updateProfile`. The custom `encode(to:)`
/// emits explicit JSON `null` for nil values — `JSONEncoder`'s default is
/// to omit absent optionals, but Postgrest needs the key present to
/// actually clear the column.
private struct ProfileUpdate: Encodable {
    let displayName: String?
    let bio: String?

    enum CodingKeys: String, CodingKey {
        case displayName = "display_name"
        case bio
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        if let displayName {
            try container.encode(displayName, forKey: .displayName)
        } else {
            try container.encodeNil(forKey: .displayName)
        }
        if let bio {
            try container.encode(bio, forKey: .bio)
        } else {
            try container.encodeNil(forKey: .bio)
        }
    }
}

/// Wire-format row for the `follow_counts` RPC — a set-returning function,
/// so Postgrest wraps even this single-row result in an array.
private struct FollowCountsRow: Decodable {
    let followers: Int
    let following: Int
}

private struct PrivacyUpdate: Encodable {
    let isPrivate: Bool

    enum CodingKeys: String, CodingKey {
        case isPrivate = "is_private"
    }
}

/// Wire payload for a rating edit. `position` and `caption` are deliberately
/// absent so an edit never disturbs where the item sits or what was written
/// about it.
/// Both payloads encode their optional explicitly, and that is the whole
/// point of writing `encode(to:)` out by hand.
///
/// Swift's synthesised `Encodable` uses `encodeIfPresent` for an Optional,
/// so a nil is *omitted from the JSON entirely* rather than sent as null.
/// Against a PostgREST PATCH an absent key means "leave this column alone",
/// so clearing a value silently did nothing: the request went out, returned
/// 200, and the old value stayed. Encoding on an Optional writes null,
/// which is what "clear this" has to mean on the wire.
struct RatingUpdatePayload: Encodable {
    let action: PostAction
    let rating: Double?

    enum CodingKeys: String, CodingKey {
        case action, rating
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(action, forKey: .action)
        // Not encodeIfPresent: clearing a rating has to reach the column,
        // or "tap the current choice to clear it" leaves the old number
        // stranded on a row that no longer claims to have one.
        try container.encode(rating, forKey: .rating)
    }
}

/// Only the caption, so the rating and the logged date are left alone.
struct CaptionUpdatePayload: Encodable {
    let caption: String?

    enum CodingKeys: String, CodingKey {
        case caption
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(caption, forKey: .caption)
    }
}
