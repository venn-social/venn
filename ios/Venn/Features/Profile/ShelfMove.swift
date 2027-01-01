import Foundation

/// The one step a shelf can take, and what to call it.
///
/// A thing moves through the library in one direction — Up Next → Now →
/// Collection — so each shelf has at most one forward move and the control
/// for it is the same control with a different label. A struct rather than
/// two optional closures on the gallery, because two would let a caller
/// offer both at once, which no shelf ever means.
///
/// Absent on the shelves with nowhere to go, rather than present and
/// disabled: a menu entry that cannot be chosen is a question the reader
/// has to answer before they can ignore it.
///
/// Mirrors the two entries web's `ProfileShelves` adds per shelf (rule 17).
struct ShelfMove: Equatable {
    enum Destination: Equatable {
        /// Up Next → Now. You picked it up.
        case started
        /// Now → Collection. You got to the end.
        case finished
    }

    let destination: Destination

    func label(for kind: MediaKind) -> String {
        switch destination {
        case .started: ProgressShelf.startLabel(for: kind)
        case .finished: ProgressShelf.finishLabel
        }
    }

    var systemImage: String {
        switch destination {
        case .started: "play.circle"
        case .finished: "checkmark.circle"
        }
    }

    /// The `post_action` the row must currently hold for this move to be
    /// allowed. Sent as a guard with the write, so a shelf rendered a
    /// minute ago cannot demote a row another device has since finished.
    var from: PostAction {
        switch destination {
        case .started: .saved
        case .finished: .started
        }
    }

    /// What the row becomes.
    var to: PostAction {
        switch destination {
        case .started: .started
        case .finished: .logged
        }
    }

    /// The move this shelf offers, if any.
    static func forward(from shelf: ProfileShelf) -> ShelfMove? {
        switch shelf {
        case .watchlist: ShelfMove(destination: .started)
        case .inProgress: ShelfMove(destination: .finished)
        case .favorites, .collection: nil
        }
    }
}
