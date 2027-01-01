import Foundation

/// How a star rating from another app becomes a venn recommendation.
///
/// One scale for every import, so a Letterboxd 4.5 and a Goodreads 5 mean
/// the same thing in your library:
///
/// - 4.5–5 stars → Don't Miss It
/// - 3.5–4 stars → Worth It
/// - 2.5–3 stars → Maybe
/// - 1.5–2 stars → Not For Me
/// - 0.5–1 star → Don't Bother
///
/// The middle band used to come back as *no opinion at all*, because venn's
/// three-way scale had no way to say "it was fine" and guessing either side
/// would have put a false opinion on a profile. Five tiers can say it, so a
/// three-star import is now a three-star import rather than a discarded one.
///
/// Mirrors web's `lib/import/rating.ts`.
enum ImportRating {
    static func choice(stars: Double?) -> Recommendation? {
        guard let stars, stars.isFinite, stars > 0 else { return nil }
        switch stars {
        case 4.5...: return .dontMiss
        case 3.5...: return .worthIt
        case 2.5...: return .maybe
        case 1.5...: return .notForMe
        default: return .dontBother
        }
    }

    /// Goes through the composer's own mapping so an imported top tier is
    /// stored exactly as one picked by hand.
    static func postValues(stars: Double?) -> (action: PostAction, rating: Double?) {
        Recommendation.postValues(for: choice(stars: stars))
    }

    /// Reads a star rating cell. Empty, zero ("not rated" on Goodreads) and
    /// anything outside 0.5–5 come back as nil rather than as a rating.
    static func parseStars(_ cell: String?) -> Double? {
        guard let cell, let value = Double(cell.trimmingCharacters(in: .whitespaces)) else { return nil }
        guard value.isFinite, value >= 0.5, value <= 5 else { return nil }
        return value
    }
}
