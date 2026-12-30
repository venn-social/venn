import SwiftUI

/// Change what you said about something already on your shelf.
///
/// The same three choices the composer offers, opened on whatever the item
/// currently holds — so the sheet shows you what you said before you change
/// it. Choosing the current value again clears it, which is how the
/// composer's chips already behave, so "no rating" needs no fourth control.
///
/// The note is here too. Captions were write-once: the composer set one and
/// nothing could touch it afterwards, which is most of "there doesn't seem
/// to be a way for me to edit what I have already logged". It saves through
/// its own call rather than alongside the rating, because
/// `posts_touch_on_state_change` fires on action and rating only — so
/// fixing a typo must not resurface a year-old log in everyone's feed.
///
/// And it says when you logged it. The shelf is a wall of artwork and a
/// date under every cover would be the first thing to wreck it, but this is
/// the one place you are already looking at a single item.
///
/// Mirrors the popover web shows from the ⋯ menu.
struct LogEditSheet: View {
    let item: LibraryItem
    /// Called with everything to persist. One callback rather than two, so
    /// the rating write and the note write cannot race each other and the
    /// sheet can stay open when either fails. They are still two separate
    /// statements on the far side — see `ProfileView.saveEdit`.
    var onSave: (PostAction, Double?, String) -> Void

    @Environment(\.dismiss)
    private var dismiss
    @State private var choice: ComposerViewModel.RatingChoice?
    @State private var caption = ""
    @FocusState private var noteFocused: Bool

    var body: some View {
        NavigationStack {
            Screen {
                VStack(alignment: .leading, spacing: Theme.Spacing.lg) {
                    Text(item.media.title)
                        .font(Theme.Font.headline)
                        .foregroundStyle(Theme.Color.textPrimary)

                    HStack(spacing: Theme.Spacing.sm) {
                        ForEach(ComposerViewModel.RatingChoice.allCases, id: \.self) { option in
                            chip(option)
                        }
                    }

                    note

                    Text("Logged \(loggedOn)")
                        .font(Theme.Font.caption)
                        .foregroundStyle(Theme.Color.textSecondary)

                    Spacer(minLength: 0)
                }
                .padding(Theme.Spacing.lg)
            }
            .navigationTitle("Edit")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let result = ComposerViewModel.RatingChoice.postValues(for: choice)
                        onSave(result.action, result.rating, caption)
                    }
                    .accessibilityIdentifier("rating_edit_save")
                }
            }
            .onAppear {
                choice = ComposerViewModel.RatingChoice(rating: item.post.rating)
                caption = item.post.caption ?? ""
            }
        }
    }

    /// The note. A text field rather than a sheet of its own: it is one
    /// line of prose about a thing you are already looking at.
    private var note: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
            TextField("Add a note", text: $caption, axis: .vertical)
                .lineLimit(2...4)
                .font(Theme.Font.body)
                .foregroundStyle(Theme.Color.textPrimary)
                .focused($noteFocused)
                .accessibilityIdentifier("log_edit_note")
            Divider()
                .background(Theme.Color.separator)
        }
    }

    /// The day it was logged. No time of day — the hour you logged a film is
    /// noise; the day is what people remember. Mirrors web's
    /// `loggedOnLabel`.
    private var loggedOn: String {
        item.post.createdAt.formatted(.dateTime.day().month(.abbreviated).year())
    }

    private func chip(_ option: ComposerViewModel.RatingChoice) -> some View {
        let isSelected = choice == option
        return Button {
            // Tapping the current choice clears it, so skipping needs no
            // separate control — same rule as the composer's chips.
            choice = isSelected ? nil : option
        } label: {
            Label(option.title, systemImage: option.systemImage)
                .font(Theme.Font.body.weight(.medium))
                .foregroundStyle(isSelected ? Theme.Color.onAccent : Theme.Color.textPrimary)
                .padding(.horizontal, Theme.Spacing.md)
                .padding(.vertical, Theme.Spacing.sm)
                .background(
                    isSelected ? Theme.Color.accent : Theme.Color.surface,
                    in: .capsule
                )
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }
}

#Preview("Light") {
    LogEditSheet(
        item: LibraryItem(
            post: Post(
                id: UUID(),
                authorID: UUID(),
                mediaID: UUID(),
                action: .rated,
                rating: 5,
                caption: nil,
                createdAt: Date(timeIntervalSince1970: 0)
            ),
            media: Media(
                id: UUID(),
                kind: .movie,
                title: "Her",
                year: 2013,
                primaryCreator: "Spike Jonze",
                coverURL: nil,
                externalID: nil,
                externalSource: nil,
                createdAt: Date(timeIntervalSince1970: 0)
            )
        )
    ) { _, _, _ in }
}
