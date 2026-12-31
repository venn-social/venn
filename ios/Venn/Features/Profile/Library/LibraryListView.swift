import SwiftUI

/// Full-screen list of a user's watchlist or consumption collection for one
/// media kind (or all kinds when `kind == nil`). Pushed onto the Profile
/// `NavigationStack` when the user taps a pill inside `LibraryCategoryCard`.
struct LibraryListView: View {
    @State var viewModel: LibraryViewModel
    /// How the list is cut. Same control, same groupings and same fallback
    /// as the wall on the profile itself — see ``LibraryArrangement``.
    @State private var chosenArrangement: LibraryArrangement = .recent

    var body: some View {
        Screen {
            switch viewModel.state {
            case .loading:
                DeferredLoadingView(caption: "Loading…")
            case let .loaded(items):
                if items.isEmpty {
                    emptyView
                } else {
                    list(of: items)
                }
            case let .error(reason):
                ErrorStateView(reason: reason, unknownTitle: "Couldn't load library") {
                    Task { await viewModel.load() }
                }
            }
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if case let .loaded(items) = viewModel.state {
                    LibraryArrangementMenu(
                        selection: $chosenArrangement,
                        available: LibraryArrangement.available(for: items)
                    )
                }
            }
        }
        .navigationTitle(viewModel.shelf.title)
        .navigationBarTitleDisplayMode(.inline)
        .containerBackground(for: .navigation) {
            Theme.Color.background
        }
        // The Profile stack this is pushed onto already registers a
        // `Media` destination; declaring a second one is ignored.
        .task { await viewModel.load() }
    }

    /// The list, cut into the chosen sections.
    ///
    /// Falls back to the shelf's own order when the chosen arrangement
    /// cannot separate anything here — a heading over a single undivided
    /// list reads as the feature being broken rather than inapplicable.
    private func list(of items: [LibraryItem]) -> some View {
        let arrangements = LibraryArrangement.available(for: items)
        let arrangement = arrangements.contains(chosenArrangement) ? chosenArrangement : .recent

        return ScrollView {
            LazyVStack(spacing: Theme.Spacing.sm, pinnedViews: [.sectionHeaders]) {
                ForEach(arrangement.sections(of: items)) { section in
                    Section {
                        ForEach(section.items) { item in
                            row(for: item)
                        }
                    } header: {
                        sectionHeader(section.title)
                    }
                }
            }
            .padding(.vertical, Theme.Spacing.lg)
            .padding(.bottom, Theme.Spacing.xxxl)
        }
        .scrollContentBackground(.hidden)
    }

    private func row(for item: LibraryItem) -> some View {
        NavigationLink(value: item.media) {
            LibraryItemRow(item: item)
        }
        .buttonStyle(.plain)
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            Button(role: .destructive) {
                Task { await viewModel.remove(item: item) }
            } label: {
                Label("Remove", systemImage: "trash")
            }
        }
    }

    @ViewBuilder
    private func sectionHeader(_ title: String) -> some View {
        if !title.isEmpty {
            Text(verbatim: title.uppercased())
                .font(Theme.Font.caption.weight(.semibold))
                .kerning(0.6)
                .foregroundStyle(Theme.Color.textSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, Theme.Spacing.lg)
                .padding(.vertical, Theme.Spacing.xs)
                .background(.bar)
                .accessibilityAddTraits(.isHeader)
        }
    }

    private var emptyView: some View {
        EmptyStateView(
            systemImage: viewModel.shelf == .watchlist ? "bookmark" : "checkmark.circle",
            title: viewModel.shelf == .watchlist ? "Nothing saved yet" : "Nothing logged yet",
            message: viewModel.shelf == .watchlist
                ? "Search for something in the Explorer tab and tap \"Add to Watchlist\"."
                : "Log what you've watched, read, or listened to using the Explorer tab."
        )
    }
}

// MARK: - Row

private struct LibraryItemRow: View {
    let item: LibraryItem

    var body: some View {
        HStack(spacing: Theme.Spacing.md) {
            MediaCoverThumb(kind: item.media.kind, coverURL: item.media.coverURL)
            details
            Spacer()
            if let choice = ComposerViewModel.RatingChoice(rating: item.post.rating) {
                ratingBadge(choice)
            }
        }
        .padding(Theme.Spacing.md)
        .background(Theme.Color.surface, in: .rect(cornerRadius: Theme.Radius.sm))
        .padding(.horizontal, Theme.Spacing.lg)
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
            Text(item.media.title)
                .font(Theme.Font.body.weight(.medium))
                .foregroundStyle(Theme.Color.textPrimary)
                .lineLimit(1)

            HStack(spacing: 4) {
                if let creator = item.media.primaryCreator {
                    Text(creator)
                        .font(Theme.Font.caption)
                        .foregroundStyle(Theme.Color.textSecondary)
                        .lineLimit(1)
                }
                if let year = item.media.year {
                    if item.media.primaryCreator != nil {
                        Text("·")
                            .font(Theme.Font.caption)
                            .foregroundStyle(Theme.Color.textSecondary)
                    }
                    Text(verbatim: "\(year)")
                        .font(Theme.Font.caption)
                        .foregroundStyle(Theme.Color.textSecondary)
                }
            }

            if let caption = item.post.caption {
                Text(verbatim: "\"\(caption)\"")
                    .font(Theme.Font.caption)
                    .foregroundStyle(Theme.Color.textSecondary)
                    .lineLimit(2)
                    .padding(.top, 2)
            }
        }
    }

    /// The sentiment, in the words it was given as.
    ///
    /// This row had its own third vocabulary — "Love", "Like", "Meh" —
    /// re-derived from the number, so the same rating read as "Meh" here,
    /// "Disliked" on the profile wall and a thumb-down glyph in the feed.
    /// ``SentimentMark`` is the one mapping now; this only puts a capsule
    /// round it.
    private func ratingBadge(_ choice: ComposerViewModel.RatingChoice) -> some View {
        HStack(spacing: Theme.Spacing.xxs) {
            SentimentMark(choice: choice, size: 11)
            Text(verbatim: SentimentMark.label(for: choice))
                .font(Theme.Font.caption.weight(.semibold))
                .foregroundStyle(Theme.Color.textPrimary)
        }
        .padding(.horizontal, Theme.Spacing.sm)
        .padding(.vertical, Theme.Spacing.xs)
        .vennGlass(.regular, in: .capsule)
    }
}
