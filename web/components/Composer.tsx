"use client";

import { useRouter } from "next/navigation";
import { useEffect, useState } from "react";
import { AddToListPicker } from "@/components/AddToListPicker";
import { CandidateList } from "@/components/CandidateList";
import { ChevronLeftIcon, StarIcon } from "@/components/Icon";
import { searchKindsFor, type ExploreCategory } from "@/components/CategoryChips";
import { SearchPanel } from "@/components/SearchPanel";
import { RecommendationPicker } from "@/components/RecommendationPicker";
import { rankCandidates } from "@/lib/candidateRanking";
import type { MediaCandidate } from "@/lib/catalog/types";
import {
  createPost,
  fetchExistingLog,
  isRateLimited,
  upsertMedia,
  type ExistingLog
} from "@/lib/compose";
import type { MediaKind } from "@/lib/media";
import {
  ratingToRecommendation,
  recommendationToPost,
  type Recommendation
} from "@/lib/recommendation";
import { sanitizeCaption } from "@/lib/sanitize";
import {
  ADD_TO_FAVORITES,
  FAVORITES,
  FAVORITES_FULL,
  IN_FAVORITES
} from "@/lib/favoritesShelf";
import { addToHall } from "@/lib/hallOfFame";
import { saveCandidate, saveToWatchlist } from "@/lib/library";
import { RELOG_EXPLANATION, RELOG_SUBMIT, relogHeading } from "@/lib/relog";
import { wantLabel } from "@/lib/savedShelf";
import { createClient } from "@/lib/supabase/client";
import { useOpenCandidate } from "@/lib/useOpenCandidate";

/** The tab that owns a kind, for callers that arrive with one already. */
function categoryForKind(kind: MediaKind): ExploreCategory {
  switch (kind) {
    case "movie":
      return "movies";
    case "show":
      return "tv";
    case "album":
      return "music";
    default:
      return "books";
  }
}

const SEARCH_DEBOUNCE_MS = 350;

/**
 * The log flow, porting ComposerViewModel: search a catalog, pick something,
 * then either save it for later or rate and caption it.
 */
export function Composer({
  userId,
  initialKind = "movie",
  initialQuery = "",
  initialPicked = null,
  onDone
}: {
  userId: string;
  initialKind?: MediaKind;
  initialQuery?: string;
  /** Opened for a title that is already decided — skips straight to the form. */
  initialPicked?: MediaCandidate | null;
  /** Called when the composer has finished its job, so a host can close it. */
  onDone?: () => void;
}) {
  const router = useRouter();
  const { open: openCandidate } = useOpenCandidate();
  // Read once as initial state rather than synced: Explorer links here with
  // a prefill, but after that the composer owns its own state.
  const [category, setCategory] = useState<ExploreCategory>(categoryForKind(initialKind));
  const [query, setQuery] = useState(initialQuery);
  const [candidates, setCandidates] = useState<MediaCandidate[]>([]);
  const [searching, setSearching] = useState(false);
  const [picked, setPicked] = useState<MediaCandidate | null>(initialPicked);
  const [rating, setRating] = useState<Recommendation | null>(null);
  const [caption, setCaption] = useState("");
  /** Put it on the profile as well as in the collection. */
  const [starred, setStarred] = useState(false);
  /** Answered "not this one" for this composition. Reset with everything else. */
  const [promptDismissed, setPromptDismissed] = useState(false);
  const [submitting, setSubmitting] = useState(false);
  const [error, setError] = useState("");
  /**
   * The log this person already has for the picked title, if any.
   *
   * A post is one row per (author, media), so logging something twice
   * replaces the first log rather than adding a second. That used to happen
   * with nothing on screen to say so — see `@/lib/relog`.
   */
  const [existing, setExisting] = useState<ExistingLog | null>(null);
  /**
   * Results saved straight from the list, so each control can say so
   * without re-reading the shelf. Keyed by candidate id, which already
   * carries source and kind.
   */
  const [savedCandidateIds, setSavedCandidateIds] = useState<ReadonlySet<string>>(new Set());
  const [savingCandidateId, setSavingCandidateId] = useState<string | null>(null);
  // Set once something is logged — the media row now exists, so it can go
  // straight into a list without another catalog round trip.
  const [logged, setLogged] = useState<{ mediaId: string; action: "log" | "watchlist" } | null>(
    null
  );

  /**
   * Start a composition about `candidate`.
   *
   * Resets the form first. `setPicked` alone left the last thing's tier,
   * note and star in place, so going back and picking something else
   * carried an opinion over to a title nobody had said it about. The
   * effect below then fills it in from what is actually stored, if
   * anything is.
   */
  function choose(candidate: MediaCandidate) {
    setPicked(candidate);
    setExisting(null);
    setRating(null);
    setCaption("");
    setStarred(false);
    setPromptDismissed(false);
    setError("");
  }

  /**
   * Open the composer on what is already stored for this title.
   *
   * Writes only into fields still untouched, because the read is a round
   * trip and the note box is focusable the whole time — arriving a moment
   * later and overwriting what somebody had started typing would be the
   * same silent loss this is here to stop.
   *
   * A failure is deliberately quiet: not knowing about a previous log
   * costs the old rating, which is bad, but blocking the log costs the new
   * one as well, which is worse.
   */
  useEffect(() => {
    if (!picked) return;
    let cancelled = false;

    void fetchExistingLog(createClient(), { authorId: userId, candidate: picked })
      .then((found) => {
        if (cancelled || !found) return;
        setExisting(found);
        setRating((current) => current ?? ratingToRecommendation(found.rating));
        setCaption((current) => (current === "" ? (found.caption ?? "") : current));
        setStarred((current) => current || found.hallPosition !== null);
      })
      .catch(() => {
        // Nothing to say. The composer still works; it just cannot warn.
      });

    return () => {
      cancelled = true;
    };
  }, [picked, userId]);

  /**
   * Save a result where it sits. No rating, no caption, no composer — you
   * are saying you have not got to this yet, which is not a thing that
   * needs a form.
   */
  async function save(candidate: MediaCandidate) {
    setSavingCandidateId(candidate.id);
    setError("");
    try {
      await saveCandidate(createClient(), { authorId: userId, candidate });
      setSavedCandidateIds((was) => new Set(was).add(candidate.id));
      // The shelf this landed on is on another screen, so the row has to
      // be what says it worked.
      router.refresh();
    } catch (caught) {
      setError(
        isRateLimited(caught)
          ? "You're doing that a lot — give it a moment."
          : "Could not save that. Try again."
      );
    } finally {
      setSavingCandidateId(null);
    }
  }

  const trimmedQuery = query.trim();
  // Derived, not stored: an empty query means "show nothing" regardless of
  // what the last search returned. Clearing this from inside the effect
  // would be a synchronous setState in an effect body, which React 19's
  // set-state-in-effect rule rejects.
  const visibleCandidates = trimmedQuery.length === 0 ? [] : candidates;

  // The effect owns only the debounced fetch; it writes state from the
  // timer callback, never synchronously in the body.
  useEffect(() => {
    const trimmed = query.trim();
    if (trimmed.length === 0) return;

    const timer = setTimeout(async () => {
      setSearching(true);
      try {
        // "All" covers four kinds, so this is one request each rather than
        // one request — the same shape Explorer uses for the same tabs.
        const kinds = searchKindsFor(category);
        const responses = await Promise.all(
          kinds.map(async (mediaKind) => {
            const response = await fetch(
              `/api/catalog/search?kind=${mediaKind}&q=${encodeURIComponent(trimmed)}`
            );
            const json = await response.json();
            if (!response.ok) throw new Error(json.error ?? "Search failed.");
            return (json.candidates ?? []) as MediaCandidate[];
          })
        );
        // Ranked, not concatenated: four catalogs each answered
        // separately, and the order they resolved in is not information.
        setCandidates(rankCandidates(trimmed, responses));
        setError("");
      } catch (searchError) {
        setCandidates([]);
        setError(searchError instanceof Error ? searchError.message : "Search failed.");
      } finally {
        setSearching(false);
      }
    }, SEARCH_DEBOUNCE_MS);

    return () => clearTimeout(timer);
  }, [query, category]);

  async function submit(action: "log" | "watchlist") {
    if (!picked) return;
    setError("");

    let captionValue: string | null = null;
    if (action === "log" && caption.trim().length > 0) {
      const result = sanitizeCaption(caption);
      if (!result.valid) {
        setError("Captions max out at 500 characters.");
        return;
      }
      captionValue = result.value;
    }

    const { action: postAction, rating: numericRating } =
      action === "watchlist"
        ? { action: "saved" as const, rating: null }
        : recommendationToPost(rating);

    setSubmitting(true);
    try {
      const supabase = createClient();
      const mediaId = await upsertMedia(supabase, picked);
      if (action === "watchlist") {
        // Insert-if-absent, not a plain upsert. `createPost` overwrites on
        // conflict, so saying "I want to get to this" about something you
        // had already rated demoted the row to `saved` and threw away the
        // rating and the note with it — the same accident `saveToWatchlist`
        // has guarded against from the feed since it was written.
        await saveToWatchlist(supabase, { authorId: userId, mediaId });
      } else {
        await createPost(supabase, {
          authorId: userId,
          mediaId,
          action: postAction,
          rating: numericRating,
          caption: captionValue
        });
      }
      // Stay put and offer the list step rather than bouncing to the
      // feed: logging and listing are the same thought, and sending the
      // user away makes them navigate back to finish it.
      // Starring is a second write rather than a column on the first: the
      // free slot has to be found, and the hall can be full, which is a
      // thing to say rather than a thing to fail on.
      if (starred && action === "log") {
        const placed = await addToHall(supabase, {
          authorId: userId,
          mediaId,
          standing: { postId: "", action: postAction, rating: null, hallPosition: null }
        });
        if (placed.full) {
          setError(`Logged, but ${FAVORITES_FULL.toLowerCase()}.`);
        }
      }

      setLogged({ mediaId, action });
      router.refresh();
    } catch (submitError) {
      setError(
        isRateLimited(submitError)
          ? "You're logging very fast — give it a moment."
          : "Couldn't save that. Please try again."
      );
    } finally {
      setSubmitting(false);
    }
  }

  if (logged && picked) {
    return (
      <div className="flex flex-col gap-4">
        <div className="flex flex-col gap-1">
          <h1 className="text-xl font-semibold text-(--color-text-primary)">
            {logged.action === "watchlist" ? "Saved" : "Logged"}
          </h1>
          <p className="text-(--color-text-secondary)">{picked.title}</p>
        </div>

        {/* The log succeeded and the star did not, which is a caveat rather
            than a failure — so it belongs here, on the confirmation, not on
            the form that has already been left behind. */}
        {error && <p className="text-sm text-red-500">{error}</p>}

        <AddToListPicker userId={userId} mediaId={logged.mediaId} />

        <div className="flex gap-3">
          <button
            type="button"
            // In a sheet, Done means "put this away and give me back the
            // page I was on". Only the standalone route has nowhere to
            // return to, and there the feed is the right destination.
            onClick={() => (onDone ? onDone() : router.push("/feed"))}
            className="rounded-pill bg-(--color-accent) px-4 py-2 font-semibold text-(--color-on-accent)"
          >
            Done
          </button>
          <button
            type="button"
            onClick={() => {
              // Back to a clean search for the next thing.
              setLogged(null);
              setPicked(null);
              setExisting(null);
              setRating(null);
              setStarred(false);
              setPromptDismissed(false);
              setCaption("");
              setQuery("");
            }}
            className="px-2 py-2 font-semibold text-(--color-text-secondary) hover:text-(--color-text-primary)"
          >
            Log another
          </button>
        </div>
      </div>
    );
  }

  if (picked) {
    return (
      <div className="flex flex-col gap-4">
        <button
          type="button"
          onClick={() => {
            setPicked(null);
            setExisting(null);
          }}
          aria-label="Back"
          className="-ml-1.5 self-start rounded-pill p-1.5 text-(--color-text-secondary) hover:text-(--color-text-primary)"
        >
          <ChevronLeftIcon size={20} />
        </button>

        <h1 className="text-xl font-semibold text-(--color-text-primary)">{picked.title}</h1>

        {/* You have been here before.

            Quiet rather than alarming: the form below is already filled in
            with what is stored, so this is describing what you are looking
            at, not warning you about something about to happen to it. A
            modal would ask you to remember what you said, which is the
            thing you arrived having forgotten. */}
        {existing && (
          <div
            role="status"
            className="flex flex-col gap-0.5 rounded-md border border-(--color-separator) bg-(--color-surface) p-3"
          >
            <p className="text-sm font-semibold text-(--color-text-primary)">
              {relogHeading(existing.loggedAt)}
            </p>
            <p className="text-sm text-(--color-text-secondary)">{RELOG_EXPLANATION}</p>
          </div>
        )}

        <RecommendationPicker value={rating} onChange={setRating} />

        {/* The question the top tier earns.

            Picking "Don't Miss It" is the strongest thing you can say about a
            thing, so it is the one moment worth asking whether this is also
            one of the twelve that represent you. It is a nudge and not a gate:
            the control below stays available whatever you answered, because
            something you merely thought was Worth It can still be a favourite.

            Dismissing it hides it for this composition only. Nothing is
            written either way until Log. */}
        {rating === "dontMiss" && !starred && !promptDismissed && (
          <div className="flex flex-col gap-2 rounded-md border border-(--color-accent)/40 bg-(--color-accent)/5 p-3">
            <p className="text-sm font-semibold text-(--color-text-primary)">
              {`One of your ${FAVORITES}?`}
            </p>
            <div className="flex items-center gap-3">
              <button
                type="button"
                onClick={() => setStarred(true)}
                className="flex items-center gap-1.5 rounded-pill bg-(--color-accent) py-1.5 pl-2.5 pr-3.5 text-sm font-semibold text-(--color-on-accent)"
              >
                <StarIcon size={14} filled />
                {ADD_TO_FAVORITES}
              </button>
              <button
                type="button"
                onClick={() => setPromptDismissed(true)}
                className="text-sm font-semibold text-(--color-text-secondary) hover:text-(--color-text-primary)"
              >
                Not this one
              </button>
            </div>
          </div>
        )}

        {/* Starring is a statement about you, not about the thing.
            It used to sit in the rating row, separated only by `ml-auto` —
            same row, same pill, same size as the three sentiment chips, so
            it read as a fourth way to rate and people asked what the star
            meant. It is its own row now, and it says what it does in words
            rather than leaving a glyph to carry the whole meaning.

            Log only: the database refuses to keep something you have not
            got to yet in a hall of things you loved, so the saved shelf
            ignores it. */}
        <button
          type="button"
          aria-pressed={starred}
          onClick={() => setStarred((was) => !was)}
          className={
            starred
              ? "flex items-center gap-2 self-start rounded-pill bg-(--color-accent) py-2 pl-3 pr-4 text-sm font-semibold text-(--color-on-accent)"
              : "flex items-center gap-2 self-start rounded-pill border border-(--color-separator) py-2 pl-3 pr-4 text-sm font-semibold text-(--color-text-secondary) hover:text-(--color-text-primary)"
          }
        >
          <StarIcon size={16} filled={starred} />
          {starred ? IN_FAVORITES : ADD_TO_FAVORITES}
        </button>

        <textarea
          value={caption}
          onChange={(event) => setCaption(event.target.value)}
          placeholder="Add a note"
          rows={2}
          className="resize-none border-b border-(--color-separator) bg-transparent py-2 text-(--color-text-primary) outline-none placeholder:text-(--color-text-secondary) focus:border-(--color-text-secondary)"
        />

        {error && <p className="text-sm text-red-500">{error}</p>}

        <div className="flex gap-3">
          <button
            type="button"
            disabled={submitting}
            onClick={() => void submit("log")}
            className="rounded-pill bg-(--color-accent) px-4 py-2 font-semibold text-(--color-on-accent) disabled:opacity-50"
          >
            {submitting ? "Saving…" : existing ? RELOG_SUBMIT : "Log"}
          </button>
          <button
            type="button"
            disabled={submitting}
            onClick={() => void submit("watchlist")}
            className="px-2 py-2 font-semibold text-(--color-text-secondary) hover:text-(--color-text-primary) disabled:opacity-50"
          >
            {wantLabel(picked.kind)}
          </button>
        </div>
      </div>
    );
  }

  return (
    <div className="flex flex-col gap-4">
      <SearchPanel
        category={category}
        onCategoryChange={setCategory}
        query={query}
        onQueryChange={setQuery}
        placeholder="Search for anything"
        // No "people" tab: you cannot log a person, and the tab would lead
        // somewhere with nothing to do.
        exclude={["people"]}
      />

      {error && <p className="text-sm text-red-500">{error}</p>}

      {searching && visibleCandidates.length === 0 && (
        <p className="text-(--color-text-secondary)">Searching…</p>
      )}

      {!searching && trimmedQuery.length > 0 && visibleCandidates.length === 0 && !error && (
        <p className="text-(--color-text-secondary)">Nothing found for that.</p>
      )}

      <CandidateList
        candidates={visibleCandidates}
        onPick={choose}
        // The row opens the form, so reading about something first needs
        // its own control — "what is this" is the question that comes
        // before "how was it", and the composer could not answer it.
        onDetails={(candidate) => void openCandidate(candidate)}
        onSave={(candidate) => void save(candidate)}
        savedIds={savedCandidateIds}
        savingId={savingCandidateId}
      />
    </div>
  );
}
