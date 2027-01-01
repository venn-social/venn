import type { SupabaseClient } from "@supabase/supabase-js";
import type { MediaCandidate } from "@/lib/catalog/types";
import type { PostAction } from "@/lib/feed";

/**
 * The rating vocabulary moved to `@/lib/recommendation`.
 *
 * It was three values and one mapping when it lived here, next to the code
 * that writes a post. It is now five tiers, two steps, a phrase apiece and a
 * mark apiece, which is a model rather than a helper — and it is read by the
 * collection's arrangement, the importer and Year in Review, none of which
 * compose anything. `recommendationToPost` and `ratingToRecommendation` are
 * the replacements for `ratingToPost` and `ratingToChoice`.
 */

/** True for the P0429 raised by the posts_rate_limit trigger. */
export function isRateLimited(error: unknown): boolean {
  return (error as { code?: string } | null)?.code === "P0429";
}

/** A log this person already has for a title, if they have one. */
export interface ExistingLog {
  postId: string;
  action: PostAction;
  rating: number | null;
  caption: string | null;
  loggedAt: Date;
  hallPosition: number | null;
}

interface ExistingLogRow {
  id: string;
  action: PostAction;
  rating: number | null;
  caption: string | null;
  created_at: string;
  hall_position: number | null;
}

/**
 * What this person has already said about a catalog result, if anything.
 *
 * `createPost` is an upsert on (author, media), so logging something a
 * second time replaces the first log outright — a different tier, and a
 * blank note wiping the note you wrote. The feedback was that this happens
 * silently; this read is what lets the composer open on what is already
 * there instead, so changing your mind is an edit and forgetting is not a
 * deletion.
 *
 * Matched by external identity rather than by media id, because the
 * composer has not written the media row yet when it needs to ask — a
 * catalog result nobody has logged exists nowhere in our database. No media
 * row therefore means no log, which is the answer without a second query.
 *
 * One request: the `media!inner` join filters on the catalog identity, and
 * RLS scopes posts to rows this person is allowed to read anyway.
 */
export async function fetchExistingLog(
  client: SupabaseClient,
  options: { authorId: string; candidate: MediaCandidate }
): Promise<ExistingLog | null> {
  const { externalSource, externalId } = options.candidate;
  if (!externalSource || !externalId) return null;

  const { data, error } = await client
    .from("posts")
    .select("id, action, rating, caption, created_at, hall_position, media!inner(id)")
    .eq("author_id", options.authorId)
    .eq("media.external_source", externalSource)
    .eq("media.external_id", externalId)
    .maybeSingle();

  if (error) throw error;
  if (!data) return null;

  const row = data as unknown as ExistingLogRow;
  return {
    postId: row.id,
    action: row.action,
    rating: row.rating,
    caption: row.caption,
    loggedAt: new Date(row.created_at),
    hallPosition: row.hall_position
  };
}

/**
 * Returns the id of the existing or newly-inserted media row.
 *
 * Select-then-insert rather than upsert: PostgREST cannot target the partial
 * unique index media_external_unique directly. A concurrent insert of the
 * same (source, id) pair is caught by the constraint, and we re-read rather
 * than fail — the row existing is the outcome we wanted. Ports
 * ComposerService.upsertMedia.
 */
export async function upsertMedia(
  client: SupabaseClient,
  candidate: MediaCandidate
): Promise<string> {
  const existing = await client
    .from("media")
    .select("id")
    .eq("external_source", candidate.externalSource)
    .eq("external_id", candidate.externalId)
    .limit(1);
  if (existing.error) throw existing.error;
  if (existing.data?.[0]) return existing.data[0].id as string;

  const inserted = await client
    .from("media")
    .insert({
      kind: candidate.kind,
      title: candidate.title,
      year: candidate.year,
      primary_creator: candidate.primaryCreator,
      cover_url: candidate.coverUrl,
      external_id: candidate.externalId,
      external_source: candidate.externalSource
    })
    .select("id");

  if (inserted.error) {
    // 23505: someone inserted the same candidate between our select and
    // insert. Re-read theirs instead of surfacing a conflict.
    if (inserted.error.code === "23505") {
      const retry = await client
        .from("media")
        .select("id")
        .eq("external_source", candidate.externalSource)
        .eq("external_id", candidate.externalId)
        .limit(1);
      if (retry.error) throw retry.error;
      if (retry.data?.[0]) return retry.data[0].id as string;
    }
    throw inserted.error;
  }

  const id = inserted.data?.[0]?.id as string | undefined;
  if (!id) throw new Error("Media insert returned no id");
  return id;
}

export async function createPost(
  client: SupabaseClient,
  options: {
    authorId: string;
    mediaId: string;
    action: PostAction;
    rating: number | null;
    caption: string | null;
  }
): Promise<void> {
  // Upsert, not insert: posts is now one row per (author, media). Logging
  // something you had saved, or rating something you had logged, updates
  // that row rather than adding a second one — which is what put the same
  // title in a collection twice. A trigger moves created_at forward so the
  // change still surfaces in friends' feeds.
  const { error } = await client.from("posts").upsert(
    {
      author_id: options.authorId,
      media_id: options.mediaId,
      action: options.action,
      rating: options.rating,
      caption: options.caption
    },
    { onConflict: "author_id,media_id" }
  );
  if (error) throw error;
}
