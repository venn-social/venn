import Foundation

/// Reporting a bad cover, and supplying a better one.
///
/// A tester: "some books don't have a good picture or any picture, should add
/// a feature where we can report those and manually add one."
///
/// `public.media` holds one row per title, shared by everybody, so a
/// replacement is not a personal setting — it changes what every other account
/// sees. The rule that follows from that lives in `report_cover()`, not here:
/// a title with no cover adopts the first replacement immediately, a title
/// that already has one keeps it and files the report for a human to look at.
///
/// Mirrors web/lib/coverReports.ts — same reasons, same copy, same limits
/// (rule 17).
enum CoverReport {
    /// Mirrors `public.cover_report_reason`.
    enum Reason: String, CaseIterable, Identifiable, Sendable {
        case missing
        case wrong
        case poor

        var id: String {
            rawValue
        }

        /// Short on purpose: this is a three-way choice made in two seconds,
        /// not a form.
        var label: String {
            switch self {
            case .missing: "No picture"
            case .wrong: "Wrong picture"
            case .poor: "Poor quality"
            }
        }
    }

    /// The reasons offered when there *is* a picture. "Missing" is not among
    /// them: with nothing on screen there is nothing to diagnose, and asking
    /// anyway would be a question whose answer is already known.
    static let reasonsForExistingCover: [Reason] = [.wrong, .poor]

    static let title = "Report this cover"

    /// What the control says, which depends on what is there. Two verbs for
    /// two different acts: adding is not reporting.
    static func actionLabel(hasCover: Bool) -> String {
        hasCover ? "Report picture" : "Add a picture"
    }

    /// Said under the picker when the title already has a cover, so nobody
    /// uploads a replacement expecting to see it appear. The honest version
    /// of "thanks, we'll look into it".
    static let hasCoverNote =
        "This title already has a picture, so yours won't replace it straight away — we'll look at it."

    /// Said when it has none: the upload goes live immediately.
    static let noCoverNote = "There's no picture yet, so yours becomes the cover."

    static let thanks = "Thanks — that's been reported."
    static let adopted = "Thanks — that's the cover now."

    /// The bucket replacements are uploaded to. Created by the same migration.
    static let bucket = "media-covers"

    /// Four megabytes. Generous for a book jacket and small enough that a
    /// misdirected photo-library pick fails fast rather than after a minute
    /// on a phone connection. Matches `COVER_MAX_BYTES` on web.
    static let maximumBytes = 4 * 1024 * 1024

    /// Where one upload lives.
    ///
    /// The first folder component has to be the uploader's own id,
    /// lowercased: that is what the bucket's insert policy checks, and what
    /// `report_cover()` checks again before it will attribute the upload to
    /// anybody.
    ///
    /// The suffix is random rather than a timestamp: a report already filed
    /// may still be pointing at the previous attempt, so a second pick must
    /// not land on the same object — and a person can easily make two picks
    /// inside the same second.
    static func uploadPath(userID: UUID, mediaID: UUID) -> String {
        let suffix = UUID().uuidString.prefix(8).lowercased()
        return "\(userID.uuidString.lowercased())/\(mediaID.uuidString.lowercased())-\(suffix).jpg"
    }

    /// Turns a stored path back into something an `AsyncImage` can load.
    static func publicURL(forPath path: String) -> URL? {
        StoragePublicURL.forObject(bucket: bucket, path: path)
    }
}
