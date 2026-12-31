import SwiftUI

/// The control that re-cuts the collection wall.
///
/// A glyph that opens a menu, not a second row of tabs. ``MediaKindFilter``
/// already owns a tab row directly above, and stacking another one turns
/// the top of a profile into a control panel — the wall is the point, so
/// the thing that rearranges it stays out of its way until asked.
///
/// `line.3.horizontal.decrease` rather than an up/down arrow pair: arrows
/// read as "reverse the order", and this picks what the order *is*.
///
/// Mirrors `web/components/LibraryArrangementMenu.tsx`, which is the same
/// glyph opening the same list in the same order.
struct LibraryArrangementMenu: View {
    @Binding var selection: LibraryArrangement
    /// The arrangements this shelf can actually tell apart, from
    /// ``LibraryArrangement/available(for:)``. Fewer than two means there
    /// is nothing to choose between and the control hides itself.
    let available: [LibraryArrangement]

    var body: some View {
        if available.count > 1 {
            Menu {
                Picker("Arrange by", selection: $selection) {
                    ForEach(available) { arrangement in
                        Text(verbatim: arrangement.title).tag(arrangement)
                    }
                }
                .pickerStyle(.inline)
            } label: {
                Image(systemName: "line.3.horizontal.decrease")
                    .font(Theme.Font.footnote.weight(.medium))
                    // Lit while something other than the shelf's own order
                    // is in force, so a rearranged wall always says so
                    // somewhere on screen.
                    .foregroundStyle(
                        selection == .recent ? Theme.Color.textSecondary : Theme.Color.accent
                    )
                    .frame(width: 28, height: 28)
                    .contentShape(.rect)
            }
            // Names the current arrangement, not just the control: a lone
            // glyph tells VoiceOver nothing about what the wall is doing.
            .accessibilityLabel("Arranged by \(selection.title.lowercased()). Change")
            .accessibilityIdentifier("library_arrangement_menu")
        }
    }
}

#Preview("Light") {
    @Previewable @State var arrangement: LibraryArrangement = .recent
    return LibraryArrangementMenu(
        selection: $arrangement,
        available: [.recent, .logged, .rating, .title]
    )
    .padding(Theme.Spacing.lg)
}

#Preview("Dark") {
    @Previewable @State var arrangement: LibraryArrangement = .rating
    return LibraryArrangementMenu(
        selection: $arrangement,
        available: [.recent, .logged, .rating, .title]
    )
    .padding(Theme.Spacing.lg)
    .preferredColorScheme(.dark)
}
