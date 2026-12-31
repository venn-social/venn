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

        let results = await settledResults(of: viewModel)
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
        let first = await settledResults(of: viewModel)

        service.delaysByKind = [.album: .milliseconds(60)]
        viewModel.search("blade runner", kinds: [.movie, .book, .album])
        let second = await settledResults(of: viewModel)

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

        let results = await settledResults(of: viewModel)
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

        let results = await settledResults(of: viewModel)
        #expect(results.map(\.title) == ["Dune"])
    }

    // MARK: - Helpers

    /// Wait out the 300 ms debounce and the fake's delays, then read the
    /// results. Fails the test by returning empty if they never arrive.
    private func settledResults(of viewModel: ComposerViewModel) async -> [MediaCandidate] {
        for _ in 0..<40 {
            if case let .results(results) = viewModel.searchState {
                return results
            }
            try? await Task.sleep(for: .milliseconds(50))
        }
        Issue.record("search never produced results")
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
