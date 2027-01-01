import SwiftUI

/// A single profile in a list — People search results, follower and
/// following lists, and a title's standings. Avatar, display name, a
/// second line, chevron; tapping pushes the public profile via the
/// enclosing `NavigationLink` or `Button`.
///
/// Takes the three fields it actually renders rather than a whole
/// ``UserProfile``, so a caller holding a standing or a search hit can pass
/// what it has instead of inventing a bio and a language to satisfy the
/// type. ``init(profile:)`` keeps every existing call site unchanged.
struct ProfileRow: View {
    let name: String
    let username: String
    let avatarURL: URL?

    /// Replaces the @handle under the name. The handle is the right second
    /// line when the question is "who is this"; when the row answers
    /// something else — what somebody did with a title — the handle is the
    /// least interesting thing on it.
    var detail: String?

    /// Marks the people who put it on their profile. One glyph, one
    /// meaning: the same star as the one on a cover.
    var starred = false

    init(
        name: String,
        username: String,
        avatarURL: URL?,
        detail: String? = nil,
        starred: Bool = false
    ) {
        self.name = name
        self.username = username
        self.avatarURL = avatarURL
        self.detail = detail
        self.starred = starred
    }

    init(profile: UserProfile) {
        self.init(
            name: profile.displayName ?? profile.username,
            username: profile.username,
            avatarURL: profile.avatarURL
        )
    }

    var body: some View {
        HStack(spacing: Theme.Spacing.md) {
            AvatarBadge(name: name, avatarURL: avatarURL)

            VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
                Text(verbatim: name)
                    .font(Theme.Font.body.weight(.medium))
                    .foregroundStyle(Theme.Color.textPrimary)
                    .lineLimit(1)
                // `verbatim` on the handle because a username is not copy;
                // the detail line is, so it goes through the normal
                // initialiser.
                if let detail {
                    Text(detail)
                        .font(Theme.Font.caption)
                        .foregroundStyle(Theme.Color.textSecondary)
                        .lineLimit(1)
                } else {
                    Text(verbatim: "@\(username)")
                        .font(Theme.Font.caption)
                        .foregroundStyle(Theme.Color.textSecondary)
                        .lineLimit(1)
                }
            }

            Spacer()

            if starred {
                Image(systemName: "star.fill")
                    .font(Theme.Font.caption)
                    .foregroundStyle(Theme.Color.accent)
                    .accessibilityLabel("In their \(FavoritesShelf.name)")
            }

            Image(systemName: "chevron.right")
                .font(.caption)
                .foregroundStyle(Theme.Color.textSecondary)
        }
        .padding(Theme.Spacing.md)
        .background(Theme.Color.surface, in: .rect(cornerRadius: Theme.Radius.sm))
    }
}

#Preview {
    VStack(spacing: 8) {
        ProfileRow(profile: UserProfile(
            id: UUID(),
            username: "maya",
            displayName: "Maya Chen",
            avatarURL: nil,
            bio: nil,
            createdAt: Date()
        ))
        ProfileRow(profile: UserProfile(
            id: UUID(),
            username: "ada_lovelace",
            displayName: nil,
            avatarURL: nil,
            bio: nil,
            createdAt: Date()
        ))
    }
    .padding()
}
