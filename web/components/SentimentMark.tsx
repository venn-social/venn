import { HeartIcon, ThumbsDownIcon, ThumbsUpIcon } from "@/components/Icon";
import type { RatingChoice } from "@/lib/compose";

/**
 * What somebody said about a thing, shown in the words they said it in.
 *
 * venn's rating is a three-way sentiment — Love, Like, Dislike. It used to
 * be *displayed* as `★ 5.0`, `★ 3.0` and `★ 1.0`, which invented two
 * problems it did not have. A star out of five reads as a score, so "Like"
 * came back as `★ 3.0` and looked like a mediocre review of something the
 * person had actually enjoyed. And `.toFixed(1)` promised a precision that
 * cannot exist: there are only ever three values.
 *
 * So the mark is the glyph the chip offered. Nothing to decode, and input
 * and output finally speak the same language.
 *
 * The star is left to mean one thing elsewhere: a provider's own score out
 * of ten on a media page, where a number is genuinely a number.
 */

const GLYPH = {
  love: HeartIcon,
  like: ThumbsUpIcon,
  dislike: ThumbsDownIcon
} as const;

const LABEL: Record<RatingChoice, string> = {
  love: "Loved",
  like: "Liked",
  dislike: "Disliked"
};

/** How the same sentiment reads when it stands for a whole year of them. */
const AVERAGE_LABEL: Record<RatingChoice, string> = {
  love: "Mostly loved",
  like: "Mostly liked",
  dislike: "Mostly disliked"
};

export function sentimentLabel(choice: RatingChoice, average = false): string {
  return average ? AVERAGE_LABEL[choice] : LABEL[choice];
}

export function SentimentMark({
  choice,
  size = 12,
  average = false,
  className = ""
}: {
  choice: RatingChoice;
  size?: number;
  /** Labels it as the typical reaction rather than a single one. */
  average?: boolean;
  className?: string;
}) {
  const Glyph = GLYPH[choice];
  const label = sentimentLabel(choice, average);

  return (
    <span className={`inline-flex shrink-0 items-center ${className}`} title={label}>
      {/* A thumb has no filled/hollow distinction to make, so only the
          heart takes the prop. */}
      {choice === "love" ? (
        <Glyph size={size} filled aria-hidden />
      ) : (
        <Glyph size={size} aria-hidden />
      )}
      <span className="sr-only">{label}</span>
    </span>
  );
}
