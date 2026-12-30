import type { MediaKind } from "@/lib/media";

/**
 * What to call the shelf of things you mean to get to, and the act of
 * putting something on it.
 *
 * "Watchlist" was the name everywhere, for all four kinds. You do not watch
 * a book, and a reader being offered "Add to Watchlist" for a novel is
 * being told, quietly, that this app was built for films and they are a
 * guest. The database never had the problem — the action is `saved`, which
 * is kind-neutral — so this is only ever a copy layer.
 *
 * Two different strings, because they do two different jobs:
 *
 *  - `wantLabel(kind)` is the *call to action*, and it is per-kind, because
 *    the verb is the whole point. "Want to read" is the phrase a reader
 *    would use.
 *  - `SAVED_SHELF` is the *place*, and it is deliberately not per-kind: one
 *    shelf holds all four, so naming it after any one of them would be the
 *    original mistake again. "Up Next" says when, not what.
 *
 * Ported to iOS as `SavedShelf.swift`. Copy matches across platforms
 * (rule 17).
 */

/** The shelf's name, wherever it is named as a place. */
export const SAVED_SHELF = "Up Next";

const WANT_VERB: Record<MediaKind, string> = {
  movie: "Want to watch",
  show: "Want to watch",
  book: "Want to read",
  album: "Want to listen"
};

/** The call to action, in the verb that fits the thing. */
export function wantLabel(kind: MediaKind): string {
  return WANT_VERB[kind];
}

/** The same thing, once it is already there. */
export function onShelfLabel(): string {
  return `In ${SAVED_SHELF}`;
}

/** What is announced after it lands. */
export const SAVED_CONFIRMATION = `Added to ${SAVED_SHELF}`;
