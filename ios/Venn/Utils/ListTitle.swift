import Foundation

/// Clean and check a list's name, the one way.
///
/// There are now three places a list can be born — the full form on the
/// Lists screen, the quick create inside the add-to-list sheet, and web's
/// equivalent — and the rule they enforce is a database constraint, not a
/// preference. Three copies of a constraint is how two of them end up
/// lenient. Mirrors `web/lib/listTitle.ts` (rule 17).
enum ListTitle {
    /// Mirrors the `lists_title_length` CHECK constraint.
    static let limit = 60

    enum Check: Equatable {
        case ok(String)
        case invalid(String)
    }

    static func validate(_ raw: String) -> Check {
        let title = Sanitize.normalise(raw)
        guard !title.isEmpty else {
            return .invalid("Give the list a name.")
        }
        guard title.count <= limit else {
            return .invalid("Names max out at \(limit) characters.")
        }
        return .ok(title)
    }
}
