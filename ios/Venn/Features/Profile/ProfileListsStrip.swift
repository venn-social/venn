import SwiftUI

/// The owner's lists, named, on the profile. Mirrors web's
/// `ProfileLists.tsx` (CLAUDE.md rule 17).
///
/// Lists have existed since August and a tester asked for them as a new
/// feature — they were reachable only through the side menu, which is
/// indistinguishable from not existing. The fix is not another tab to tap
/// but the names themselves on the screen people already visit to find
/// their own things.
///
/// Names rather than covers: a cover row would be one query per list on a
/// screen that already makes several, and "girls night" says more about a
/// list than four thumbnails from it do.
///
/// Loads itself rather than being fed by ``ProfileViewModel``: a profile
/// without its lists is a profile, and a failed list query should cost the
/// strip rather than the screen.
struct ProfileListsStrip: View {
    let ownerID: UUID
    let service: any ListServicing
    /// Opens the Lists screen — the profile has no stack of its own to
    /// push a list onto, so the host decides where "All" goes.
    let onOpenAll: () -> Void

    @State private var lists: [UserList] = []

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            HStack(alignment: .firstTextBaseline) {
                Text("Lists")
                    .font(Theme.Font.footnote.weight(.semibold))
                    .foregroundStyle(Theme.Color.textPrimary)
                Spacer(minLength: Theme.Spacing.md)
                Button(lists.isEmpty ? "Make one" : "All", action: onOpenAll)
                    .font(Theme.Font.footnote.weight(.semibold))
                    .foregroundStyle(Theme.Color.accent)
            }

            if lists.isEmpty {
                Text("Group your logs however you like — a night, a mood, a year.")
                    .font(Theme.Font.footnote)
                    .foregroundStyle(Theme.Color.textSecondary)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: Theme.Spacing.sm) {
                        ForEach(lists) { list in
                            Button(action: onOpenAll) {
                                Text(list.title)
                                    .font(Theme.Font.footnote)
                                    .foregroundStyle(Theme.Color.textPrimary)
                                    .lineLimit(1)
                                    .padding(.horizontal, Theme.Spacing.md)
                                    .padding(.vertical, Theme.Spacing.xs)
                                    .background(Theme.Color.surface, in: .capsule)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .scrollClipDisabled()
            }
        }
        .task {
            // Quiet on failure: see the type's note.
            lists = await (try? service.lists(ownerID: ownerID)) ?? []
        }
    }
}
