import SwiftUI

/// Profile tab. Loads the signed-in user's profile from Supabase and renders
/// the identity header, follow counts, primary actions, and a Favorites /
/// Collection / Up Next cover gallery. Tapping "See all" opens the full,
/// editable `LibraryListView`. Share is wired in a later pass.
struct ProfileView: View {
    @Environment(AuthState.self)
    private var authState
    @Environment(SupabaseClientProvider.self)
    private var clientProvider

    @State private var viewModel: ProfileViewModel?
    @State private var editViewModel: ProfileEditViewModel?
    /// The tab you picked, if you picked one. Resolved through
    /// ``ProfileSnapshot/startingShelf(preferring:)`` rather than stored
    /// outright, so the profile can open on Favorites when there is one
    /// without an effect writing state back on every load.
    @State private var chosenShelf: ProfileShelf?
    @State private var kindFilter: MediaKind?
    /// How the wall is cut. Read through `arrangement(for:)` rather than
    /// used directly: narrowing to one kind can take the chosen
    /// arrangement away, and falling back beats showing a heading for a cut
    /// that no longer separates anything.
    @State private var chosenArrangement: LibraryArrangement = .recent
    /// The item whose rating is being edited, if any.
    @State private var editingItem: LibraryItem?
    @State private var libraryDestination: LibraryDestination?
    @State private var followListDestination: FollowListDestination?
    @State private var showFollowRequests = false
    /// The Lists screen, opened from the strip under the header. Presented
    /// here rather than through `MainView`'s side menu so the profile owns
    /// the one place lists are now visible from.
    @State private var showLists = false
    /// The list opened from the strip, pushed rather than presented — it is
    /// a place, not a task.
    @State private var openedList: UserList?
    /// Why the last edit did not land. The sheet stays open behind it, so
    /// nothing typed is lost to a failed write.
    @State private var editError: String?

    var body: some View {
        NavigationStack {
            content
                .toolbar(.hidden, for: .navigationBar)
                .containerBackground(for: .navigation) {
                    Theme.Color.background
                }
                .navigationDestination(item: $libraryDestination) { dest in
                    LibraryListView(viewModel: makeLibraryViewModel(for: dest))
                }
                .navigationDestination(item: $followListDestination) { destination in
                    FollowListView(viewModel: FollowListViewModel(
                        userID: destination.userID,
                        kind: destination.kind,
                        service: FollowService(client: clientProvider.client)
                    ))
                }
                .navigationDestination(for: UserProfile.self) { profile in
                    PublicProfileView(profile: profile)
                }
                .navigationDestination(for: Media.self) { media in
                    MediaDetailView(media: media)
                }
                // By item rather than by value: this stack has no path
                // binding, and a list is reached from exactly one control.
                .navigationDestination(item: $openedList) { list in
                    ListDetailView(
                        list: list,
                        viewerID: list.ownerID,
                        service: ListService(client: clientProvider.client)
                    )
                }
                .sheet(item: $editingItem) { item in
                    LogEditSheet(item: item) { action, rating, caption in
                        Task { await saveEdit(item, action: action, rating: rating, caption: caption) }
                    }
                    // Over the sheet, not behind it: the sheet stays open so
                    // nothing typed is lost to a failed write.
                    .alert(
                        "Couldn't save",
                        isPresented: .init(
                            get: { editError != nil },
                            set: {
                                if !$0 {
                                    editError = nil
                                }
                            }
                        )
                    ) {
                        Button("OK", role: .cancel) { editError = nil }
                    } message: {
                        Text(editError ?? "")
                    }
                }
                .sheet(isPresented: $showLists) { ListsView() }
                .navigationDestination(isPresented: $showFollowRequests) {
                    if case let .loaded(snapshot) = viewModel?.state {
                        FollowRequestsView(viewModel: FollowRequestsViewModel(
                            userID: snapshot.profile.id,
                            service: FollowService(client: clientProvider.client)
                        ))
                    }
                }
        }
        .task { await ensureLoaded() }
    }

    @ViewBuilder private var content: some View {
        if let viewModel {
            switch viewModel.state {
            case .loading:
                DeferredLoadingView(caption: "Loading your profile…")
            case let .loaded(snapshot):
                loadedView(snapshot)
            case let .error(reason):
                ErrorStateView(reason: reason, unknownTitle: "Couldn't load your profile") {
                    Task { await viewModel.load() }
                }
            }
        } else {
            DeferredLoadingView()
        }
    }

    private func loadedView(_ snapshot: ProfileSnapshot) -> some View {
        let profile = snapshot.profile
        let shelf = snapshot.startingShelf(preferring: chosenShelf)
        return Screen {
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Spacing.lg) {
                    topBar(isPrivate: profile.isPrivate)
                    ProfileHeaderView(
                        name: profile.displayName ?? profile.username,
                        handle: profile.username,
                        avatarURL: profile.avatarURL,
                        followers: snapshot.followCounts.followers,
                        following: snapshot.followCounts.following,
                        onTapFollowers: {
                            followListDestination = .init(userID: profile.id, kind: .followers)
                        },
                        onTapFollowing: {
                            followListDestination = .init(userID: profile.id, kind: .following)
                        },
                        onTapAvatar: { presentEditSheet() }
                    )
                    actionButtons
                    ProfileListsStrip(
                        ownerID: profile.id,
                        service: ListService(client: clientProvider.client),
                        onOpen: { openedList = $0 },
                        onOpenAll: { showLists = true }
                    )
                    HStack {
                        ShelfTabs(
                            selection: Binding(
                                get: { shelf },
                                set: { chosenShelf = $0 }
                            ),
                            shelves: snapshot.shelves
                        )
                        Spacer(minLength: Theme.Spacing.md)
                        seeAllButton(snapshot, shelf: shelf)
                    }
                    shelfGallery(snapshot, shelf: shelf)
                }
                .padding(.top, Theme.Spacing.sm)
                .padding(.bottom, Theme.Spacing.xxxl)
            }
            .scrollContentBackground(.hidden)
            .tracksGlassSkyParallax()
        }
    }

    /// The requests icon only appears for a private account — a public one
    /// can never have pending requests (`request_follow` auto-accepts).
    private func topBar(isPrivate: Bool) -> some View {
        HStack {
            iconButton("square.and.arrow.up", label: "Share") {}
            Spacer()
            if isPrivate {
                iconButton("person.crop.circle.badge.questionmark", label: "Follow Requests") {
                    showFollowRequests = true
                }
            }
            // Last 12 Months and Settings moved to the side menu, and are
            // only there — one way to each keeps this bar about the profile.
        }
    }

    private func iconButton(
        _ systemImage: String,
        label: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(Theme.Font.title3)
                .foregroundStyle(Theme.Color.textPrimary)
        }
        .accessibilityLabel(label)
    }

    /// Editing moved onto the avatar — a pen on the picture rather than a
    /// permanent button under the bio for something you do rarely.
    private var actionButtons: some View {
        PrimaryButton(title: "Add") {}
    }

    private func shelfGallery(_ snapshot: ProfileSnapshot, shelf: ProfileShelf) -> some View {
        let all = snapshot.items(on: shelf)
        let shown = kindFilter.map { kind in all.filter { $0.media.kind == kind } } ?? all
        let emptyMessage: LocalizedStringKey = if all.isEmpty {
            LocalizedStringKey(shelf.emptyMessage(mine: true))
        } else {
            "Nothing of that type here yet."
        }

        let arrangements = LibraryArrangement.available(for: shown)
        let arrangement = arrangements.contains(chosenArrangement) ? chosenArrangement : .recent

        return VStack(spacing: Theme.Spacing.sm) {
            // One row: what is shown on the left, how it is laid out on the
            // right. The kind filter hides itself when a shelf holds a
            // single kind, so the glyph keeps its own box to stay put.
            HStack(spacing: Theme.Spacing.sm) {
                MediaKindFilter(
                    selection: $kindFilter,
                    available: Set(all.map(\.media.kind))
                )
                Spacer(minLength: 0)
                LibraryArrangementMenu(
                    selection: $chosenArrangement,
                    available: arrangements
                )
                .padding(.trailing, Theme.Spacing.lg)
            }
            ProfileShelfGallery(
                items: shown,
                emptyMessage: emptyMessage,
                arrangement: arrangement,
                // Reordering is only coherent over the whole shelf in its
                // own order — dragging inside a filtered or re-sorted view
                // would write positions that describe nothing on screen.
                canEdit: kindFilter == nil,
                onEdit: { editingItem = $0 },
                onRemove: { item in Task { await remove(item, from: shelf) } },
                move: ShelfMove.forward(from: shelf),
                onMove: { item in
                    guard let step = ShelfMove.forward(from: shelf) else { return }
                    Task { await move(item, step) }
                },
                onReorder: { order in Task { await reorder(order, on: shelf, in: shown) } }
            )
        }
    }

    /// Covers themselves now open the title, so the editable list needs its
    /// own way in. Only shown when the shelf has something on it — and never
    /// for Favorites, which is capped at twelve and therefore already shown
    /// in full, with nothing a "see all" could reveal.
    @ViewBuilder
    private func seeAllButton(_ snapshot: ProfileSnapshot, shelf: ProfileShelf) -> some View {
        if shelf != .favorites, !snapshot.items(on: shelf).isEmpty {
            Button("See all") {
                libraryDestination = LibraryDestination(
                    userID: snapshot.profile.id,
                    kind: nil,
                    shelf: shelf
                )
            }
            .font(Theme.Font.footnote.weight(.semibold))
            .foregroundStyle(Theme.Color.accent)
        }
    }

    private func presentEditSheet() {
        guard let viewModel,
              case let .loaded(snapshot) = viewModel.state
        else {
            return
        }
        let profile = snapshot.profile
        editViewModel = ProfileEditViewModel(
            userID: profile.id,
            displayName: profile.displayName,
            bio: profile.bio,
            avatarURL: profile.avatarURL,
            service: ProfileService(client: clientProvider.client)
        )
    }

    /// Remove takes something off the shelf you are looking at.
    ///
    /// Favorites is a column on a post, not a shelf of its own, so removing
    /// from it clears the star and leaves the log alone — deleting the post
    /// would silently take the title out of your collection too, which is
    /// not what unstarring means.
    private func remove(_ item: LibraryItem, from shelf: ProfileShelf) async {
        if shelf == .favorites {
            await viewModel?.removeFavorite(item)
            return
        }
        let service = ProfileService(client: clientProvider.client)
        try? await service.removeFromLibrary(postID: item.id)
        await viewModel?.load()
    }

    /// Move something one step along the library.
    ///
    /// Reloads rather than patching the snapshot in place: the item leaves
    /// one shelf and joins another, which changes which tabs exist — Now
    /// appears the moment its first item lands, and disappears when the
    /// last one leaves.
    private func move(_ item: LibraryItem, _ step: ShelfMove) async {
        let service = ProfileService(client: clientProvider.client)
        try? await service.moveAction(postID: item.id, from: step.from, to: step.to)
        await viewModel?.load()
    }

    /// Write a new order for the shelf you are looking at.
    ///
    /// Favorites is ordered by its own column through its own RPC. Sending
    /// a Favorites order to `reorderLibrary` would write the shelves'
    /// column instead, which on screen reads as the drag being rejected.
    private func reorder(_ order: [UUID], on shelf: ProfileShelf, in shown: [LibraryItem]) async {
        if shelf == .favorites {
            let byID = Dictionary(uniqueKeysWithValues: shown.map { ($0.id, $0) })
            await viewModel?.reorderFavorites(order.compactMap { byID[$0] })
            return
        }
        let service = ProfileService(client: clientProvider.client)
        try? await service.reorderLibrary(postIDs: order)
        await viewModel?.load()
    }

    /// Persist an edit, then close.
    ///
    /// Two statements, not one: the caption must not travel with action or
    /// rating, or `posts_touch_on_state_change` would fire on a note edit
    /// and move the logged date. Sequential rather than two detached tasks
    /// so a failure in either is reportable, and the sheet stays open when
    /// one happens rather than swallowing it and looking like it worked.
    private func saveEdit(
        _ item: LibraryItem,
        action: PostAction,
        rating: Double?,
        caption: String
    ) async {
        let service = ProfileService(client: clientProvider.client)
        do {
            try await service.updateRating(postID: item.id, action: action, rating: rating)
            try await service.updateCaption(postID: item.id, caption: caption)
        } catch let error as AppError {
            editError = LoadErrorReason(error).sentence
            return
        } catch {
            editError = LoadErrorReason.unknown.sentence
            return
        }
        editingItem = nil
        await viewModel?.load()
    }

    private func makeLibraryViewModel(for dest: LibraryDestination) -> LibraryViewModel {
        LibraryViewModel(
            userID: dest.userID,
            kind: dest.kind,
            shelf: dest.shelf,
            service: ProfileService(client: clientProvider.client)
        )
    }

    private func ensureLoaded() async {
        if viewModel == nil, case let .signedIn(session) = authState.status {
            let viewModel = ProfileViewModel(
                userID: session.user.id,
                service: ProfileService(client: clientProvider.client),
                favoritesService: FavoritesService(client: clientProvider.client)
            )
            self.viewModel = viewModel
            await viewModel.load()
        }
    }
}

/// Value pushed onto the `NavigationStack` when a shelf is tapped — everything
/// `LibraryViewModel` needs to load the full, editable list.
struct LibraryDestination: Hashable {
    let userID: UUID
    let kind: MediaKind?
    let shelf: ProfileShelf
}
