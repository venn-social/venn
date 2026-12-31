import Foundation
import Testing
@testable import Venn

/// Tests for logging something you have logged before.
///
/// `log` is an upsert on (author, media), so a second log replaces the
/// first rather than adding a second row. That is the right data model and
/// the wrong experience: arriving at an empty form and saving overwrote a
/// considered rating with nothing, and an empty note field overwrote the
/// note. Mirrors `web/components/__tests__/Composer.test.tsx`.
@MainActor
struct ComposerRelogTests {
    // MARK: - Opening on what is stored

    @Test
    func opensOnTheStoredRatingAndNote() async {
        let service = FakeComposerService()
        service.existingLogResult = .success(priorLog())
        let viewModel = ComposerViewModel(service: service)
        viewModel.pick(makeCandidate())

        await viewModel.loadExistingLog(authorID: UUID())

        #expect(viewModel.ratingChoice == .worthIt)
        #expect(viewModel.caption == "Lovely, quiet film.")
        #expect(viewModel.existingLog != nil)
    }

    @Test
    func saysNothingForATitleThatIsNewToYou() async {
        let service = FakeComposerService()
        let viewModel = ComposerViewModel(service: service)
        viewModel.pick(makeCandidate())

        await viewModel.loadExistingLog(authorID: UUID())

        #expect(viewModel.existingLog == nil)
        #expect(viewModel.ratingChoice == nil)
        #expect(viewModel.caption.isEmpty)
    }

    @Test
    func anUnratedPriorLogPrefillsNoTier() async {
        // Logged but never rated: there is still a note to protect and a
        // date to name, but no tier to light up.
        let service = FakeComposerService()
        service.existingLogResult = .success(priorLog(action: .logged, rating: nil))
        let viewModel = ComposerViewModel(service: service)
        viewModel.pick(makeCandidate())

        await viewModel.loadExistingLog(authorID: UUID())

        #expect(viewModel.existingLog != nil)
        #expect(viewModel.ratingChoice == nil)
        #expect(viewModel.caption == "Lovely, quiet film.")
    }

    @Test
    func aPriorFavouriteShowsItsStarAlreadyOn() async {
        let service = FakeComposerService()
        service.existingLogResult = .success(priorLog(hallPosition: 3))
        let viewModel = ComposerViewModel(service: service)
        viewModel.pick(makeCandidate())

        await viewModel.loadExistingLog(authorID: UUID())

        #expect(viewModel.starred)
    }

    // MARK: - Not trampling the person using it

    @Test
    func neverOverwritesANoteAlreadyBeingTyped() async {
        // The read is a round trip and the note field is focusable the whole
        // time. Landing late and replacing what somebody typed would be the
        // same silent loss this exists to stop.
        let service = FakeComposerService()
        service.existingLogResult = .success(priorLog())
        let viewModel = ComposerViewModel(service: service)
        viewModel.pick(makeCandidate())
        viewModel.caption = "Second time around"
        viewModel.ratingChoice = .dontMiss

        await viewModel.loadExistingLog(authorID: UUID())

        #expect(viewModel.caption == "Second time around")
        #expect(viewModel.ratingChoice == .dontMiss)
        // Still says you have been here before — the notice is about the
        // date, not about the fields.
        #expect(viewModel.existingLog != nil)
    }

    @Test
    func aLookupThatFailsLeavesTheComposerUsable() async {
        // Not knowing about a previous log costs the old rating. Blocking
        // the log would cost the new one too.
        let service = FakeComposerService()
        service.existingLogResult = .failure(AppError.unknown(message: "offline"))
        let viewModel = ComposerViewModel(service: service)
        viewModel.pick(makeCandidate())

        await viewModel.loadExistingLog(authorID: UUID())

        #expect(viewModel.existingLog == nil)
        #expect(viewModel.submitState == .ready)
        #expect(viewModel.canSubmit)
    }

    @Test
    func pickingSomethingElseForgetsThePreviousLog() async {
        let service = FakeComposerService()
        service.existingLogResult = .success(priorLog())
        let viewModel = ComposerViewModel(service: service)
        viewModel.pick(makeCandidate())
        await viewModel.loadExistingLog(authorID: UUID())

        viewModel.pick(makeCandidate(title: "Aftersun", externalID: "2"))

        // A notice carried over would date the wrong film, and the prefilled
        // note would be about the wrong film too.
        #expect(viewModel.existingLog == nil)
        #expect(viewModel.caption.isEmpty)
        #expect(viewModel.ratingChoice == nil)
    }

    // MARK: - Saving

    @Test
    func savingWithoutTouchingAnythingKeepsTheRatingAndTheNote() async {
        let service = FakeComposerService()
        service.existingLogResult = .success(priorLog())
        service.logResult = .success(makePost())
        let viewModel = ComposerViewModel(service: service)
        viewModel.pick(makeCandidate())
        await viewModel.loadExistingLog(authorID: UUID())

        await viewModel.submit(authorID: UUID())

        #expect(service.lastAction == .rated)
        #expect(service.lastRating == 4)
        #expect(service.lastCaption == "Lovely, quiet film.")
    }

    // MARK: - The tier a stored rating lands in

    @Test
    func everyStoredRatingMapsBackToATier() {
        // The picker takes `recommendation` directly, so a rating that maps
        // to nil would open the form blank and overwrite itself on save.
        for tier in Recommendation.allCases {
            let log = priorLog(rating: tier.rating)
            #expect(log.recommendation == tier)
        }
    }

    @Test
    func anUnratedLogMapsToNoTier() {
        #expect(priorLog(action: .logged, rating: nil).recommendation == nil)
    }

    // MARK: - Fixtures

    private func priorLog(
        action: PostAction = .rated,
        rating: Double? = 4,
        hallPosition: Int? = nil
    ) -> ExistingLog {
        ExistingLog(
            postID: UUID(),
            action: action,
            rating: rating,
            caption: "Lovely, quiet film.",
            loggedAt: Date(timeIntervalSince1970: 1_772_534_400),
            hallPosition: hallPosition
        )
    }

    private func makeCandidate(
        title: String = "Past Lives",
        externalID: String = "976573"
    ) -> MediaCandidate {
        MediaCandidate(
            title: title,
            primaryCreator: nil,
            year: 2023,
            coverURL: nil,
            overview: nil,
            externalID: externalID,
            externalSource: .tmdb,
            kind: .movie
        )
    }

    private func makePost() -> Post {
        Post(
            id: UUID(),
            authorID: UUID(),
            mediaID: UUID(),
            action: .rated,
            rating: 4,
            caption: "Lovely, quiet film.",
            createdAt: Date()
        )
    }
}
