import Foundation
import Observation

/// Bundle of everything `ProfileView` needs once a profile has loaded — the
/// row, the follow counts, and the shelves.
/// Carried by `ProfileViewModel.State.loaded` so the view renders the full
/// surface from a single state transition.
struct ProfileSnapshot: Equatable {
    let profile: UserProfile
    let followCounts: FollowCounts
    /// The handful that represent you, in the order they were arranged. See
    /// ``FavoritesShelf``.
    let favorites: [LibraryItem]
    /// What is on the go. See ``ProgressShelf``.
    let inProgress: [LibraryItem]
    let collection: [LibraryItem]
    let watchlist: [LibraryItem]

    /// What sits on one shelf.
    ///
    /// Here rather than in each view because both ``ProfileView`` and
    /// ``PublicProfileView`` render the same tabs, and a two-way
    /// `shelf == .collection ? … : …` in each of them silently sent
    /// Favorites to Up Next the moment a third shelf existed.
    func items(on shelf: ProfileShelf) -> [LibraryItem] {
        switch shelf {
        case .favorites: favorites
        case .inProgress: inProgress
        case .collection: collection
        case .watchlist: watchlist
        }
    }

    /// The tabs this profile has earned.
    ///
    /// Favorites and Now only appear once they hold something. Neither is
    /// filled from the profile — Favorites from the composer, Now from the
    /// saved shelf — so an empty tab would be a dead end with nothing to say
    /// and no way out of it, and both sit ahead of Collection, which is the
    /// worst place for one. Matches web, which builds its tab list the same
    /// way.
    var shelves: [ProfileShelf] {
        ProfileShelf.allCases.filter { shelf in
            switch shelf {
            case .favorites: !favorites.isEmpty
            case .inProgress: !inProgress.isEmpty
            default: true
            }
        }
    }

    /// Which tab to open on, given whatever the viewer last chose.
    ///
    /// Favorites when there is one, because it is the answer to "who is
    /// this person" and the whole reason the shelf is capped. A choice
    /// already made wins, unless it was Favorites and the shelf has since
    /// emptied.
    func startingShelf(preferring chosen: ProfileShelf?) -> ProfileShelf {
        if let chosen, shelves.contains(chosen) {
            return chosen
        }
        return favorites.isEmpty ? .collection : .favorites
    }
}

/// Loads and exposes a profile row plus its aggregate metrics.
/// Stateless beyond the `state` enum so `ProfileView` can pattern-
/// match on it directly.
///
/// `userID` is the profile to load — usually the current user, but
/// the same view-model is reused once profile-by-username navigation
/// lands.
@MainActor
@Observable
final class ProfileViewModel {
    typealias State = LoadState<ProfileSnapshot>

    private(set) var state: State = .loading
    let userID: UUID

    private let service: any ProfileServicing
    private let favoritesService: any FavoritesServicing

    init(
        userID: UUID,
        service: any ProfileServicing,
        favoritesService: any FavoritesServicing
    ) {
        self.userID = userID
        self.service = service
        self.favoritesService = favoritesService
    }

    /// Fetches the profile and its metrics in parallel and updates
    /// `state`. Safe to call again on retry — flips state back to
    /// `.loading` first.
    func load() async {
        state = .loading
        do {
            async let profile = service.profile(for: userID)
            async let followCounts = service.followCounts(for: userID)
            async let collection = service.collection(for: userID, kind: nil)
            async let watchlist = service.watchlist(for: userID, kind: nil)
            async let inProgress = service.inProgress(for: userID, kind: nil)
            async let favorites = favoritesService.favorites(for: userID)
            let snapshot = try await ProfileSnapshot(
                profile: profile,
                followCounts: followCounts,
                favorites: favorites,
                inProgress: inProgress,
                collection: collection,
                watchlist: watchlist
            )
            state = .loaded(snapshot)
        } catch let error as AppError {
            state = .error(LoadErrorReason(error))
        } catch {
            state = .error(.unknown)
        }
    }

    /// Re-fetch just the follow counts and patch them into the loaded
    /// snapshot — used after a follow/unfollow so the numbers update
    /// without bouncing the whole screen through `.loading`. No-ops
    /// (keeping the stale counts) when not loaded or when the fetch fails.
    func refreshFollowCounts() async {
        guard case let .loaded(snapshot) = state,
              let counts = try? await service.followCounts(for: userID)
        else { return }
        state = .loaded(ProfileSnapshot(
            profile: snapshot.profile,
            followCounts: counts,
            favorites: snapshot.favorites,
            inProgress: snapshot.inProgress,
            collection: snapshot.collection,
            watchlist: snapshot.watchlist
        ))
    }

    /// Take something out of Favorites and patch it out of the snapshot.
    ///
    /// Optimistic, and reverts by reloading: a star that stays lit after you
    /// pressed it reads as a broken button, and the whole screen bouncing
    /// through `.loading` for one removal reads as a broken screen.
    func removeFavorite(_ item: LibraryItem) async {
        guard case let .loaded(snapshot) = state else { return }
        state = .loaded(ProfileSnapshot(
            profile: snapshot.profile,
            followCounts: snapshot.followCounts,
            favorites: snapshot.favorites.filter { $0.id != item.id },
            inProgress: snapshot.inProgress,
            collection: snapshot.collection,
            watchlist: snapshot.watchlist
        ))
        do {
            try await favoritesService.remove(authorID: userID, mediaID: item.media.id)
        } catch {
            await load()
        }
    }

    /// Rewrite the order of Favorites.
    ///
    /// Sends every id rather than the moved pair, so the server applies one
    /// statement and a failure cannot leave two covers claiming one slot.
    func reorderFavorites(_ items: [LibraryItem]) async {
        guard case let .loaded(snapshot) = state else { return }
        state = .loaded(ProfileSnapshot(
            profile: snapshot.profile,
            followCounts: snapshot.followCounts,
            favorites: items,
            inProgress: snapshot.inProgress,
            collection: snapshot.collection,
            watchlist: snapshot.watchlist
        ))
        do {
            try await favoritesService.reorder(postIDs: items.map(\.post.id))
        } catch {
            await load()
        }
    }
}
