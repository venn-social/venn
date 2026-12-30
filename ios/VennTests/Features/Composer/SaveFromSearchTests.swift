import Foundation
import Testing
@testable import Venn

/// Saving a search result without walking through the composer, and the
/// guarantee that doing so cannot overwrite what you already have.
///
/// Mirrors `web/lib/__tests__/saveCandidate.test.ts` and
/// `web/components/__tests__/CandidateList.test.tsx`.
@MainActor
struct SaveFromSearchTests {
    private func candidate(_ id: String = "OL123W", kind: MediaKind = .book) -> MediaCandidate {
        MediaCandidate(
            title: "Piranesi",
            primaryCreator: "Susanna Clarke",
            year: 2020,
            coverURL: nil,
            overview: nil,
            externalID: id,
            externalSource: .openlibrary,
            kind: kind
        )
    }

    @Test
    func savingGoesThroughSaveRatherThanLog() async {
        // `log` upserts and overwrites on conflict, so routing a save
        // through it demoted anything already rated and threw the rating
        // and the note away.
        let service = FakeComposerService()
        let viewModel = ComposerViewModel(service: service)

        await viewModel.save(candidate: candidate(), authorID: UUID())

        #expect(service.savedCandidates.count == 1)
        #expect(service.logCallCount == 0)
    }

    @Test
    func theSelectedCandidateSavesTheSameWay() async {
        // The composer's own save button had the identical bug.
        let service = FakeComposerService()
        let viewModel = ComposerViewModel(service: service)
        viewModel.pick(candidate())

        await viewModel.addToWatchlist(authorID: UUID())

        #expect(service.savedCandidates.count == 1)
        #expect(service.logCallCount == 0)
    }

    @Test
    func aSavedResultIsRememberedSoItsRowCanSaySo() async {
        let service = FakeComposerService()
        let viewModel = ComposerViewModel(service: service)
        let subject = candidate()

        #expect(!viewModel.savedCandidateIDs.contains(subject.id))
        await viewModel.save(candidate: subject, authorID: UUID())
        #expect(viewModel.savedCandidateIDs.contains(subject.id))
    }

    @Test
    func theSaveControlNamesTheVerbThatFitsTheKind() {
        // A reader saving a novel should not be offered "Add to Watchlist".
        #expect(SavedShelf.wantLabel(for: candidate(kind: .book).kind) == "Want to read")
        #expect(SavedShelf.wantLabel(for: candidate(kind: .movie).kind) == "Want to watch")
        #expect(SavedShelf.wantLabel(for: candidate(kind: .album).kind) == "Want to listen")
    }
}
