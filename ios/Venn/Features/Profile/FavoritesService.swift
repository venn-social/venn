import Foundation
import Supabase

/// Reads and writes Favorites — the handful of things that represent you.
///
/// A profile opens with these rather than the whole collection, because a
/// collection records what you got through and Favorites says what you would
/// hand to somebody. Everything stays in the collection either way: Favorites
/// is a column on a log, not a separate place things move to.
///
/// Its own service rather than three more methods on ``ProfileServicing``,
/// because membership is a *column* (`posts.hall_position`) and not a
/// `post_action` — so it cannot go through `ProfileService.libraryItems`,
/// which selects by action. See ``FavoritesShelf`` for the naming.
///
/// Ports `web/lib/hallOfFame.ts`, function for function. iOS had none of this
/// until now; the column had only ever been written from web, which is
/// tech-debt row 41.
protocol FavoritesServicing: Sendable {
    /// Someone's Favorites, in the order they arranged them.
    func favorites(for userID: UUID) async throws -> [LibraryItem]

    /// What this person has already done with this title, or nil if nothing.
    func standing(userID: UUID, mediaID: UUID) async throws -> MediaStanding?

    /// Put a title in Favorites, rating it as unmissable on the way in if it
    /// has no rating of its own.
    ///
    /// Returns whether it landed, and whether the shelf was full — which is a
    /// thing to say rather than a thing to fail on.
    func add(
        authorID: UUID,
        mediaID: UUID,
        standing: MediaStanding?
    ) async throws -> FavoritePlacement

    /// Take a title out. The log itself stays.
    func remove(authorID: UUID, mediaID: UUID) async throws

    /// Rewrite the order.
    func reorder(postIDs: [UUID]) async throws
}

/// Where a title already sits for one person.
struct MediaStanding: Equatable, Hashable, Sendable {
    /// The post's own id, when it was read from the database.
    ///
    /// Optional because the composer builds a standing from the action it
    /// has just written, and does not know — or need — the row's id. Web's
    /// media page uses it to take the title back out of the library, and
    /// invents an empty string for the same case; nil says the same thing
    /// without pretending to be an id.
    let postID: UUID?
    let action: PostAction
    /// What you said about it, when you said anything. Null on a bookmark
    /// by definition, and on a log you left unrated — which is itself an
    /// answer, so the detail screen reads it rather than guessing.
    let rating: Double?
    let hallPosition: Int?

    var isFavorite: Bool {
        hallPosition != nil
    }
}

/// The outcome of trying to add one.
struct FavoritePlacement: Equatable, Sendable {
    let added: Bool
    let full: Bool
}

struct FavoritesService: FavoritesServicing {
    let client: SupabaseClient

    func favorites(for userID: UUID) async throws -> [LibraryItem] {
        do {
            let rows: [FavoriteRow] = try await client
                .from("posts")
                .select(FavoriteRow.selectClause)
                .eq("author_id", value: userID)
                .not("hall_position", operator: .is, value: "null")
                .order("hall_position", ascending: true)
                .execute()
                .value
            return rows.compactMap(LibraryItem.init(row:))
        } catch {
            throw AppError.from(error)
        }
    }

    func standing(userID: UUID, mediaID: UUID) async throws -> MediaStanding? {
        do {
            let rows: [StandingRow] = try await client
                .from("posts")
                .select("id, action, rating, hall_position")
                .eq("author_id", value: userID)
                .eq("media_id", value: mediaID)
                .limit(1)
                .execute()
                .value
            guard let row = rows.first, let action = PostAction(rawValue: row.action) else {
                return nil
            }
            return MediaStanding(
                postID: row.id,
                action: action,
                rating: row.rating,
                hallPosition: row.hallPosition
            )
        } catch {
            throw AppError.from(error)
        }
    }

    func add(
        authorID: UUID,
        mediaID: UUID,
        standing: MediaStanding?
    ) async throws -> FavoritePlacement {
        do {
            let taken: [SlotRow] = try await client
                .from("posts")
                .select("hall_position")
                .eq("author_id", value: authorID)
                .not("hall_position", operator: .is, value: "null")
                .execute()
                .value

            guard let slot = Self.nextFreeSlot(taken: taken.compactMap(\.hallPosition)) else {
                return FavoritePlacement(added: false, full: true)
            }

            // Something already rated keeps its own rating: overwriting a
            // considered answer with an implied one would be worse than
            // leaving it. Anything else is being called unmissable by the act
            // of putting it here, so it is written that way.
            let keepsOwnRating = standing?.action == .rated
            let top = Recommendation.postValues(for: .dontMiss)

            var payload: [String: AnyJSON] = [
                "author_id": .string(authorID.uuidString),
                "media_id": .string(mediaID.uuidString),
                "action": .string((keepsOwnRating ? PostAction.rated : top.action).rawValue),
                "hall_position": .integer(slot),
            ]
            if !keepsOwnRating, let rating = top.rating {
                payload["rating"] = .double(rating)
            }

            try await client
                .from("posts")
                .upsert(payload, onConflict: "author_id,media_id")
                .execute()

            return FavoritePlacement(added: true, full: false)
        } catch {
            throw AppError.from(error)
        }
    }

    func remove(authorID: UUID, mediaID: UUID) async throws {
        do {
            try await client
                .from("posts")
                .update(["hall_position": AnyJSON.null])
                .eq("author_id", value: authorID)
                .eq("media_id", value: mediaID)
                .execute()
        } catch {
            throw AppError.from(error)
        }
    }

    func reorder(postIDs: [UUID]) async throws {
        do {
            // Its own RPC rather than `reorder_library_items`, which writes
            // `position` — the column the collection and Up Next are sorted
            // by. Favorites reads `hall_position`, so reordering it through
            // the shelves' function moved covers on screen, wrote a column
            // nothing was reading, and let the old order come back on the
            // next load.
            try await client
                .rpc("reorder_hall", params: [
                    "_post_ids": AnyJSON.array(postIDs.map { .string($0.uuidString) }),
                ])
                .execute()
        } catch {
            throw AppError.from(error)
        }
    }

    /// The lowest free slot, or nil when there is no room.
    ///
    /// Lowest rather than highest: leaving Favorites frees a slot in the
    /// middle, and the next thing added should fill the gap rather than the
    /// grid growing a hole nothing can occupy. Mirrors web's `nextFreeSlot`.
    static func nextFreeSlot(taken: [Int]) -> Int? {
        (1...FavoritesShelf.capacity).first { !taken.contains($0) }
    }
}

/// Wire rows. Private to the service, like every other row type here.
private struct StandingRow: Decodable {
    let id: UUID
    let action: String
    let rating: Double?
    let hallPosition: Int?

    enum CodingKeys: String, CodingKey {
        case id, action, rating
        case hallPosition = "hall_position"
    }
}

private struct SlotRow: Decodable {
    let hallPosition: Int?

    enum CodingKeys: String, CodingKey {
        case hallPosition = "hall_position"
    }
}

private struct FavoriteRow: Decodable {
    let id: UUID
    let authorId: UUID
    let mediaId: UUID
    let action: String
    let rating: Double?
    let caption: String?
    let createdAt: Date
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
    init?(row: FavoriteRow) {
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
