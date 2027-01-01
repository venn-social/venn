import Foundation

/// Domain model for a row in `public.media` — the polymorphic catalog of
/// things a user can log on venn (movies, shows, books, albums). Services
/// map `MediaSchema.Row` → `Media` so the rest of the app gets a typed
/// `kind` enum instead of a raw string.
struct Media: Identifiable, Equatable, Hashable {
    let id: UUID
    let kind: MediaKind
    let title: String
    let year: Int?
    let primaryCreator: String?
    let coverURL: URL?
    /// Set when a reader supplied the picture rather than the catalog. Kept
    /// alongside ``coverURL`` — which already resolves to it — so a surface
    /// can tell the two apart without a second fetch. See ``CoverReport``.
    let coverPath: String?
    let externalID: String?
    let externalSource: ExternalSource?
    let createdAt: Date
    let genres: [Int]

    init(
        id: UUID,
        kind: MediaKind,
        title: String,
        year: Int?,
        primaryCreator: String?,
        coverURL: URL?,
        coverPath: String? = nil,
        externalID: String?,
        externalSource: ExternalSource?,
        createdAt: Date,
        genres: [Int] = []
    ) {
        self.id = id
        self.kind = kind
        self.title = title
        self.year = year
        self.primaryCreator = primaryCreator
        self.coverURL = coverURL
        self.coverPath = coverPath
        self.externalID = externalID
        self.externalSource = externalSource
        self.createdAt = createdAt
        self.genres = genres
    }
}

/// Discriminator for the media catalog. Mirrors `public.media_kind`.
enum MediaKind: String, Codable, CaseIterable, Hashable {
    case movie
    case show
    case book
    case album

    /// Label for the "X logged a Y" verb-y action-line in the feed.
    var displayName: String {
        switch self {
        case .movie: "movie"
        case .show: "show"
        case .book: "book"
        case .album: "album"
        }
    }

    /// Title-case plural, for filter chips and section headers. Matches
    /// the labels in web's MediaKindFilter.tsx.
    var pluralDisplayName: String {
        switch self {
        case .movie: "Movies"
        case .show: "Shows"
        case .book: "Books"
        case .album: "Albums"
        }
    }

    /// SF Symbol for this kind — cover placeholders, search-result rows,
    /// library badges. Defined once here; don't re-declare per feature.
    var systemImage: String {
        switch self {
        case .movie: "film"
        case .show: "tv"
        case .book: "book.closed"
        case .album: "music.note"
        }
    }
}

/// Origin of a `Media` row when sourced from an external catalog API.
/// Nil on the domain model when the user typed the entry by hand.
enum ExternalSource: String, Codable, Hashable {
    case tmdb // movies + shows
    case openlibrary // books
    case musicbrainz // albums
}

extension Media {
    /// Lift a DB row into the domain model. Returns nil if `kind` is an
    /// unknown enum value (forwards-compat: new kinds added to the DB
    /// won't crash older clients).
    init?(row: MediaSchema.Row) {
        guard let kind = MediaKind(rawValue: row.kind) else { return nil }
        id = row.id
        self.kind = kind
        title = row.title
        year = row.year
        primaryCreator = row.primaryCreator
        // A reader's replacement wins over the catalog's. Resolved here, at
        // the one boundary every surface goes through, so the feed, the
        // shelves, the lists and the detail screen all pick it up without
        // knowing it exists — the alternative was the same two-line
        // preference repeated at a dozen cover call sites, nine of which
        // would have been missed.
        coverPath = row.coverPath
        coverURL = row.coverPath.flatMap(CoverReport.publicURL(forPath:))
            ?? row.coverUrl.flatMap(URL.init(string:))
        externalID = row.externalId
        externalSource = row.externalSource.flatMap(ExternalSource.init(rawValue:))
        createdAt = row.createdAt
        genres = row.genres ?? []
    }
}
