import Foundation

/// How well a title answers a query. Lower is better; the gaps are
/// deliberate ordering, not scores to add up.
enum MatchTier: Int, Comparable, Sendable {
    /// The title is what you typed.
    case exact = 0
    /// The title begins with what you typed.
    case prefix = 1
    /// What you typed starts a word inside the title.
    case wordStart = 2
    /// What you typed appears somewhere in the title.
    case contains = 3
    /// The title does not match, but the creator does.
    case creator = 4
    /// Neither matches. The catalog returned it for a reason it has not
    /// shown us — an alternate title, an alias, a translation — so it keeps
    /// its place relative to other unmatched results rather than being
    /// dropped.
    case none = 5

    static func < (lhs: Self, rhs: Self) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
}

/// How search results from four catalogs become one list.
///
/// An "All" search asks TMDB, OpenLibrary and MusicBrainz separately and
/// used to show the answers concatenated — every movie, then every show,
/// then every book, then every album. So searching "dune" put ten
/// loosely-matching films above the novel, and a title typed in full could
/// sit below things that merely share a word with it. The order carried no
/// information except which request was written first.
///
/// Two signals decide it instead, in this order:
///
/// 1. **How well the title answers what you typed** — ``tier(query:candidate:)``.
/// 2. **Where its own catalog ranked it** — TMDB knows more about which Dune
///    you meant than any rule here does, so its judgement is kept and only
///    used *within* a tier.
///
/// The second signal is what makes an "All" search interleave rather than
/// clump: the best movie, the best book and the best album land next to
/// each other, then the second of each.
///
/// Mirrors `web/lib/candidateRanking.ts` test for test.
enum CandidateRanking {
    /// Lowercase, unaccented, punctuation flattened to spaces.
    ///
    /// Punctuation becomes a space rather than nothing so "Dune: Part Two"
    /// matches "dune part" — collapsing it to "duneparttwo" would make that
    /// a substring hit by accident while breaking the word boundaries the
    /// tiers depend on.
    ///
    /// What survives is any Unicode letter or number, not `[a-z0-9]`. An
    /// ASCII allowlist turned every Japanese title into an empty string,
    /// which made every result tier `.none` for a reader venn ships a
    /// language setting for. It degraded to the catalog's own order rather
    /// than breaking, which is exactly why it would never have been
    /// noticed.
    static func normalize(_ value: String) -> String {
        let folded = value.folding(
            options: [.diacriticInsensitive, .caseInsensitive],
            locale: Locale(identifier: "en_US_POSIX")
        )
        let spaced = String(folded.unicodeScalars.map {
            CharacterSet.alphanumerics.contains($0) ? Character($0) : " "
        })
        return spaced.split(separator: " ").joined(separator: " ")
    }

    /// Which tier `candidate` falls in for `query`.
    static func tier(query: String, candidate: MediaCandidate) -> MatchTier {
        let needle = normalize(query)
        guard !needle.isEmpty else { return .none }

        let title = normalize(candidate.title)
        if title == needle {
            return .exact
        }
        if title.hasPrefix("\(needle) ") {
            return .prefix
        }
        if title.contains(" \(needle)") {
            return .wordStart
        }
        if title.contains(needle) {
            return .contains
        }

        let creator = candidate.primaryCreator.map(normalize) ?? ""
        if !creator.isEmpty, creator.contains(needle) {
            return .creator
        }

        return .none
    }

    /// Merge per-catalog result lists into one ranked list.
    ///
    /// `groups` is one array per request, each still in its catalog's own
    /// order — that order is the second signal, so it must not be flattened
    /// before it gets here. Duplicates are removed by candidate id, keeping
    /// the first occurrence, because the same title can come back from two
    /// requests when a kind is searched more than once.
    static func rank(query: String, groups: [[MediaCandidate]]) -> [MediaCandidate] {
        struct Entry {
            let candidate: MediaCandidate
            let tier: MatchTier
            let providerRank: Int
            let groupIndex: Int
        }

        let entries = groups.enumerated().flatMap { groupIndex, group in
            group.enumerated().map { providerRank, candidate in
                Entry(
                    candidate: candidate,
                    tier: tier(query: query, candidate: candidate),
                    providerRank: providerRank,
                    groupIndex: groupIndex
                )
            }
        }

        let sorted = entries.sorted { lhs, rhs in
            if lhs.tier != rhs.tier {
                return lhs.tier < rhs.tier
            }
            if lhs.providerRank != rhs.providerRank {
                return lhs.providerRank < rhs.providerRank
            }
            return lhs.groupIndex < rhs.groupIndex
        }

        var seen: Set<String> = []
        return sorted.compactMap { entry in
            seen.insert(entry.candidate.id).inserted ? entry.candidate : nil
        }
    }
}
