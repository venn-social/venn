import SwiftUI

/// What a shelf adds up to, above the wall it describes. Mirrors web's
/// `LibraryStats.tsx` (CLAUDE.md rule 17).
///
/// Symbols rather than words, because the same four glyphs already label
/// kinds everywhere else and the same five marks already carry a verdict on
/// every cover. A legend would be teaching a vocabulary the reader has seen
/// on every screen of the app.
///
/// The host decides when to show it — on "All" only, since narrowed to one
/// kind the breakdown is the total restated. Below ``LibraryStats/minimum``
/// it renders nothing at all.
struct LibraryStatsView: View {
    let items: [LibraryItem]

    var body: some View {
        if items.count >= LibraryStats.minimum {
            let stats = LibraryStats(items: items)

            VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
                HStack(alignment: .firstTextBaseline, spacing: Theme.Spacing.md) {
                    HStack(alignment: .firstTextBaseline, spacing: Theme.Spacing.xxs) {
                        Text(verbatim: "\(stats.total)")
                            .font(Theme.Font.title3.weight(.semibold))
                            .foregroundStyle(Theme.Color.textPrimary)
                            .monospacedDigit()
                        Text("in all")
                            .font(Theme.Font.footnote)
                            .foregroundStyle(Theme.Color.textSecondary)
                    }

                    Spacer(minLength: 0)

                    HStack(spacing: Theme.Spacing.md) {
                        ForEach(stats.byKind) { entry in
                            Label {
                                Text(verbatim: "\(entry.count)")
                                    .font(Theme.Font.footnote)
                                    .monospacedDigit()
                            } icon: {
                                Image(systemName: entry.kind.systemImage)
                                    .font(Theme.Font.footnote)
                            }
                            .foregroundStyle(Theme.Color.textSecondary)
                            .accessibilityLabel("\(entry.count) \(entry.kind.pluralDisplayName)")
                        }
                    }
                }

                if !stats.mix.isEmpty {
                    HStack(spacing: Theme.Spacing.md) {
                        ForEach(stats.mix) { entry in
                            HStack(spacing: Theme.Spacing.xxs) {
                                RecommendationMark(choice: entry.choice, size: 15)
                                Text(verbatim: "\(entry.count)")
                                    .font(Theme.Font.footnote)
                                    .monospacedDigit()
                            }
                            .foregroundStyle(Theme.Color.textSecondary)
                            .accessibilityLabel("\(entry.count) \(entry.choice.phrase)")
                        }

                        Spacer(minLength: 0)

                        if let verdict = stats.verdictSummary {
                            Text(verdict)
                                .font(Theme.Font.footnote.weight(.medium))
                                .foregroundStyle(Theme.Color.textPrimary)
                        }
                    }
                }
            }
            .padding(Theme.Spacing.md)
            .background(Theme.Color.surface, in: .rect(cornerRadius: Theme.Radius.sm))
        }
    }
}
