import SwiftUI

/// The rows and the new-list field — everything inside an add-to-list
/// surface that is not the surface itself.
///
/// Shared by the composer's collapsible panel (``AddToListPicker``) and the
/// feed's sheet (``AddToListSheet``) so the two cannot drift. Each owns its
/// own framing; this owns what is in it. Mirrors web's `AddToListBody.tsx`
/// (CLAUDE.md rule 17).
struct AddToListPanel: View {
    let viewModel: AddToListPickerViewModel

    @State private var newTitle = ""

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            switch viewModel.state {
            case .loading:
                DeferredLoadingView(caption: "Loading your lists…")
            case let .loaded(lists):
                if lists.isEmpty {
                    Text("No lists yet — name one below.")
                        .font(Theme.Font.footnote)
                        .foregroundStyle(Theme.Color.textSecondary)
                } else {
                    ForEach(lists) { list in
                        row(list)
                    }
                }
                newListField
            case let .error(reason):
                ErrorStateView(reason: reason, unknownTitle: "Couldn't load your lists") {
                    Task { await viewModel.load() }
                }
            }

            if let message = viewModel.errorMessage {
                Text(message)
                    .font(Theme.Font.caption)
                    .foregroundStyle(.red)
            }
        }
    }

    /// Make a list and land this in it. Without it the empty state was a
    /// dead end for exactly the person this control is for.
    private var newListField: some View {
        HStack(spacing: Theme.Spacing.sm) {
            TextField("New list", text: $newTitle)
                .font(Theme.Font.callout)
                .textFieldStyle(.plain)
                .submitLabel(.done)
                .onSubmit(submit)
                .accessibilityLabel("New list name")

            Button(viewModel.creating ? "Making…" : "Create", action: submit)
                .font(Theme.Font.footnote.weight(.semibold))
                .foregroundStyle(Theme.Color.accent)
                .disabled(
                    viewModel.creating
                        || viewModel.working != nil
                        || newTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                )
        }
        .padding(.top, Theme.Spacing.xxs)
    }

    private func submit() {
        let title = newTitle
        newTitle = ""
        Task { await viewModel.create(title: title) }
    }

    private func row(_ list: UserList) -> some View {
        let isAdded = viewModel.added.contains(list.id)
        let isWorking = viewModel.working == list.id

        return Button {
            Task { await viewModel.add(to: list) }
        } label: {
            HStack {
                Text(list.title)
                    .font(Theme.Font.callout)
                    .foregroundStyle(Theme.Color.textPrimary)
                    .lineLimit(1)
                Spacer()
                Text(status(isAdded: isAdded, isWorking: isWorking))
                    .font(Theme.Font.footnote)
                    .foregroundStyle(Theme.Color.textSecondary)
            }
        }
        .buttonStyle(.plain)
        .disabled(isAdded || viewModel.working != nil || viewModel.creating)
    }

    private func status(isAdded: Bool, isWorking: Bool) -> LocalizedStringKey {
        if isAdded {
            "Added"
        } else if isWorking {
            "Adding…"
        } else {
            "Add"
        }
    }
}
