import Foundation
import Testing
@testable import Venn

/// Tests for the Favorites half of the composer — the question the top tier
/// earns, the control that is always there, and the second write after the
/// log lands.
///
/// Favorites is a separate claim from a rating: the top tier says "I would
/// not miss this" and Favorites says "this is me", and the whole point of
/// capping the shelf at twelve is that those are not the same. So these
/// assert the two stay separable in both directions.
@MainActor
struct ComposerFavoritesTests {
    // MARK: - The question

    @Test
    func onlyTheTopTierAsksTheQuestion() {
        let viewModel = ComposerViewModel(service: FakeComposerService())
        viewModel.pick(makeCandidate())

        for tier in Recommendation.allCases {
            viewModel.ratingChoice = tier
            #expect(viewModel.showsFavoritesPrompt == (tier == .dontMiss))
        }
    }

    @Test
    func anUnratedLogIsNeverAsked() {
        let viewModel = ComposerViewModel(service: FakeComposerService())
        viewModel.pick(makeCandidate())
        viewModel.ratingChoice = nil

        #expect(viewModel.showsFavoritesPrompt == false)
    }

    @Test
    func acceptingTheQuestionTakesItAway() {
        let viewModel = ComposerViewModel(service: FakeComposerService())
        viewModel.pick(makeCandidate())
        viewModel.ratingChoice = .dontMiss

        viewModel.starred = true

        #expect(viewModel.showsFavoritesPrompt == false)
    }

    @Test
    func decliningHidesTheQuestionButNotTheControl() {
        let viewModel = ComposerViewModel(service: FakeComposerService())
        viewModel.pick(makeCandidate())
        viewModel.ratingChoice = .dontMiss

        viewModel.favoritesPromptDismissed = true

        // The question is gone and nothing was written: "not this one" is an
        // answer about this composition, not a vote against the shelf.
        #expect(viewModel.showsFavoritesPrompt == false)
        #expect(viewModel.starred == false)
    }

    @Test
    func pickingSomethingElseAsksAgain() {
        let viewModel = ComposerViewModel(service: FakeComposerService())
        viewModel.pick(makeCandidate())
        viewModel.ratingChoice = .dontMiss
        viewModel.starred = true

        viewModel.pick(makeCandidate(title: "Aftersun"))
        viewModel.ratingChoice = .dontMiss

        // A star carried over from the last thing would quietly favourite
        // something nobody said that about.
        #expect(viewModel.starred == false)
        #expect(viewModel.showsFavoritesPrompt == true)
    }

    // MARK: - The write

    @Test
    func starringWritesAfterTheLog() async {
        let service = FakeComposerService()
        let post = makePost(action: .rated)
        service.logResult = .success(post)
        let viewModel = ComposerViewModel(service: service)
        viewModel.pick(makeCandidate())
        viewModel.ratingChoice = .dontMiss
        viewModel.starred = true

        await viewModel.submit(authorID: UUID())

        #expect(service.favoriteCalls.count == 1)
        #expect(service.favoriteCalls.first?.mediaID == post.mediaID)
        // The action that was just written, so the shelf knows the row
        // already carries a considered rating and leaves it alone.
        #expect(service.favoriteCalls.first?.action == .rated)
        #expect(viewModel.submitState == .submitted)
    }

    @Test
    func notStarringWritesNothing() async {
        let service = FakeComposerService()
        service.logResult = .success(makePost(action: .rated))
        let viewModel = ComposerViewModel(service: service)
        viewModel.pick(makeCandidate())
        viewModel.ratingChoice = .dontMiss

        await viewModel.submit(authorID: UUID())

        #expect(service.favoriteCalls.isEmpty)
    }

    @Test
    func aFullShelfSaysSoWithoutLosingTheLog() async {
        let service = FakeComposerService()
        service.logResult = .success(makePost(action: .rated))
        service.favoritePlacement = FavoritePlacement(added: false, full: true)
        let viewModel = ComposerViewModel(service: service)
        viewModel.pick(makeCandidate())
        viewModel.ratingChoice = .dontMiss
        viewModel.starred = true

        await viewModel.submit(authorID: UUID())

        // The log landed. Failing the submit over a full shelf would throw
        // away the rating and the note with it.
        #expect(viewModel.submitState == .submitted)
        #expect(viewModel.favoritesFullMessage != nil)
        #expect(viewModel.favoritesFullMessage?.contains(FavoritesShelf.name.lowercased()) == true)
    }

    @Test
    func roomOnTheShelfSaysNothing() async {
        let service = FakeComposerService()
        service.logResult = .success(makePost(action: .rated))
        let viewModel = ComposerViewModel(service: service)
        viewModel.pick(makeCandidate())
        viewModel.ratingChoice = .dontMiss
        viewModel.starred = true

        await viewModel.submit(authorID: UUID())

        #expect(viewModel.favoritesFullMessage == nil)
    }

    @Test
    func anythingCanBeAFavouriteWhateverItWasRated() async {
        let service = FakeComposerService()
        service.logResult = .success(makePost(action: .rated))
        let viewModel = ComposerViewModel(service: service)
        viewModel.pick(makeCandidate())
        // Never asked at this tier, but the control below the question is
        // always there — something you merely called Worth It can still be
        // one of the twelve.
        viewModel.ratingChoice = .worthIt
        viewModel.starred = true

        await viewModel.submit(authorID: UUID())

        #expect(service.favoriteCalls.count == 1)
    }

    // MARK: - Fixtures

    private func makeCandidate(title: String = "Past Lives") -> MediaCandidate {
        MediaCandidate(
            title: title,
            primaryCreator: nil,
            year: 2023,
            coverURL: nil,
            overview: nil,
            externalID: "976573",
            externalSource: .tmdb,
            kind: .movie
        )
    }

    private func makePost(action: PostAction) -> Post {
        Post(
            id: UUID(),
            authorID: UUID(),
            mediaID: UUID(),
            action: action,
            rating: action == .rated ? 5 : nil,
            caption: nil,
            createdAt: Date()
        )
    }
}
