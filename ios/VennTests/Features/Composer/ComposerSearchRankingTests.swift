import Foundation
import Testing
@testable import Venn

/// What an "All" search hands back, and in what order.
///
/// Four catalogs answer a search for "dune" and the results were simply
/// concatenated in whichever order the network finished — so the film
/// everybody meant could land below an album that merely has the word in
/// it, and the same query twice could give two different lists. The
/// ordering itself is ``CandidateRankingTests``' subject; these tests are
/// about the view-model actually using it.
@MainActor
struct ComposerSearchRankingTests {
    @Test
    func anAllSearchLeadsWithTheTitleThatMatches() async {
        let service = FakeComposerService()
        // The exact match is in the catalog that answers last.
        service.resultsByKind = [
            .movie: [candidate("Dune", kind: .movie, id: "1")],
            .album: [candidate("Dune Soundtrack", kind: .album, id: "2")],
        ]
        service.delaysByKind = [.movie: .milliseconds(120)]

        let viewModel = ComposerViewModel(service: service)
        viewModel.search("dune", kinds: [.movie, .album])

        let results = await settledResults(of: viewModel, onceAllOf: service, haveAnswered: 2)
        #expect(results.map(\.title) == ["Dune", "Dune Soundtrack"])
    }

    @Test
    func theSameSearchGivesTheSameOrderTwice() async {
        let service = FakeComposerService()
        service.resultsByKind = [
            .movie: [candidate("Blade Runner", kind: .movie, id: "1")],
            .book: [candidate("Blade Runner", kind: .book, id: "2")],
            .album: [candidate("Blade Runner", kind: .album, id: "3")],
        ]

        let viewModel = ComposerViewModel(service: service)

        // Equal titles, so only the order the kinds were asked in can
        // break the tie — the thing that used to be a race.
        service.delaysByKind = [.movie: .milliseconds(60)]
        viewModel.search("blade runner", kinds: [.movie, .book, .album])
        let first = await settledResults(of: viewModel, onceAllOf: service, haveAnswered: 3)

        service.delaysByKind = [.album: .milliseconds(60)]
        viewModel.search("blade runner", kinds: [.movie, .book, .album])
        // Six, not three: the fake counts every catalog it has answered
        // for, across both searches.
        let second = await settledResults(of: viewModel, onceAllOf: service, haveAnswered: 6)

        #expect(first.map(\.id) == second.map(\.id))
        #expect(first.map(\.kind) == [.movie, .book, .album])
    }

    @Test
    func aSingleKindSearchIsRankedToo() async {
        let service = FakeComposerService()
        // TMDB's own order puts the sequel first; the title you typed wins.
        service.searchResult = .success([
            candidate("Dune: Part Two", kind: .movie, id: "1"),
            candidate("Dune", kind: .movie, id: "2"),
        ])

        let viewModel = ComposerViewModel(service: service)
        viewModel.search("dune", kinds: [.movie])

        let results = await settledResults(of: viewModel, onceAllOf: service, haveAnswered: 1)
        #expect(results.map(\.title) == ["Dune", "Dune: Part Two"])
    }

    @Test
    func aCatalogThatFailsDoesNotTakeTheOthersDown() async {
        let service = FakeComposerService()
        service.resultsByKind = [.book: [candidate("Dune", kind: .book, id: "1")]]
        // Every unlisted kind falls through to this.
        service.searchResult = .failure(AppError.network)

        let viewModel = ComposerViewModel(service: service)
        viewModel.search("dune", kinds: [.movie, .book])

        let results = await settledResults(of: viewModel, onceAllOf: service, haveAnswered: 2)
        #expect(results.map(\.title) == ["Dune"])
    }

    // MARK: - When the results appear

    @Test
    func resultsAppearAsEachCatalogAnswersRatherThanWhenTheLastOneDoes() async {
        let service = FakeComposerService()
        service.resultsByKind = [
            .movie: [candidate("Dune", kind: .movie, id: "1")],
            .book: [candidate("Dune", kind: .book, id: "2")],
        ]
        // Open Library spending its whole deadline, in miniature. On the
        // live site this was eleven seconds, and sixty rows from three
        // other catalogs waited behind it. Generous, because the window
        // being asserted on has to survive a loaded CI runner.
        service.delaysByKind = [.book: .milliseconds(900)]

        let viewModel = ComposerViewModel(service: service)
        viewModel.search("dune", kinds: [.movie, .book])

        // The film is on screen while the book catalog is still talking:
        // somewhere between the 300 ms debounce and the book's 900 ms.
        var sawPartial = false
        for _ in 0..<50 {
            try? await Task.sleep(for: .milliseconds(50))
            if case let .results(results) = viewModel.searchState, results.map(\.externalID) == ["1"] {
                sawPartial = true
                break
            }
        }
        #expect(sawPartial)

        #expect(await settledResults(of: viewModel, onceAllOf: service, haveAnswered: 2).map(\.externalID) == [
            "1",
            "2",
        ])
    }

    @Test
    func aSlowCatalogDoesNotBrieflyReadAsNothingFound() async {
        let service = FakeComposerService()
        // Nothing from the fast catalog, everything from the slow one.
        service.resultsByKind = [
            .movie: [],
            .book: [candidate("Dune", kind: .book, id: "1")],
        ]
        service.delaysByKind = [.book: .milliseconds(900)]

        let viewModel = ComposerViewModel(service: service)
        viewModel.search("dune", kinds: [.movie, .book])

        // Publishing every answer would put an empty-results state on
        // screen the moment TMDB came back with nothing, which says "we
        // found nothing" before that is known. It must stay `.searching`.
        // Read after the 300 ms debounce and well before the book's
        // 900 ms, with room either side for a slow runner.
        try? await Task.sleep(for: .milliseconds(500))
        #expect(viewModel.searchState == .searching)

        #expect(await settledResults(of: viewModel, onceAllOf: service, haveAnswered: 2).map(\.externalID) == ["1"])
    }

    @Test
    func anAllSearchThatFindsNothingStillEndsInAnEmptyResult() async {
        let service = FakeComposerService()
        service.resultsByKind = [.movie: [], .book: []]

        let viewModel = ComposerViewModel(service: service)
        viewModel.search("qwertyuiop", kinds: [.movie, .book])

        // The one publish that is allowed to be empty is the last one.
        #expect(await settledResults(of: viewModel, onceAllOf: service, haveAnswered: 2).isEmpty)
    }

    // MARK: - Helpers

    /// The list as it stands once every catalog has answered.
    ///
    /// Waits on the fake's own completion count rather than on the results
    /// going quiet. Each catalog's answer is published as it arrives, so a
    /// list that has stopped changing is indistinguishable from a list that
    /// is still waiting on a slow catalog — which is precisely the case
    /// these tests set up. Returns empty, and fails the test, if the search
    /// never finishes.
    private func settledResults(
        of viewModel: ComposerViewModel,
        onceAllOf service: FakeComposerService,
        haveAnswered expected: Int
    ) async -> [MediaCandidate] {
        for _ in 0..<80 {
            try? await Task.sleep(for: .milliseconds(50))
            guard service.completedSearches >= expected else { continue }
            // The publish that follows the last answer runs on this actor,
            // so by the next tick it has already happened.
            if case let .results(results) = viewModel.searchState {
                return results
            }
        }
        Issue.record("search never settled")
        return []
    }

    private func candidate(_ title: String, kind: MediaKind, id: String) -> MediaCandidate {
        MediaCandidate(
            title: title,
            primaryCreator: nil,
            year: nil,
            coverURL: nil,
            overview: nil,
            externalID: id,
            externalSource: kind == .book ? .openlibrary : (kind == .album ? .musicbrainz : .tmdb),
            kind: kind
        )
    }
}
