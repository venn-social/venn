import Foundation
import Testing
@testable import Venn

/// The numbers, and the one sentence they add up to.
///
/// Web has its own copy of this table in
/// `web/lib/__tests__/libraryStats.test.ts`, case for case. Both platforms
/// summarise the same shelf from the same rows, so a threshold that differs
/// is a profile that tells two different stories (CLAUDE.md rule 17).
struct LibraryStatsTests {
    private func item(_ kind: MediaKind, rating: Double? = nil) -> LibraryItem {
        LibraryItem(
            post: Post(
                id: UUID(),
                authorID: UUID(),
                mediaID: UUID(),
                action: rating == nil ? .logged : .rated,
                rating: rating,
                caption: nil,
                createdAt: Date(timeIntervalSince1970: 1_780_000_000)
            ),
            media: Media(
                id: UUID(),
                kind: kind,
                title: "A Title",
                year: 2020,
                primaryCreator: nil,
                coverURL: nil,
                externalID: nil,
                externalSource: nil,
                createdAt: Date(timeIntervalSince1970: 1_780_000_000)
            )
        )
    }

    // MARK: - Counting

    @Test
    func countsTheWholeShelfAndEachKindInIt() {
        let stats = LibraryStats(items: [item(.movie), item(.movie), item(.book)])

        #expect(stats.total == 3)
        #expect(stats.byKind.map(\.kind) == [.movie, .book])
        #expect(stats.byKind.map(\.count) == [2, 1])
    }

    @Test
    func leavesOutKindsTheShelfDoesNotHold() {
        #expect(LibraryStats(items: [item(.album)]).byKind.map(\.kind) == [.album])
    }

    /// Otherwise the same shelf reads differently depending on the sort the
    /// reader happens to have chosen above it.
    @Test
    func breaksATieByTheCanonicalKindOrder() {
        let bookFirst = LibraryStats(items: [item(.book), item(.movie)])
        let movieFirst = LibraryStats(items: [item(.movie), item(.book)])

        #expect(bookFirst.byKind == movieFirst.byKind)
    }

    @Test
    func countsOnlyTheItemsCarryingAVerdict() {
        let stats = LibraryStats(items: [item(.movie, rating: 5), item(.movie), item(.book, rating: 4)])

        #expect(stats.rated == 2)
        #expect(stats.mix.map(\.choice) == [.dontMiss, .worthIt])
        #expect(stats.mix.map(\.count) == [1, 1])
    }

    @Test
    func hasNothingToSayAboutAWatchlist() {
        let stats = LibraryStats(items: [item(.movie), item(.book)])

        #expect(stats.rated == 0)
        #expect(stats.mix.isEmpty)
    }

    // MARK: - The sentence

    private func worthIt(_ count: Int) -> [LibraryItem] {
        (0..<count).map { _ in item(.movie, rating: 4) }
    }

    @Test
    func namesAClearFavourite() {
        #expect(LibraryStats(items: worthIt(6)).verdictSummary == "Mostly worth it")
    }

    /// "Don't Miss It" is a sentence about one film. Said over ninety of
    /// them it is a different claim.
    @Test
    func usesTheShelfLevelWordingNotTheSingleTitleWording() {
        let items = (0..<6).map { _ in item(.movie, rating: 5) }

        #expect(LibraryStats(items: items).verdictSummary == "Mostly unmissable")
    }

    @Test
    func saysNothingWhenTwoTiersAreClose() {
        let items = worthIt(4) + (0..<3).map { _ in item(.book, rating: 5) }

        #expect(LibraryStats(items: items).verdictSummary == nil)
    }

    @Test
    func saysNothingWhenTheLeaderIsAMinorityOfWhatIsRated() {
        let items = worthIt(2)
            + (0..<2).map { _ in item(.book, rating: 5) }
            + (0..<2).map { _ in item(.show, rating: 3) }
            + (0..<2).map { _ in item(.album, rating: 1) }

        #expect(LibraryStats(items: items).verdictSummary == nil)
    }

    @Test
    func saysNothingFromTooFewVerdictsToGeneraliseFrom() {
        #expect(LibraryStats(items: worthIt(LibraryStats.minimum - 1)).verdictSummary == nil)
    }
}
