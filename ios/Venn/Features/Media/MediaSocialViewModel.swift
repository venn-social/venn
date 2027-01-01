import Foundation
import Observation

/// What this title means to you and to the people you follow.
///
/// Separate from ``MediaDetailViewModel`` rather than folded into it: that
/// one loads the *catalog's* record over the network and owns the screen's
/// `LoadState`, while this loads two rows of our own and must never be able
/// to take the screen down. A failed standings read leaves the section
/// absent, which is the same thing it renders when the honest answer is
/// "nobody you follow has this".
@MainActor
@Observable
final class MediaSocialViewModel {
    private(set) var yours: MediaStanding?
    private(set) var friends: [FriendStanding] = []

    private let media: Media
    private let viewerID: UUID
    private let favorites: any FavoritesServicing
    private let social: any MediaSocialServicing

    init(
        media: Media,
        viewerID: UUID,
        favorites: any FavoritesServicing,
        social: any MediaSocialServicing
    ) {
        self.media = media
        self.viewerID = viewerID
        self.favorites = favorites
        self.social = social
    }

    /// Both reads, concurrently, and quiet on failure.
    ///
    /// Neither is worth an error box over a synopsis, and they are
    /// independent: your own standing is still worth saying when the
    /// follow graph read fails, and the other way round.
    func load() async {
        async let mine = try? favorites.standing(userID: viewerID, mediaID: media.id)
        async let theirs = try? social.friendStandings(mediaID: media.id, viewerID: viewerID)

        // `try?` on a call that already returns an optional flattens, so
        // this is a MediaStanding? either way: nothing to coalesce.
        yours = await mine
        friends = await theirs ?? []
    }

    /// Your own standing as a sentence, or nil when there is nothing to say.
    var yourSentence: String? {
        guard let yours else { return nil }
        return MediaSocial.yourStanding(
            action: yours.action,
            rating: yours.rating,
            kind: media.kind,
            inFavorites: yours.isFavorite
        )
    }
}
