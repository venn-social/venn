import Foundation
import Testing
@testable import Venn

/// Mirrors `web/lib/__tests__/candidateRanking.test.ts` case for case. The
/// two platforms must order one search identically (rule 17), and the only
/// way to know they do is to ask them the same questions.
struct CandidateRankingTests {
    // MARK: - Normalising

    @Test
    func ignoresCaseAndAccents() {
        #expect(CandidateRanking.normalize("Amélie") == "amelie")
        #expect(CandidateRanking.normalize("BLADE RUNNER") == "blade runner")
    }

    @Test
    func turnsPunctuationIntoABoundaryNotIntoNothing() {
        // "duneparttwo" would make "eparttw" a substring hit by accident,
        // and would destroy the word boundaries the tiers depend on.
        #expect(CandidateRanking.normalize("Dune: Part Two") == "dune part two")
        #expect(CandidateRanking.normalize("Spider-Man") == "spider man")
    }

    @Test
    func collapsesRunsOfWhitespaceAndTrims() {
        #expect(CandidateRanking.normalize("  The   Matrix ") == "the matrix")
    }

    @Test
    func keepsLettersThatAreNotLatin() {
        // An `[a-z0-9]` allowlist turned every Japanese title into an empty
        // string, so every result scored `.none` and the ranking silently
        // did nothing — for a reader venn ships a language setting for.
        #expect(CandidateRanking.normalize("千と千尋の神隠し") == "千と千尋の神隠し")
        #expect(CandidateRanking.normalize("Война и мир") == "воина и мир")
    }

    // MARK: - Tiers

    @Test
    func putsAnExactTitleFirst() {
        #expect(tier("dune", item("Dune")) == .exact)
        #expect(tier("  DUNE ", item("Dune")) == .exact)
    }

    @Test
    func thenATitleThatBeginsWithIt() {
        #expect(tier("dune", item("Dune: Part Two")) == .prefix)
    }

    @Test
    func thenATitleWhereItStartsAWord() {
        #expect(tier("dune", item("Jodorowsky's Dune")) == .wordStart)
    }

    @Test
    func thenATitleThatMerelyContainsIt() {
        #expect(tier("une", item("Dune")) == .contains)
    }

    @Test
    func thenACreatorWhenTheTitleSaysNothing() {
        // Searching a director's name is a real search, and nothing in the
        // title will ever match it.
        #expect(tier("celine song", item("Past Lives", creator: "Celine Song")) == .creator)
    }

    @Test
    func keepsAResultTheCatalogMatchedOnSomethingItDidNotShowUs() {
        // An alternate title, an alias, a translation. Dropping it would be
        // worse than ranking it last.
        #expect(tier("dune", item("Arrakis")) == .none)
    }

    @Test
    func neverClaimsAMatchForAnEmptyQuery() {
        #expect(tier("", item("Dune")) == .none)
        #expect(tier("   ", item("Dune")) == .none)
    }

    @Test
    func doesNotLetACreatorOutrankItsOwnTitle() {
        // Title first, always: a film called "Dune" directed by someone else
        // beats a film by a director called Dune.
        let byTitle = tier("dune", item("Dune", creator: "Denis Villeneuve"))
        let byCreator = tier("dune", item("Arrakis", creator: "Dune Jones"))
        #expect(byTitle < byCreator)
    }

    // MARK: - Ranking

    @Test
    func liftsAnExactMatchAboveACatalogsOwnFirstResult() {
        // The whole complaint: typing a title in full and finding it below
        // things that merely share a word with it.
        let movies = [item("Dune: Part Two"), item("Dune")]
        #expect(titles(rank("dune", [movies])) == ["Dune", "Dune: Part Two"])
    }

    @Test
    func interleavesTheCatalogsRatherThanClumpingThem() {
        // Four requests, each confident about its own best answer.
        // Concatenating put ten loosely-matching films above the novel.
        let movies = [item("Dune", kind: .movie), item("Dune: Part Two", kind: .movie)]
        let books = [item("Dune", kind: .book), item("Dune Messiah", kind: .book)]

        #expect(titles(rank("dune", [movies, books])) == [
            "Dune", "Dune", "Dune: Part Two", "Dune Messiah",
        ])
    }

    @Test
    func keepsEachCatalogsOwnOrderInsideATier() {
        // TMDB knows which Dune you meant better than any rule here does,
        // so its judgement decides ties.
        let movies = [item("Dune Drifter"), item("Dune Warriors"), item("Dune Country")]
        #expect(titles(rank("dune", [movies])) == [
            "Dune Drifter", "Dune Warriors", "Dune Country",
        ])
    }

    @Test
    func ranksACreatorMatchBelowEveryTitleMatch() {
        let movies = [
            item("Past Lives", creator: "Celine Song"),
            item("Song of the Sea", creator: "Tomm Moore"),
        ]
        #expect(titles(rank("song", [movies])) == ["Song of the Sea", "Past Lives"])
    }

    @Test
    func keepsUnmatchedResultsLast() {
        let movies = [item("Arrakis"), item("Dune")]
        #expect(titles(rank("dune", [movies])) == ["Dune", "Arrakis"])
    }

    @Test
    func dropsADuplicateThatCameBackFromTwoRequests() {
        let first = [item("Dune", kind: .movie)]
        let second = [item("Dune", kind: .movie), item("Dune: Part Two", kind: .movie)]
        #expect(titles(rank("dune", [first, second])) == ["Dune", "Dune: Part Two"])
    }

    @Test
    func returnsEverythingItWasGivenMinusDuplicates() {
        // A ranking that silently loses results is worse than a bad order.
        let movies = [item("Dune"), item("Arrakis"), item("Jodorowsky's Dune")]
        let books = [item("Dune", kind: .book)]
        #expect(rank("dune", [movies, books]).count == 4)
    }

    @Test
    func leavesAnEmptyQuerysResultsInTheOrderTheyArrived() {
        // Nothing to rank by. Reordering on no signal would be noise.
        let movies = [item("Beta"), item("Alpha")]
        #expect(titles(rank("", [movies])) == ["Beta", "Alpha"])
    }

    @Test
    func handlesNoResultsAtAll() {
        #expect(rank("dune", [[], []]).isEmpty)
    }

    @Test
    func ranksANonLatinTitleTheSameWayAsAnyOther() {
        let films = [item("もののけ姫"), item("千と千尋の神隠し")]
        #expect(titles(rank("千と千尋の神隠し", [films])) == ["千と千尋の神隠し", "もののけ姫"])
    }

    // MARK: - Helpers

    private func tier(_ query: String, _ candidate: MediaCandidate) -> MatchTier {
        CandidateRanking.tier(query: query, candidate: candidate)
    }

    private func rank(_ query: String, _ groups: [[MediaCandidate]]) -> [MediaCandidate] {
        CandidateRanking.rank(query: query, groups: groups)
    }

    private func titles(_ list: [MediaCandidate]) -> [String] {
        list.map(\.title)
    }

    private func item(
        _ title: String,
        kind: MediaKind = .movie,
        creator: String? = nil
    ) -> MediaCandidate {
        MediaCandidate(
            title: title,
            primaryCreator: creator,
            year: 2021,
            coverURL: nil,
            overview: nil,
            externalID: title,
            externalSource: kind == .book ? .openlibrary : kind == .album ? .musicbrainz : .tmdb,
            kind: kind
        )
    }
}
