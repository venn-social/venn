import { AlbumIcon, BookIcon, FilmIcon, ShowIcon } from "@/components/Icon";
import { kindNoun, type MediaKind } from "@/lib/media";

const GLYPH = {
  movie: FilmIcon,
  show: ShowIcon,
  book: BookIcon,
  album: AlbumIcon
} as const;

/**
 * What kind of thing this is, as one glyph.
 *
 * The question an "All" search raises is "which of these is the book", and
 * cover art does not answer it — a film poster and a book jacket are both a
 * portrait rectangle with a title on it, and at 40px a sleeve and a
 * paperback are the same picture. Four results with four different shapes
 * beside them answer it without reading anything.
 *
 * One component rather than a switch at each call site, so a fifth kind is
 * one change here and not a hunt. Mirrors `MediaKind.systemImage` on iOS,
 * which is the same mapping for the same reason.
 */
export function MediaKindIcon({
  kind,
  size = 14,
  className,
  /**
   * Set where the kind is already written next to the glyph, or where the
   * glyph decorates something whose name already says the kind. A screen
   * reader hearing "book, book" is worse than hearing it once.
   */
  decorative = false
}: {
  kind: MediaKind;
  size?: number;
  className?: string;
  decorative?: boolean;
}) {
  const Glyph = GLYPH[kind];
  if (decorative) return <Glyph size={size} className={className} />;

  return (
    <span className="inline-flex items-center">
      <Glyph size={size} className={className} />
      <span className="sr-only">{kindNoun(kind)}</span>
    </span>
  );
}
