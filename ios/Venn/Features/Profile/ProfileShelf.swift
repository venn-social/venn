import Foundation

/// The four shelves on a profile.
///
/// Collection is everything logged or rated, ``ProgressShelf`` is what you
/// are part-way through, the saved shelf (see ``SavedShelf``) is everything
/// saved, and Favorites (see ``FavoritesShelf``) is the handful that
/// represent you. The case is still called `watchlist` because that is the
/// shape of the data; only the name shown to people changed.
///
/// They read in the order a thing moves through them, backwards: what you
/// chose, what you are doing, what you have done, what you mean to do.
///
/// Favorites is the odd one out: the other three select by `post_action`,
/// and this one is a *column* (`posts.hall_position`), so it has no
/// `actions` and is fetched by ``FavoritesServicing`` instead.
enum ProfileShelf: String, CaseIterable, Identifiable {
    case favorites
    case inProgress
    case collection
    case watchlist

    var id: Self {
        self
    }

    var title: String {
        switch self {
        case .favorites: FavoritesShelf.name
        case .inProgress: ProgressShelf.name
        case .collection: "Collection"
        case .watchlist: SavedShelf.name
        }
    }

    /// `post_action` raw values that belong on this shelf, or nil when the
    /// shelf is not defined by an action at all.
    var actions: [String]? {
        switch self {
        case .favorites: nil
        case .inProgress: [PostAction.started.rawValue]
        case .collection: [PostAction.logged.rawValue, PostAction.rated.rawValue]
        case .watchlist: [PostAction.saved.rawValue]
        }
    }

    /// What an empty shelf says.
    ///
    /// Two sets, because an empty shelf of your own is a prompt and an empty
    /// shelf of somebody else's is a fact. "Nothing in your collection yet"
    /// is addressed to the person who can fix it; on a stranger's profile
    /// the same sentence would be addressing the wrong person.
    ///
    /// Favorites and Now carry copy they should never need — their tabs only
    /// exist once they have something on them — but a shelf that can be
    /// selected and cannot describe itself is one refactor away from a blank
    /// screen.
    func emptyMessage(mine: Bool) -> String {
        switch self {
        case .favorites:
            // The one shelf whose copy does not split: nobody can add to
            // somebody else's Favorites, so there is no prompt to give.
            "No \(FavoritesShelf.name) yet."
        case .inProgress:
            mine ? ProgressShelf.emptyMessage : "Nothing on the go."
        case .collection:
            mine ? "Nothing in your collection yet." : "Nothing logged yet."
        case .watchlist:
            mine ? SavedShelf.emptyMessage : "Nothing saved yet."
        }
    }
}
