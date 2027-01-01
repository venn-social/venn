import SwiftUI

/// Add something to a list from a surface that has no room for a panel.
///
/// The feed's artwork is a tile with a scrim on it; the composer can afford
/// to grow a section underneath itself and the feed cannot, so the same
/// panel arrives over the screen instead of inside it. Mirrors web's
/// `AddToListDialog.tsx` (CLAUDE.md rule 17).
///
/// Sized to its contents rather than filling the screen: a list of four
/// names does not need a full sheet, and the post it came from stays
/// visible behind it.
struct AddToListSheet: View {
    let ownerID: UUID
    /// Must already exist in `public.media`. A feed post's media does.
    let mediaID: UUID
    let mediaTitle: String
    let service: any ListServicing
    let onClose: () -> Void

    @State private var viewModel: AddToListPickerViewModel?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
                    Text(mediaTitle)
                        .font(Theme.Font.footnote)
                        .foregroundStyle(Theme.Color.textSecondary)
                        .lineLimit(1)

                    if let viewModel {
                        AddToListPanel(viewModel: viewModel)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(Theme.Spacing.md)
            }
            .background(Theme.Color.background)
            .navigationTitle("Add to a list")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", action: onClose)
                }
            }
        }
        .presentationDetents([.medium])
        .task {
            guard viewModel == nil else { return }
            let model = AddToListPickerViewModel(
                ownerID: ownerID,
                mediaID: mediaID,
                service: service
            )
            viewModel = model
            await model.load()
        }
    }
}
