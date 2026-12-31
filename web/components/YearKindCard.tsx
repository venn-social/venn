import type { KindStats } from "@/lib/yearInReview";
import { RecommendationMark } from "@/components/RecommendationMark";
import { ratingToRecommendation, recommendationPhrase } from "@/lib/recommendation";

const PLURAL: Record<KindStats["kind"], string> = {
  movie: "Movies",
  show: "Shows",
  book: "Books",
  album: "Albums"
};

/** One media kind's totals. Ports YearInReviewKindCard.swift. */
export function YearKindCard({ stats }: { stats: KindStats }) {
  // The sentiment the year's average lands nearest to.
  const typical = ratingToRecommendation(stats.avgRating);
  return (
    <div className="flex items-center gap-3 rounded-2xl border border-(--color-separator) p-4">
      <div className="flex flex-col gap-0.5">
        <p className="font-semibold text-(--color-text-primary)">{PLURAL[stats.kind]}</p>
        {stats.topCreator && (
          <p className="truncate text-sm text-(--color-text-secondary)">
            Most logged: {stats.topCreator}
          </p>
        )}
      </div>

      <div className="ml-auto flex flex-col items-end gap-0.5">
        <p className="text-xl font-semibold tabular-nums text-(--color-text-primary)">
          {stats.consumedCount}
        </p>
        {typical && (
          // The average of a five-tier scale is not a number anybody can
          // read: `★ 3.7` across a year of answers says less than "mostly
          // worth it" does, and implies a precision the scale never had.
          // Same vocabulary as a single post, so the card and the feed
          // agree — in the year's phrasing rather than the film's, because
          // "Don't Miss It" is a sentence about one title, not twelve
          // months of them.
          <p className="flex items-center gap-1 text-sm font-semibold text-(--color-text-primary)">
            <RecommendationMark choice={typical} size={14} average />
            <span className="text-(--color-text-secondary)">{recommendationPhrase(typical, true)}</span>
          </p>
        )}
      </div>
    </div>
  );
}
