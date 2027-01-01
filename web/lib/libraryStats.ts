import type { LibraryItem } from "@/lib/library";
import { MEDIA_KINDS, type MediaKind } from "@/lib/media";
import {
  ratingToRecommendation,
  recommendationPhrase,
  RECOMMENDATION_ORDER,
  type Recommendation
} from "@/lib/recommendation";

/**
 * What a shelf adds up to.
 *
 * A tester asked for it in so many words: "in the 'All' section, I do
 * think it would still be cool to have some sort of statistics or analysis
 * that it gives as opposed to just a wall of pictures". A wall of covers
 * says what is there and nothing about the shape of it.
 *
 * Derived from the items already on screen rather than counted by the
 * database. The shelf is fully loaded by the time anything renders, so a
 * `count(*)` per kind would be five round trips to learn what is already
 * in memory — and it would be able to disagree with the wall beneath it,
 * which is worse than being slow.
 */
export interface LibraryStats {
  total: number;
  /** Kinds present, most first. Kinds with none are left out entirely. */
  byKind: { kind: MediaKind; count: number }[];
  /** How many carry a verdict. Zero on a watchlist, by definition. */
  rated: number;
  /** Tiers with at least one, strongest first. */
  mix: { choice: Recommendation; count: number }[];
}

/**
 * Below this there is nothing to analyse: three covers are already a
 * summary of themselves, and a panel saying "2 films" over two films reads
 * as the app padding itself out.
 */
export const STATS_MINIMUM = 4;

export function libraryStats(items: LibraryItem[]): LibraryStats {
  const kindCounts = new Map<MediaKind, number>();
  const choiceCounts = new Map<Recommendation, number>();
  let rated = 0;

  for (const item of items) {
    kindCounts.set(item.media.kind, (kindCounts.get(item.media.kind) ?? 0) + 1);

    const choice = ratingToRecommendation(item.rating);
    if (choice) {
      rated += 1;
      choiceCounts.set(choice, (choiceCounts.get(choice) ?? 0) + 1);
    }
  }

  return {
    total: items.length,
    // Ties break by the canonical kind order rather than by insertion, so
    // the same shelf always reads the same way.
    byKind: (MEDIA_KINDS as readonly MediaKind[])
      .map((kind) => ({ kind, count: kindCounts.get(kind) ?? 0 }))
      .filter((entry) => entry.count > 0)
      .sort((a, b) => b.count - a.count),
    rated,
    mix: RECOMMENDATION_ORDER.map((choice) => ({
      choice,
      count: choiceCounts.get(choice) ?? 0
    })).filter((entry) => entry.count > 0)
  };
}

/**
 * The one sentence the numbers add up to, or null when they do not add up
 * to one.
 *
 * Needs a clear winner — a third of the shelf and twice the runner-up.
 * "Mostly Worth It" over a shelf split evenly between two tiers is not
 * analysis, it is a rounding error presented as a finding.
 */
export function verdictSummary(stats: LibraryStats): string | null {
  const [first, second] = stats.mix
    .slice()
    .sort((a, b) => b.count - a.count);
  if (!first || stats.rated < STATS_MINIMUM) return null;
  if (first.count * 3 < stats.rated) return null;
  if (second && first.count < second.count * 2) return null;

  // The *average* phrasing, which already exists for Year in Review:
  // "Don't Miss It" is a sentence about one film, and said over ninety of
  // them it is a different claim. A second table here drifted from that one
  // within a minute of being written.
  return recommendationPhrase(first.choice, true);
}
