import Foundation

/// What somebody would tell a friend about a thing.
///
/// venn asks "Would you recommend it?" rather than "how many stars?", and it
/// asks it in two taps: an answer (yes / maybe / no), then — for yes and no —
/// how strongly. Five tiers, never a number on screen.
///
/// The number exists, because averaging, overlap and recommendations all need
/// one. It just never surfaces. `posts.rating` is a `numeric(2,1)` and these
/// five write 5 / 4 / 3 / 2 / 1 into it.
///
/// Why two taps rather than five tiles: picking one of five is a ranking
/// problem, and people stall on it the same way they stall on 3½ versus 4
/// stars. Picking a direction and then an intensity is two easy questions,
/// and it finishes in at most two taps either way.
///
/// Why words rather than stars: Netflix replaced five stars with thumbs in
/// 2017 and reported a 200% rise in how often people rated anything. Then in
/// 2022 it added a second thumb for "loved, not just liked" — after testing a
/// heart and finding people preferred the doubled thumb. Both findings are
/// baked in here.
///
/// Mirrors `web/lib/recommendation.ts` — the tiers, the words, the numbers and
/// the thresholds are defined there and copied here by hand (rule 17). If you
/// change one, change both; `RecommendationTests` on each side assert the same
/// table.
///
/// It is a top-level domain type rather than something nested inside the
/// composer, because the collection's arrangement, the importer and Year in
/// Review all read it and none of them compose anything.
enum Recommendation: String, CaseIterable, Equatable, Hashable, Sendable {
    case dontMiss
    case worthIt
    case maybe
    case notForMe
    case dontBother

    /// Strongest to weakest. `allCases` is declared in this order, so the
    /// order sections, menus and previews run in needs no second list.
    static var strongestFirst: [Recommendation] {
        allCases
    }

    /// The words on the tile, and the only words for this tier anywhere.
    ///
    /// venn has had four competing vocabularies for one scale before
    /// ("Love" / "Loved" / "Mostly loved" / "Meh"); this is the single place a
    /// tier is spelled.
    ///
    /// Deliberately free of any word that names a *cost*. "Worth the Time" was
    /// the first draft of ``worthIt`` and it breaks across content: time is the
    /// cost of a novel, money is the cost of a restaurant, and forty minutes is
    /// not a commitment anybody weighs for an album.
    var phrase: String {
        switch self {
        case .dontMiss: "Don't Miss It"
        case .worthIt: "Worth It"
        case .maybe: "Maybe"
        case .notForMe: "Not For Me"
        case .dontBother: "Don't Bother"
        }
    }

    /// How the same tier reads when it stands for a whole year of them.
    ///
    /// Year in Review shows the tier a year's average lands nearest to, and
    /// "Don't Miss It" is a sentence about one film, not about twelve months.
    var averagePhrase: String {
        switch self {
        case .dontMiss: "Mostly unmissable"
        case .worthIt: "Mostly worth it"
        case .maybe: "Mostly middling"
        case .notForMe: "Mostly not for you"
        case .dontBother: "Mostly not worth it"
        }
    }

    /// What goes in `posts.rating`. Never rendered.
    var rating: Double {
        switch self {
        case .dontMiss: 5
        case .worthIt: 4
        case .maybe: 3
        case .notForMe: 2
        case .dontBother: 1
        }
    }

    /// Which first tap this tier belongs to.
    var answer: RecommendationAnswer {
        switch self {
        case .dontMiss, .worthIt: .yes
        case .maybe: .maybe
        case .notForMe, .dontBother: .no
        }
    }

    /// The row this tier writes. Nil means the rating was skipped — logged,
    /// unrated, which stays possible for something you have not finished.
    ///
    /// The single source of the mapping, so the composer and the rating editor
    /// cannot drift. Mirrors web's `recommendationToPost`.
    static func postValues(for recommendation: Recommendation?) -> (
        action: PostAction, rating: Double?
    ) {
        guard let recommendation else { return (.logged, nil) }
        return (.rated, recommendation.rating)
    }

    /// The tier a stored rating corresponds to, so an editor opens on what the
    /// user actually said.
    ///
    /// Bands rather than equality: the column is a 0–5 numeric and imports land
    /// values between the five the composer writes. Each band is the half-point
    /// either side of its tier, so a 4.5 rounds up to the stronger claim and a
    /// 3.4 rounds down — an imported rating should never overstate.
    init?(rating: Double?) {
        guard let rating, rating.isFinite else { return nil }
        switch rating {
        case 4.5...: self = .dontMiss
        case 3.5...: self = .worthIt
        case 2.5...: self = .maybe
        case 1.5...: self = .notForMe
        default: self = .dontBother
        }
    }
}

/// The first tap. ``RecommendationAnswer/maybe`` is its own tier, so it has no
/// follow-up.
enum RecommendationAnswer: String, CaseIterable, Equatable, Hashable, Sendable {
    case yes
    case maybe
    case no

    /// The words on the three first-tap tiles.
    var phrase: String {
        switch self {
        case .yes: "Yes"
        case .maybe: "Maybe"
        case .no: "No"
        }
    }

    /// The tiers the second tap offers, strongest first.
    ///
    /// Empty for ``maybe``: answering "maybe" is already the whole answer, so
    /// the flow ends there rather than asking how strongly you feel nothing.
    var followUps: [Recommendation] {
        guard self != .maybe else { return [] }
        return Recommendation.strongestFirst.filter { $0.answer == self }
    }

    /// The tier this answer settles on by itself, if it settles on one.
    ///
    /// Only ``maybe`` does. The composer uses this to know whether to show the
    /// second pair or go straight to the note.
    var settled: Recommendation? {
        self == .maybe ? .maybe : nil
    }

    /// The tier whose mark previews this answer on the first step.
    ///
    /// The single thumb, not the doubled one: the second tap is what doubles
    /// it, so the first step has to show the shape the doubling happens to.
    var previewTier: Recommendation {
        switch self {
        case .yes: .worthIt
        case .maybe: .maybe
        case .no: .notForMe
        }
    }
}

/// The question above the three answers.
enum RecommendationCopy {
    static let question = "Would you recommend it?"
    /// The question above the second pair, once an answer is picked.
    static let intensityQuestion = "How strongly?"
    static let backToAnswers = "Back to the three answers"
}
