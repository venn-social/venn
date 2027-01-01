import type { SupabaseClient } from "@supabase/supabase-js";

/**
 * Reporting a bad cover, and supplying a better one.
 *
 * A tester: "some books don't have a good picture or any picture, should add
 * a feature where we can report those and manually add one."
 *
 * `public.media` holds one row per title, shared by everybody, so a
 * replacement is not a personal setting — it changes what every other account
 * sees. The rule that follows from that lives in `report_cover()`, not here: a
 * title with no cover adopts the first replacement immediately, a title that
 * already has one keeps it and files the report for a human to look at. This
 * module only carries the upload and the call.
 *
 * Mirrors ios/Venn/Features/Media/CoverReportService.swift and
 * ios/Venn/Models/CoverReport.swift — same reasons, same copy, same limits
 * (rule 17).
 */

export type CoverReportReason = "missing" | "wrong" | "poor";

/**
 * The reasons, in the order they are offered, each with the words shown to
 * the person choosing. Short on purpose: this is a three-way choice made in
 * two seconds, not a form.
 */
export const COVER_REPORT_REASONS: readonly { reason: CoverReportReason; label: string }[] = [
  { reason: "missing", label: "No picture" },
  { reason: "wrong", label: "Wrong picture" },
  { reason: "poor", label: "Poor quality" }
];

/** What the surface is called, on both platforms. */
export const COVER_REPORT_TITLE = "Report this cover";

/**
 * Said under the picker when the title already has a cover, so nobody uploads
 * a replacement expecting to see it appear. The honest version of "thanks,
 * we'll look into it".
 */
export const COVER_REPORT_HAS_COVER_NOTE =
  "This title already has a picture, so yours won't replace it straight away — we'll look at it.";

/** Said when it has none: the upload goes live immediately. */
export const COVER_REPORT_NO_COVER_NOTE = "There's no picture yet, so yours becomes the cover.";

export const COVER_REPORT_THANKS = "Thanks — that's been reported.";
export const COVER_REPORT_ADOPTED = "Thanks — that's the cover now.";

/** The bucket replacements are uploaded to. Created by the same migration. */
export const COVER_BUCKET = "media-covers";

/**
 * Four megabytes. Generous for a book jacket and small enough that a
 * misdirected photo-library pick fails fast rather than after a minute on a
 * phone connection. Matches `CoverReport.maximumBytes` on iOS.
 */
export const COVER_MAX_BYTES = 4 * 1024 * 1024;

/** What a browser file picker should accept, and what the upload allows. */
export const COVER_MIME_TYPES: readonly string[] = [
  "image/jpeg",
  "image/png",
  "image/webp",
  "image/heic"
];

export class CoverTooLargeError extends Error {
  constructor() {
    super("That picture is too large. Pick one under 4 MB.");
    this.name = "CoverTooLargeError";
  }
}

export class CoverWrongTypeError extends Error {
  constructor() {
    super("That file isn't a picture.");
    this.name = "CoverWrongTypeError";
  }
}

/**
 * Where one upload lives.
 *
 * The first folder component has to be the uploader's own id, lowercased:
 * that is what the bucket's insert policy checks, what `report_cover()`
 * checks again before it will attribute the upload to anybody, and what the
 * `media_cover_path_shape` constraint requires of the stored value.
 *
 * The suffix is random rather than a timestamp: a report already filed may
 * still be pointing at the previous attempt, so a second pick must not land
 * on the same object — and a person can easily make two picks inside the same
 * second.
 *
 * Always `.jpg`, because everything is re-encoded before it gets here. See
 * lib/coverImage.ts for why that happens at all.
 */
export function coverUploadPath(userId: string, mediaId: string): string {
  const suffix = Math.random().toString(36).slice(2, 10);
  return `${userId.toLowerCase()}/${mediaId}-${suffix}.jpg`;
}

/**
 * Uploads a prepared replacement and returns its object path — not a URL.
 *
 * The path is what `report_cover()` takes, deliberately: a URL from a client
 * is unverifiable (see the migration's header), so the database stores the
 * path and the clients resolve it. Nothing here writes to `public.media`; the
 * RPC decides whether this becomes the cover.
 *
 * Takes a prepared JPEG, not the picked file: `prepareCover` has already
 * downscaled it and dropped its metadata, and doing that here would put a
 * canvas in a module the server imports.
 */
export async function uploadCoverReplacement(
  client: SupabaseClient,
  userId: string,
  mediaId: string,
  image: Blob
): Promise<string> {
  // The bucket enforces this too, which is the copy that counts (rule 8).
  // Here it is so the refusal arrives before the upload rather than after it.
  if (image.size > COVER_MAX_BYTES) throw new CoverTooLargeError();

  const path = coverUploadPath(userId, mediaId);
  const { error } = await client.storage.from(COVER_BUCKET).upload(path, image, {
    cacheControl: "3600",
    contentType: "image/jpeg",
    upsert: false
  });
  if (error) throw error;
  return path;
}

/** Whether a picked file is worth trying to decode at all. */
export function isCoverCandidate(file: File): boolean {
  return COVER_MIME_TYPES.includes(file.type);
}

/**
 * Files the report. Resolves to whether the replacement became the cover, so
 * the caller can say which of the two things just happened instead of
 * guessing.
 */
export async function reportCover(
  client: SupabaseClient,
  mediaId: string,
  reason: CoverReportReason,
  replacementPath: string | null
): Promise<{ adopted: boolean }> {
  const { data, error } = await client.rpc("report_cover", {
    _media_id: mediaId,
    _reason: reason,
    _replacement_path: replacementPath
  });
  if (error) throw error;
  return { adopted: Boolean((data as { adopted?: boolean } | null)?.adopted) };
}
