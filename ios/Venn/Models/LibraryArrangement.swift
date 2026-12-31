import Foundation

/// How the collection wall is arranged.
///
/// The shelf used to offer exactly one axis — media kind — and the feedback
/// was that format is the least interesting thing about a collection:
/// "would be cool if there were other ways to organize everything aside
/// from media format (i.e. date, genre, etc) but also still have the
/// massive wall".
///
/// So this groups rather than replaces. Every arrangement returns the same
/// covers in the same grid, cut into labelled sections — the wall stays a
/// wall. Kind remains its own filter alongside, because narrowing to books
/// and *then* arranging them by year is a different question from either on
/// its own.
///
/// Mirrors `web/lib/libraryArrangement.ts`. The groupings, the section
/// titles, and the order sections come back in are defined in both files by
/// hand (rule 17) — if you change one, change both.
enum LibraryArrangement: String, CaseIterable, Identifiable, Hashable {
    /// The shelf's own order: curated positions first, then newest. The one
    /// arrangement in which a manual reorder means anything.
    case recent
    case logged
    case rating
    case released
    case title

    var id: String {
        rawValue
    }

    var title: String {
        switch self {
        case .recent: "Recent"
        case .logged: "Date logged"
        case .rating: "Rating"
        case .released: "Release date"
        case .title: "Title"
        }
    }
}

/// One labelled run of the wall.
struct LibrarySection: Identifiable, Equatable {
    /// Stable across reloads; the `ForEach` identity.
    let key: String
    /// The heading. Empty for ``LibraryArrangement/recent``, whose single
    /// section needs no explaining.
    let title: String
    let items: [LibraryItem]

    var id: String {
        key
    }
}

/// The intermediate result of a grouping pass, before the caller decides
/// what order the sections come back in.
///
/// A named type rather than a tuple because three members is one more than
/// a tuple should carry, and because `unkeyed` is the part every caller has
/// to think about: items that fall in no group are placed deliberately
/// (last, under their own heading), never dropped.
private struct Buckets {
    /// Keys in the order they were first seen.
    var keys: [String] = []
    var groups: [String: [LibraryItem]] = [:]
    /// Items whose key was nil — no rating, no release year.
    var unkeyed: [LibraryItem] = []
}

extension LibraryArrangement {
    /// Sections for ``rating`` run strongest to weakest, and are headed by the
    /// phrase the user picked — "Don't Miss It", not "Loved".
    ///
    /// The section titles used to be a fourth vocabulary of their own. There
    /// is now exactly one word per tier, on ``Recommendation/phrase``, so a
    /// heading cannot drift from the tile that produced the things under it.
    private static let ratingOrder: [Recommendation] = Recommendation.strongestFirst

    /// Leading articles dropped when sorting by title, so *The Bear* files
    /// under B and *A Little Life* under L.
    ///
    /// Every catalog that sorts titles does this, and not doing it buckets
    /// a third of a collection under T. It is also the same instinct behind
    /// the search fix: a leading "the" is noise in a title, not part of it.
    ///
    /// Deliberately English-only. Guessing at articles across every
    /// language a catalog returns would mis-file more than it fixed, and
    /// the fallback — filing under the first letter as written — is
    /// correct, just less tidy.
    private static let articles = ["the ", "a ", "an "]

    /// What a title sorts as: articles dropped, case folded, and everything
    /// that is not a letter or a digit removed — spaces included, so this
    /// sorts letter by letter rather than word by word, and an apostrophe
    /// in *'Salem's Lot* cannot jump the queue ahead of every letter.
    static func titleSortKey(_ title: String) -> String {
        var value = title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        for article in articles where value.hasPrefix(article) {
            value = String(value.dropFirst(article.count))
            break
        }
        return value.filter { $0.isLetter || $0.isNumber }
    }

    /// The bucket a title falls in: its first letter, or `#` for a title
    /// that starts with a digit or a script this does not fold to A–Z.
    ///
    /// Non-Latin titles land in `#` together rather than each in their own
    /// section — one short "everything else" beats a scatter of single-item
    /// headings in a wall meant to be scanned.
    static func titleBucket(_ title: String) -> String {
        guard let first = titleSortKey(title).first, first.isLetter, first.isASCII else {
            return "#"
        }
        return String(first).uppercased()
    }

    /// The decade a year sits in, as it is shown: 1994 → "1990s".
    static func decadeLabel(_ year: Int) -> String {
        "\(year / 10 * 10)s"
    }

    private static func year(of date: Date) -> Int {
        Calendar.current.component(.year, from: date)
    }

    /// Group into sections keyed by `keyOf`, preserving the order keys are
    /// first seen. Items with no key are collected separately so the caller
    /// can place them last rather than wherever they happened to fall.
    private static func bucket(
        _ items: [LibraryItem],
        keyOf: (LibraryItem) -> String?
    ) -> Buckets {
        var cut = Buckets()

        for item in items {
            guard let key = keyOf(item) else {
                cut.unkeyed.append(item)
                continue
            }
            if cut.groups[key] == nil {
                cut.keys.append(key)
                cut.groups[key] = [item]
            } else {
                cut.groups[key]?.append(item)
            }
        }

        return cut
    }

    /// Cut a shelf into sections.
    ///
    /// Pure, and the single definition of every grouping rule: the gallery
    /// renders whatever comes back and holds no opinion about how it was
    /// cut. An empty shelf returns no sections at all rather than one empty
    /// one, so the caller's own empty state is what shows.
    func sections(of items: [LibraryItem]) -> [LibrarySection] {
        guard !items.isEmpty else { return [] }

        switch self {
        case .recent:
            return [LibrarySection(key: "recent", title: "", items: items)]

        case .logged:
            // Year rather than month: a month-by-month wall of two covers
            // each stops being a wall. Newest first, like the default.
            let sorted = items.sorted { $0.post.createdAt > $1.post.createdAt }
            let cut = Self.bucket(sorted) { String(Self.year(of: $0.post.createdAt)) }
            return cut.keys.map {
                LibrarySection(key: $0, title: $0, items: cut.groups[$0] ?? [])
            }

        case .rating:
            let sorted = items.sorted { $0.post.createdAt > $1.post.createdAt }
            let cut = Self.bucket(sorted) {
                Recommendation(rating: $0.post.rating).map(\.sectionKey)
            }
            var sections = Self.ratingOrder.compactMap { choice -> LibrarySection? in
                guard let group = cut.groups[choice.sectionKey] else { return nil }
                return LibrarySection(
                    key: choice.sectionKey,
                    title: choice.phrase,
                    items: group
                )
            }
            // Unrated last, and only when there is something in it. Putting
            // it first buries the opinions under the things with none.
            if !cut.unkeyed.isEmpty {
                sections.append(
                    LibrarySection(key: "unrated", title: "Unrated", items: cut.unkeyed)
                )
            }
            return sections

        case .released:
            // Newest decade first, within it newest year first, then title
            // order so a decade of one year is not arbitrary.
            let sorted = items.sorted { left, right in
                let a = left.media.year ?? Int.min
                let b = right.media.year ?? Int.min
                if a != b {
                    return a > b
                }
                return Self.titleSortKey(left.media.title) < Self.titleSortKey(right.media.title)
            }
            let cut = Self.bucket(sorted) { $0.media.year.map(Self.decadeLabel) }
            var sections = cut.keys.map {
                LibrarySection(key: $0, title: $0, items: cut.groups[$0] ?? [])
            }
            if !cut.unkeyed.isEmpty {
                sections.append(
                    LibrarySection(key: "undated", title: "No release date", items: cut.unkeyed)
                )
            }
            return sections

        case .title:
            let sorted = items.sorted {
                Self.titleSortKey($0.media.title) < Self.titleSortKey($1.media.title)
            }
            let cut = Self.bucket(sorted) { Self.titleBucket($0.media.title) }
            // `#` sorts before A by code point but reads as "everything
            // else", so it goes last.
            let letters = cut.keys.filter { $0 != "#" }.sorted()
            let ordered = cut.keys.contains("#") ? letters + ["#"] : letters
            return ordered.map {
                LibrarySection(key: $0, title: $0, items: cut.groups[$0] ?? [])
            }
        }
    }

    /// The arrangements worth offering for this shelf.
    ///
    /// Same rule as ``MediaKindFilter``: a control that cannot tell
    /// anything apart is noise. Arranging an unrated saved shelf by rating,
    /// or a six-item shelf logged on one afternoon by date, produces a
    /// single section with a heading — which looks like the feature is
    /// broken rather than inapplicable.
    ///
    /// ``recent`` is always present and always first, so the result is
    /// never empty and the default never has to be special-cased.
    static func available(for items: [LibraryItem]) -> [LibraryArrangement] {
        var available: [LibraryArrangement] = [.recent]
        guard items.count > 1 else { return available }

        if Set(items.map { year(of: $0.post.createdAt) }).count > 1 {
            available.append(.logged)
        }
        if items.contains(where: { Recommendation(rating: $0.post.rating) != nil }) {
            available.append(.rating)
        }
        if Set(items.compactMap(\.media.year).map(decadeLabel)).count > 1 {
            available.append(.released)
        }
        if Set(items.map { titleBucket($0.media.title) }).count > 1 {
            available.append(.title)
        }
        return available
    }
}

extension Recommendation {
    /// The section key this tier groups under. The raw value is already the
    /// same string web keys its sections by, so the two files describe the
    /// same cut without a second table to keep in step.
    var sectionKey: String {
        rawValue
    }
}
