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

    @Test
    func allCasesOrderedCollectionThenWatchlist() {
        #expect(ProfileShelf.allCases == [.collection, .watchlist])
    }
}
