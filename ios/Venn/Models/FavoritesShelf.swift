import Foundation

/// What to call the handful of things that represent you.
///
/// The shelf was labelled **"Starred"** on web and the composer's control said
/// **"Add to your profile"**, which is two names for one place and neither of
/// them is the word anybody used. The feedback was literally *"the favorites
/// list seems to be gone?"* — it was not gone, it was the first tab on the
/// profile, under a name nobody was looking for. On iOS it genuinely was gone:
/// the shelf, the control and the column had never been built here at all
/// (tech-debt row 41).
///
/// So: **Favorites**, everywhere, with the star as its mark. ★ is Favorites, 🔖
/// is Up Next, ♥ is somebody liking a post, and venn's own verdict is five
/// thumbs (see ``Recommendation``). Four symbols, four meanings, no overlap —
/// which is the end of a question that got asked three separate times.
///
/// Membership is one column, `posts.hall_position`: nil means not a favourite,
/// 1...12 is the place in the grid. The internal name stays `hall` because the
/// database, its RLS and its `reorder_hall` RPC all use it, and renaming a
/// shipped column to fix a label would be the tail wagging the dog.
///
/// Mirrors `web/lib/favoritesShelf.ts`. Copy matches across platforms
/// (rule 17).
enum FavoritesShelf {
    /// The shelf's name, wherever it is named as a place.
    static let name = "Favorites"

    /// The call to action.
    static let add = "Add to \(name)"

    /// The same control once the thing is already there.
    static let inShelf = "In \(name)"

    /// What is announced after it lands.
    static let confirmation = "Added to \(name)"

    /// The question the top recommendation tier earns.
    static let prompt = "One of your \(name)?"

    /// Declining that question.
    static let declinePrompt = "Not this one"

    /// How many things may represent you at once.
    ///
    /// Kept scarce deliberately. A collection records what you got through and
    /// Favorites says what you would hand to somebody — and those are only
    /// different if the second one has an edge. Forty posts already sit at the
    /// top rating against these twelve slots, which is the argument made by
    /// the data: "I would not miss this" and "this is me" are not the same
    /// claim.
    ///
    /// Enforced by the database, not here — a range check plus a unique index
    /// per author — so nothing counts before inserting and two devices cannot
    /// both claim a twelfth slot.
    static let capacity = 12

    /// What to say when there is no room left.
    static let full = "\(name) is full — remove one to add another"
}
