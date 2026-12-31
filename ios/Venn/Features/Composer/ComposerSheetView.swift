import SwiftUI

/// Sheet wrapper for the log-it composer flow.
///
/// Hosts a NavigationStack that starts at `ComposerCandidateView` and pushes
/// `ComposerRatingView` when the user taps "Log it".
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
            ComposerRatingView(viewModel: viewModel)
        }
        // Asked here rather than on the rating step, so the answer has
        // landed by the time "Log it" pushes it — the prefill appearing
        // under a cursor already in the note field is the one thing this
        // is meant to prevent.
        .task(id: candidate.id) {
            guard case let .signedIn(session) = authState.status else { return }
            await viewModel.loadExistingLog(authorID: session.user.id)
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
            PrimaryButton(
                title: viewModel.existingLog == nil
                    ? "Log it"
                    : LocalizedStringKey(RelogNotice.submit)
            ) {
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

    func existingLog(authorID _: UUID, candidate _: MediaCandidate) async throws -> ExistingLog? {
        nil
    }
}
