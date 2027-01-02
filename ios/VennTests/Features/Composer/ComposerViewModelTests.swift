import Foundation
import Testing
@testable import Venn

/// Tests for ComposerViewModel state machine. All network calls go through
/// FakeComposerService — no real HTTP or Supabase in these tests.
@MainActor
struct ComposerViewModelTests {
    // MARK: - Search state

    @Test
    func searchEmptyQueryResetsToIdle() {
        let viewModel = ComposerViewModel(service: FakeComposerService())
        viewModel.search("", kinds: [.movie])
        #expect(viewModel.searchState == .idle)
    }

    @Test
    func searchWhitespaceOnlyQueryResetsToIdle() {
        let viewModel = ComposerViewModel(service: FakeComposerService())
        viewModel.search("   ", kinds: [.movie])
        #expect(viewModel.searchState == .idle)
    }

    @Test
    func searchNonEmptyQueryFlipsToSearching() {
        let viewModel = ComposerViewModel(service: FakeComposerService())
        viewModel.search("Fight Club", kinds: [.movie])
        #expect(viewModel.searchState == .searching)
    }

    @Test
    func clearSearchResetsToIdle() {
        let viewModel = ComposerViewModel(service: FakeComposerService())
        viewModel.search("anything", kinds: [.book])
        viewModel.clearSearch()
        #expect(viewModel.searchState == .idle)
    }

    // MARK: - Pick

    @Test
    func pickSetsCandidateAndResetsActionFields() {
        let viewModel = ComposerViewModel(service: FakeComposerService())
        viewModel.ratingChoice = .dontMiss
        viewModel.caption = "great film"

        let candidate = makeCandidate()
        viewModel.pick(candidate)

        #expect(viewModel.selectedCandidate == candidate)
        #expect(viewModel.ratingChoice == nil)
        #expect(viewModel.caption.isEmpty)
        #expect(viewModel.submitState == .ready)
    }

    @Test
    func clearPickRemovesCandidate() {
        let viewModel = ComposerViewModel(service: FakeComposerService())
        viewModel.pick(makeCandidate())
        viewModel.clearPick()
        #expect(viewModel.selectedCandidate == nil)
    }

    // MARK: - canSubmit

    @Test
    func canSubmitFalseWithNoPick() {
        let viewModel = ComposerViewModel(service: FakeComposerService())
        #expect(viewModel.canSubmit == false)
    }

    @Test
    func canSubmitTrueAfterPick() {
        let viewModel = ComposerViewModel(service: FakeComposerService())
        viewModel.pick(makeCandidate())
        #expect(viewModel.canSubmit == true)
    }

    @Test
    func canSubmitTrueWithNoRecommendation() {
        // Skip (nil ratingChoice) is valid — posts as .logged
        let viewModel = ComposerViewModel(service: FakeComposerService())
        viewModel.pick(makeCandidate())
        viewModel.ratingChoice = nil
        #expect(viewModel.canSubmit == true)
    }

    @Test
    func canSubmitTrueWithARecommendation() {
        let viewModel = ComposerViewModel(service: FakeComposerService())
        viewModel.pick(makeCandidate())
        viewModel.ratingChoice = .dontMiss
        #expect(viewModel.canSubmit == true)
    }

    // MARK: - Submit happy path

    @Test
    func submitSuccessFlipsToSubmitted() async {
        let service = FakeComposerService()
        service.logResult = .success(makePost())
        let viewModel = ComposerViewModel(service: service)
        viewModel.pick(makeCandidate())

        await viewModel.submit(authorID: UUID())

        #expect(viewModel.submitState == .submitted)
    }

    @Test
    func submitPassesCaptionThroughSanitize() async {
        let service = FakeComposerService()
        service.logResult = .success(makePost())
        let viewModel = ComposerViewModel(service: service)
        viewModel.pick(makeCandidate())
        viewModel.caption = "  great film  "

        await viewModel.submit(authorID: UUID())

        // Sanitize.caption trims whitespace
        #expect(service.lastCaption == "great film")
    }

    @Test
    func submitWithEmptyCaptionPassesNilToService() async {
        let service = FakeComposerService()
        service.logResult = .success(makePost())
        let viewModel = ComposerViewModel(service: service)
        viewModel.pick(makeCandidate())
        viewModel.caption = ""

        await viewModel.submit(authorID: UUID())

        #expect(service.lastCaption == nil)
    }

    @Test
    func submitDoesNothingWithNoCandidate() async {
        let service = FakeComposerService()
        let viewModel = ComposerViewModel(service: service)

        await viewModel.submit(authorID: UUID())

        #expect(service.logCallCount == 0)
        #expect(viewModel.submitState == .ready)
    }

    // MARK: - Recommendation → PostAction mapping

    @Test
    func submitLoveMapsToRatedFive() async {
        let service = FakeComposerService()
        service.logResult = .success(makePost())
        let viewModel = ComposerViewModel(service: service)
        viewModel.pick(makeCandidate())
        viewModel.ratingChoice = .dontMiss

        await viewModel.submit(authorID: UUID())

        #expect(service.lastAction == .rated)
        #expect(service.lastRating == 5.0)
    }

    @Test
    func submitDislikeMapsToRatedOne() async {
        let service = FakeComposerService()
        service.logResult = .success(makePost())
        let viewModel = ComposerViewModel(service: service)
        viewModel.pick(makeCandidate())
        viewModel.ratingChoice = .dontBother

        await viewModel.submit(authorID: UUID())

        #expect(service.lastAction == .rated)
        #expect(service.lastRating == 1.0)
    }

    @Test
    func submitNoRecommendationMapsToLogged() async {
        let service = FakeComposerService()
        service.logResult = .success(makePost())
        let viewModel = ComposerViewModel(service: service)
        viewModel.pick(makeCandidate())
        viewModel.ratingChoice = nil

        await viewModel.submit(authorID: UUID())

        #expect(service.lastAction == .logged)
        #expect(service.lastRating == .some(nil))
    }

    // MARK: - Submit error paths

    @Test
    func submitNetworkErrorFlipsToOffline() async {
        let viewModel = makeViewModelForSubmit(failingWith: AppError.network)
        await viewModel.submit(authorID: UUID())
        #expect(viewModel.submitState == .error(.offline))
    }

    @Test
    func submitRateLimitedFlipsToRateLimited() async {
        let viewModel = makeViewModelForSubmit(failingWith: AppError.rateLimited)
        await viewModel.submit(authorID: UUID())
        #expect(viewModel.submitState == .error(.rateLimited))
    }

    @Test
    func submitUnknownErrorFlipsToUnknown() async {
        struct Boom: Error {}
        let viewModel = makeViewModelForSubmit(failingWith: Boom())
        await viewModel.submit(authorID: UUID())
        #expect(viewModel.submitState == .error(.unknown))
    }

    // MARK: - Helpers

    private func makeViewModelForSubmit(failingWith error: some Error) -> ComposerViewModel {
        let service = FakeComposerService()
        service.logResult = .failure(error)
        let viewModel = ComposerViewModel(service: service)
        viewModel.pick(makeCandidate())
        return viewModel
    }

    private func makeCandidate() -> MediaCandidate {
        MediaCandidate(
            title: "Past Lives",
            primaryCreator: nil,
            year: 2023,
            coverURL: nil,
            overview: nil,
            externalID: "976573",
            externalSource: .tmdb,
            kind: .movie
        )
    }

    private func makePost() -> Post {
        Post(
            id: UUID(),
            authorID: UUID(),
            mediaID: UUID(),
            action: .logged,
            rating: nil,
            caption: nil,
            createdAt: Date()
        )
    }
}

// MARK: - Fake

final class FakeComposerService: ComposerServicing, @unchecked Sendable {
    var searchResult: Result<[MediaCandidate], Error> = .success([])
    var logResult: Result<Post, Error> = .failure(NotConfigured())
    var upsertResult: Result<UUID, Error> = .success(UUID())
    /// What the shelf says when something is put on it. Default is room.
    var favoritePlacement = FavoritePlacement(added: true, full: false)
    /// Whether this title has been logged before. Default is no.
    var existingLogResult: Result<ExistingLog?, Error> = .success(nil)

    private(set) var logCallCount = 0
    private(set) var searchCallCount = 0
    private(set) var upsertCallCount = 0
    private(set) var savedCandidates: [MediaCandidate] = []
    private(set) var lastCandidate: MediaCandidate?
    private(set) var lastAction: PostAction?
    private(set) var lastRating: Double??
    private(set) var lastCaption: String?
    /// Every call to ``addToFavorites``, so a test can assert that the
    /// composer wrote the star — and that it did not when nobody asked.
    private(set) var favoriteCalls: [(mediaID: UUID, action: PostAction)] = []

    /// Per-kind results, for an "All" search. A kind that is not listed
    /// falls back to ``searchResult``.
    var resultsByKind: [MediaKind: [MediaCandidate]] = [:]
    /// How long a kind's catalog takes to answer, so a test can make the
    /// slow one the catalog whose results must still come first.
    var delaysByKind: [MediaKind: Duration] = [:]
    /// Catalogs that have finished answering, counted *after* the delay.
    ///
    /// Results are published as each catalog answers, so "the list stopped
    /// changing" does not mean the search is over — it is exactly what
    /// waiting on a slow catalog looks like. A test that wants the final
    /// list waits on this instead of on a quiet period.
    private(set) var completedSearches = 0

    func search(query _: String, kind: MediaKind, page _: Int) async throws -> [MediaCandidate] {
        searchCallCount += 1
        if let delay = delaysByKind[kind] {
            try? await Task.sleep(for: delay)
        }
        completedSearches += 1
        if let results = resultsByKind[kind] {
            return results
        }
        return try searchResult.get()
    }

    func upsertMedia(candidate _: MediaCandidate) async throws -> UUID {
        upsertCallCount += 1
        return try upsertResult.get()
    }

    func save(candidate: MediaCandidate, authorID _: UUID) async throws -> UUID {
        savedCandidates.append(candidate)
        return try upsertResult.get()
    }

    func log(
        candidate: MediaCandidate,
        authorID _: UUID,
        action: PostAction,
        rating: Double?,
        caption: String?
    ) async throws -> Post {
        logCallCount += 1
        lastCandidate = candidate
        lastAction = action
        lastRating = rating
        lastCaption = caption
        return try logResult.get()
    }

    func addToFavorites(
        authorID _: UUID,
        mediaID: UUID,
        action: PostAction
    ) async throws -> FavoritePlacement {
        favoriteCalls.append((mediaID: mediaID, action: action))
        return favoritePlacement
    }

    func existingLog(authorID _: UUID, candidate _: MediaCandidate) async throws -> ExistingLog? {
        try existingLogResult.get()
    }

    private struct NotConfigured: Error {}
}
