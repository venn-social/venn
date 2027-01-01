import Foundation
import Testing
@testable import Venn

/// The post-log "also add to a list" picker.
@MainActor
struct AddToListPickerViewModelTests {
    @Test
    func loadsTheOwnersLists() async {
        let service = FakeListsService(lists: [Self.list(title: "Best of 2026")])
        let viewModel = AddToListPickerViewModel(
            ownerID: Self.ownerID,
            mediaID: Self.mediaID,
            service: service
        )

        await viewModel.load()

        #expect(viewModel.state == .loaded(service.seeded))
        #expect(service.listedOwners == [Self.ownerID])
    }

    @Test
    func mapsALoadFailureToTheSharedErrorReason() async {
        let service = FakeListsService(lists: [])
        service.error = AppError.network
        let viewModel = AddToListPickerViewModel(
            ownerID: Self.ownerID,
            mediaID: Self.mediaID,
            service: service
        )

        await viewModel.load()

        #expect(viewModel.state == .error(.offline))
    }

    @Test
    func appendsAtTheEndOfTheList() async {
        // Position is read fresh rather than tracked, so a second device
        // adding at the same time doesn't claim the same slot.
        let list = Self.list(title: "Best of 2026")
        let service = FakeListsService(lists: [list])
        service.itemPositions = [0, 1, 2]
        let viewModel = AddToListPickerViewModel(
            ownerID: Self.ownerID,
            mediaID: Self.mediaID,
            service: service
        )
        await viewModel.load()

        await viewModel.add(to: list)

        #expect(service.addedPositions == [3])
        #expect(viewModel.added.contains(list.id))
    }

    @Test
    func firstItemInAnEmptyListGoesToPositionZero() async {
        let list = Self.list(title: "Empty")
        let service = FakeListsService(lists: [list])
        let viewModel = AddToListPickerViewModel(
            ownerID: Self.ownerID,
            mediaID: Self.mediaID,
            service: service
        )
        await viewModel.load()

        await viewModel.add(to: list)

        #expect(service.addedPositions == [0])
    }

    @Test
    func addingTwiceToTheSameListIsOneWrite() async {
        // The row disables itself once added; this makes sure the model
        // enforces it too rather than trusting the view.
        let list = Self.list(title: "Best of 2026")
        let service = FakeListsService(lists: [list])
        let viewModel = AddToListPickerViewModel(
            ownerID: Self.ownerID,
            mediaID: Self.mediaID,
            service: service
        )
        await viewModel.load()

        await viewModel.add(to: list)
        await viewModel.add(to: list)

        #expect(service.addedPositions.count == 1)
    }

    @Test
    func aFailedAddSurfacesAMessageAndLeavesTheRowAddable() async {
        let list = Self.list(title: "Best of 2026")
        let service = FakeListsService(lists: [list])
        let viewModel = AddToListPickerViewModel(
            ownerID: Self.ownerID,
            mediaID: Self.mediaID,
            service: service
        )
        await viewModel.load()
        service.error = AppError.network

        await viewModel.add(to: list)

        #expect(viewModel.errorMessage != nil)
        #expect(!viewModel.added.contains(list.id))
        #expect(viewModel.working == nil)
    }

    // MARK: - Quick create

    @Test
    func makingAListAlsoPutsTheItemInIt() async {
        // The whole reason the control exists is the person who has never
        // made a list. A new, empty list is the wrong outcome of a control
        // whose job is to put this somewhere.
        let service = FakeListsService(lists: [])
        let viewModel = AddToListPickerViewModel(
            ownerID: Self.ownerID,
            mediaID: Self.mediaID,
            service: service
        )
        await viewModel.load()

        await viewModel.create(title: "for when life sucks")

        #expect(service.created.map(\.title) == ["for when life sucks"])
        #expect(service.created.map(\.ownerID) == [Self.ownerID])
        #expect(service.addedLists == service.created.map(\.id))
        #expect(service.addedPositions == [0])
    }

    @Test
    func theNewListAppearsWithoutARefetch() async {
        let service = FakeListsService(lists: [])
        let viewModel = AddToListPickerViewModel(
            ownerID: Self.ownerID,
            mediaID: Self.mediaID,
            service: service
        )
        await viewModel.load()

        await viewModel.create(title: "girls night")

        guard case let .loaded(lists) = viewModel.state else {
            Issue.record("expected the panel to be showing lists")
            return
        }
        #expect(lists.map(\.title) == ["girls night"])
        #expect(viewModel.added.contains(lists[0].id))
        // One listing, from the load — the new list is known, not fetched.
        #expect(service.listedOwners.count == 1)
    }

    @Test
    func aNameTheColumnWouldRejectNeverReachesTheServer() async {
        let service = FakeListsService(lists: [])
        let viewModel = AddToListPickerViewModel(
            ownerID: Self.ownerID,
            mediaID: Self.mediaID,
            service: service
        )
        await viewModel.load()

        await viewModel.create(title: "   ")

        #expect(service.created.isEmpty)
        #expect(viewModel.errorMessage == "Give the list a name.")
    }

    @Test
    func aFailedCreateSaysSoAndLeavesNothingBehind() async {
        let service = FakeListsService(lists: [])
        let viewModel = AddToListPickerViewModel(
            ownerID: Self.ownerID,
            mediaID: Self.mediaID,
            service: service
        )
        await viewModel.load()
        service.error = AppError.network

        await viewModel.create(title: "girls night")

        #expect(viewModel.errorMessage == "Couldn't make that list.")
        #expect(viewModel.creating == false)
        if case let .loaded(lists) = viewModel.state {
            #expect(lists.isEmpty)
        }
    }

    // MARK: - Fixtures

    private static let ownerID = UUID(
        uuidString: "11111111-1111-1111-1111-111111111111"
    ) ?? UUID()
    private static let mediaID = UUID(
        uuidString: "22222222-2222-2222-2222-222222222222"
    ) ?? UUID()

    private static func list(title: String) -> UserList {
        UserList(
            id: UUID(),
            ownerID: ownerID,
            title: title,
            description: nil,
            isPublic: true,
            createdAt: Date(timeIntervalSince1970: 1_700_000_000),
            updatedAt: Date(timeIntervalSince1970: 1_700_000_000)
        )
    }
}

/// One list made through ``FakeListsService/createList(ownerID:title:description:isPublic:)``.
struct CreatedList: Equatable {
    let ownerID: UUID
    let title: String
    let id: UUID
}

/// Records what was written so tests can assert positions without a
/// database. Set `error` to fail the next call.
final class FakeListsService: ListServicing, @unchecked Sendable {
    /// Not named `lists`: the protocol requires a `lists(ownerID:)` method,
    /// and a property sharing that base name makes every reference resolve
    /// to the throwing function instead of the array.
    let seeded: [UserList]
    /// Positions the fake reports as already occupied.
    var itemPositions: [Int] = []
    var error: AppError?
    private(set) var listedOwners: [UUID] = []
    private(set) var addedPositions: [Int] = []
    /// Every list made through ``createList``, so a test can assert the
    /// name that was stored rather than the one that was typed.
    private(set) var created: [CreatedList] = []
    private(set) var addedLists: [UUID] = []
    private(set) var removed: [UUID] = []
    private(set) var reordered: [[UUID]] = []

    init(lists: [UserList]) {
        seeded = lists
    }

    func lists(ownerID: UUID) async throws -> [UserList] {
        listedOwners.append(ownerID)
        if let error {
            throw error
        }
        return seeded
    }

    func list(id _: UUID) async throws -> UserList? {
        seeded.first
    }

    func items(listID _: UUID) async throws -> [ListItem] {
        if let error {
            throw error
        }
        return itemPositions.map { position in
            ListItem(
                media: Media(
                    id: UUID(),
                    kind: .movie,
                    title: "Existing \(position)",
                    year: nil,
                    primaryCreator: nil,
                    coverURL: nil,
                    externalID: nil,
                    externalSource: nil,
                    createdAt: Date(timeIntervalSince1970: 1_700_000_000)
                ),
                position: position,
                note: nil
            )
        }
    }

    func createList(
        ownerID: UUID,
        title: String,
        description _: String?,
        isPublic _: Bool
    ) async throws -> UUID {
        if let error {
            throw error
        }
        let id = UUID()
        created.append(CreatedList(ownerID: ownerID, title: title, id: id))
        return id
    }

    func deleteList(id _: UUID) async throws {}

    func addItem(listID: UUID, mediaID _: UUID, position: Int, note _: String?) async throws {
        if let error {
            throw error
        }
        addedLists.append(listID)
        addedPositions.append(position)
    }

    func removeItem(listID _: UUID, mediaID: UUID) async throws {
        removed.append(mediaID)
    }

    func reorder(listID _: UUID, mediaIDs: [UUID]) async throws {
        if let error {
            throw error
        }
        reordered.append(mediaIDs)
    }
}
