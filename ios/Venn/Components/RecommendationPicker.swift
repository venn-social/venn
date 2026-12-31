import SwiftUI

/// "Would you recommend it?", in two taps.
///
/// One tap for the answer, one for how strongly — except *Maybe*, which is
/// already the whole answer and ends there. Nobody picks from five at once,
/// because choosing one of five is a ranking problem and people stall on it
/// the same way they stall on 3½ stars versus 4.
///
/// The second tap doubles the thumb you just saw. That is not decoration: the
/// mark this picker produces is assembled by the taps that produce it, so
/// making the choice is also how you learn to read the mark afterwards.
///
/// Opens on the second step when there is already an answer, so changing
/// *Worth It* to *Don't Miss It* is one tap rather than a journey. Tapping the
/// answer you already gave clears it — the same gesture the three chips used,
/// which is why skipping the rating needs no separate control.
///
/// Ports `web/components/RecommendationPicker.tsx`.
struct RecommendationPicker: View {
    @Binding var value: Recommendation?
    /// Tighter type and padding, for the rating editor's sheet.
    var isCompact = false

    /// Nil means "show the three answers". Seeded from the current value so an
    /// editor opens where the choice already is.
    @State private var answer: RecommendationAnswer?

    init(value: Binding<Recommendation?>, isCompact: Bool = false) {
        _value = value
        self.isCompact = isCompact
        _answer = State(initialValue: value.wrappedValue?.answer)
    }

    private var followUps: [Recommendation] {
        answer?.followUps ?? []
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            header
            if followUps.isEmpty {
                answerTiles
            } else {
                followUpTiles
            }
        }
        // Follow a value that arrives from outside.
        //
        // Seeding in `init` is not enough: the composer prefills the rating
        // of a title you logged before, and that read lands a moment after
        // this view has appeared on nil. Without this the tier was set and
        // the picker still showed step one, so the stored answer was
        // invisible and one tap would replace it.
        //
        // The parent's own taps also land here, where they are a no-op: the
        // answer a tier implies is the step you are already on. Which is
        // also why the Back button survives — it changes `answer` without
        // changing `value`, so nothing here fires.
        .onChange(of: value) { _, now in
            answer = now?.answer
        }
    }

    private var header: some View {
        HStack(spacing: Theme.Spacing.xs) {
            if !followUps.isEmpty {
                Button {
                    answer = nil
                } label: {
                    Image(systemName: "chevron.left")
                        .font(Theme.Font.caption.weight(.semibold))
                        .foregroundStyle(Theme.Color.textSecondary)
                }
                .accessibilityLabel(RecommendationCopy.backToAnswers)
            }
            Text(followUps.isEmpty
                ? RecommendationCopy.question
                : RecommendationCopy.intensityQuestion)
                .font(isCompact ? Theme.Font.caption.weight(.semibold) : Theme.Font.title3)
                .foregroundStyle(Theme.Color.textPrimary)
        }
    }

    private var answerTiles: some View {
        HStack(spacing: Theme.Spacing.sm) {
            ForEach(RecommendationAnswer.allCases, id: \.self) { option in
                // Only Maybe is a tier in its own right; Yes and No lead to
                // the pair that follows, so neither is ever "selected".
                let settled = option.settled
                RecommendationTile(
                    tier: option.previewTier,
                    phrase: option.phrase,
                    identifier: "recommendation_answer_\(option.rawValue)",
                    isSelected: settled != nil && value == settled,
                    isCompact: isCompact
                ) {
                    if let settled {
                        value = value == settled ? nil : settled
                    } else {
                        answer = option
                    }
                }
            }
        }
    }

    private var followUpTiles: some View {
        HStack(spacing: Theme.Spacing.sm) {
            ForEach(followUps, id: \.self) { tier in
                RecommendationTile(
                    tier: tier,
                    phrase: tier.phrase,
                    identifier: "recommendation_tier_\(tier.rawValue)",
                    isSelected: value == tier,
                    isCompact: isCompact
                ) {
                    // Re-picking what is already chosen clears the rating back
                    // to an unrated log, and drops to the answers so the next
                    // choice starts from the top.
                    if value == tier {
                        value = nil
                        answer = nil
                    } else {
                        value = tier
                    }
                }
            }
        }
    }
}

/// One tile. Extracted because both steps draw the same thing and rule 16 asks
/// for the shape to leave before it is copied.
private struct RecommendationTile: View {
    let tier: Recommendation
    let phrase: String
    /// Stable across copy changes, so a UI test can tap this tile without
    /// knowing what it says. The composer's chips used to be identified by
    /// their own label — `rating_chip_love` — which is only half a fix: the
    /// identifier moved the moment the word did. See TECH_DEBT row 45.
    let identifier: String
    let isSelected: Bool
    let isCompact: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: Theme.Spacing.xs) {
                RecommendationMark(
                    choice: tier,
                    size: isCompact ? 16 : 22,
                    isDecorative: true,
                    tint: isSelected ? Theme.Color.accent : Theme.Color.textSecondary
                )
                Text(phrase)
                    .font(Theme.Font.caption.weight(.semibold))
                    .foregroundStyle(isSelected ? Theme.Color.accent : Theme.Color.textSecondary)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, isCompact ? Theme.Spacing.sm : Theme.Spacing.md)
            .background(
                isSelected ? Theme.Color.accent.opacity(0.15) : Theme.Color.surface,
                in: .rect(cornerRadius: Theme.Radius.md)
            )
            .overlay(
                RoundedRectangle(cornerRadius: Theme.Radius.md)
                    .stroke(isSelected ? Theme.Color.accent : Color.clear, lineWidth: 1.5)
            )
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(identifier)
        .accessibilityLabel(phrase)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : [.isButton])
    }
}

#Preview("Answers") {
    @Previewable @State var value: Recommendation?
    return RecommendationPicker(value: $value)
        .padding(Theme.Spacing.lg)
}

#Preview("Follow-ups") {
    @Previewable @State var value: Recommendation? = .worthIt
    return RecommendationPicker(value: $value)
        .padding(Theme.Spacing.lg)
}

#Preview("Compact, dark") {
    @Previewable @State var value: Recommendation? = .notForMe
    return RecommendationPicker(value: $value, isCompact: true)
        .padding(Theme.Spacing.lg)
        .preferredColorScheme(.dark)
}
