import Foundation
import Observation

/// Drives `LibraryListView` for a single `(userID, kind, shelf)` combination.
/// Load is triggered by the view's `.task` modifier; optimistic removal
/// reverts on failure.
@MainActor
@Observable
final class LibraryViewModel {
    typealias State = LoadState<[LibraryItem]>

    private(set) var state: State = .loading

    let userID: UUID
    let kind: MediaKind?
    let shelf: ProfileShelf
    private let service: any ProfileServicing

    init(userID: UUID, kind: MediaKind?, shelf: ProfileShelf, service: any ProfileServicing) {
        self.userID = userID
        self.kind = kind
        self.shelf = shelf
        self.service = service
    }

    func load() async {
        state = .loading
        do {
            state = try await .loaded(items())
        } catch let error as AppError {
            state = .error(LoadErrorReason(error))
        } catch {
            state = .error(.unknown)
        }
    }

    /// The shelf's contents.
    ///
    /// `.favorites` is deliberately not here. It is capped at twelve and
    /// rendered in full on the profile, so it has no "see all" page to drill
    /// into and no kind filter to apply — nothing builds a
    /// ``LibraryDestination`` for it, and ``ProfileViewModel`` loads it
    /// through ``FavoritesServicing`` instead. Asserted rather than quietly
    /// empty, so that if something ever does route here it says so.
    private func items() async throws -> [LibraryItem] {
        switch shelf {
        case .watchlist:
            return try await service.watchlist(for: userID, kind: kind)
        case .collection:
            return try await service.collection(for: userID, kind: kind)
        case .inProgress:
            return try await service.inProgress(for: userID, kind: kind)
        case .favorites:
            assertionFailure("Favorites has no drill-down; ProfileViewModel loads it")
            return []
        }
    }

    func remove(item: LibraryItem) async {
        guard case var .loaded(items) = state else { return }
        items.removeAll { $0.id == item.id }
        state = .loaded(items)
        do {
            try await service.removeFromLibrary(postID: item.post.id)
        } catch {
            await load()
        }
    }
}
