import Foundation

/// What a shelf adds up to.
///
/// A tester asked for it in so many words: "in the 'All' section, I do
/// think it would still be cool to have some sort of statistics or analysis
/// that it gives as opposed to just a wall of pictures". A wall of covers
/// says what is there and nothing about the shape of it.
///
/// Derived from the items already on screen rather than counted by the
/// database. The shelf is fully loaded by the time anything renders, so a
/// count per kind would be five round trips to learn what is already in
/// memory — and it could disagree with the wall beneath it, which is worse
/// than being slow.
///
/// Ports `web/lib/libraryStats.ts`. Copy matches across platforms
/// (rule 17).
struct LibraryStats: Equatable, Sendable {
    /// Below this there is nothing to analyse: three covers are already a
    /// summary of themselves, and a panel reading "2 films" over two films
    /// is the app padding itself out.
    static let minimum = 4

    struct KindCount: Equatable, Identifiable, Sendable {
        let kind: MediaKind
        let count: Int

        var id: MediaKind {
            kind
        }
    }

    struct ChoiceCount: Equatable, Identifiable, Sendable {
        let choice: Recommendation
        let count: Int

        var id: Recommendation {
            choice
        }
    }

    let total: Int
    /// Kinds present, most first. Kinds with none are left out entirely.
    let byKind: [KindCount]
    /// How many carry a verdict. Zero on a watchlist, by definition.
    let rated: Int
    /// Tiers with at least one, strongest first.
    let mix: [ChoiceCount]

    init(items: [LibraryItem]) {
        var kindCounts: [MediaKind: Int] = [:]
        var choiceCounts: [Recommendation: Int] = [:]
        var rated = 0

        for item in items {
            kindCounts[item.media.kind, default: 0] += 1
            if let choice = Recommendation(rating: item.post.rating) {
                rated += 1
                choiceCounts[choice, default: 0] += 1
            }
        }

        total = items.count
        // Ties break by the canonical kind order rather than by insertion,
        // so the same shelf always reads the same way.
        // compactMap rather than map-then-filter: a kind only has an entry
        // in the dictionary once something incremented it, so its presence
        // is the test — and `.filter { $0.count > 0 }` reads to SwiftLint
        // as a collection emptiness check, which it is not.
        byKind = MediaKind.allCases
            .compactMap { kind in
                kindCounts[kind].map { KindCount(kind: kind, count: $0) }
            }
            .sorted { $0.count > $1.count }
        self.rated = rated
        mix = Recommendation.allCases
            .compactMap { choice in
                choiceCounts[choice].map { ChoiceCount(choice: choice, count: $0) }
            }
    }

    /// The one sentence the numbers add up to, or nil when they do not add
    /// up to one.
    ///
    /// Needs a clear winner — a third of what is rated, and twice the
    /// runner-up. "Mostly worth it" over a shelf split evenly between two
    /// tiers is not analysis, it is a rounding error presented as a
    /// finding.
    var verdictSummary: String? {
        let ranked = mix.sorted { $0.count > $1.count }
        guard let first = ranked.first, rated >= Self.minimum else { return nil }
        guard first.count * 3 >= rated else { return nil }
        if let second = ranked.dropFirst().first, first.count < second.count * 2 {
            return nil
        }
        // The *average* phrasing, which already exists for Year in Review:
        // "Don't Miss It" is a sentence about one film, and said over
        // ninety of them it is a different claim.
        return first.choice.averagePhrase
    }
}
