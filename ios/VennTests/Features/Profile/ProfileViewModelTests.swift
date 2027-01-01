import Foundation
import Testing
@testable import Venn

@MainActor
struct ProfileViewModelTests {
    @Test
    func initialStateIsLoading() {
        let viewModel = ProfileViewModel(
            userID: .init(),
            service: FakeProfileService(),
            favoritesService: FakeFavoritesService()
        )
        #expect(viewModel.state == .loading)
    }

    @Test
    func loadSuccessTransitionsToLoaded() async {
        let profile = makeProfile(username: "ada")
        let counts = FollowCounts(followers: 12, following: 7)
        let service = FakeProfileService()
        service.result = .success(profile)
        service.followCountsResult = .success(counts)
        let viewModel = ProfileViewModel(userID: profile.id, service: service, favoritesService: FakeFavoritesService())

        await viewModel.load()

        #expect(viewModel.state == .loaded(
            .init(
                profile: profile,
                followCounts: counts,
                favorites: [],
                inProgress: [],
                collection: [],
                watchlist: []
            )
        ))
        #expect(service.lastRequestedID == profile.id)
        #expect(service.lastFollowCountsID == profile.id)
    }

    @Test
    func loadFailureWithNonAppErrorFallsBackToUnknown() async {
        struct Boom: Error {}
        let viewModel = makeViewModel(failingWith: Boom())

        await viewModel.load()

        #expect(viewModel.state == .error(.unknown))
    }

    @Test
    func loadFailureWithAppErrorNetworkMapsToOffline() async {
        let viewModel = makeViewModel(failingWith: AppError.network)

        await viewModel.load()

        #expect(viewModel.state == .error(.offline))
    }

    @Test
    func loadFailureWithAppErrorServerMapsToUnknown() async {
        let viewModel = makeViewModel(failingWith: AppError.server)

        await viewModel.load()

        #expect(viewModel.state == .error(.unknown))
    }

    @Test
    func followCountsFailureAloneStillFailsTheLoad() async {
        // Profile + counts + shelves fan out via `async let`; any failing
        // collapses the whole load to .error. We don't render partial state.
        let service = FakeProfileService()
        service.result = .success(makeProfile(username: "ada"))
        service.followCountsResult = .failure(AppError.network)
        let viewModel = ProfileViewModel(userID: .init(), service: service, favoritesService: FakeFavoritesService())

        await viewModel.load()

        #expect(viewModel.state == .error(.offline))
    }

    @Test
    func reloadAfterErrorReturnsToLoaded() async {
        struct Boom: Error {}
        let service = FakeProfileService()
        service.result = .failure(Boom())
        let viewModel = ProfileViewModel(userID: .init(), service: service, favoritesService: FakeFavoritesService())
        await viewModel.load()
        #expect(viewModel.state == .error(.unknown))

        service.result = .success(makeProfile(username: "ada"))
        await viewModel.load()

        if case .loaded = viewModel.state {
            // ok
        } else {
            Issue.record("expected .loaded after successful reload, got \(viewModel.state)")
        }
    }

    @Test
    func refreshFollowCountsPatchesLoadedSnapshotInPlace() async {
        let profile = makeProfile(username: "ada")
        let service = FakeProfileService()
        service.result = .success(profile)
        service.followCountsResult = .success(FollowCounts(followers: 1, following: 0))
        let viewModel = ProfileViewModel(userID: profile.id, service: service, favoritesService: FakeFavoritesService())
        await viewModel.load()

        service.followCountsResult = .success(FollowCounts(followers: 2, following: 0))
        await viewModel.refreshFollowCounts()

        #expect(viewModel.state == .loaded(
            .init(
                profile: profile,
                followCounts: FollowCounts(followers: 2, following: 0),
                favorites: [],
                inProgress: [],
                collection: [],
                watchlist: []
            )
        ))
    }

    @Test
    func refreshFollowCountsKeepsStaleCountsOnFailure() async {
        let profile = makeProfile(username: "ada")
        let counts = FollowCounts(followers: 1, following: 0)
        let service = FakeProfileService()
        service.result = .success(profile)
        service.followCountsResult = .success(counts)
        let viewModel = ProfileViewModel(userID: profile.id, service: service, favoritesService: FakeFavoritesService())
        await viewModel.load()

        service.followCountsResult = .failure(AppError.network)
        await viewModel.refreshFollowCounts()

        #expect(viewModel.state == .loaded(
            .init(
                profile: profile,
                followCounts: counts,
                favorites: [],
                inProgress: [],
                collection: [],
                watchlist: []
            )
        ))
    }

    // MARK: - helpers

    private func makeViewModel(failingWith error: any Error) -> ProfileViewModel {
        let service = FakeProfileService()
        service.result = .failure(error)
        service.followCountsResult = .failure(error)
        service.collectionResult = .failure(error)
        service.watchlistResult = .failure(error)
        return ProfileViewModel(userID: .init(), service: service, favoritesService: FakeFavoritesService())
    }

    private func makeProfile(username: String) -> UserProfile {
        UserProfile(
            id: .init(),
            username: username,
            displayName: username.capitalized,
            avatarURL: nil,
            bio: nil,
            createdAt: Date(timeIntervalSince1970: 0)
        )
    }
}

/// One ``ProfileServicing/moveAction(postID:from:to:)`` call. Shared by the
/// fakes in this target: the guard that was sent matters as much as the
/// destination, and a test that only checks the destination would pass
/// against a write that can demote a finished log.
struct ShelfMoveCall: Equatable {
    let postID: UUID
    let from: PostAction
    let to: PostAction
}

final class FakeProfileService: ProfileServicing, @unchecked Sendable {
    struct UpdateCall: Equatable {
        let userID: UUID
        let displayName: String?
        let bio: String?
    }

    var result: Result<UserProfile, Error> = .failure(NotConfigured())
    var updateResult: Result<Void, Error> = .success(())
    var uploadAvatarResult: Result<URL, Error> = .success(URL(filePath: "/dev/null"))
    var followCountsResult: Result<FollowCounts, Error> = .success(.zero)
    var collectionResult: Result<[LibraryItem], Error> = .success([])
    var inProgressResult: Result<[LibraryItem], Error> = .success([])
    /// Every ``moveAction(postID:from:to:)`` call, so a test can assert the
    /// guard that was sent with it.
    private(set) var moves: [ShelfMoveCall] = []
    var moveError: Error?
    var watchlistResult: Result<[LibraryItem], Error> = .success([])
    private(set) var lastRequestedID: UUID?
    private(set) var lastFollowCountsID: UUID?
    private(set) var updateCalls: [UpdateCall] = []
    private(set) var uploadedAvatarData: [Data] = []

    func profile(for userID: UUID) async throws -> UserProfile {
        lastRequestedID = userID
        return try result.get()
    }

    func updateProfile(
        userID: UUID,
        displayName: String?,
        bio: String?
    ) async throws {
        updateCalls.append(.init(userID: userID, displayName: displayName, bio: bio))
        try updateResult.get()
    }

    func uploadAvatar(userID _: UUID, jpegData: Data) async throws -> URL {
        uploadedAvatarData.append(jpegData)
        return try uploadAvatarResult.get()
    }

    func followCounts(for userID: UUID) async throws -> FollowCounts {
        lastFollowCountsID = userID
        return try followCountsResult.get()
    }

    func updatePrivacy(userID _: UUID, isPrivate _: Bool) async throws {}

    func updateLanguage(userID _: UUID, language _: AppLanguage) async throws {}

    func watchlist(for _: UUID, kind _: MediaKind?) async throws -> [LibraryItem] {
        try watchlistResult.get()
    }

    func collection(for _: UUID, kind _: MediaKind?) async throws -> [LibraryItem] {
        try collectionResult.get()
    }

    func inProgress(for _: UUID, kind _: MediaKind?) async throws -> [LibraryItem] {
        try inProgressResult.get()
    }

    func removeFromLibrary(postID _: UUID) async throws {}
    func updateRating(postID _: UUID, action _: PostAction, rating _: Double?) async throws {}

    func moveAction(postID: UUID, from: PostAction, to: PostAction) async throws {
        moves.append(ShelfMoveCall(postID: postID, from: from, to: to))
        if let moveError {
            throw moveError
        }
    }

    func updateCaption(postID _: UUID, caption _: String) async throws {}
    func reorderLibrary(postIDs _: [UUID]) async throws {}

    private struct NotConfigured: Error {}
}

/// Stands in for `FavoritesService`. Hand-rolled like its sibling rather than
/// generated, so a test can make the shelf full or make a write fail without
/// a network.
final class FakeFavoritesService: FavoritesServicing, @unchecked Sendable {
    var items: [LibraryItem] = []
    var standingResult: MediaStanding?
    var placement = FavoritePlacement(added: true, full: false)
    var shouldThrow = false

    private(set) var removed: [(authorID: UUID, mediaID: UUID)] = []
    private(set) var reordered: [[UUID]] = []
    private(set) var added: [(authorID: UUID, mediaID: UUID)] = []

    func favorites(for _: UUID) async throws -> [LibraryItem] {
        if shouldThrow {
            throw AppError.unknown(message: "fake")
        }
        return items
    }

    func standing(userID _: UUID, mediaID _: UUID) async throws -> MediaStanding? {
        if shouldThrow {
            throw AppError.unknown(message: "fake")
        }
        return standingResult
    }

    func add(
        authorID: UUID,
        mediaID: UUID,
        standing _: MediaStanding?
    ) async throws -> FavoritePlacement {
        if shouldThrow {
            throw AppError.unknown(message: "fake")
        }
        added.append((authorID, mediaID))
        return placement
    }

    func remove(authorID: UUID, mediaID: UUID) async throws {
        if shouldThrow {
            throw AppError.unknown(message: "fake")
        }
        removed.append((authorID, mediaID))
    }

    func reorder(postIDs: [UUID]) async throws {
        if shouldThrow {
            throw AppError.unknown(message: "fake")
        }
        reordered.append(postIDs)
    }
}
