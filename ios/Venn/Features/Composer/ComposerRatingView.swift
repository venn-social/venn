import SwiftUI

/// Step two of the composer: say whether you would recommend it, whether it
/// is one of your Favorites, and anything you want to add.
///
/// Its own file rather than a third screen stacked inside
/// `ComposerSheetView` — a sheet, a candidate page and a rating page in
/// one file is three screens in one place, which rule 16 exists to stop.
struct ComposerRatingView: View {
    @Bindable var viewModel: ComposerViewModel
    @Environment(AuthState.self)
    private var authState
    @Environment(\.dismiss)
    private var dismiss

    var body: some View {
        Screen {
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Spacing.xl) {
                    if let existing = viewModel.existingLog {
                        relogNotice(existing)
                    }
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

    // MARK: - Logged before

    /// You have been here before.
    ///
    /// Quiet rather than alarming: the form below is already filled in with
    /// what is stored, so this describes what you are looking at rather
    /// than warning you about something about to happen to it. An alert
    /// would ask you to remember what you said, which is the thing you
    /// arrived having forgotten.
    private func relogNotice(_ existing: ExistingLog) -> some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
            Text(RelogNotice.heading(loggedAt: existing.loggedAt))
                .font(Theme.Font.callout.weight(.semibold))
                .foregroundStyle(Theme.Color.textPrimary)
            Text(RelogNotice.explanation)
                .font(Theme.Font.footnote)
                .foregroundStyle(Theme.Color.textSecondary)
        }
        .padding(Theme.Spacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.Color.surface, in: .rect(cornerRadius: Theme.Radius.md))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("relog_notice")
    }

    // MARK: - Rating

    /// "Would you recommend it?", in two taps.
    ///
    /// Was three chips captioned with raw emoji — ❤️ 👍 👎 — which `Icon.tsx`
    /// on web had already written off for good reasons: emoji draw a
    /// different picture on every platform, cannot take a tint, and cannot be
    /// sized against the type beside them. So the two clients were showing
    /// different glyphs for the same three choices. They now share one mark.
    ///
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
            Button(viewModel.existingLog == nil ? "Finish" : RelogNotice.submit) {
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
