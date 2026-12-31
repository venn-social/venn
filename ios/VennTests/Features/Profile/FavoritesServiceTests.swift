import Foundation
import Testing
@testable import Venn

/// Tests for the one piece of Favorites that is arithmetic rather than a
/// query: which of the twelve slots the next one goes in.
///
/// The slot matters because `hall_position` is both membership and order.
/// Appending at `count + 1` looks right until something is removed from the
/// middle, after which it either collides with a taken slot or walks past
/// twelve while the shelf still has a hole in it.
struct FavoritesSlotTests {
    @Test
    func anEmptyShelfStartsAtOne() {
        #expect(FavoritesService.nextFreeSlot(taken: []) == 1)
    }

    @Test
    func fillsTheHoleRatherThanAppending() {
        // Three favourites, the second one removed. `count + 1` would say 3
        // and collide; the gap is the answer.
        #expect(FavoritesService.nextFreeSlot(taken: [1, 3]) == 2)
    }

    @Test
    func appendsWhenThereIsNoHole() {
        #expect(FavoritesService.nextFreeSlot(taken: [1, 2, 3]) == 4)
    }

    @Test
    func ignoresTheOrderTheSlotsComeIn() {
        // The query that feeds this is not ordered, so an unsorted list must
        // give the same answer as a sorted one.
        #expect(FavoritesService.nextFreeSlot(taken: [3, 1, 5, 2]) == 4)
    }

    @Test
    func aFullShelfHasNoSlot() {
        let full = Array(1...FavoritesShelf.capacity)
        #expect(FavoritesService.nextFreeSlot(taken: full) == nil)
    }

    @Test
    func theLastSlotIsStillASlot() {
        let allButLast = Array(1..<FavoritesShelf.capacity)
        #expect(FavoritesService.nextFreeSlot(taken: allButLast) == FavoritesShelf.capacity)
    }

    @Test
    func neverGoesPastTheCapEvenWithStrayPositions() {
        // A row above the cap should not buy a thirteenth slot. The database
        // has a range check, so this is belt and braces — but the client
        // deciding the number is the one that has to not ask for it.
        let taken = Array(1...FavoritesShelf.capacity) + [13, 14]
        #expect(FavoritesService.nextFreeSlot(taken: taken) == nil)
    }
}
