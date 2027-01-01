import { COVER_BUCKET } from "@/lib/coverReports";
import { publicObjectUrl } from "@/lib/storage";

/**
 * The media catalog's shared shape. Lives on its own because both the feed
 * and the profile shelves decode the same embedded `media` row — on iOS
 * those two decoders are near-duplicates and are tracked as tech-debt row
 * 3 ("if a third copy appears, extract a shared row DTO"). Web extracts it
 * up front instead.
 *
 * Mirrors `public.media` and ios/Venn/Models/Media.swift.
 */
export type MediaKind = "movie" | "show" | "book" | "album";

/** Mirrors ios/Venn/Models/Media.swift's ExternalSource. */
export type ExternalSource = "tmdb" | "openlibrary" | "musicbrainz";

const EXTERNAL_SOURCES: readonly string[] = ["tmdb", "openlibrary", "musicbrainz"];

function isExternalSource(value: unknown): value is ExternalSource {
  return typeof value === "string" && EXTERNAL_SOURCES.includes(value);
}

export const MEDIA_KINDS: readonly string[] = ["movie", "show", "book", "album"];

export interface Media {
  id: string;
  kind: MediaKind;
  title: string;
  year: number | null;
  primaryCreator: string | null;
  coverUrl: string | null;
  /**
   * Set when a reader supplied the picture, rather than the catalog. Kept
   * alongside `coverUrl` — which already resolves to it — so a surface can
   * tell the two apart without a second fetch. See lib/coverReports.ts.
   */
  coverPath: string | null;
  /**
   * Which catalog this came from, and its id there. Null for rows a user
   * typed by hand. Together they're what lets the detail page fetch
   * description, cast, and availability from the right provider.
   */
  externalSource: ExternalSource | null;
  externalId: string | null;
}

export interface MediaRow {
  id: string;
  kind: MediaKind;
  title: string;
  year: number | null;
  primary_creator: string | null;
  cover_url: string | null;
  cover_path?: string | null;
  external_source?: string | null;
  external_id?: string | null;
}

/**
 * Lifts a wire row into the domain shape. Returns null for a `kind` this
 * client doesn't know, so a new media kind shipped server-side ahead of a
 * client release makes individual items disappear rather than breaking the
 * whole surface. Mirrors iOS's failable `Media.init(row:)`.
 */
function coverFromPath(path: string | null | undefined): string | null {
  return path ? publicObjectUrl(COVER_BUCKET, path) : null;
}

export function toMedia(row: MediaRow | null | undefined): Media | null {
  if (!row || !MEDIA_KINDS.includes(row.kind)) return null;

  return {
    id: row.id,
    kind: row.kind,
    title: row.title,
    year: row.year,
    primaryCreator: row.primary_creator,
    // A reader's replacement wins over the catalog's. Resolved here, at the
    // one boundary every surface goes through, so the feed, the shelves,
    // Explorer and the detail screen all pick it up without knowing it
    // exists — the alternative was the same two-line preference repeated at
    // a dozen `<img src>` sites, nine of which would have been missed.
    coverUrl: coverFromPath(row.cover_path) ?? row.cover_url,
    coverPath: row.cover_path ?? null,
    externalSource: isExternalSource(row.external_source) ? row.external_source : null,
    externalId: row.external_id ?? null,
  };
}

/** "2023 · Celine Song" — whichever of year / creator is present. */
export function mediaMetadata(media: Media): string {
  return [media.year?.toString(), media.primaryCreator]
    .filter((part): part is string => Boolean(part))
    .join(" · ");
}

/**
 * What one of these is called, singular and lowercase — "a movie", "a book".
 *
 * Mirrors `MediaKind.displayName` on iOS, which is used for the same job in
 * the feed's "X logged a Y" line.
 */
export function kindNoun(kind: MediaKind): string {
  return kind;
}

/**
 * Title-case plural, for filter chips and section headings.
 *
 * Mirrors `MediaKind.pluralDisplayName` on iOS. Here rather than inside
 * `MediaKindFilter` because the arrangement menu and the kind icon need the
 * same words, and three copies of a four-case mapping is how two of them
 * end up disagreeing.
 */
export function kindPlural(kind: MediaKind): string {
  switch (kind) {
    case "movie":
      return "Movies";
    case "show":
      return "Shows";
    case "book":
      return "Books";
    case "album":
      return "Albums";
  }
}
