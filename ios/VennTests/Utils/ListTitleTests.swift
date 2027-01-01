import Foundation
import Testing
@testable import Venn

/// The one rule a list's name goes through, on both platforms. Mirrors
/// `web/lib/__tests__/listTitle.test.ts` case for case.
struct ListTitleTests {
    @Test
    func cleansTheNameItAccepts() {
        #expect(ListTitle.validate("  girls   night  ") == .ok("girls night"))
    }

    @Test
    func refusesANameThatIsOnlyWhitespace() {
        // The database would refuse it too — `lists_title_length` counts
        // the trimmed length — so the only question is whether the refusal
        // arrives as a sentence or as a 400.
        #expect(ListTitle.validate("   ") == .invalid("Give the list a name."))
    }

    @Test
    func refusesANamePastTheColumnsLimit() {
        let name = String(repeating: "x", count: ListTitle.limit + 1)
        #expect(ListTitle.validate(name) == .invalid("Names max out at 60 characters."))
    }

    @Test
    func acceptsANameExactlyAtTheLimit() {
        let name = String(repeating: "x", count: ListTitle.limit)
        #expect(ListTitle.validate(name) == .ok(name))
    }

    @Test
    func countsTheCleanedNameNotWhatWasTyped() {
        // Collapsing runs of spaces brings this back under the limit, and
        // the limit belongs to the column, which stores the cleaned name.
        let body = String(repeating: "x", count: ListTitle.limit - 5)
        let typed = body + String(repeating: " ", count: 10) + "y"
        #expect(typed.count > ListTitle.limit)
        #expect(ListTitle.validate(typed) == .ok("\(body) y"))
    }
}
