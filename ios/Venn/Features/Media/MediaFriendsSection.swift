import SwiftUI

/// The people you follow who have this title, and what each of them did
/// with it. Mirrors web's `MediaFriends.tsx` (CLAUDE.md rule 17).
///
/// This is the other half of the tester's "disjointed" complaint. The app
/// could already tell you a title existed, and could already tell you what
/// you thought of it; what it could never tell you is the thing you open a
/// title to find out — whether anybody you trust has read it, and whether
/// they got anything out of it.
///
/// Renders nothing at all when nobody has it. An empty heading over a
/// blank space says the feature is broken rather than that the question
/// has no answer yet.
struct MediaFriendsSection: View {
    let standings: [FriendStanding]
    let kind: MediaKind
    /// Opens somebody's profile. The host owns the stack.
    let onOpen: (FriendStanding) -> Void

    var body: some View {
        if !standings.isEmpty {
            // Wrapped rather than written as a literal: the heading is a
            // constant shared with web so the two cannot drift apart, and
            // `MediaDetailSection` takes the key type every other section
            // gets for free from its string literal.
            MediaDetailSection(title: LocalizedStringKey(MediaSocial.friendsHeading)) {
                VStack(spacing: Theme.Spacing.sm) {
                    ForEach(standings) { standing in
                        Button {
                            onOpen(standing)
                        } label: {
                            ProfileRow(
                                name: standing.name,
                                username: standing.username,
                                avatarURL: standing.profile.avatarURL,
                                detail: MediaSocial.theirStanding(
                                    action: standing.action,
                                    rating: standing.rating,
                                    kind: kind
                                ),
                                starred: standing.inFavorites
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }
}
