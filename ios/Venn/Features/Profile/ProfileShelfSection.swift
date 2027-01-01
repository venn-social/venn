import SwiftUI

/// Your own shelf, with the two controls above it and the summary between.
///
/// Split out of ``ProfileView`` (CLAUDE.md rule 16): the screen had grown
/// past what one type should hold, and this block is self-contained — it
/// reads one shelf, narrows it, sorts it, and hands every write back to the
/// host. Someone else's wall is ``PublicProfileView``'s own, because it has
/// no kind filter and none of the editing affordances.
struct ProfileShelfSection: View {
    let all: [LibraryItem]
    let shelf: ProfileShelf
    @Binding var kindFilter: MediaKind?
    @Binding var arrangementChoice: LibraryArrangement

    let onEdit: (LibraryItem) -> Void
    let onRemove: (LibraryItem) -> Void
    let onMove: (LibraryItem, ShelfMove) -> Void
    /// Called with the settled order, and with the items it was settled
    /// over — the host needs both to write positions.
    let onReorder: ([UUID], [LibraryItem]) -> Void

    private var shown: [LibraryItem] {
        kindFilter.map { kind in all.filter { $0.media.kind == kind } } ?? all
    }

    private var emptyMessage: LocalizedStringKey {
        all.isEmpty
            ? LocalizedStringKey(shelf.emptyMessage(mine: true))
            : "Nothing of that type here yet."
    }

    var body: some View {
        let visible = shown
        let arrangements = LibraryArrangement.available(for: visible)
        let arrangement = arrangements.contains(arrangementChoice) ? arrangementChoice : .recent

        VStack(spacing: Theme.Spacing.sm) {
            // One row: what is shown on the left, how it is laid out on the
            // right. The kind filter hides itself when a shelf holds a
            // single kind, so the glyph keeps its own box to stay put.
            HStack(spacing: Theme.Spacing.sm) {
                MediaKindFilter(
                    selection: $kindFilter,
                    available: Set(all.map(\.media.kind))
                )
                Spacer(minLength: 0)
                LibraryArrangementMenu(
                    selection: $arrangementChoice,
                    available: arrangements
                )
                .padding(.trailing, Theme.Spacing.lg)
            }

            // Under the filter rather than over it: the filter is what
            // decides whether this is here at all, so it has to be the
            // thing you reach first. Narrowed to one kind the breakdown is
            // the total restated, so it is absent there.
            if kindFilter == nil {
                LibraryStatsView(items: visible)
            }

            ProfileShelfGallery(
                items: visible,
                emptyMessage: emptyMessage,
                arrangement: arrangement,
                // Reordering is only coherent over the whole shelf in its
                // own order — dragging inside a filtered or re-sorted view
                // would write positions that describe nothing on screen.
                canEdit: kindFilter == nil,
                onEdit: onEdit,
                onRemove: onRemove,
                move: ShelfMove.forward(from: shelf),
                onMove: { item in
                    guard let step = ShelfMove.forward(from: shelf) else { return }
                    onMove(item, step)
                },
                onReorder: { order in onReorder(order, visible) }
            )
        }
    }
}
