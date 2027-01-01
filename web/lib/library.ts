import type { SupabaseClient } from "@supabase/supabase-js";
import type { MediaCandidate } from "@/lib/catalog/types";
import { upsertMedia } from "@/lib/compose";
import { toMedia, type Media, type MediaKind, type MediaRow } from "@/lib/media";
import type { PostAction } from "@/lib/feed";
import { sanitizeCaption } from "@/lib/sanitize";

/**
 * A post joined with its media — the building block for both the watchlist
 * (`saved`) and the collection (`logged` / `rated`). Ports
 * ios/Venn/Models/LibraryItem.swift and the queries behind
 * ProfileService.watchlist(for:kind:) / collection(for:kind:).
 */
export interface LibraryItem {
  id: string;
  action: PostAction;
  rating: number | null;
  /** The note, so the editor can open on what is actually stored. */
  caption: string | null;
  createdAt: Date;
  /**
   * Where this sits in Favorites, or null if it is not one.
   *
   * Carried on every library item, not just the Favorites shelf, because the
   * collection wall badges its favourites with a star — you asked which ones
   * you had marked, and the answer has to be visible on the wall itself
   * rather than only on a separate tab.
   */
  hallPosition: number | null;
  media: Media;
}

export interface LibraryItemRow {
  id: string;
  action: PostAction;
  rating: number | null;
  caption: string | null;
  created_at: string;
  /**
   * Optional on the wire, required on the item. Every select asks for it, but
   * a row built by hand or returned by an older cached query will not have
   * it — and a missing favourite badge is the right failure there, not a
   * crash. `toLibraryItem` coalesces it.
   */
  hall_position?: number | null;
  media: MediaRow;
}

/** Things the user has consumed. Mirrors ProfileService.collection. */
export const COLLECTION_ACTIONS: readonly PostAction[] = ["logged", "rated"];
/** Things the user intends to consume. Mirrors ProfileService.watchlist. */
export const WATCHLIST_ACTIONS: readonly PostAction[] = ["saved"];
/**
 * Things the user is part-way through. Mirrors ProfileService.inProgress.
 *
 * Its own action rather than a flag on `saved`, so the three shelves stay
 * disjoint and nothing has to decide which of two columns to believe.
 */
export const PROGRESS_ACTIONS: readonly PostAction[] = ["started"];
/**
 * Everything that is not finished.
 *
 * What a promotion to `logged` is allowed to overwrite. Spelled out rather
 * than written as `<> 'logged'` so that the next action added to the enum
 * has to be considered rather than silently swept up.
 */
export const UNFINISHED_ACTIONS: readonly PostAction[] = ["saved", "started"];

export function toLibraryItem(row: LibraryItemRow): LibraryItem | null {
  const media = toMedia(row.media);
  if (!media) return null;

  return {
    id: row.id,
    action: row.action,
    rating: row.rating,
    caption: row.caption,
    createdAt: new Date(row.created_at),
    hallPosition: row.hall_position ?? null,
    media
  };
}

/**
 * The author's posts with the given actions, joined with media, newest
 * first, optionally scoped to one kind.
 *
 * `media!inner` makes the join inner, so filtering the embedded
 * `media.kind` restricts the parent rows — that's what lets the kind filter
 * run server-side instead of fetching every kind and discarding most of it
 * in the client (the fix recorded as tech-debt row 2 on iOS).
 */
async function libraryItems(
  client: SupabaseClient,
  userId: string,
  actions: readonly PostAction[],
  kind?: MediaKind
): Promise<LibraryItem[]> {
  let query = client
    .from("posts")
    .select("id, action, rating, caption, created_at, hall_position, media!inner(*)")
    .eq("author_id", userId)
    .in("action", actions as PostAction[]);

  if (kind) {
    query = query.eq("media.kind", kind);
  }

  // Curated first, then everything never placed, newest-first among itself.
  // Matches the index and iOS's ProfileService ordering exactly.
  const { data, error } = await query
    .order("position", { ascending: true, nullsFirst: false })
    .order("created_at", { ascending: false });
  if (error) throw error;

  return ((data ?? []) as unknown as LibraryItemRow[])
    .map(toLibraryItem)
    .filter((item): item is LibraryItem => item !== null);
}

export function fetchCollection(
  client: SupabaseClient,
  userId: string,
  kind?: MediaKind
): Promise<LibraryItem[]> {
  return libraryItems(client, userId, COLLECTION_ACTIONS, kind);
}

export function fetchWatchlist(
  client: SupabaseClient,
  userId: string,
  kind?: MediaKind
): Promise<LibraryItem[]> {
  return libraryItems(client, userId, WATCHLIST_ACTIONS, kind);
}

export function fetchInProgress(
  client: SupabaseClient,
  userId: string,
  kind?: MediaKind
): Promise<LibraryItem[]> {
  return libraryItems(client, userId, PROGRESS_ACTIONS, kind);
}

/**
 * Delete one of your own posts, removing the item from the shelf it sits on.
 *
 * Ports ProfileService.removeFromLibrary. RLS refuses a delete that is not
 * the author's, so this is safe to call optimistically; the app only ever
 * surfaces the control on your own profile.
 */
export async function removeFromLibrary(client: SupabaseClient, postId: string): Promise<void> {
  const { error } = await client.from("posts").delete().eq("id", postId);
  if (error) throw error;
}

/**
 * Change the rating on a post you already have.
 *
 * Only touches action and rating — the caption and the media it points at
 * stay as they were. The BEFORE UPDATE trigger moves created_at forward, so
 * a re-rate resurfaces in friends' feeds rather than staying buried at the
 * moment you first logged it.
 */
export async function updatePostRating(
  client: SupabaseClient,
  postId: string,
  options: { action: PostAction; rating: number | null }
): Promise<void> {
  const { error } = await client
    .from("posts")
    .update({ action: options.action, rating: options.rating })
    .eq("id", postId);
  if (error) throw error;
}

/**
 * Change the note on a post you already have.
 *
 * Captions were write-once: the composer set one when you logged something
 * and nothing could touch it afterwards, which is most of "there doesn't
 * seem to be a way for me to edit what I have already logged". Comments on
 * a post have been editable since `editable_comments`; the post's own note
 * was the gap.
 *
 * Only the caption. Rating goes through `updatePostRating`, and keeping
 * them apart is what stops an edit to a note from moving `created_at`: the
 * `posts_touch_on_state_change` trigger fires on action and rating only, so
 * fixing a typo does not resurface a year-old log in everyone's feed or
 * rewrite the date it was logged on.
 *
 * An empty caption clears it rather than failing. Same reading as the
 * composer's, and `posts_caption_length` allows null — removing a note you
 * no longer want is an edit, not an error.
 */
export async function updatePostCaption(
  client: SupabaseClient,
  postId: string,
  caption: string
): Promise<void> {
  let value: string | null = null;
  if (caption.trim().length > 0) {
    const result = sanitizeCaption(caption);
    if (!result.valid) throw new CaptionTooLongError();
    value = result.value;
  }

  const { error } = await client.from("posts").update({ caption: value }).eq("id", postId);
  if (error) throw error;
}

/** A caption past the 500 the column allows. */
export class CaptionTooLongError extends Error {
  constructor() {
    super("Caption too long");
    this.name = "CaptionTooLongError";
  }
}

/**
 * Put someone else's feed item on your own watchlist.
 *
 * `ignoreDuplicates` matters: posts is unique on (author_id, media_id), so a
 * plain upsert would overwrite a row you already have — quietly demoting a
 * film you rated five stars back to "saved". Doing nothing when a row
 * exists is the only safe behaviour here.
 */
export async function saveToWatchlist(
  client: SupabaseClient,
  options: { authorId: string; mediaId: string }
): Promise<void> {
  const { error } = await client.from("posts").upsert(
    {
      author_id: options.authorId,
      media_id: options.mediaId,
      action: "saved" as PostAction,
      rating: null,
      caption: null
    },
    { onConflict: "author_id,media_id", ignoreDuplicates: true }
  );
  if (error) throw error;
}

/**
 * Log someone else's feed item into your own collection.
 *
 * Two statements, not one upsert. The plain upsert this replaces wrote
 * `rating: null, caption: null` over whatever was already there, so tapping
 * the tick on a film you had rated "Love" with a caption silently threw
 * both away and demoted the row to a bare log. `saveToWatchlist` already
 * guards against the same accident in the other direction; this is the
 * missing half of that guard.
 *
 * So: insert if you have nothing for this item, and otherwise promote only
 * a watchlist row. Anything you have already consumed is left exactly as it
 * is — tapping "log" on it is a no-op, which is the only sane reading of
 * logging something that is already logged.
 *
 * Both statements are safe in any order and safe to repeat, so two
 * concurrent taps cannot interleave into a lost rating.
 */
export async function logFromFeed(
  client: SupabaseClient,
  options: { authorId: string; mediaId: string }
): Promise<void> {
  const { error: insertError } = await client.from("posts").upsert(
    {
      author_id: options.authorId,
      media_id: options.mediaId,
      action: "logged" as PostAction,
      rating: null,
      caption: null
    },
    { onConflict: "author_id,media_id", ignoreDuplicates: true }
  );
  if (insertError) throw insertError;

  // Only an unfinished row is promoted. The `action` filter is what
  // protects an existing rating and caption; without it this is the old bug
  // again. Both unfinished states count: something you are half-way through
  // is exactly the thing you are most likely to log from the feed.
  const { error: promoteError } = await client
    .from("posts")
    .update({ action: "logged" as PostAction })
    .eq("author_id", options.authorId)
    .eq("media_id", options.mediaId)
    .in("action", UNFINISHED_ACTIONS as PostAction[]);
  if (promoteError) throw promoteError;
}

/**
 * Up Next → Now. You have picked it up.
 *
 * Guarded on the action it is moving *from*, not just the row id: a shelf
 * rendered a minute ago may be describing a row another tab has since
 * moved, and a guard that fails is better than one that silently demotes a
 * finished log back to in-progress.
 */
export async function startItem(client: SupabaseClient, postId: string): Promise<void> {
  const { error } = await client
    .from("posts")
    .update({ action: "started" as PostAction })
    .eq("id", postId)
    .eq("action", "saved" as PostAction);
  if (error) throw error;
}

/**
 * Now → Collection. You got to the end.
 *
 * Leaves the rating alone. Most things are finished without an opinion
 * worth recording, and the ones that are not are rated from the shelf they
 * land on — wiping the column here would lose a rating somebody gave while
 * they were part-way through.
 */
export async function finishItem(client: SupabaseClient, postId: string): Promise<void> {
  const { error } = await client
    .from("posts")
    .update({ action: "logged" as PostAction })
    .eq("id", postId)
    .eq("action", "started" as PostAction);
  if (error) throw error;
}

/**
 * Put a search result straight on the saved shelf, without walking through
 * the composer.
 *
 * The saved action used to be reachable only from the bottom of the
 * composer, in the row where Log and Cancel live — so saying "I want to
 * read this" meant opening a flow built around "I have read this" and then
 * picking the quieter of two buttons sitting where a confirm/cancel pair
 * normally sits. Saving is not a confirmation of anything; it is a thing
 * you do to a search result, and it belongs on the result.
 *
 * Resolves the candidate to a media row first, exactly as logging does, so
 * both paths share one definition of what the thing is.
 *
 * Insert-if-absent, like `saveToWatchlist`: this must never demote
 * something already in your collection.
 */
export async function saveCandidate(
  client: SupabaseClient,
  options: { authorId: string; candidate: MediaCandidate }
): Promise<void> {
  const mediaId = await upsertMedia(client, options.candidate);
  await saveToWatchlist(client, { authorId: options.authorId, mediaId });
}

/**
 * Rewrite the order of a shelf.
 *
 * Sends every id rather than the moved pair: the RPC applies it in one
 * statement, so a failure cannot leave two covers claiming one slot, and a
 * shelf whose positions have drifted comes back consistent. Same shape as
 * `reorderList`.
 */
export async function reorderLibrary(client: SupabaseClient, postIds: string[]): Promise<void> {
  const { error } = await client.rpc("reorder_library_items", { _post_ids: postIds });
  if (error) throw error;
}

/**
 * The order that results from moving `postId` to `toIndex`.
 *
 * Pure, so the rules are testable without a database and the grid can
 * render the new arrangement before the write lands. Returns the input
 * unchanged if either end is out of range.
 */
export function movedLibraryOrder(items: LibraryItem[], postId: string, toIndex: number): string[] {
  const ids = items.map((item) => item.id);
  const from = ids.indexOf(postId);
  if (from === -1 || toIndex < 0 || toIndex >= ids.length || from === toIndex) return ids;

  const next = [...ids];
  const [moved] = next.splice(from, 1);
  next.splice(toIndex, 0, moved);
  return next;
}
