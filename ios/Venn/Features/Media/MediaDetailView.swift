import SwiftUI

/// Everything worth knowing about one title. Reached by tapping a title
/// anywhere — the feed, a profile shelf, Explorer, or a list — and mirrors
/// web's `/media/[id]` in copy and layout (CLAUDE.md rule 17).
///
/// The header renders from our own `media` row, so the screen is useful
/// the instant it opens and stays useful when a provider is unreachable.
/// Only the enriched sections below it wait on the network.
struct MediaDetailView: View {
    let media: Media

    @Environment(AppConfig.self)
    private var config
    @Environment(LanguageStore.self)
    private var languageStore
    @Environment(SupabaseClientProvider.self)
    private var clientProvider
    @Environment(AuthState.self)
    private var authState

    @State private var viewModel: MediaDetailViewModel?
    @State private var socialViewModel: MediaSocialViewModel?
    /// Somebody whose standing was tapped, pushed onto whichever stack is
    /// above this screen — which is this view's own when it was pushed, and
    /// the sheet's when it was presented.
    @State private var openedProfile: FriendStanding?
    @State private var composerViewModel: ComposerViewModel?
    /// The cover report sheet, while it is open. Carries its own view-model
    /// so one dismissal resets the whole pass.
    @State private var coverReport: CoverReportViewModel?

    var body: some View {
        Screen(padding: EdgeInsets()) {
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Spacing.xl) {
                    MediaDetailHeader(
                        media: media,
                        detail: loadedDetail ?? .empty,
                        onLog: logAction,
                        onReportCover: openCoverReport
                    )

                    // Under the header and above the catalog's own copy:
                    // what you and the people you follow made of it is a
                    // more useful answer than a synopsis, and it is ours
                    // rather than a provider's, so it never waits on the
                    // network the way the sections below it do.
                    if let sentence = socialViewModel?.yourSentence {
                        Text(sentence)
                            .font(Theme.Font.footnote)
                            .foregroundStyle(Theme.Color.textSecondary)
                    }

                    if let socialViewModel {
                        MediaFriendsSection(
                            standings: socialViewModel.friends,
                            kind: media.kind
                        ) { openedProfile = $0 }
                    }

                    enrichedSections
                }
                .padding(Theme.Spacing.lg)
                .padding(.bottom, Theme.Spacing.xxl)
            }
            .scrollContentBackground(.hidden)
        }
        .navigationTitle(media.title)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: isComposerPresented) {
            if let composerViewModel {
                ComposerSheetView(viewModel: composerViewModel)
            }
        }
        .sheet(item: $coverReport) { reportViewModel in
            CoverReportSheet(viewModel: reportViewModel) { coverReport = nil }
        }
        .navigationDestination(item: $openedProfile) { standing in
            PublicProfileView(profile: standing.profile)
        }
        .task { await ensureLoaded() }
    }

    @ViewBuilder private var enrichedSections: some View {
        if let viewModel {
            switch viewModel.state {
            case .loading:
                DeferredLoadingView(caption: "Loading the details…")
            case let .loaded(detail):
                loadedSections(detail)
            case let .error(reason):
                // The header is already on screen, so this replaces the
                // extra detail only — never the page.
                ErrorStateView(reason: reason, unknownTitle: "Couldn't load the details") {
                    Task { await viewModel.load() }
                }
            }
        }
    }

    @ViewBuilder
    private func loadedSections(_ detail: MediaDetail) -> some View {
        if let overview = detail.overview, !overview.isEmpty {
            MediaDetailSection(title: "About") {
                Text(overview)
                    .font(Theme.Font.callout)
                    .foregroundStyle(Theme.Color.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }

        MediaWatchLinksView(
            links: detail.watchLinks,
            regionName: detail.watchRegionName,
            kind: media.kind
        )

        MediaCreditsView(creators: detail.creators, cast: detail.credits)

        if !detail.genres.isEmpty {
            MediaDetailSection(title: "Genres") {
                FlowLayout {
                    ForEach(detail.genres, id: \.self) { genre in
                        MediaDetailChip(text: genre)
                    }
                }
            }
        }

        if let sourceURL = detail.sourceURL {
            Link(destination: sourceURL) {
                Text("More on \(sourceLabel) ↗")
                    .font(Theme.Font.footnote.weight(.semibold))
                    .foregroundStyle(Theme.Color.accent)
            }
        }
    }

    /// Nil hides the "Log this" button entirely — for a hand-typed row
    /// there's nothing to hand the composer.
    private var logAction: (() -> Void)? {
        guard viewModel?.logCandidate != nil else { return nil }
        return presentComposer
    }

    /// Nil when nobody is signed in: `report_cover()` refuses an anonymous
    /// call, so offering the control would be offering a dead end.
    private var openCoverReport: (() -> Void)? {
        guard case let .signedIn(session) = authState.status else { return nil }
        return {
            coverReport = CoverReportViewModel(
                mediaID: media.id,
                hasCover: media.coverURL != nil,
                userID: session.user.id,
                service: CoverReportService(client: clientProvider.client)
            )
        }
    }

    private var loadedDetail: MediaDetail? {
        if case let .loaded(detail) = viewModel?.state {
            return detail
        }
        return nil
    }

    private var sourceLabel: String {
        switch media.externalSource {
        case .tmdb: "TMDB"
        case .openlibrary: "OpenLibrary"
        case .musicbrainz: "MusicBrainz"
        case nil: "the source"
        }
    }

    // MARK: - Composer

    private var isComposerPresented: Binding<Bool> {
        Binding(
            get: { composerViewModel?.selectedCandidate != nil },
            set: {
                if !$0 {
                    composerViewModel?.clearPick()
                }
            }
        )
    }

    /// "Log this" skips search entirely: we already know exactly which item
    /// the user means, so the composer opens straight on the rating step.
    private func presentComposer() {
        guard let candidate = viewModel?.logCandidate else { return }

        let composer = composerViewModel ?? ComposerViewModel(
            service: ComposerService(
                tmdb: config.tmdbAPIKey.map { TMDBService(apiKey: $0, language: languageStore.current) },
                client: clientProvider.client
            )
        )
        composerViewModel = composer
        composer.pick(candidate)
    }

    private func ensureLoaded() async {
        // The standings first, and not awaited together with the catalog
        // read: they are two rows of our own and land in milliseconds,
        // while the provider call is a network round trip that can time
        // out. Chaining them would hold "you read this" behind a synopsis.
        await ensureSocialLoaded()

        if viewModel == nil {
            let model = MediaDetailViewModel(
                media: media,
                service: MediaDetailService(tmdbAPIKey: config.tmdbAPIKey)
            )
            viewModel = model
            await model.load()
        }
    }

    /// Signed out there is no "you" and no follow graph, so the whole
    /// section is absent rather than empty.
    private func ensureSocialLoaded() async {
        guard socialViewModel == nil, case let .signedIn(session) = authState.status else {
            return
        }
        let model = MediaSocialViewModel(
            media: media,
            viewerID: session.user.id,
            favorites: FavoritesService(client: clientProvider.client),
            social: MediaSocialService(client: clientProvider.client)
        )
        socialViewModel = model
        await model.load()
    }
}

#Preview {
    NavigationStack {
        MediaDetailView(
            media: Media(
                id: UUID(),
                kind: .movie,
                title: "Past Lives",
                year: 2023,
                primaryCreator: "Celine Song",
                coverURL: nil,
                externalID: "666277",
                externalSource: .tmdb,
                createdAt: .now
            )
        )
    }
    .environment(AppConfig.preview)
    .environment(SupabaseClientProvider.preview)
    .environment(LanguageStore())
}
