import Foundation
import Observation

/// Drives `AddToListPicker`: the user's lists, and which of them this item
/// has been added to during this session.
///
/// Lists load lazily on first open rather than on mount. Most logging
/// sessions never touch a list, and fetching them every time would be a
/// query nobody asked for.
@MainActor
@Observable
final class AddToListPickerViewModel {
    typealias State = LoadState<[UserList]>

    private(set) var state: State = .loading
    /// Lists this item has landed in, so their rows can read "Added".
    private(set) var added: Set<UUID> = []
    /// The list currently being written to, for its row's spinner.
    private(set) var working: UUID?
    /// True while a brand-new list is being made.
    private(set) var creating = false
    /// Set when a write fails; the view renders it inline.
    private(set) var errorMessage: String?

    private let ownerID: UUID
    private let mediaID: UUID
    private let service: any ListServicing

    init(ownerID: UUID, mediaID: UUID, service: any ListServicing) {
        self.ownerID = ownerID
        self.mediaID = mediaID
        self.service = service
    }

    func load() async {
        state = .loading
        do {
            state = try await .loaded(service.lists(ownerID: ownerID))
        } catch let error as AppError {
            state = .error(LoadErrorReason(error))
        } catch {
            state = .error(.unknown)
        }
    }

    func add(to list: UserList) async {
        guard !added.contains(list.id), working == nil else { return }

        working = list.id
        errorMessage = nil
        do {
            // Position is read fresh rather than tracked, so a second device
            // adding to the same list doesn't claim the same slot.
            let items = try await service.items(listID: list.id)
            let position = (items.map(\.position).max() ?? -1) + 1
            try await service.addItem(
                listID: list.id,
                mediaID: mediaID,
                position: position,
                note: nil
            )
            added.insert(list.id)
        } catch {
            errorMessage = "Couldn't add it to that list."
        }
        working = nil
    }

    /// Make a list and put this in it, in one go.
    ///
    /// Without this the empty state was a dead end: someone who had never
    /// made a list was told they had none and left there, which is exactly
    /// the person the control was added for.
    func create(title rawTitle: String) async {
        guard !creating, working == nil else { return }

        let title: String
        switch ListTitle.validate(rawTitle) {
        case let .ok(clean):
            title = clean
        case let .invalid(message):
            errorMessage = message
            return
        }

        creating = true
        errorMessage = nil
        defer { creating = false }

        do {
            let id = try await service.createList(
                ownerID: ownerID,
                title: title,
                description: nil,
                isPublic: true
            )
            try await service.addItem(listID: id, mediaID: mediaID, position: 0, note: nil)
            let made = UserList(
                id: id,
                ownerID: ownerID,
                title: title,
                description: nil,
                isPublic: true,
                createdAt: Date(),
                updatedAt: Date()
            )
            // Prepended rather than refetched: the list is new and empty
            // apart from this, so there is nothing a round trip would say
            // that we do not already know.
            if case let .loaded(lists) = state {
                state = .loaded([made] + lists)
            } else {
                state = .loaded([made])
            }
            added.insert(id)
        } catch {
            errorMessage = "Couldn't make that list."
        }
    }
}
