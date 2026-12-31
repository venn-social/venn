import Foundation
import Testing
@testable import Venn

/// Tests for which tab a profile opens on and what sits under it.
///
/// This lives on ``ProfileSnapshot`` rather than in each view because both
/// profile screens render the same three tabs, and each of them used to read
/// `shelf == .collection ? collection : watchlist`. The moment a third shelf
/// existed, that sent Favorites to Up Next — a wall of the wrong covers
/// under the right heading, which looks like working software.
struct ProfileSnapshotShelfTests {
    // MARK: - What is on a shelf

    @Test
    func eachShelfReturnsItsOwnItems() {
        let snapshot = makeSnapshot(
            favorites: [item("01", title: "Favorite")],
            collection: [item("02", title: "Logged")],
            watchlist: [item("03", title: "Saved")]
        )

        #expect(snapshot.items(on: .favorites).map(\.media.title) == ["Favorite"])
        #expect(snapshot.items(on: .collection).map(\.media.title) == ["Logged"])
        #expect(snapshot.items(on: .watchlist).map(\.media.title) == ["Saved"])
    }

    @Test
    func aFavoritesTabIsNeverAnEmptyWall() {
        // The gating rule, stated as the thing it protects: if the tab is
        // there, there is something under it. Favorites is filled from the
        // composer, so an empty one would be a dead end at the front of the
        // profile with nothing to say and no way to fix it.
        let withSome = makeSnapshot(favorites: [item("01")], collection: [item("02")])
        let withNone = makeSnapshot(collection: [item("02")])

        #expect(withSome.shelves.contains(.favorites))
        #expect(!withSome.items(on: .favorites).isEmpty)
        #expect(!withNone.shelves.contains(.favorites))
    }

    // MARK: - Which tabs exist

    @Test
    func favoritesEarnsNoTabWhileEmpty() {
        let snapshot = makeSnapshot(collection: [item("01")])
        #expect(snapshot.shelves == [.collection, .watchlist])
    }

    @Test
    func favoritesEarnsItsTabOnceItHasSomething() {
        let snapshot = makeSnapshot(favorites: [item("01")])
        #expect(snapshot.shelves == [.favorites, .collection, .watchlist])
    }

    @Test
    func theOtherTwoTabsAreAlwaysThere() {
        // They have empty-state copy of their own and something to say;
        // Favorites is filled from the composer and has neither.
        let snapshot = makeSnapshot()
        #expect(snapshot.shelves == [.collection, .watchlist])
    }

    // MARK: - Which tab opens

    @Test
    func opensOnFavoritesWhenThereAreAny() {
        let snapshot = makeSnapshot(favorites: [item("01")], collection: [item("02")])
        #expect(snapshot.startingShelf(preferring: nil) == .favorites)
    }

    @Test
    func opensOnTheCollectionWhenThereAreNone() {
        let snapshot = makeSnapshot(collection: [item("01")])
        #expect(snapshot.startingShelf(preferring: nil) == .collection)
    }

    @Test
    func aChoiceAlreadyMadeWins() {
        let snapshot = makeSnapshot(favorites: [item("01")], collection: [item("02")])
        #expect(snapshot.startingShelf(preferring: .watchlist) == .watchlist)
    }

    @Test
    func aChoiceOfAShelfThatNoLongerExistsDoesNot() {
        // Unstar the last favourite while looking at the shelf: the tab goes,
        // and a stale choice pointing at it would leave the wall blank with
        // no tab selected.
        let snapshot = makeSnapshot(collection: [item("01")])
        #expect(snapshot.startingShelf(preferring: .favorites) == .collection)
    }

    // MARK: - Fixtures

    private func makeSnapshot(
        favorites: [LibraryItem] = [],
        collection: [LibraryItem] = [],
        watchlist: [LibraryItem] = []
    ) -> ProfileSnapshot {
        ProfileSnapshot(
            profile: UserProfile(
                id: UUID(),
                username: "ada",
                displayName: nil,
                avatarURL: nil,
                bio: nil,
                isPrivate: false,
                language: .en,
                createdAt: Date()
            ),
            followCounts: FollowCounts(followers: 0, following: 0),
            favorites: favorites,
            collection: collection,
            watchlist: watchlist
        )
    }

    private func item(_ id: String, title: String? = nil) -> LibraryItem {
        LibraryItem(
            post: Post(
                id: UUID(uuidString: "00000000-0000-0000-0000-0000000000\(id)") ?? UUID(),
                authorID: UUID(),
                mediaID: UUID(),
                action: .logged,
                rating: nil,
                caption: nil,
                createdAt: Date()
            ),
            media: Media(
                id: UUID(),
                kind: .movie,
                title: title ?? "Title \(id)",
                year: nil,
                primaryCreator: nil,
                coverURL: nil,
                externalID: nil,
                externalSource: nil,
                createdAt: Date()
            )
        )
    }
}
