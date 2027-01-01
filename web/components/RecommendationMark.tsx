import {
  DoubleThumbsDownIcon,
  DoubleThumbsUpIcon,
  ThumbsDownIcon,
  ThumbsSidewaysIcon,
  ThumbsUpIcon
} from "@/components/Icon";
import { recommendationPhrase, type Recommendation } from "@/lib/recommendation";

/**
 * What somebody would tell a friend, as a mark.
 *
 * After the choice is made, the symbol is the whole of it — the phrase never
 * appears beside a cover, only on the tile you picked and in the accessible
 * name. That is the point of five thumbs rather than five words: a mark can
 * sit in the corner of artwork, and a sentence cannot.
 *
 * The five are one shape at three angles plus a doubling, so the scale is
 * self-ordering. Up is better than down, two is more than one, and sideways
 * is neither. Nobody has to be taught the order, which is the thing five
 * unrelated glyphs could never manage.
 *
 * It is deliberately **not** a star and not a heart. ★ means Favorites, ♥
 * means somebody liked a post, 🔖 means Up Next. Venn's own verdict used to
 * borrow the heart for its top tier, which is the whole reason people kept
 * asking what the difference between a heart and a star was. `RatingLabel`
 * is still the right thing for a *provider's* score out of ten on a media
 * page, where a number is genuinely a number.
 *
 * Ports ios/Venn/Components/RecommendationMark.swift.
 */

const GLYPH: Record<Recommendation, typeof ThumbsUpIcon> = {
  dontMiss: DoubleThumbsUpIcon,
  worthIt: ThumbsUpIcon,
  maybe: ThumbsSidewaysIcon,
  notForMe: ThumbsDownIcon,
  dontBother: DoubleThumbsDownIcon
};

export function RecommendationMark({
  choice,
  size = 12,
  average = false,
  decorative = false,
  className = ""
}: {
  choice: Recommendation;
  size?: number;
  /** Labels it as the year's typical answer rather than a single one. */
  average?: boolean;
  /**
   * Drops the name and the tooltip, for the one place the mark sits next to
   * the very words it stands for: the picker's own tiles. Announcing "Don't
   * Miss It" twice on a button that already says it is noise, and on the
   * first step it is worse than noise — the *Yes* tile shows a single thumb
   * to preview what *Worth It* will look like, so a name there would read
   * out the wrong answer.
   */
  decorative?: boolean;
  className?: string;
}) {
  const Glyph = GLYPH[choice];
  const label = recommendationPhrase(choice, average);

  if (decorative) {
    return (
      <span className={`inline-flex shrink-0 items-center ${className}`}>
        <Glyph size={size} />
      </span>
    );
  }

  return (
    <span className={`inline-flex shrink-0 items-center ${className}`} title={label}>
      <Glyph size={size} />
      <span className="sr-only">{label}</span>
    </span>
  );
}
