import Foundation

/// Where a title sits for one person you follow.
///
/// A tester named the gap: "its a bit disjointed rn between feed and
/// searching sm. I think we should do sm similar to beli — if you click on
/// a book in a feed, you can see if it is somehow in your profile (you
/// saved it, you rated it etc) but then also see how your friends have
/// added it to their profile". The app knew both facts and showed neither.
struct FriendStanding: Identifiable, Equatable, Hashable, Sendable {
    /// The whole profile, not three fields of it: tapping a standing opens
    /// that person, and `PublicProfileView` needs a ``UserProfile``.
    /// `profiles(*)` decodes into one directly, so carrying it costs the
    /// query nothing.
    let profile: UserProfile
    let action: PostAction
    let rating: Double?
    /// On their profile wall, not merely in their library.
    let inFavorites: Bool

    var id: UUID {
        profile.id
    }

    var username: String {
        profile.username
    }

    var name: String {
        profile.displayName ?? profile.username
    }

    /// How far this person got, as one number, so a single sort orders
    /// every standing.
    ///
    /// Deliberately the same shape as `taste_internal.signal_weight`: a
    /// rating outranks a bare log, a log outranks being part-way through,
    /// and that outranks meaning to. Two places agreeing on what "further"
    /// means is worth more than either being clever.
    var reach: Double {
        if inFavorites {
            return 6
        }
        if let rating {
            return 1 + rating / 5
        }
        switch action {
        case .logged, .rated: return 1
        case .started: return 0.5
        case .saved: return 0
        }
    }
}

/// What somebody did with a title, in words.
///
/// Ports `web/lib/mediaSocial.ts`. Copy matches across platforms
/// (rule 17).
enum MediaSocial {
    /// The heading over the people you follow who have it.
    static let friendsHeading = "Your people"

    /// What somebody did, as a phrase that follows their name.
    ///
    /// No subject and no possessive, on purpose. The row already shows
    /// whose standing it is, and venn never asks anybody for their
    /// pronouns — so "Ana rated it Worth It" is both shorter than and safer
    /// than any sentence that would have to guess.
    static func theirStanding(
        action: PostAction,
        rating: Double?,
        kind: MediaKind
    ) -> String {
        if let choice = Recommendation(rating: rating) {
            return "rated it \(choice.phrase)"
        }
        switch action {
        case .started:
            switch kind {
            case .movie, .show: return "is watching it"
            case .book: return "is reading it"
            case .album: return "is listening to it"
            }
        case .saved:
            return "has it in \(SavedShelf.name)"
        case .logged, .rated:
            switch kind {
            case .movie, .show: return "watched it"
            case .book: return "read it"
            case .album: return "listened to it"
            }
        }
    }

    /// The same fact about yourself, in the second person.
    ///
    /// Separate from ``theirStanding(action:rating:kind:)`` rather than
    /// templated from it: "You is watching it" is the sentence a shared
    /// template produces, and the few characters saved are not worth it.
    static func yourStanding(
        action: PostAction,
        rating: Double?,
        kind: MediaKind,
        inFavorites: Bool
    ) -> String {
        let core = yourCore(action: action, rating: rating, kind: kind)
        return inFavorites ? "\(core) · in your \(FavoritesShelf.name)" : core
    }

    private static func yourCore(
        action: PostAction,
        rating: Double?,
        kind: MediaKind
    ) -> String {
        if let choice = Recommendation(rating: rating) {
            return "You rated this \(choice.phrase)"
        }
        switch action {
        case .started:
            switch kind {
            case .movie, .show: return "You're watching this"
            case .book: return "You're reading this"
            case .album: return "You're listening to this"
            }
        case .saved:
            return "This is in your \(SavedShelf.name)"
        case .logged, .rated:
            switch kind {
            case .movie, .show: return "You watched this"
            case .book: return "You read this"
            case .album: return "You listened to this"
            }
        }
    }
}
