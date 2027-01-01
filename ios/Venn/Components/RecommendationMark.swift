import SwiftUI

/// What somebody would tell a friend, as a mark.
///
/// After the choice is made, the symbol is the whole of it — the phrase never
/// appears beside a cover, only on the tile you picked and in the accessible
/// name. That is the point of five thumbs rather than five words: a mark can
/// sit in the corner of artwork, and a sentence cannot.
///
/// The five are one shape at three angles plus a doubling, so the scale is
/// self-ordering. Up is better than down, two is more than one, and sideways
/// is neither. Nobody has to be taught the order, which is the thing five
/// unrelated glyphs could never manage.
///
/// It is deliberately **not** a star and not a heart. ★ means Favorites, ♥
/// means somebody liked a post, 🔖 means Up Next. Venn's own verdict used to
/// borrow the heart for its top tier, which is the whole reason people kept
/// asking what the difference between a heart and a star was. ``RatingLabel``
/// is still the right thing for a *provider's* score out of ten on a media
/// detail page, where a number is genuinely a number.
///
/// SF Symbols has no sideways thumb and no doubled thumb, so those two are
/// composed here: a quarter turn, and a pair in an `HStack`. Checked against
/// the 8,526-symbol catalog rather than assumed.
///
/// Ports `web/components/RecommendationMark.tsx`.
struct RecommendationMark: View {
    let choice: Recommendation
    var size: CGFloat = 14
    /// Labels it as the year's typical answer rather than a single one.
    var isAverage = false
    /// Drops the name, for the one place the mark sits next to the very words
    /// it stands for: the picker's own tiles.
    var isDecorative = false
    /// Overridden to white where the mark sits on artwork rather than on the
    /// page — a scrim is dark in both themes, so the token that follows the
    /// theme is the wrong one there.
    var tint: SwiftUI.Color = Theme.Color.textPrimary

    /// Each thumb in a pair, as a fraction of a single thumb. Two of these
    /// plus the gap read as "two marks" rather than as "one fainter mark",
    /// which is the distinction that has to survive at badge size — it is the
    /// one separating the top tier from the one below it.
    private static let pairScale: CGFloat = 0.62

    private var label: String {
        isAverage ? choice.averagePhrase : choice.phrase
    }

    var body: some View {
        glyph
            .foregroundStyle(tint)
            .modifier(MarkLabel(label: label, isDecorative: isDecorative))
    }

    @ViewBuilder private var glyph: some View {
        switch choice {
        case .dontMiss:
            pair(systemName: "hand.thumbsup")
        case .worthIt:
            thumb(systemName: "hand.thumbsup", size: size)
        case .maybe:
            // A quarter turn, thumb to the right rather than the left: a row
            // reads left to right, and a thumb pointing back the way you came
            // looks like a mistake.
            thumb(systemName: "hand.thumbsup", size: size)
                .rotationEffect(.degrees(90))
        case .notForMe:
            thumb(systemName: "hand.thumbsdown", size: size)
        case .dontBother:
            pair(systemName: "hand.thumbsdown")
        }
    }

    private func thumb(systemName: String, size: CGFloat) -> some View {
        Image(systemName: systemName)
            .font(.system(size: size))
    }

    private func pair(systemName: String) -> some View {
        HStack(spacing: size * 0.06) {
            thumb(systemName: systemName, size: size * Self.pairScale)
            thumb(systemName: systemName, size: size * Self.pairScale)
        }
    }
}

/// Names the mark, or deliberately does not.
///
/// A modifier rather than two branches in `body`, because `accessibilityLabel`
/// and `accessibilityHidden` return different opaque types and a `switch` over
/// them does not type-check without erasing the view.
private struct MarkLabel: ViewModifier {
    let label: String
    let isDecorative: Bool

    func body(content: Content) -> some View {
        if isDecorative {
            content.accessibilityHidden(true)
        } else {
            content.accessibilityLabel(label)
        }
    }
}

#Preview("Light") {
    VStack(alignment: .leading, spacing: Theme.Spacing.md) {
        ForEach(Recommendation.strongestFirst, id: \.self) { choice in
            HStack(spacing: Theme.Spacing.sm) {
                RecommendationMark(choice: choice)
                Text(choice.phrase)
                    .font(Theme.Font.caption)
                    .foregroundStyle(Theme.Color.textSecondary)
            }
        }
        // Badge size, which is the size that matters: the pair has to stay
        // readable as a pair in the corner of a cover.
        HStack(spacing: Theme.Spacing.sm) {
            ForEach(Recommendation.strongestFirst, id: \.self) { choice in
                RecommendationMark(choice: choice, size: 11)
            }
        }
        HStack(spacing: Theme.Spacing.sm) {
            ForEach(Recommendation.strongestFirst, id: \.self) { choice in
                RecommendationMark(choice: choice, tint: .white)
            }
        }
        .padding(Theme.Spacing.sm)
        .background(.black)
    }
    .padding(Theme.Spacing.lg)
}

#Preview("Dark") {
    VStack(alignment: .leading, spacing: Theme.Spacing.md) {
        ForEach(Recommendation.strongestFirst, id: \.self) { choice in
            HStack(spacing: Theme.Spacing.sm) {
                RecommendationMark(choice: choice)
                Text(choice.phrase)
                    .font(Theme.Font.caption)
                    .foregroundStyle(Theme.Color.textSecondary)
            }
        }
    }
    .padding(Theme.Spacing.lg)
    .preferredColorScheme(.dark)
}
