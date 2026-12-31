import { recommendationToPost, type Recommendation } from "@/lib/recommendation";
import type { PostAction } from "@/lib/feed";

/**
 * How a star rating from another app becomes a venn recommendation.
 *
 * One scale for every import, so a Letterboxd 4.5 and a Goodreads 5 mean
 * the same thing in your library:
 *
 *   4.5–5 stars  → Don't Miss It
 *   3.5–4 stars  → Worth It
 *   2.5–3 stars  → Maybe
 *   1.5–2 stars  → Not For Me
 *   0.5–1 star   → Don't Bother
 *
 * The middle band used to come back as *no opinion at all*, because venn's
 * three-way scale had no way to say "it was fine" and guessing either side
 * would have put a false opinion on a profile. Five tiers can say it, so a
 * three-star import is now a three-star import rather than a discarded one.
 *
 * Mirrors ios/Venn/Features/Import/ImportRating.swift.
 */
export function starsToChoice(stars: number | null): Recommendation | null {
  if (stars === null || !Number.isFinite(stars) || stars <= 0) return null;
  if (stars >= 4.5) return "dontMiss";
  if (stars >= 3.5) return "worthIt";
  if (stars >= 2.5) return "maybe";
  if (stars >= 1.5) return "notForMe";
  return "dontBother";
}

export function starsToPost(stars: number | null): { action: PostAction; rating: number | null } {
  return recommendationToPost(starsToChoice(stars));
}

/**
 * Reads a star rating cell. Empty, zero ("not rated" on Goodreads) and
 * anything outside 0.5–5 come back as null rather than as a rating.
 */
export function parseStars(cell: string | undefined): number | null {
  if (!cell) return null;
  const value = Number.parseFloat(cell.trim());
  if (!Number.isFinite(value) || value < 0.5 || value > 5) return null;
  return value;
}
