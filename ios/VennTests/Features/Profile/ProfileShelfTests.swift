import Foundation
import Testing
@testable import Venn

struct ProfileShelfTests {
    @Test
    func collectionMapsToConsumedActions() {
        #expect(ProfileShelf.collection.actions == ["logged", "rated"])
    }

    @Test
    func watchlistMapsToSavedAction() {
        #expect(ProfileShelf.watchlist.actions == ["saved"])
    }

    @Test
    func titlesAreUserFacing() {
        #expect(ProfileShelf.collection.title == "Collection")
        // Deliberately not the literal: ``SavedShelfTests`` already pins the
        // word, and pinning it twice is what left this test asserting
        // "Watchlist" for a shelf that had been renamed. What matters here
        // is that the shelf takes its name from ``SavedShelf`` at all.
        #expect(ProfileShelf.watchlist.title == SavedShelf.name)
    }

    /// The declaration order *is* the tab order, left to right.
    ///
    /// The two that can be absent come first, and that is the point: a
    /// profile leads with what somebody likes, then what they are in the
    /// middle of, and only then with the full record. Reordering the enum
    /// silently reorders every profile on both platforms, which is why this
    /// is pinned rather than left to read off the screen.
    ///
    /// This assertion said `[.collection, .watchlist]` until 2027-01-01 —
    /// stale since Favorites shipped. It went unnoticed because the four
    /// pull requests that changed it were stacked on each other, and the
    /// workflows only run against `main`, so none of them ever ran.
    @Test
    func allCasesRunOptionalShelvesFirst() {
        #expect(ProfileShelf.allCases == [.favorites, .inProgress, .collection, .watchlist])
    }

    @Test
    func inProgressMapsToTheStartedAction() {
        #expect(ProfileShelf.inProgress.actions == ["started"])
    }

    /// Favorites is the one shelf that is not an action at all — membership
    /// is `posts.hall_position`, so it cannot be fetched by the same filter
    /// as the other three, and nil is how it says so.
    @Test
    func favoritesIsNotSelectedByAction() {
        #expect(ProfileShelf.favorites.actions == nil)
    }
}
