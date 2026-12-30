import SwiftUI

/// A single row in the Explorer search results list. Tapping the row
/// opens the composer sheet via the `onTap` callback.
///
/// The bookmark is the second half of the row. Saying "I want to read this"
/// used to mean picking the result, waiting for the composer, and then
/// choosing the quieter of two buttons in the row where a confirm/cancel
/// pair normally sits — a flow built around having finished something, used
/// to say you have not started it. The intent belongs on the result.
///
/// Two buttons side by side rather than one inside the other: a button
/// nested in another button's label does not reliably get the tap.
///
/// Mirrors web's `CandidateList`.
struct ExplorerSearchResultRow: View {
    let candidate: MediaCandidate
    let onTap: () -> Void
    /// Save without opening the composer. Omitted where there is nobody to
    /// save it for.
    var onSave: (() -> Void)?
    var isSaved = false

    var body: some View {
        HStack(spacing: 0) {
            Button(action: onTap) {
                HStack(spacing: Theme.Spacing.md) {
                    MediaCoverThumb(kind: candidate.kind, coverURL: candidate.coverURL)
                    details
                    Spacer(minLength: Theme.Spacing.sm)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)

            if let onSave {
                Button(action: onSave) {
                    Image(systemName: isSaved ? "checkmark" : "bookmark")
                        .font(.body)
                        .foregroundStyle(
                            isSaved ? Theme.Color.accent : Theme.Color.textSecondary
                        )
                        .frame(width: 44, height: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .disabled(isSaved)
                // The verb, not the shelf: on a book this reads "Want to
                // read", which is the whole reason the control exists.
                .accessibilityLabel(
                    isSaved ? SavedShelf.onShelfLabel : SavedShelf.wantLabel(for: candidate.kind)
                )
            } else {
                Image(systemName: "plus.circle")
                    .foregroundStyle(Theme.Color.accent)
                    .font(.body)
            }
        }
        .padding(Theme.Spacing.md)
        .background(Theme.Color.surface, in: .rect(cornerRadius: Theme.Radius.sm))
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
            Text(candidate.title)
                .font(Theme.Font.body.weight(.medium))
                .foregroundStyle(Theme.Color.textPrimary)
                .lineLimit(1)

            HStack(spacing: 4) {
                if let creator = candidate.primaryCreator {
                    Text(creator)
                        .font(Theme.Font.caption)
                        .foregroundStyle(Theme.Color.textSecondary)
                        .lineLimit(1)
                }
                if let year = candidate.year {
                    if candidate.primaryCreator != nil {
                        Text("·")
                            .font(Theme.Font.caption)
                            .foregroundStyle(Theme.Color.textSecondary)
                    }
                    Text(verbatim: "\(year)")
                        .font(Theme.Font.caption)
                        .foregroundStyle(Theme.Color.textSecondary)
                }
            }
        }
    }
}

#Preview {
    VStack(spacing: 8) {
        ExplorerSearchResultRow(
            candidate: MediaCandidate(
                title: "Past Lives",
                primaryCreator: "Celine Song",
                year: 2023,
                coverURL: nil,
                overview: "Two childhood sweethearts separated when Nora's family emigrates from South Korea.",
                externalID: "976573",
                externalSource: .tmdb,
                kind: .movie
            )
        ) {}
        ExplorerSearchResultRow(
            candidate: MediaCandidate(
                title: "OK Computer",
                primaryCreator: "Radiohead",
                year: 1997,
                coverURL: nil,
                overview: nil,
                externalID: "f5093c06",
                externalSource: .musicbrainz,
                kind: .album
            )
        ) {}
        ExplorerSearchResultRow(
            candidate: MediaCandidate(
                title: "Piranesi",
                primaryCreator: "Susanna Clarke",
                year: 2020,
                coverURL: nil,
                overview: nil,
                externalID: "OL123W",
                externalSource: .openlibrary,
                kind: .book
            ),
            onTap: {},
            onSave: {}
        )
        ExplorerSearchResultRow(
            candidate: MediaCandidate(
                title: "Piranesi",
                primaryCreator: "Susanna Clarke",
                year: 2020,
                coverURL: nil,
                overview: nil,
                externalID: "OL123W",
                externalSource: .openlibrary,
                kind: .book
            ),
            onTap: {},
            onSave: {},
            isSaved: true
        )
    }
    .padding()
}
