import SwiftUI

/// What somebody said about a thing, shown in the words they said it in.
///
/// venn's rating is a three-way sentiment — Love, Like, Dislike. It used to
/// be *displayed* as "★ 5.0", "★ 3.0" and "★ 1.0", which invented two
/// problems it did not have. A star out of five reads as a score, so "Like"
/// came back as "★ 3.0" and looked like a mediocre review of something the
/// person had actually enjoyed. And a decimal place promised a precision
/// that cannot exist: there are only ever three values.
///
/// So the mark is the glyph the chip offered. Nothing to decode, and input
/// and output finally speak the same language.
///
/// ``RatingLabel`` is still the right thing for a *provider's* score out of
/// ten on a media detail page, where a number is genuinely a number. This is
/// for venn's own ratings only.
///
/// Ports `web/components/SentimentMark.tsx`.
struct SentimentMark: View {
    let choice: ComposerViewModel.RatingChoice
    var size: CGFloat = 14
    /// Labels it as the typical reaction rather than a single one.
    var isAverage = false
    /// Overridden to white where the mark sits on artwork rather than on the
    /// page — a scrim is dark in both themes, so the token that follows the
    /// theme is the wrong one there.
    var tint: SwiftUI.Color = Theme.Color.textPrimary

    private var label: String {
        isAverage ? Self.averageLabel(for: choice) : Self.label(for: choice)
    }

    var body: some View {
        Image(systemName: choice.systemImage)
            .font(.system(size: size))
            .foregroundStyle(tint)
            .accessibilityLabel(label)
    }

    /// How a single reaction reads.
    ///
    /// `nonisolated` because it is a pure mapping from a choice to a word:
    /// a `View` is main-actor isolated, and nothing about looking up a
    /// string needs to be. Keeps it callable from tests and from anything
    /// off the main actor that needs the same vocabulary.
    nonisolated static func label(for choice: ComposerViewModel.RatingChoice) -> String {
        switch choice {
        case .love: "Loved"
        case .like: "Liked"
        case .dislike: "Disliked"
        }
    }

    /// How the same sentiment reads when it stands for a whole year of
    /// them. `nonisolated` for the same reason as ``label(for:)``.
    nonisolated static func averageLabel(for choice: ComposerViewModel.RatingChoice) -> String {
        switch choice {
        case .love: "Mostly loved"
        case .like: "Mostly liked"
        case .dislike: "Mostly disliked"
        }
    }
}

#Preview("Light") {
    VStack(alignment: .leading, spacing: Theme.Spacing.md) {
        ForEach(ComposerViewModel.RatingChoice.allCases, id: \.self) { choice in
            HStack(spacing: Theme.Spacing.sm) {
                SentimentMark(choice: choice)
                Text(SentimentMark.label(for: choice))
                    .font(Theme.Font.caption)
                    .foregroundStyle(Theme.Color.textSecondary)
            }
        }
        SentimentMark(choice: .love, tint: .white)
            .padding(Theme.Spacing.sm)
            .background(.black)
    }
    .padding(Theme.Spacing.lg)
}

#Preview("Dark") {
    VStack(alignment: .leading, spacing: Theme.Spacing.md) {
        ForEach(ComposerViewModel.RatingChoice.allCases, id: \.self) { choice in
            SentimentMark(choice: choice)
        }
    }
    .padding(Theme.Spacing.lg)
    .preferredColorScheme(.dark)
}
