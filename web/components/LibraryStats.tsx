import { MediaKindIcon } from "@/components/MediaKindIcon";
import { RecommendationMark } from "@/components/RecommendationMark";
import { kindPlural } from "@/lib/media";
import { libraryStats, STATS_MINIMUM, verdictSummary } from "@/lib/libraryStats";
import type { LibraryItem } from "@/lib/library";

interface LibraryStatsProps {
  items: LibraryItem[];
}

/**
 * What a shelf adds up to, above the wall it describes. Mirrors iOS's
 * `LibraryStatsView.swift` (CLAUDE.md rule 17).
 *
 * Symbols rather than words, because the same four glyphs already label
 * kinds everywhere else and the same five marks already carry a verdict on
 * every cover. A legend would teach a vocabulary the reader has seen on
 * every screen of the app.
 *
 * Shown only on "All" — narrowed to one kind, the kind breakdown is the
 * total restated, and the reader has already told the app what they are
 * looking at. And only above `STATS_MINIMUM` items, because a panel
 * reading "2 films" over two films is the app padding itself out.
 */
export function LibraryStats({ items }: LibraryStatsProps) {
  if (items.length < STATS_MINIMUM) return null;

  const stats = libraryStats(items);
  const verdict = verdictSummary(stats);

  return (
    <section
      aria-label="Summary"
      className="flex flex-wrap items-center gap-x-5 gap-y-2 rounded-md
        bg-(--color-surface) px-4 py-3"
    >
      <p className="flex items-baseline gap-1.5">
        <span className="text-xl font-semibold text-(--color-text-primary)">{stats.total}</span>
        <span className="text-sm text-(--color-text-secondary)">in all</span>
      </p>

      <ul className="flex flex-wrap items-center gap-x-4 gap-y-1">
        {stats.byKind.map(({ kind, count }) => (
          <li
            key={kind}
            className="flex items-center gap-1.5 text-sm text-(--color-text-secondary)"
          >
            <MediaKindIcon kind={kind} size={15} decorative />
            <span>{count}</span>
            {/* The glyph carries it on screen; this is what a screen
                reader hears instead of a bare number. */}
            <span className="sr-only">{kindPlural(kind)}</span>
          </li>
        ))}
      </ul>

      {stats.mix.length > 0 && (
        <ul className="flex flex-wrap items-center gap-x-4 gap-y-1">
          {stats.mix.map(({ choice, count }) => (
            <li
              key={choice}
              className="flex items-center gap-1.5 text-sm text-(--color-text-secondary)"
            >
              <RecommendationMark choice={choice} size={15} />
              <span>{count}</span>
            </li>
          ))}
        </ul>
      )}

      {verdict && (
        <p className="text-sm font-medium text-(--color-text-primary)">{verdict}</p>
      )}
    </section>
  );
}
