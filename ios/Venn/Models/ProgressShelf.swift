import Foundation

/// What to call the shelf of things you are part-way through, and the acts
/// of putting something on it and taking it off.
///
/// A tester asked for "a reading or watching option to show things in
/// progress". The library had two states and no middle — something you mean
/// to get to, and something you are done with — and most of what anybody is
/// actually doing on a given evening is neither.
///
/// Same split as ``SavedShelf``, for the same reason:
///
///  - ``startLabel(for:)`` and ``startedVerb(for:)`` are per-kind, because
///    the verb is the point. "Start reading" is the phrase a reader would
///    use.
///  - ``name`` is the *place*, and is deliberately not per-kind: one shelf
///    holds all four. "Now" says when, not what, and sits beside "Up Next"
///    as the other half of a pair.
///
/// Ports `web/lib/progressShelf.ts`. Copy matches across platforms
/// (rule 17).
enum ProgressShelf {
    /// The shelf's name, wherever it is named as a place.
    static let name = "Now"

    /// The call to action, in the verb that fits the thing.
    static func startLabel(for kind: MediaKind) -> String {
        switch kind {
        case .movie, .show: "Start watching"
        case .book: "Start reading"
        case .album: "Start listening"
        }
    }

    /// The feed's sentence: "Ada started reading".
    static func startedVerb(for kind: MediaKind) -> String {
        switch kind {
        case .movie, .show: "started watching"
        case .book: "started reading"
        case .album: "started listening to"
        }
    }

    /// What a post's action reads as in the feed.
    ///
    /// The other three are the action's own name — "logged", "rated",
    /// "saved" — which has always been enough. "started" on its own is not:
    /// started what? So that one, and only that one, takes the kind's verb.
    static func feedVerb(for action: PostAction, kind: MediaKind) -> String {
        action == .started ? startedVerb(for: kind) : action.rawValue
    }

    /// Taking it off the shelf, which means logging it properly.
    static let finishLabel = "Finished it"

    /// What is announced after it lands.
    static var confirmation: String {
        "Moved to \(name)"
    }

    /// The shelf's empty state.
    static let emptyMessage = "Nothing on the go right now."
}
