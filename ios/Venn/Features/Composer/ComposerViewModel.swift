import Foundation
import Observation

/// Drives the search → pick → detail → rate → submit flow.
///
/// Lifecycle:
///   1. User types a query  → `search(_:kind:)` debounces and sets `searchState`
///   2. User taps a result  → `pick(_:)` captures `selectedCandidate`
///   3. Detail page: user taps "Add to Watchlist" → `addToWatchlist(authorID:)`
///                   or taps "Log it" → navigates to rating screen
///   4. Rating screen: user picks Love/Like/Dislike (or skips)
///   5. User taps Finish    → `submit(authorID:)` calls the service
@MainActor
@Observable
final class ComposerViewModel {
    // MARK: - State enums

    typealias SearchState = Venn.SearchState<[MediaCandidate]>

    enum SubmitState: Equatable {
        case ready
        case submitting
        case submitted
        case error(ErrorReason)
    }

    typealias ErrorReason = LoadErrorReason

    // The rating vocabulary moved to ``Recommendation``.
    //
    // It was three cases and one mapping when it was nested here. It is now
    // five tiers, two steps, a phrase apiece and a mark apiece, and it is
    // read by the collection's arrangement, the importer and Year in Review,
    // none of which compose anything — so it is a domain type rather than a
    // detail of this view model.

    // MARK: - Observable state

    private(set) var searchState: SearchState = .idle
    private(set) var submitState: SubmitState = .ready

    /// Non-nil once the user taps a search result and the detail sheet opens.
    var selectedCandidate: MediaCandidate?
    /// The tier the user chose on the rating screen. Nil = unrated.
    var ratingChoice: Recommendation?
    /// Optional. Validated + sanitized on submit via `Sanitize.caption`.
    var caption = ""
    /// Whether this is one of the twelve that represent you.
    ///
    /// Separate from `ratingChoice`: the top tier is "I would not miss
    /// this" and Favorites is "this is me", and collapsing them would make
    /// the cap meaningless. Written after the log lands, not with it.
    var starred = false
    /// Whether the Favorites nudge has been waved off for this composition.
    ///
    /// Its own flag rather than reusing `starred`, so "no" hides the
    /// question without also meaning "never" — the control below the
    /// question stays available either way.
    var favoritesPromptDismissed = false
    /// Said when the log landed but Favorites had no room left. The log is
    /// still written; only the star was refused.
    private(set) var favoritesFullMessage: String?
    /// The log this person already has for the picked title, if any.
    ///
    /// ``log`` is an upsert on (author, media), so logging something twice
    /// replaces the first log rather than adding a second. That used to
    /// happen with nothing on screen to say so — see ``RelogNotice``.
    private(set) var existingLog: ExistingLog?

    /// Whether to put the Favorites question on screen.
    ///
    /// Only the top tier earns it. A nudge and not a gate: the control
    /// stays available whatever you answer, because something you merely
    /// called Worth It can still be a favourite.
    var showsFavoritesPrompt: Bool {
        ratingChoice == .dontMiss && !starred && !favoritesPromptDismissed
    }

    /// The catalog row the last successful submit wrote to, so the
    /// confirmation step can offer to add it to a list without looking it
    /// up again. Nil until something has been logged.
    private(set) var loggedMediaID: UUID?
    /// Results already saved from the list, so each row's control can say
    /// so without re-reading the shelf.
    private(set) var savedCandidateIDs: Set<String> = []

    var canSubmit: Bool {
        guard selectedCandidate != nil else { return false }
        guard submitState != .submitting else { return false }
        return true
    }

    // MARK: - Private

    private let service: any ComposerServicing
    private var searchTask: Task<Void, Never>?

    init(service: any ComposerServicing) {
        self.service = service
    }

    // MARK: - Search

    /// Debounced (300 ms) text-search across one or more media kinds.
    /// Pass multiple kinds (e.g. from `.all`) to run parallel searches and merge.
    /// Empty or whitespace-only query resets to `.idle`.
    func search(_ query: String, kinds: [MediaKind]) {
        searchTask?.cancel()
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            searchState = .idle
            return
        }
        searchState = .searching
        searchTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled, let self else { return }
            await performSearch(query: trimmed, kinds: kinds)
        }
    }

    /// Cancels any in-flight search and resets to `.idle`.
    func clearSearch() {
        searchTask?.cancel()
        searchState = .idle
    }

    // MARK: - Pick

    /// Capture the user's selection and reset all action/rating/caption fields.
    func pick(_ candidate: MediaCandidate) {
        selectedCandidate = candidate
        ratingChoice = nil
        caption = ""
        starred = false
        favoritesPromptDismissed = false
        favoritesFullMessage = nil
        existingLog = nil
        submitState = .ready
        // A stale id here would offer to add the *previous* thing to a list.
        loggedMediaID = nil
    }

    /// Open the composer on what is already stored for the picked title.
    ///
    /// Writes only into fields still untouched, because this is a round
    /// trip and the note field is focusable the whole time — arriving a
    /// moment later and overwriting what somebody had started typing would
    /// be the same silent loss this is here to stop.
    ///
    /// A failure is deliberately quiet: not knowing about a previous log
    /// costs the old rating, which is bad, but blocking the log costs the
    /// new one as well, which is worse. Nothing about the composer changes
    /// except that it cannot warn.
    func loadExistingLog(authorID: UUID) async {
        guard let candidate = selectedCandidate else { return }
        guard let found = try? await service.existingLog(
            authorID: authorID,
            candidate: candidate
        ) else { return }
        // The pick may have moved on while this was in flight.
        guard selectedCandidate?.id == candidate.id else { return }

        existingLog = found
        if ratingChoice == nil {
            ratingChoice = found.recommendation
        }
        if caption.isEmpty {
            caption = found.caption ?? ""
        }
        if !starred {
            starred = found.hallPosition != nil
        }
    }

    /// Put a catalog result into `public.media` and return its row id,
    /// without logging anything about it.
    ///
    /// Explorer uses this to open a recommendation's detail page: a catalog
    /// result exists nowhere in our database, so there is no detail page to
    /// push until the row exists. Idempotent on (source, external id).
    func upsertMedia(_ candidate: MediaCandidate) async throws -> UUID {
        try await service.upsertMedia(candidate: candidate)
    }

    /// The catalog row for `candidate`, ready to push onto a navigation
    /// stack, or nil if it could not be written.
    ///
    /// "What is this" is the question that comes before "how was it", and a
    /// search result had no way to answer it: the only thing a row could do
    /// was open the log form. A catalog result has no row in `public.media`
    /// and therefore no page, which is why — so the row is created on the
    /// way, with the same idempotent call logging would make moments later.
    ///
    /// The cost is catalog rows for things people looked at and never
    /// logged. The page is worth more than that is worth avoiding; web made
    /// the same trade in `useOpenCandidate`.
    func mediaForDetail(_ candidate: MediaCandidate) async -> Media? {
        guard let id = try? await upsertMedia(candidate) else { return nil }
        return Media(
            id: id,
            kind: candidate.kind,
            title: candidate.title,
            year: candidate.year,
            primaryCreator: candidate.primaryCreator,
            coverURL: candidate.coverURL,
            externalID: candidate.externalID,
            externalSource: candidate.externalSource,
            createdAt: Date()
        )
    }

    /// Deselect — returns the UI to the search results list.
    func clearPick() {
        selectedCandidate = nil
    }

    // MARK: - Submit

    /// Sanitize the caption, map the rating choice to an action, and submit.
    /// The view listens for `.submitted` to dismiss the sheet.
    func submit(authorID: UUID) async {
        guard let candidate = selectedCandidate, canSubmit else { return }

        let sanitizedCaption: String? = {
            let trimmed = caption.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return nil }
            guard case let .valid(normalized) = Sanitize.caption(trimmed) else { return nil }
            return normalized
        }()

        let (action, numericRating) = Recommendation.postValues(for: ratingChoice)

        submitState = .submitting
        do {
            let post = try await service.log(
                candidate: candidate,
                authorID: authorID,
                action: action,
                rating: numericRating,
                caption: sanitizedCaption
            )
            loggedMediaID = post.mediaID
            // After the log, not with it: a free slot has to be found and
            // the shelf can be full, which is a thing to say rather than a
            // thing to fail the log over. Saved rows are refused by the
            // database, so only a log goes through.
            if starred, action != .saved {
                let placed = try await service.addToFavorites(
                    authorID: authorID,
                    mediaID: post.mediaID,
                    action: action
                )
                if placed.full {
                    favoritesFullMessage = "Logged, but \(FavoritesShelf.full.lowercased())."
                }
            }
            submitState = .submitted
        } catch let error as AppError {
            submitState = .error(LoadErrorReason(error))
        } catch {
            submitState = .error(.unknown)
        }
    }

    /// Put the selected candidate on the saved shelf, with no rating and no
    /// caption.
    ///
    /// Goes through `save`, not `log`: the plain upsert behind `log`
    /// overwrote on conflict, so saying "I want to get to this" about
    /// something already rated demoted the row and threw the rating and the
    /// note away.
    func addToWatchlist(authorID: UUID) async {
        guard let candidate = selectedCandidate else { return }
        await save(candidate: candidate, authorID: authorID)
    }

    /// Save a search result where it sits, without picking it first.
    ///
    /// Saying you have not got to something yet is not a thing that needs a
    /// form, and the saved action used to be reachable only from the bottom
    /// of the composer — in the row where a confirm/cancel pair normally
    /// sits. Mirrors web's `saveCandidate`.
    func save(candidate: MediaCandidate, authorID: UUID) async {
        submitState = .submitting
        do {
            loggedMediaID = try await service.save(candidate: candidate, authorID: authorID)
            savedCandidateIDs.insert(candidate.id)
            submitState = .submitted
        } catch let error as AppError {
            submitState = .error(LoadErrorReason(error))
        } catch {
            submitState = .error(.unknown)
        }
    }

    // MARK: - Private helpers

    /// Ask each kind's catalog, then rank the answers into one list.
    ///
    /// Results used to be appended in *completion* order — `withTaskGroup`
    /// yields whichever request finished first — so the same search put its
    /// results in a different order depending on which network call won the
    /// race. Each group now keeps the slot its kind was asked in, and
    /// ``CandidateRanking`` decides the order from the query and each
    /// catalog's own ranking. See `web/lib/candidateRanking.ts`.
    private func performSearch(query: String, kinds: [MediaKind]) async {
        do {
            if kinds.count == 1, let kind = kinds.first {
                let results = try await service.search(query: query, kind: kind, page: 1)
                searchState = .results(CandidateRanking.rank(query: query, groups: [results]))
            } else {
                // Per-kind failures yield empty results rather than
                // aborting the whole "All" search.
                var groups = [[MediaCandidate]](repeating: [], count: kinds.count)
                let svc = service
                await withTaskGroup(of: (Int, [MediaCandidate]).self) { group in
                    for (index, kind) in kinds.enumerated() {
                        group.addTask {
                            await (index, (try? svc.search(query: query, kind: kind, page: 1)) ?? [])
                        }
                    }
                    for await (index, results) in group {
                        groups[index] = results
                        guard !Task.isCancelled else { return }
                        // Publish as each catalog answers rather than once
                        // the last one has. Waiting for all four made the
                        // slowest provider the speed of the whole search:
                        // TMDB answers in about two seconds and Open
                        // Library can spend its entire deadline, so rows
                        // that were already in hand sat unshown.
                        //
                        // Only when there is something to show — replacing
                        // "Searching…" with an empty-results state while
                        // three catalogs are still talking would say "we
                        // found nothing" before that is known.
                        let sofar = CandidateRanking.rank(query: query, groups: groups)
                        if !sofar.isEmpty {
                            searchState = .results(sofar)
                        }
                    }
                }
                guard !Task.isCancelled else { return }
                // The last word, which is also the only one that may be
                // empty: by here every catalog has had its say.
                searchState = .results(CandidateRanking.rank(query: query, groups: groups))
            }
        } catch let error as AppError {
            searchState = .error(LoadErrorReason(error))
        } catch {
            searchState = .error(.unknown)
        }
    }
}
