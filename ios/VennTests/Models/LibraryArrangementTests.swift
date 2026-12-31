import Foundation
import Testing
@testable import Venn

/// Mirrors `web/lib/__tests__/libraryArrangement.test.ts` case for case.
/// The two platforms must cut a shelf identically (rule 17), and the only
/// way to know they do is to ask them the same questions.
struct LibraryArrangementTests {
    // MARK: - Fixtures

    private static func item(
        _ id: String,
        title: String? = nil,
        rating: Double? = nil,
        logged: String = "2026-08-01T10:00:00Z",
        year: Int? = nil,
        kind: MediaKind = .movie
    ) -> LibraryItem {
        let uuid = UUID(uuidString: "00000000-0000-0000-0000-0000000000\(id)") ?? UUID()
        return LibraryItem(
            post: Post(
                id: uuid,
                authorID: UUID(),
                mediaID: UUID(),
                action: rating == nil ? .logged : .rated,
                rating: rating,
                caption: nil,
                createdAt: ISO8601DateFormatter().date(from: logged) ?? Date()
            ),
            media: Media(
                id: UUID(),
                kind: kind,
                title: title ?? "Title \(id)",
                year: year,
                primaryCreator: nil,
                coverURL: nil,
                externalID: nil,
                externalSource: nil,
                createdAt: Date()
            )
        )
    }

    /// The shape of a cut: the heading, then the titles under it.
    private static func shape(
        _ items: [LibraryItem],
        _ arrangement: LibraryArrangement
    ) -> [[String]] {
        arrangement.sections(of: items).map { section in
            [section.title] + section.items.map(\.media.title)
        }
    }

    // MARK: - Title sorting

    @Test
    func dropsALeadingArticleSoTheBearFilesUnderB() {
        #expect(LibraryArrangement.titleSortKey("The Bear") == "bear")
        #expect(LibraryArrangement.titleSortKey("A Little Life") == "littlelife")
        #expect(LibraryArrangement.titleSortKey("An Education") == "education")
    }

    @Test
    func dropsOnlyTheLeadingArticleNotOneInsideTheTitle() {
        #expect(LibraryArrangement.titleSortKey("The Wind in the Willows") == "windinthewillows")
    }

    @Test
    func doesNotEatAWordThatMerelyStartsWithAnArticle() {
        #expect(LibraryArrangement.titleSortKey("Theatre of Blood") == "theatreofblood")
        #expect(LibraryArrangement.titleSortKey("Annihilation") == "annihilation")
    }

    @Test
    func ignoresPunctuationSoItCannotJumpTheQueue() {
        #expect(LibraryArrangement.titleSortKey("'Salem's Lot") == "salemslot")
    }

    @Test
    func bucketsByTheLetterTheTitleSortsUnder() {
        #expect(LibraryArrangement.titleBucket("The Bear") == "B")
    }

    @Test
    func putsDigitsAndOtherScriptsTogetherUnderHash() {
        #expect(LibraryArrangement.titleBucket("1984") == "#")
        #expect(LibraryArrangement.titleBucket("海辺のカフカ") == "#")
    }

    @Test
    func namesTheDecadeAYearSitsIn() {
        #expect(LibraryArrangement.decadeLabel(1994) == "1990s")
        #expect(LibraryArrangement.decadeLabel(2000) == "2000s")
        #expect(LibraryArrangement.decadeLabel(2026) == "2020s")
    }

    // MARK: - Cutting

    @Test
    func returnsNoSectionsAtAllForAnEmptyShelf() {
        #expect(LibraryArrangement.logged.sections(of: []).isEmpty)
    }

    @Test
    func leavesRecentAsOneUnlabelledSectionInTheOrderGiven() {
        let items = [Self.item("1"), Self.item("2"), Self.item("3")]
        #expect(Self.shape(items, .recent) == [["", "Title 1", "Title 2", "Title 3"]])
    }

    @Test
    func cutsLoggedIntoYearsNewestFirst() {
        let items = [
            Self.item("1", title: "Old", logged: "2024-03-02T00:00:00Z"),
            Self.item("2", title: "New", logged: "2026-01-05T00:00:00Z"),
            Self.item("3", title: "Mid", logged: "2025-11-30T00:00:00Z"),
        ]
        #expect(Self.shape(items, .logged) == [
            ["2026", "New"],
            ["2025", "Mid"],
            ["2024", "Old"],
        ])
    }

    @Test
    func ordersRatingStrongestToWeakestThenUnratedLast() {
        let items = [
            Self.item("1", title: "None"),
            Self.item("2", title: "Awful", rating: 1),
            Self.item("3", title: "Meh", rating: 2),
            Self.item("4", title: "Fine", rating: 3),
            Self.item("5", title: "Good", rating: 4),
            Self.item("6", title: "Great", rating: 5),
        ]
        #expect(Self.shape(items, .rating) == [
            ["Don't Miss It", "Great"],
            ["Worth It", "Good"],
            ["Maybe", "Fine"],
            ["Not For Me", "Meh"],
            ["Don't Bother", "Awful"],
            ["Unrated", "None"],
        ])
    }

    @Test
    func omitsARatingSectionNothingFallsIn() {
        let items = [
            Self.item("1", title: "Great", rating: 5),
            Self.item("2", title: "Also", rating: 5),
        ]
        #expect(Self.shape(items, .rating) == [["Don't Miss It", "Great", "Also"]])
    }

    @Test
    func cutsReleasedIntoDecadesNewestFirstUndatedLast() {
        let items = [
            Self.item("1", title: "Unknown"),
            Self.item("2", title: "Nineties", year: 1994),
            Self.item("3", title: "Recent", year: 2024),
            Self.item("4", title: "Also nineties", year: 1999),
        ]
        #expect(Self.shape(items, .released) == [
            ["2020s", "Recent"],
            ["1990s", "Also nineties", "Nineties"],
            ["No release date", "Unknown"],
        ])
    }

    @Test
    func cutsTitleAlphabeticallyWithHashLast() {
        let items = [
            Self.item("1", title: "1984"),
            Self.item("2", title: "The Bear"),
            Self.item("3", title: "Amadeus"),
        ]
        #expect(Self.shape(items, .title) == [
            ["A", "Amadeus"],
            ["B", "The Bear"],
            ["#", "1984"],
        ])
    }

    @Test
    func keepsEveryItemWhicheverWayTheWallIsCut() {
        let items = [
            Self.item("1", title: "The Bear", rating: 5, logged: "2024-01-01T00:00:00Z", year: 1994),
            Self.item("2", title: "1984", logged: "2026-01-01T00:00:00Z", year: 2024),
            Self.item("3", title: "Amadeus", rating: 1, logged: "2025-01-01T00:00:00Z"),
        ]
        for arrangement in LibraryArrangement.allCases {
            let ids = arrangement.sections(of: items).flatMap { $0.items.map(\.id) }
            #expect(Set(ids) == Set(items.map(\.id)), "\(arrangement) lost or duplicated an item")
            #expect(ids.count == items.count, "\(arrangement) duplicated an item")
        }
    }

    // MARK: - What is offered

    @Test
    func offersNothingButRecentForAShelfOfOne() {
        let items = [Self.item("1", rating: 5, year: 1994)]
        #expect(LibraryArrangement.available(for: items) == [.recent])
    }

    @Test
    func alwaysLeadsWithRecent() {
        let items = [Self.item("1"), Self.item("2")]
        #expect(LibraryArrangement.available(for: items).first == .recent)
    }

    @Test
    func withholdsLoggedWhenEverythingWasLoggedTheSameYear() {
        let items = [
            Self.item("1", logged: "2026-01-01T00:00:00Z"),
            Self.item("2", logged: "2026-09-09T00:00:00Z"),
        ]
        #expect(!LibraryArrangement.available(for: items).contains(.logged))
    }

    @Test
    func offersLoggedOnceTwoYearsAreInPlay() {
        let items = [
            Self.item("1", logged: "2025-01-01T00:00:00Z"),
            Self.item("2", logged: "2026-09-09T00:00:00Z"),
        ]
        #expect(LibraryArrangement.available(for: items).contains(.logged))
    }

    @Test
    func withholdsRatingFromAShelfWithNothingRated() {
        let items = [Self.item("1"), Self.item("2")]
        #expect(!LibraryArrangement.available(for: items).contains(.rating))
    }

    @Test
    func offersRatingAsSoonAsOneThingIsRated() {
        let items = [Self.item("1", rating: 3), Self.item("2")]
        #expect(LibraryArrangement.available(for: items).contains(.rating))
    }

    @Test
    func withholdsReleasedWhenOneDecadeCoversEverything() {
        let items = [Self.item("1", year: 2021), Self.item("2", year: 2024)]
        #expect(!LibraryArrangement.available(for: items).contains(.released))
    }

    @Test
    func withholdsTitleWhenEveryTitleBucketsTheSame() {
        let items = [Self.item("1", title: "Arrival"), Self.item("2", title: "Amadeus")]
        #expect(!LibraryArrangement.available(for: items).contains(.title))
    }
}
