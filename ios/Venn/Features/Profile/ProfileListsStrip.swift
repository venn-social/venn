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
///
/// On somebody else's profile it shows what they have made public — RLS
/// filters the rest, so there is no `is_public` check here to drift from
/// the policy — and drops the All / Make one link, which would lead
/// nowhere.
struct ProfileListsStrip: View {
    let ownerID: UUID
    let service: any ListServicing
    /// Open one list. The host owns the navigation stack, so it decides
    /// where a list goes.
    let onOpen: (UserList) -> Void
    /// Open the Lists screen. Nil on somebody else's profile, where there
    /// is no index of theirs to show and nothing of yours to make.
    var onOpenAll: (() -> Void)?

    @State private var lists: [UserList] = []

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            HStack(alignment: .firstTextBaseline) {
                Text("Lists")
                    .font(Theme.Font.footnote.weight(.semibold))
                    .foregroundStyle(Theme.Color.textPrimary)
                Spacer(minLength: Theme.Spacing.md)
                if let onOpenAll {
                    Button(lists.isEmpty ? "Make one" : "All", action: onOpenAll)
                        .font(Theme.Font.footnote.weight(.semibold))
                        .foregroundStyle(Theme.Color.accent)
                }
            }

            if lists.isEmpty {
                Text(
                    onOpenAll == nil
                        ? "No lists yet."
                        : "Group your logs however you like — a night, a mood, a year."
                )
                .font(Theme.Font.footnote)
                .foregroundStyle(Theme.Color.textSecondary)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: Theme.Spacing.sm) {
                        ForEach(lists) { list in
                            Button {
                                onOpen(list)
                            } label: {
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
        .task(load)
    }

    /// Quiet on failure: see the type's note.
    @Sendable
    private func load() async {
        lists = await (try? service.lists(ownerID: ownerID)) ?? []
    }
}
