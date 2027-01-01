import Foundation
import Supabase

/// End-to-end logging surface. The post composer calls this:
///   1. `search` — queries the right external catalog (TMDB / OpenLibrary /
///      MusicBrainz) and returns ranked results for the user to pick from.
///   2. `log` — once the user confirms, upserts the chosen item into
///      `public.media` (idempotent) and inserts a `public.posts` row.
///
/// Behind a protocol so `ComposerViewModel` can be unit-tested with a fake
/// (ADR 0005) without hitting any network or Supabase.
protocol ComposerServicing: Sendable {
    /// Search an external catalog for `query` narrowed to `kind`. Page is
    /// 1-based; each page returns up to 20 results.
    func search(query: String, kind: MediaKind, page: Int) async throws -> [MediaCandidate]

    /// Put `candidate` into `public.media` without logging anything about
    /// it, returning the row's id.
    ///
    /// Needed because `list_items.media_id` references `public.media`: a
    /// catalog result nobody has logged yet exists nowhere in our database,
    /// so adding an unlogged film to a list would fail on a foreign key.
    /// `log` already does this internally; this exposes it for the callers
    /// that want the row but not the post.
    func upsertMedia(candidate: MediaCandidate) async throws -> UUID

    /// Upsert the chosen `candidate` into `public.media` (select-then-insert,
    /// idempotent on `external_source + external_id`), then insert a post row.
    func log(
        candidate: MediaCandidate,
        authorID: UUID,
        action: PostAction,
        rating: Double?,
        caption: String?
    ) async throws -> Post

    /// Put a candidate on the saved shelf without disturbing anything you
    /// already have for it.
    ///
    /// Insert-if-absent, unlike ``log``. A plain upsert here quietly
    /// demoted a film you had rated back to `saved` and threw the rating
    /// and the note away with it — the one outcome nobody wants from
    /// tapping a save control. Mirrors web's `saveToWatchlist`.
    ///
    /// Returns the media row's id so callers can carry on with lists.
    func save(candidate: MediaCandidate, authorID: UUID) async throws -> UUID

    /// Put something the composer just logged into Favorites.
    ///
    /// A second write rather than a column on ``log``: a free slot has to be
    /// found, and the shelf can be full — which is a thing to say rather than
    /// a thing to fail the log over. Matches web, where the composer calls
    /// `addToHall` after the post lands.
    ///
    /// Here rather than as a second dependency on `ComposerViewModel` so
    /// every caller that builds a composer keeps working, and so the hall's
    /// slot arithmetic stays in ``FavoritesService`` and is not written
    /// twice. Views still never touch a service (rule 10).
    ///
    /// `action` is the one ``log`` just wrote, passed in rather than read
    /// back: the read would be a second round trip for a fact the caller
    /// already knows, and it could land before the post it is asking about.
    func addToFavorites(
        authorID: UUID,
        mediaID: UUID,
        action: PostAction
    ) async throws -> FavoritePlacement

    /// What this person has already said about a catalog result, if
    /// anything.
    ///
    /// ``log`` is an upsert on (author, media), so logging something a
    /// second time replaces the first log outright — a different tier, and
    /// a blank note wiping the note you wrote. This read is what lets the
    /// composer open on what is already there instead, so changing your
    /// mind is an edit and forgetting is not a deletion. See
    /// ``RelogNotice``.
    ///
    /// Matched by external identity rather than by media id, because the
    /// composer has not written the media row yet when it needs to ask. No
    /// media row therefore means no log, which is the answer without a
    /// second query.
    func existingLog(authorID: UUID, candidate: MediaCandidate) async throws -> ExistingLog?
}

/// A log this person already has for a title.
struct ExistingLog: Equatable, Hashable, Sendable {
    let postID: UUID
    let action: PostAction
    let rating: Double?
    let caption: String?
    let loggedAt: Date
    let hallPosition: Int?

    /// The tier this rating lands in, or nil for an unrated log. The
    /// composer's picker takes this directly.
    var recommendation: Recommendation? {
        rating.flatMap(Recommendation.init(rating:))
    }
}

/// Production implementation. Holds the three external search services and
/// the Supabase client.
struct ComposerService: ComposerServicing {
    private let tmdb: (any TMDBServicing)?
    private let openLibrary: any OpenLibraryServicing
    private let musicBrainz: any MusicBrainzServicing
    private let client: SupabaseClient

    /// `tmdb` is optional — if nil, searching `.movie` or `.show` throws
    /// `AppError.validation` with a helpful message rather than crashing.
    /// `openLibrary` and `musicBrainz` default to their production
    /// implementations since they need no API key.
    init(
        tmdb: (any TMDBServicing)?,
        openLibrary: any OpenLibraryServicing = OpenLibraryService(),
        musicBrainz: any MusicBrainzServicing = MusicBrainzService(),
        client: SupabaseClient
    ) {
        self.tmdb = tmdb
        self.openLibrary = openLibrary
        self.musicBrainz = musicBrainz
        self.client = client
    }

    func search(query: String, kind: MediaKind, page: Int = 1) async throws -> [MediaCandidate] {
        do {
            switch kind {
            case .movie:
                guard let tmdb else {
                    throw AppError.validation("Movie search requires a TMDB API key — add TMDB_API_KEY to .env.")
                }
                return try await tmdb.searchMovies(query: query, page: page)
            case .show:
                guard let tmdb else {
                    throw AppError.validation("Show search requires a TMDB API key — add TMDB_API_KEY to .env.")
                }
                return try await tmdb.searchShows(query: query, page: page)
            case .book:
                return try await openLibrary.searchBooks(query: query, page: page)
            case .album:
                return try await musicBrainz.searchAlbums(query: query, page: page)
            }
        } catch let error as AppError {
            throw error
        } catch {
            throw AppError.from(error)
        }
    }

    func log(
        candidate: MediaCandidate,
        authorID: UUID,
        action: PostAction,
        rating: Double?,
        caption: String?
    ) async throws -> Post {
        do {
            let mediaID = try await upsertMedia(candidate: candidate)
            return try await insertPost(
                authorID: authorID,
                mediaID: mediaID,
                action: action,
                rating: rating,
                caption: caption
            )
        } catch let error as AppError {
            throw error
        } catch {
            throw AppError.from(error)
        }
    }

    func save(candidate: MediaCandidate, authorID: UUID) async throws -> UUID {
        do {
            let mediaID = try await upsertMedia(candidate: candidate)
            try await client
                .from("posts")
                .upsert(
                    PostInsertPayload(
                        authorID: authorID,
                        mediaID: mediaID,
                        action: .saved,
                        rating: nil,
                        caption: nil
                    ),
                    onConflict: "author_id,media_id",
                    ignoreDuplicates: true
                )
                .execute()
            return mediaID
        } catch let error as AppError {
            throw error
        } catch {
            throw AppError.from(error)
        }
    }

    /// Delegates to ``FavoritesService``, which owns the slot arithmetic and
    /// the `reorder_hall` RPC.
    ///
    /// The standing is built from the action just written rather than
    /// fetched, which is what tells `add` whether a rating already on the
    /// row should be left alone.
    func addToFavorites(
        authorID: UUID,
        mediaID: UUID,
        action: PostAction
    ) async throws -> FavoritePlacement {
        try await FavoritesService(client: client).add(
            authorID: authorID,
            mediaID: mediaID,
            standing: MediaStanding(postID: nil, action: action, rating: nil, hallPosition: nil)
        )
    }

    func existingLog(authorID: UUID, candidate: MediaCandidate) async throws -> ExistingLog? {
        do {
            // Filtered through the `media!inner` join on the catalog
            // identity, so this is one request and needs no media row of
            // our own to exist yet.
            let rows: [ExistingLogRow] = try await client
                .from("posts")
                .select("id, action, rating, caption, created_at, hall_position, media!inner(id)")
                .eq("author_id", value: authorID)
                .eq("media.external_source", value: candidate.externalSource.rawValue)
                .eq("media.external_id", value: candidate.externalID)
                .limit(1)
                .execute()
                .value
            guard let row = rows.first, let action = PostAction(rawValue: row.action) else {
                return nil
            }
            return ExistingLog(
                postID: row.id,
                action: action,
                rating: row.rating,
                caption: row.caption,
                loggedAt: row.createdAt,
                hallPosition: row.hallPosition
            )
        } catch {
            throw AppError.from(error)
        }
    }

    // MARK: - Private helpers

    /// Returns the UUID of the existing or newly-inserted media row.
    ///
    /// PostgREST cannot target the partial unique index
    /// `media_external_unique` directly, so we use a select-then-insert
    /// pattern. A concurrent insert of the same (source, id) pair will be
    /// caught by the DB constraint; the calling code treats that as success.
    func upsertMedia(candidate: MediaCandidate) async throws -> UUID {
        do {
            return try await catalogRowID(for: candidate)
        } catch let error as AppError {
            throw error
        } catch {
            throw AppError.from(error)
        }
    }

    private func catalogRowID(for candidate: MediaCandidate) async throws -> UUID {
        let existing: [MediaIDRow] = try await client
            .from("media")
            .select("id")
            .eq("external_source", value: candidate.externalSource.rawValue)
            .eq("external_id", value: candidate.externalID)
            .limit(1)
            .execute()
            .value
        if let row = existing.first {
            return row.id
        }

        let inserted: [MediaIDRow] = try await client
            .from("media")
            .insert(MediaInsertPayload(candidate))
            .select("id")
            .execute()
            .value
        guard let row = inserted.first else {
            throw AppError.unknown(message: "Media insert returned no id")
        }
        return row.id
    }

    private func insertPost(
        authorID: UUID,
        mediaID: UUID,
        action: PostAction,
        rating: Double?,
        caption: String?
    ) async throws -> Post {
        // Upsert, not insert: posts is one row per (author, media). Logging
        // something you had saved, or rating something you had logged,
        // updates that row rather than adding a second one — which is what
        // put the same title in a collection twice. A trigger moves
        // created_at forward so the change still reaches friends' feeds.
        let rows: [PostsSchema.Row] = try await client
            .from("posts")
            .upsert(
                PostInsertPayload(
                    authorID: authorID,
                    mediaID: mediaID,
                    action: action,
                    rating: rating,
                    caption: caption
                ),
                onConflict: "author_id,media_id"
            )
            .select()
            .execute()
            .value
        guard let row = rows.first, let post = Post(row: row) else {
            throw AppError.unknown(message: "Post upsert failed to decode")
        }
        return post
    }
}

// MARK: - Wire payloads (internal so ComposerServiceTests can encode-check them)

struct MediaInsertPayload: Encodable {
    let kind: String
    let title: String
    let year: Int?
    let primaryCreator: String?
    let coverUrl: String?
    let externalId: String
    let externalSource: String

    enum CodingKeys: String, CodingKey {
        case kind, title, year
        case primaryCreator = "primary_creator"
        case coverUrl = "cover_url"
        case externalId = "external_id"
        case externalSource = "external_source"
    }

    init(_ candidate: MediaCandidate) {
        kind = candidate.kind.rawValue
        title = candidate.title
        year = candidate.year
        primaryCreator = candidate.primaryCreator
        coverUrl = candidate.coverURL?.absoluteString
        externalId = candidate.externalID
        externalSource = candidate.externalSource.rawValue
    }
}

private struct MediaIDRow: Decodable {
    let id: UUID
}

struct PostInsertPayload: Encodable {
    let authorId: UUID
    let mediaId: UUID
    let action: String
    let rating: Double?
    let caption: String?

    enum CodingKeys: String, CodingKey {
        case authorId = "author_id"
        case mediaId = "media_id"
        case action, rating, caption
    }

    init(authorID: UUID, mediaID: UUID, action: PostAction, rating: Double?, caption: String?) {
        authorId = authorID
        mediaId = mediaID
        self.action = action.rawValue
        self.rating = rating
        self.caption = caption
    }

    /// Written out so the optionals encode as null rather than vanishing.
    ///
    /// Synthesised `Encodable` uses `encodeIfPresent` for an Optional, and
    /// this payload is sent to an *upsert*: on conflict an absent key means
    /// "leave that column as it was". So re-logging something you had rated,
    /// without a rating, kept the old rating on a row that no longer claimed
    /// to have one.
    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(authorId, forKey: .authorId)
        try container.encode(mediaId, forKey: .mediaId)
        try container.encode(action, forKey: .action)
        try container.encode(rating, forKey: .rating)
        try container.encode(caption, forKey: .caption)
    }
}

/// Wire shape for ``ComposerService/existingLog(authorID:candidate:)``.
private struct ExistingLogRow: Decodable {
    let id: UUID
    let action: String
    let rating: Double?
    let caption: String?
    let createdAt: Date
    let hallPosition: Int?

    enum CodingKeys: String, CodingKey {
        case id
        case action
        case rating
        case caption
        case createdAt = "created_at"
        case hallPosition = "hall_position"
    }
}
