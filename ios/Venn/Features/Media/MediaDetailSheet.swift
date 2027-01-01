import SwiftUI

/// ``MediaDetailView`` presented over the feed rather than pushed onto it.
/// Mirrors web's `DetailDialog.tsx` (CLAUDE.md rule 17).
///
/// A tester asked for this — "when you click on something someone has
/// logged, it should take you to a pop up of the description/details as
/// opposed to a brand new page, so there isnt as much back and forth". The
/// back-and-forth was real: a push covered the feed entirely, so reading
/// one synopsis meant leaving the stream and finding your place again.
///
/// Two detents rather than one. It opens at `.medium`, which is enough for
/// the cover, the title, what you have already done with it and the start
/// of the synopsis, with the post still visible behind — that visible feed
/// *is* the feature. Anyone who wants the cast and the genres drags up to
/// `.large`, at which point they have asked for the whole screen and can
/// have it.
///
/// The same screen is still *pushed* everywhere else — a profile shelf,
/// Explorer, a list — because there you went looking for the title, and a
/// half-height sheet over a grid you were browsing on purpose is a worse
/// answer than the screen itself. Web makes the same split, by where the
/// navigation came from rather than by who called it.
struct MediaDetailSheet: View {
    let media: Media
    let onClose: () -> Void

    var body: some View {
        NavigationStack {
            MediaDetailView(media: media)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done", action: onClose)
                    }
                }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}
