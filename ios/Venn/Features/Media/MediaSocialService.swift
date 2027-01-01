import Foundation
import Supabase

/// Who you follow that has this title, and what each of them did with it.
///
/// Ports `web/lib/mediaSocial.ts`'s `fetchFriendStandings`.
protocol MediaSocialServicing: Sendable {
    func friendStandings(mediaID: UUID, viewerID: UUID) async throws -> [FriendStanding]
}

struct MediaSocialService: MediaSocialServicing {
    let client: SupabaseClient

    /// Two reads, not one per friend.
    ///
    /// Privacy is the database's, not this function's: `posts_select_visible`
    /// already hides a private author's rows from anyone who does not follow
    /// them, so there is no `is_private` check here to drift out of step with
    /// the policy. The follow filter is about *relevance* — "everyone on venn
    /// who logged this" is a different, noisier feature.
    func friendStandings(mediaID: UUID, viewerID: UUID) async throws -> [FriendStanding] {
        do {
            // `FolloweeRow` is the feed's, reused: the follow-graph read is
            // the same query and a second copy of the row would be one
            // more thing to keep in step with the column name.
            let follows: [FolloweeRow] = try await client
                .from("follows")
                .select("followee_id")
                .eq("follower_id", value: viewerID)
                .eq("status", value: "accepted")
                .execute()
                .value

            let authorIDs = follows.map(\.followeeId)
            // An empty `in` list is a query that can only return nothing.
            guard !authorIDs.isEmpty else { return [] }

            let rows: [FriendStandingRow] = try await client
                .from("posts")
                // The FK is named for the same reason the feed names it:
                // post_likes joins posts to profiles too, so a bare
                // `profiles(*)` is ambiguous and fails with PGRST201.
                .select("author_id, action, rating, hall_position, author:profiles!posts_author_id_fkey(*)")
                .eq("media_id", value: mediaID)
                .in("author_id", values: authorIDs)
                .execute()
                .value

            return rows
                .compactMap(FriendStanding.init(row:))
                .sorted { left, right in
                    left.reach == right.reach
                        ? left.username < right.username
                        : left.reach > right.reach
                }
        } catch {
            throw AppError.from(error)
        }
    }
}

private struct FriendStandingRow: Decodable {
    let action: String
    let rating: Double?
    let hallPosition: Int?
    /// Decodes straight into the shared profile type, exactly as the feed's
    /// own row does.
    let author: UserProfile?

    enum CodingKeys: String, CodingKey {
        case action, rating, author
        case hallPosition = "hall_position"
    }
}

private extension FriendStanding {
    /// Nil for a row whose author did not come back — an avatar with no
    /// name is not worth rendering, and an unknown action is not worth
    /// guessing at.
    init?(row: FriendStandingRow) {
        guard let author = row.author, let action = PostAction(rawValue: row.action) else {
            return nil
        }
        self.init(
            profile: author,
            action: action,
            rating: row.rating,
            inFavorites: row.hallPosition != nil
        )
    }
}
