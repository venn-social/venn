import Foundation

/// What to say when you are logging something you have logged before.
///
/// A post is one row per (author, media), so a second log replaces the
/// first — a different tier overwrites the old one, and an empty note
/// overwrites the note you wrote. None of that was visible: the composer
/// looked identical whether the title was new to you or not, and the
/// feedback was that re-logging quietly ate what was already there.
///
/// The fix is not a warning dialog. A dialog asks you to remember what you
/// said, which is the thing you came here having forgotten. Instead the
/// composer opens on what is already stored — the tier lit, the note in the
/// box — so changing your mind is an edit, and this copy only names what
/// you are already looking at.
///
/// Mirrors `web/lib/relog.ts`. Copy matches across platforms (rule 17).
enum RelogNotice {
    /// The heading. Names the day rather than how long ago, because a shelf
    /// holds years of things and "68w" is not an answer to "when did I log
    /// this" — the same reasoning as ``RelativeTime/loggedOn(_:)``, which
    /// formats it.
    static func heading(loggedAt: Date) -> String {
        "You logged this on \(RelativeTime.loggedOn(loggedAt))"
    }

    /// The consequence, stated plainly. True only because the form is
    /// prefilled — without that this sentence would be a threat rather than
    /// a description.
    static let explanation = "Your rating and note are below. Saving replaces them."

    /// What the submit button says when there is already a log to replace.
    static let submit = "Update"
}
