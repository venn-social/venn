import Foundation
import Testing
@testable import Venn

/// The saved shelf's copy, which has to match `web/lib/savedShelf.ts`
/// exactly (rule 17).
struct SavedShelfTests {
    @Test
    func neverSaysWatchForSomethingYouReadOrListenTo() {
        #expect(SavedShelf.wantLabel(for: .book) == "Want to read")
        #expect(SavedShelf.wantLabel(for: .album) == "Want to listen")
        #expect(SavedShelf.wantLabel(for: .movie) == "Want to watch")
        #expect(SavedShelf.wantLabel(for: .show) == "Want to watch")
    }

    @Test
    func givesEveryKindAVerbThatFitsIt() {
        for kind in MediaKind.allCases {
            #expect(SavedShelf.wantLabel(for: kind).hasPrefix("Want to "))
        }
    }

    @Test
    func namesTheShelfAfterWhenNotWhatBecauseItHoldsAllFour() {
        #expect(SavedShelf.name == "Up Next")
        #expect(!SavedShelf.name.lowercased().contains("watch"))
        #expect(!SavedShelf.name.lowercased().contains("read"))
    }

    @Test
    func agreesWithItselfAcrossThePlaceTheOnStateAndTheToast() {
        #expect(SavedShelf.onShelfLabel.contains(SavedShelf.name))
        #expect(SavedShelf.confirmation.contains(SavedShelf.name))
        #expect(SavedShelf.emptyMessage.contains(SavedShelf.name))
    }
}
