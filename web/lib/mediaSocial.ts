import type { PostAction } from "@/lib/feed";
import type { MediaKind } from "@/lib/media";
import { ratingToRecommendation, recommendationPhrase } from "@/lib/recommendation";
import { SAVED_SHELF } from "@/lib/savedShelf";
import type { SupabaseClient } from "@supabase/supabase-js";

/**
 * Where a title sits for one person you follow.
 *
 * A tester put the gap plainly: "its a bit disjointed rn between feed and
 * searching… I think we should do sm similar to beli — if you click on a
 * book in a feed, you can see if it is somehow in your profile (you saved
 * it, you rated it etc) but then also see how your friends have added it to
 * their profile". The app knew both of those facts and showed neither.
 */
export interface FriendStanding {
  userId: string;
  username: string;
  displayName: string | null;
  avatarUrl: string | null;
  action: PostAction;
  rating: number | null;
  /** On their profile wall, not just in their library. */
  inFavorites: boolean;
}

interface FriendStandingRow {
  author_id: string;
  action: PostAction;
  rating: number | null;
  hall_position: number | null;
  author: {
    username: string;
    display_name: string | null;
    avatar_url: string | null;
  } | null;
}

/**
 * How far somebody got, as a number, so one sort orders every standing.
 *
 * Deliberately the same shape as `taste_internal.signal_weight`: a rating
 * outranks a bare log, a log outranks being part-way through, and that
 * outranks meaning to. Two places agreeing about what "further" means is
 * worth more than either being clever.
 */
function reach(standing: FriendStanding): number {
  if (standing.inFavorites) return 6;
  if (standing.rating !== null) return 1 + standing.rating / 5;
  if (standing.action === "logged" || standing.action === "rated") return 1;
  if (standing.action === "started") return 0.5;
  return 0;
}

/**
 * Who among the people you follow has this title, and what they did with
 * it.
 *
 * Privacy is the database's, not this function's: `posts_select_visible`
 * already hides a private author's rows from anyone who does not follow
 * them, so there is no `is_private` check here to drift out of step with
 * the policy. The follow filter here is about relevance, not access —
 * "everyone on venn who logged this" is a different, noisier feature.
 */
export async function fetchFriendStandings(
  client: SupabaseClient,
  options: { viewerId: string; mediaId: string }
): Promise<FriendStanding[]> {
  const { data: follows, error: followsError } = await client
    .from("follows")
    .select("followee_id")
    .eq("follower_id", options.viewerId)
    .eq("status", "accepted");
  if (followsError) throw followsError;

  const authorIds = (follows ?? []).map((row) => row.followee_id as string);
  if (authorIds.length === 0) return [];

  const { data, error } = await client
    .from("posts")
    // The FK is named explicitly for the same reason the feed names it:
    // post_likes joins posts to profiles too, so a bare `profiles(*)` is
    // ambiguous and fails with PGRST201.
    .select("author_id, action, rating, hall_position, author:profiles!posts_author_id_fkey(username, display_name, avatar_url)")
    .eq("media_id", options.mediaId)
    .in("author_id", authorIds);
  if (error) throw error;

  return ((data ?? []) as unknown as FriendStandingRow[])
    .filter((row): row is FriendStandingRow & { author: NonNullable<FriendStandingRow["author"]> } =>
      row.author !== null
    )
    .map((row) => ({
      userId: row.author_id,
      username: row.author.username,
      displayName: row.author.display_name,
      avatarUrl: row.author.avatar_url,
      action: row.action,
      rating: row.rating,
      inFavorites: row.hall_position !== null
    }))
    .sort((a, b) => reach(b) - reach(a) || a.username.localeCompare(b.username));
}

const DID_VERB: Record<MediaKind, string> = {
  movie: "watched it",
  show: "watched it",
  book: "read it",
  album: "listened to it"
};

const DOING_VERB: Record<MediaKind, string> = {
  movie: "is watching it",
  show: "is watching it",
  book: "is reading it",
  album: "is listening to it"
};

/**
 * What somebody did with a title, as a phrase that follows their name.
 *
 * No subject and no possessive, on purpose. The row already shows whose
 * standing it is, and venn does not ask anybody for their pronouns — so
 * "Ana rated it Worth It" is both shorter than and safer than any sentence
 * that would have to guess.
 */
export function theirStanding(
  action: PostAction,
  rating: number | null,
  kind: MediaKind
): string {
  const choice = ratingToRecommendation(rating);
  if (choice) return `rated it ${recommendationPhrase(choice)}`;
  if (action === "started") return DOING_VERB[kind];
  if (action === "saved") return `has it in ${SAVED_SHELF}`;
  return DID_VERB[kind];
}

const YOUR_DOING: Record<MediaKind, string> = {
  movie: "You're watching this",
  show: "You're watching this",
  book: "You're reading this",
  album: "You're listening to this"
};

const YOUR_DID: Record<MediaKind, string> = {
  movie: "You watched this",
  show: "You watched this",
  book: "You read this",
  album: "You listened to this"
};

/**
 * The same fact about yourself, in the second person.
 *
 * Separate from ``theirStanding`` rather than templated from it: "You is
 * watching it" is the kind of sentence a shared template produces, and the
 * three words saved are not worth it.
 */
export function yourStanding(
  action: PostAction,
  rating: number | null,
  kind: MediaKind,
  inFavorites: boolean
): string {
  const choice = ratingToRecommendation(rating);
  const core = choice
    ? `You rated this ${recommendationPhrase(choice)}`
    : action === "started"
      ? YOUR_DOING[kind]
      : action === "saved"
        ? `This is in your ${SAVED_SHELF}`
        : YOUR_DID[kind];

  return inFavorites ? `${core} · in your Favorites` : core;
}

/** The heading over the people you follow who have it. */
export const FRIENDS_HEADING = "Your people";
