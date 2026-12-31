import SwiftUI

/// Sheet wrapper for the log-it composer flow.
///
/// Hosts a NavigationStack that starts at `ComposerCandidateView` and pushes
/// `RatingView` when the user taps "Log it".
///
/// A successful submit lands on a confirmation step rather than dismissing
/// straight away, because that is the one moment we know exactly which
/// catalog row the user cares about — and so the only sensible place to
/// offer "also add to a list" without making them find the thing again.
/// Web does the same thing after logging.
struct ComposerSheetView: View {
    @Bindable var viewModel: ComposerViewModel
    @Environment(\.dismiss)
    private var dismiss
    @Environment(AuthState.self)
    private var authState
    @Environment(SupabaseClientProvider.self)
    private var clientProvider

    private var signedInUserID: UUID? {
        if case let .signedIn(session) = authState.status {
            session.user.id
        } else {
            nil
        }
    }

    var body: some View {
        NavigationStack {
            if viewModel.submitState == .submitted {
                confirmation
            } else if let candidate = viewModel.selectedCandidate {
                ComposerCandidateView(candidate: candidate, viewModel: viewModel)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Cancel") {
                                viewModel.clearPick()
                                dismiss()
                            }
                        }
                    }
            }
        }
    }

    private var confirmation: some View {
        Screen {
            VStack(alignment: .leading, spacing: Theme.Spacing.xl) {
                VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                    Text("Logged")
                        .font(Theme.Font.title2)
                        .foregroundStyle(Theme.Color.textPrimary)
                    if let title = viewModel.selectedCandidate?.title {
                        Text(title)
                            .font(Theme.Font.callout)
                            .foregroundStyle(Theme.Color.textSecondary)
                    }
                    // Shown here rather than as an error, because the log
                    // did land — only the star was refused. Failing the
                    // whole submit over a full shelf would throw away the
                    // rating and the note with it.
                    if let message = viewModel.favoritesFullMessage {
                        Text(message)
                            .font(Theme.Font.footnote)
                            .foregroundStyle(Theme.Color.textSecondary)
                            .padding(.top, Theme.Spacing.xs)
                    }
                }

                // Absent for a hand-typed row, and while the id is still
                // settling — there would be nothing to add.
                if let mediaID = viewModel.loggedMediaID, let ownerID = signedInUserID {
                    AddToListPicker(
                        ownerID: ownerID,
                        mediaID: mediaID,
                        service: ListService(client: clientProvider.client)
                    )
                }

                Spacer()

                PrimaryButton(title: "Done") {
                    viewModel.clearPick()
                    dismiss()
                }
            }
        }
        .navigationBarBackButtonHidden(true)
    }
}

// MARK: - Candidate page

/// Step one of the composer: confirm the thing you picked, then rate it.
/// Distinct from `MediaDetailView`, which is the catalog record for an
/// item already in our database.
private struct ComposerCandidateView: View {
    let candidate: MediaCandidate
    @Bindable var viewModel: ComposerViewModel
    @Environment(AuthState.self)
    private var authState

    @State private var pushRating = false

    var body: some View {
        Screen {
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Spacing.lg) {
                    coverAndHeader
                    if let overview = candidate.overview {
                        overviewSection(overview)
                    }
                    Spacer(minLength: Theme.Spacing.xl)
                    actionButtons
                }
                .padding(Theme.Spacing.lg)
                .padding(.bottom, Theme.Spacing.xxxl)
            }
            .scrollContentBackground(.hidden)
        }
        .navigationTitle(candidate.title)
        .navigationBarTitleDisplayMode(.inline)
        .containerBackground(for: .navigation) {
            Theme.Color.background
        }
        .navigationDestination(isPresented: $pushRating) {
            RatingView(viewModel: viewModel)
        }
    }

    // MARK: - Cover + header

    private var coverAndHeader: some View {
        HStack(alignment: .top, spacing: Theme.Spacing.md) {
            coverImage
            VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                Text(candidate.title)
                    .font(Theme.Font.title2)
                    .foregroundStyle(Theme.Color.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)

                if let creator = candidate.primaryCreator {
                    Text(creator)
                        .font(Theme.Font.callout)
                        .foregroundStyle(Theme.Color.textSecondary)
                }

                HStack(spacing: Theme.Spacing.sm) {
                    if let year = candidate.year {
                        Text(verbatim: "\(year)")
                            .font(Theme.Font.caption)
                            .foregroundStyle(Theme.Color.textSecondary)
                    }
                    kindBadge(candidate.kind)
                }
                .padding(.top, Theme.Spacing.xxs)
            }
        }
    }

    private var coverImage: some View {
        AsyncImage(url: candidate.coverURL) { phase in
            switch phase {
            case let .success(image):
                image
                    .resizable()
                    .scaledToFill()
            default:
                Image(systemName: candidate.kind.systemImage)
                    .font(.largeTitle)
                    .foregroundStyle(Theme.Color.accent)
            }
        }
        .frame(width: 100, height: 150)
        .clipShape(.rect(cornerRadius: Theme.Radius.sm))
        .background(Theme.Color.surfaceStrong, in: .rect(cornerRadius: Theme.Radius.sm))
    }

    private func kindBadge(_ kind: MediaKind) -> some View {
        Text(kind.displayName.capitalized)
            .font(Theme.Font.caption.weight(.semibold))
            .foregroundStyle(Theme.Color.accent)
            .padding(.horizontal, Theme.Spacing.sm)
            .padding(.vertical, Theme.Spacing.xxs)
            .background(Theme.Color.accent.opacity(0.12), in: Capsule())
    }

    // MARK: - Overview

    private func overviewSection(_ text: String) -> some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
            Text("Overview")
                .font(Theme.Font.callout.weight(.semibold))
                .foregroundStyle(Theme.Color.textSecondary)
            Text(text)
                .font(Theme.Font.body)
                .foregroundStyle(Theme.Color.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(Theme.Spacing.md)
        .background(Theme.Color.surface, in: .rect(cornerRadius: Theme.Radius.md))
    }

    // MARK: - Action buttons

    private var actionButtons: some View {
        VStack(spacing: Theme.Spacing.sm) {
            PrimaryButton(title: "Log it") {
                pushRating = true
            }
            SecondaryButton(
                title: LocalizedStringKey(SavedShelf.wantLabel(for: candidate.kind)),
                isEnabled: viewModel.submitState != .submitting
            ) {
                Task { await handleWatchlist() }
            }
        }
    }

    private func handleWatchlist() async {
        guard case let .signedIn(session) = authState.status else { return }
        await viewModel.addToWatchlist(authorID: session.user.id)
    }
}

// MARK: - Rating page

private struct RatingView: View {
    @Bindable var viewModel: ComposerViewModel
    @Environment(AuthState.self)
    private var authState
    @Environment(\.dismiss)
    private var dismiss

    var body: some View {
        Screen {
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Spacing.xl) {
                    ratingSection
                    if viewModel.showsFavoritesPrompt {
                        favoritesPrompt
                    }
                    favoritesToggle
                    captionSection
                    feedToggle
                    Spacer(minLength: Theme.Spacing.xl)
                }
                .padding(Theme.Spacing.lg)
                .padding(.bottom, Theme.Spacing.xxxl)
            }
            .scrollContentBackground(.hidden)
            .overlay(alignment: .bottomTrailing) {
                skipButton
                    .padding(.trailing, Theme.Spacing.lg)
                    .padding(.bottom, Theme.Spacing.xl)
            }
        }
        // "Log it", not a question: the picker below asks the only question
        // this screen has, and a navigation bar asking "How was it?" above a
        // heading asking "Would you recommend it?" is two different questions
        // about one thing. Named after the action that opened it, which is
        // what a pushed screen is usually titled.
        .navigationTitle("Log it")
        .navigationBarTitleDisplayMode(.inline)
        .containerBackground(for: .navigation) {
            Theme.Color.background
        }
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                finishButton
            }
        }
    }

    // MARK: - Rating

    /// "Would you recommend it?", in two taps.
    ///
    /// Was three chips captioned with raw emoji — ❤️ 👍 👎 — which `Icon.tsx`
    /// on web had already written off for good reasons: emoji draw a
    /// different picture on every platform, cannot take a tint, and cannot be
    /// sized against the type beside them. So the two clients were showing
    /// different glyphs for the same three choices. They now share one mark.
    /// No identifier on the picker itself. It is a plain stack, which
    /// SwiftUI does not put in the accessibility tree, so one here resolves
    /// to nothing and reads as a hook that exists — the UI test was written
    /// against it and failed on the assertion rather than the flow. The
    /// tiles carry their own, and those are Buttons.
    private var ratingSection: some View {
        RecommendationPicker(value: $viewModel.ratingChoice)
    }

    // MARK: - Favorites

    /// The question the top tier earns.
    ///
    /// "I would not miss this" and "this is me" are not the same claim —
    /// forty posts already sit at the top tier against twelve slots — so the
    /// top tier asks rather than assumes. A nudge and not a gate: the
    /// control below stays available whatever you answer, and nothing is
    /// written either way until Finish.
    private var favoritesPrompt: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            Text(FavoritesShelf.prompt)
                .font(Theme.Font.callout.weight(.semibold))
                .foregroundStyle(Theme.Color.textPrimary)
            HStack(spacing: Theme.Spacing.md) {
                Button {
                    viewModel.starred = true
                } label: {
                    Label(FavoritesShelf.add, systemImage: "star.fill")
                        .font(Theme.Font.footnote.weight(.semibold))
                }
                .buttonStyle(.borderedProminent)
                .tint(Theme.Color.accent)
                .accessibilityIdentifier("favorites_prompt_accept")

                Button(FavoritesShelf.declinePrompt) {
                    viewModel.favoritesPromptDismissed = true
                }
                .font(Theme.Font.footnote.weight(.semibold))
                .foregroundStyle(Theme.Color.textSecondary)
                .buttonStyle(.plain)
                .accessibilityIdentifier("favorites_prompt_decline")
            }
        }
        .padding(Theme.Spacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.Color.accent.opacity(0.08), in: .rect(cornerRadius: Theme.Radius.md))
    }

    /// Favoriting, in words rather than a bare glyph.
    ///
    /// On web this started life in the rating row, the same pill at the same
    /// size as the rating chips, and people asked what the star meant — it
    /// read as a fourth way to rate. Its own row, and it says what it does.
    private var favoritesToggle: some View {
        Button {
            viewModel.starred.toggle()
        } label: {
            Label(
                viewModel.starred ? FavoritesShelf.inShelf : FavoritesShelf.add,
                systemImage: viewModel.starred ? "star.fill" : "star"
            )
            .font(Theme.Font.footnote.weight(.semibold))
        }
        .buttonStyle(.bordered)
        .tint(viewModel.starred ? Theme.Color.accent : Theme.Color.textSecondary)
        .accessibilityIdentifier("favorites_toggle")
        .accessibilityAddTraits(viewModel.starred ? .isSelected : [])
    }

    // MARK: - Favorites

    /// The question the top tier earns.
    ///
    /// "I would not miss this" and "this is me" are not the same claim —
    /// forty posts already sit at the top tier against twelve slots — so the
    /// top tier asks rather than assumes. A nudge and not a gate: the
    /// control below stays available whatever you answer, and nothing is
    /// written either way until Finish.
    private var favoritesPrompt: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            Text(FavoritesShelf.prompt)
                .font(Theme.Font.callout.weight(.semibold))
                .foregroundStyle(Theme.Color.textPrimary)
            HStack(spacing: Theme.Spacing.md) {
                Button {
                    viewModel.starred = true
                } label: {
                    Label(FavoritesShelf.add, systemImage: "star.fill")
                        .font(Theme.Font.footnote.weight(.semibold))
                }
                .buttonStyle(.borderedProminent)
                .tint(Theme.Color.accent)
                .accessibilityIdentifier("favorites_prompt_accept")

                Button(FavoritesShelf.declinePrompt) {
                    viewModel.favoritesPromptDismissed = true
                }
                .font(Theme.Font.footnote.weight(.semibold))
                .foregroundStyle(Theme.Color.textSecondary)
                .buttonStyle(.plain)
                .accessibilityIdentifier("favorites_prompt_decline")
            }
        }
        .padding(Theme.Spacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.Color.accent.opacity(0.08), in: .rect(cornerRadius: Theme.Radius.md))
    }

    /// Favoriting, in words rather than a bare glyph.
    ///
    /// On web this started life in the rating row, the same pill at the same
    /// size as the rating chips, and people asked what the star meant — it
    /// read as a fourth way to rate. Its own row, and it says what it does.
    private var favoritesToggle: some View {
        Button {
            viewModel.starred.toggle()
        } label: {
            Label(
                viewModel.starred ? FavoritesShelf.inShelf : FavoritesShelf.add,
                systemImage: viewModel.starred ? "star.fill" : "star"
            )
            .font(Theme.Font.footnote.weight(.semibold))
        }
        .buttonStyle(.bordered)
        .tint(viewModel.starred ? Theme.Color.accent : Theme.Color.textSecondary)
        .accessibilityIdentifier("favorites_toggle")
        .accessibilityAddTraits(viewModel.starred ? .isSelected : [])
    }

    // MARK: - Caption

    private var captionSection: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            Text("Comments (optional)")
                .font(Theme.Font.callout.weight(.semibold))
                .foregroundStyle(Theme.Color.textSecondary)

            TextField(
                "Say something about it…",
                text: $viewModel.caption,
                axis: .vertical
            )
            .lineLimit(3...6)
            .padding(Theme.Spacing.md)
            .background(Theme.Color.surfaceStrong, in: .rect(cornerRadius: Theme.Radius.sm))
        }
    }

    // MARK: - Post to feed toggle

    private var feedToggle: some View {
        Toggle(isOn: $viewModel.postToFeed) {
            VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
                Text("Post to feed?")
                    .font(Theme.Font.body.weight(.medium))
                    .foregroundStyle(Theme.Color.textPrimary)
                Text("Share this with your followers")
                    .font(Theme.Font.caption)
                    .foregroundStyle(Theme.Color.textSecondary)
            }
        }
        .tint(Theme.Color.accent)
        .padding(Theme.Spacing.md)
        .background(Theme.Color.surface, in: .rect(cornerRadius: Theme.Radius.md))
    }

    // MARK: - Buttons

    private var skipButton: some View {
        Button {
            viewModel.ratingChoice = nil
            Task { await handleSubmit() }
        } label: {
            Text("Skip")
                .font(Theme.Font.caption)
                .foregroundStyle(Theme.Color.textSecondary)
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder private var finishButton: some View {
        switch viewModel.submitState {
        case .ready, .error:
            Button("Finish") {
                Task { await handleSubmit() }
            }
            .fontWeight(.semibold)
            .disabled(!viewModel.canSubmit)
        case .submitting:
            ProgressView().controlSize(.small)
        case .submitted:
            EmptyView()
        }
    }

    private func handleSubmit() async {
        guard case let .signedIn(session) = authState.status else { return }
        await viewModel.submit(authorID: session.user.id)
    }
}

#Preview {
    let vm = ComposerViewModel(service: PreviewComposerService())
    vm.pick(MediaCandidate(
        title: "Past Lives",
        primaryCreator: "Celine Song",
        year: 2023,
        coverURL: nil,
        overview: "Two childhood sweethearts separated when Nora's family emigrates from South Korea. " +
            "Two decades later, they reunite in New York City for one fateful week.",
        externalID: "976573",
        externalSource: .tmdb,
        kind: .movie
    ))
    return ComposerSheetView(viewModel: vm)
        .environment(AppConfig.preview)
        .environment(SupabaseClientProvider.preview)
        .environment(AuthState(service: AuthService(client: SupabaseClientProvider.preview.client)))
}

/// Preview-only service that never resolves (sheet is for visual inspection).
private final class PreviewComposerService: ComposerServicing, @unchecked Sendable {
    func search(query _: String, kind _: MediaKind, page _: Int) async throws -> [MediaCandidate] {
        []
    }

    func upsertMedia(candidate _: MediaCandidate) async throws -> UUID {
        UUID()
    }

    func save(candidate _: MediaCandidate, authorID _: UUID) async throws -> UUID {
        UUID()
    }

    func log(
        candidate _: MediaCandidate,
        authorID _: UUID,
        action _: PostAction,
        rating _: Double?,
        caption _: String?
    ) async throws -> Post {
        try await Task.sleep(for: .seconds(60))
        throw AppError.unknown(message: "preview")
    }

    func addToFavorites(
        authorID _: UUID,
        mediaID _: UUID,
        action _: PostAction
    ) async throws -> FavoritePlacement {
        FavoritePlacement(added: true, full: false)
    }
}
