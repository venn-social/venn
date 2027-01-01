import SwiftUI

/// A single row in the Explorer search results list.
///
/// The row's own tap is the host's primary action, and the controls beside
/// it are the ones that tap does not cover. In Explorer the tap opens the
/// title's page — "what is this" is the question you came to a search with
/// — so the row carries a **+** to log it instead. The list picker's tap
/// adds to the list and carries neither. The kind glyph on the metadata
/// line says which of the four kinds it is.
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
    /// Log the result without leaving the list. Omitted where the tap
    /// already logs it — the composer's own search — and where logging
    /// makes no sense, as in the list picker.
    var onLog: (() -> Void)?
    /// True while the row's tap is still working. Explorer has to write a
    /// catalog row before there is a page to push, so the tap is not
    /// instant and the row would otherwise look dead.
    var isOpening = false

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
            .disabled(isOpening)
            .opacity(isOpening ? 0.5 : 1)

            if let onLog {
                Button(action: onLog) {
                    Image(systemName: "plus")
                        .font(.body)
                        .foregroundStyle(Theme.Color.textSecondary)
                        .frame(width: 40, height: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Log \(candidate.title)")
                .accessibilityIdentifier("candidate_log")
            }

            if let onSave {
                Button(action: onSave) {
                    Image(systemName: isSaved ? "checkmark" : "bookmark")
                        .font(.body)
                        .foregroundStyle(
                            isSaved ? Theme.Color.accent : Theme.Color.textSecondary
                        )
                        .frame(width: 40, height: 44)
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

    /// Creator and year, or the kind's own noun when the catalog gave
    /// neither — a line that says "book" beats an empty one. Mirrors the
    /// `metadata || kindNoun(kind)` in web's `CandidateList`.
    private var metadata: String {
        [candidate.primaryCreator, candidate.year.map(String.init)]
            .compactMap(\.self)
            .joined(separator: " · ")
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
            Text(candidate.title)
                .font(Theme.Font.body.weight(.medium))
                .foregroundStyle(Theme.Color.textPrimary)
                .lineLimit(1)

            HStack(spacing: 5) {
                // Which of the four this is. An "All" search mixes them and
                // the covers do not say: a film poster and a book jacket
                // are both a portrait rectangle with a title on it, and at
                // thumbnail size a sleeve and a paperback are the same
                // picture. Mirrors web's `MediaKindIcon`.
                Image(systemName: candidate.kind.systemImage)
                    .font(Theme.Font.caption)
                    .foregroundStyle(Theme.Color.textSecondary)
                    .accessibilityLabel(candidate.kind.displayName)
                Text(metadata.isEmpty ? candidate.kind.displayName : metadata)
                    .font(Theme.Font.caption)
                    .foregroundStyle(Theme.Color.textSecondary)
                    .lineLimit(1)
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
        // Explorer's shape: the tap opens the page, so the row logs from
        // the **+** beside it.
        ExplorerSearchResultRow(
            candidate: MediaCandidate(
                title: "Severance",
                primaryCreator: "Dan Erickson",
                year: 2022,
                coverURL: nil,
                overview: nil,
                externalID: "95396",
                externalSource: .tmdb,
                kind: .show
            ),
            onTap: {},
            onSave: {},
            onLog: {}
        )
    }
    .padding()
}
