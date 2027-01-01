import type { PostAction } from "@/lib/feed";
import type { MediaKind } from "@/lib/media";

/**
 * What to call the shelf of things you are part-way through, and the acts of
 * putting something on it and taking it off.
 *
 * A tester asked for "a reading or watching option to show things in
 * progress". The library had two states and no middle — something you mean
 * to get to, and something you are done with — and most of what anybody is
 * actually doing on a given evening is neither.
 *
 * Same split as `savedShelf.ts`, for the same reason:
 *
 *  - `startLabel(kind)` and `startedVerb(kind)` are per-kind, because the
 *    verb is the point. "Start reading" is the phrase a reader would use.
 *  - `PROGRESS_SHELF` is the *place*, and is deliberately not per-kind: one
 *    shelf holds all four. "Now" says when, not what, and sits beside
 *    "Up Next" as the other half of a pair.
 *
 * Ported to iOS as `ProgressShelf.swift`. Copy matches across platforms
 * (rule 17).
 */

/** The shelf's name, wherever it is named as a place. */
export const PROGRESS_SHELF = "Now";

const START_VERB: Record<MediaKind, string> = {
  movie: "Start watching",
  show: "Start watching",
  book: "Start reading",
  album: "Start listening"
};

const STARTED_VERB: Record<MediaKind, string> = {
  movie: "started watching",
  show: "started watching",
  book: "started reading",
  album: "started listening to"
};

/** The call to action, in the verb that fits the thing. */
export function startLabel(kind: MediaKind): string {
  return START_VERB[kind];
}

/** The feed's sentence: "Ada started reading". */
export function startedVerb(kind: MediaKind): string {
  return STARTED_VERB[kind];
}

/**
 * What a post's action reads as in the feed.
 *
 * The other three are the action's own name — "logged", "rated", "saved" —
 * which has always been enough. "started" on its own is not: started what?
 * So that one, and only that one, takes the kind's verb.
 */
export function feedVerb(action: PostAction, kind: MediaKind): string {
  return action === "started" ? startedVerb(kind) : action;
}

/** Taking it off the shelf, which means logging it properly. */
export const FINISH_LABEL = "Finished it";

/** What is announced after it lands. */
export const PROGRESS_CONFIRMATION = `Moved to ${PROGRESS_SHELF}`;

/** The shelf's empty state. */
export const PROGRESS_EMPTY = "Nothing on the go right now.";
