import Foundation

/// What to call the shelf of things you mean to get to, and the act of
/// putting something on it.
///
/// "Watchlist" was the name everywhere, for all four kinds. You do not watch
/// a book, and a reader being offered "Add to Watchlist" for a novel is
/// being told, quietly, that this app was built for films and they are a
/// guest. The database never had the problem — the action is `saved`, which
/// is kind-neutral — so this is only ever a copy layer.
///
/// Two different strings, because they do two different jobs:
///
///  - ``wantLabel(for:)`` is the *call to action*, and it is per-kind,
///    because the verb is the whole point. "Want to read" is the phrase a
///    reader would use.
///  - ``name`` is the *place*, and it is deliberately not per-kind: one
///    shelf holds all four, so naming it after any one of them would be the
///    original mistake again. "Up Next" says when, not what.
///
/// Ports `web/lib/savedShelf.ts`. Copy matches across platforms (rule 17).
enum SavedShelf {
    /// The shelf's name, wherever it is named as a place.
    static let name = "Up Next"

    /// The call to action, in the verb that fits the thing.
    static func wantLabel(for kind: MediaKind) -> String {
        switch kind {
        case .movie, .show: "Want to watch"
        case .book: "Want to read"
        case .album: "Want to listen"
        }
    }

    /// The same thing, once it is already there.
    static var onShelfLabel: String {
        "In \(name)"
    }

    /// What is announced after it lands.
    static var confirmation: String {
        "Added to \(name)"
    }

    /// The shelf's empty state.
    static var emptyMessage: String {
        "Nothing in \(name) yet."
    }
}
