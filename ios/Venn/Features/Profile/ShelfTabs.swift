import SwiftUI

/// Favorites / Collection / Up Next text tabs above a profile's cover
/// gallery. Each tab takes an equal share of the available width with its
/// title centered, so the row spans the whole screen. Shared by the
/// signed-in `ProfileView` and the read-only `PublicProfileView`.
///
/// `shelves` is a parameter rather than `ProfileShelf.allCases` because
/// Favorites only earns a tab once it has something on it — an empty
/// Favorites tab is a dead end, since the shelf is filled from the
/// composer and has no empty-state call to action of its own. Matches
/// web, where the tab list is built the same way.
struct ShelfTabs: View {
    @Binding var selection: ProfileShelf

    var shelves: [ProfileShelf] = ProfileShelf.allCases

    var body: some View {
        HStack(spacing: 0) {
            ForEach(shelves) { shelf in
                let isSelected = shelf == selection
                Button {
                    selection = shelf
                } label: {
                    Text(shelf.title)
                        .font(Theme.Font.headline)
                        .foregroundStyle(isSelected ? Theme.Color.textPrimary : Theme.Color.textSecondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, Theme.Spacing.xs)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
        }
    }
}

#Preview {
    @Previewable @State var shelf: ProfileShelf = .collection
    return ShelfTabs(selection: $shelf)
        .padding(Theme.Spacing.lg)
}
