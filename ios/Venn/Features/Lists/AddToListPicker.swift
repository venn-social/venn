import SwiftUI

/// "Also add to a list" — offered after something is logged, so the catalog
/// row already exists and this is a pure append. Mirrors web's
/// `AddToListPicker.tsx` in copy and behaviour (CLAUDE.md rule 17).
///
/// Collapsed until tapped: the lists load on first open rather than on
/// appearance, because most logging sessions never touch a list.
///
/// The feed's version of the same thing is ``AddToListSheet``; both render
/// ``AddToListPanel``.
struct AddToListPicker: View {
    let ownerID: UUID
    /// Must already exist in `public.media` — the caller writes it first.
    let mediaID: UUID
    let service: any ListServicing

    @State private var viewModel: AddToListPickerViewModel?

    var body: some View {
        if let viewModel {
            expanded(viewModel)
        } else {
            Button("Also add to a list") {
                let model = AddToListPickerViewModel(
                    ownerID: ownerID,
                    mediaID: mediaID,
                    service: service
                )
                viewModel = model
                Task { await model.load() }
            }
            .font(Theme.Font.callout.weight(.semibold))
            .foregroundStyle(Theme.Color.accent)
        }
    }

    private func expanded(_ viewModel: AddToListPickerViewModel) -> some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            Text("Add to a list")
                .font(Theme.Font.footnote.weight(.semibold))
                .foregroundStyle(Theme.Color.textPrimary)

            AddToListPanel(viewModel: viewModel)
        }
        .padding(Theme.Spacing.md)
        .background(Theme.Color.surface, in: .rect(cornerRadius: Theme.Radius.md))
    }
}
