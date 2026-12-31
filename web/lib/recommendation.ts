import type { PostAction } from "@/lib/feed";

/**
 * What somebody would tell a friend about a thing.
 *
 * venn asks "Would you recommend it?" rather than "how many stars?", and it
 * asks it in two taps: an answer (yes / maybe / no), then — for yes and no —
 * how strongly. Five tiers, never a number on screen.
 *
 * The number exists, because averaging, overlap and recommendations all need
 * one. It just never surfaces. `posts.rating` is a `numeric(2,1)` and these
 * five write 5 / 4 / 3 / 2 / 1 into it.
 *
 * Why two taps rather than five tiles: picking one of five is a ranking
 * problem, and people stall on it the same way they stall on 3½ versus 4
 * stars. Picking a direction and then an intensity is two easy questions,
 * and it finishes in at most two taps either way.
 *
 * Why words rather than stars: Netflix replaced five stars with thumbs in
 * 2017 and reported a 200% rise in how often people rated anything. Then in
 * 2022 it added a second thumb for "loved, not just liked" — after testing a
 * heart and finding people preferred the doubled thumb. Both findings are
 * baked in here.
 *
 * Mirrored by ios/Venn/Models/Recommendation.swift — the tiers, the words,
 * the numbers and the thresholds are defined here and copied there by hand
 * (rule 17). If you change one, change both; `RecommendationTests` on each
 * side assert the same table.
 */
export type Recommendation = "dontMiss" | "worthIt" | "maybe" | "notForMe" | "dontBother";

/** The first tap. `maybe` is its own tier, so it has no follow-up. */
export type RecommendationAnswer = "yes" | "maybe" | "no";

/** Strongest to weakest. The order sections, menus and previews run in. */
export const RECOMMENDATION_ORDER: Recommendation[] = [
  "dontMiss",
  "worthIt",
  "maybe",
  "notForMe",
  "dontBother"
];

/**
 * The words on the tile, and the only words for this tier anywhere.
 *
 * One phrase per tier, used by the composer, the editor, the collection's
 * section headings and every accessible name. venn has had four competing
 * vocabularies for one scale before ("Love"/"Loved"/"Mostly loved"/"Meh");
 * this is the single place a tier is spelled.
 *
 * Deliberately free of any word that names a *cost*. "Worth the Time" was
 * the first draft and it breaks across content: time is the cost of a novel,
 * money is the cost of a restaurant, and forty minutes is not a commitment
 * anybody weighs for an album. "Worth It" is worth whatever it cost you.
 */
export const RECOMMENDATION_PHRASE: Record<Recommendation, string> = {
  dontMiss: "Don't Miss It",
  worthIt: "Worth It",
  maybe: "Maybe",
  notForMe: "Not For Me",
  dontBother: "Don't Bother"
};

/**
 * How the same tier reads when it stands for a whole year of them.
 *
 * Year in Review shows the tier a year's average lands nearest to, and
 * "Don't Miss It" is a sentence about one film, not about twelve months.
 */
export const RECOMMENDATION_AVERAGE_PHRASE: Record<Recommendation, string> = {
  dontMiss: "Mostly unmissable",
  worthIt: "Mostly worth it",
  maybe: "Mostly middling",
  notForMe: "Mostly not for you",
  dontBother: "Mostly not worth it"
};

/** The words on the three first-tap tiles. */
export const ANSWER_PHRASE: Record<RecommendationAnswer, string> = {
  yes: "Yes",
  maybe: "Maybe",
  no: "No"
};

/** The question above them. */
export const RECOMMENDATION_QUESTION = "Would you recommend it?";

/** The question above the second pair, once an answer is picked. */
export const INTENSITY_QUESTION = "How strongly?";

/** What goes in `posts.rating`. Never rendered. */
const RATING: Record<Recommendation, number> = {
  dontMiss: 5,
  worthIt: 4,
  maybe: 3,
  notForMe: 2,
  dontBother: 1
};

/** Which first tap a tier belongs to. */
const ANSWER_OF: Record<Recommendation, RecommendationAnswer> = {
  dontMiss: "yes",
  worthIt: "yes",
  maybe: "maybe",
  notForMe: "no",
  dontBother: "no"
};

export function answerOf(recommendation: Recommendation): RecommendationAnswer {
  return ANSWER_OF[recommendation];
}

/**
 * The tiers the second tap offers, strongest first.
 *
 * Empty for `maybe`: answering "maybe" is already the whole answer, so the
 * flow ends there rather than asking how strongly you feel nothing.
 */
export function followUps(answer: RecommendationAnswer): Recommendation[] {
  if (answer === "maybe") return [];
  return RECOMMENDATION_ORDER.filter((tier) => ANSWER_OF[tier] === answer);
}

/**
 * The tier a first tap settles on by itself, if it settles on one.
 *
 * Only `maybe` does. The composer uses this to know whether to show the
 * second pair or go straight to the note.
 */
export function settledBy(answer: RecommendationAnswer): Recommendation | null {
  return answer === "maybe" ? "maybe" : null;
}

/**
 * The row a tier writes. Null means the rating was skipped — logged,
 * unrated, which stays possible for something you have not finished.
 *
 * The single source of the mapping, so the composer and the editor cannot
 * drift. Mirrors `Recommendation.postValues(for:)`.
 */
export function recommendationToPost(recommendation: Recommendation | null): {
  action: PostAction;
  rating: number | null;
} {
  if (recommendation === null) return { action: "logged", rating: null };
  return { action: "rated", rating: RATING[recommendation] };
}

/**
 * The tier a stored rating corresponds to, so an editor opens on what the
 * user actually said.
 *
 * Bands rather than equality: the column is a 0–5 numeric and imports land
 * values between the five the composer writes. Each band is the half-point
 * either side of its tier, so a 4.5 rounds up to the stronger claim and a
 * 3.4 rounds down — an imported rating should never overstate.
 */
export function ratingToRecommendation(rating: number | null): Recommendation | null {
  if (rating === null || !Number.isFinite(rating)) return null;
  if (rating >= 4.5) return "dontMiss";
  if (rating >= 3.5) return "worthIt";
  if (rating >= 2.5) return "maybe";
  if (rating >= 1.5) return "notForMe";
  return "dontBother";
}

/** How a tier reads. `average` labels it as a year's typical answer. */
export function recommendationPhrase(recommendation: Recommendation, average = false): string {
  return average
    ? RECOMMENDATION_AVERAGE_PHRASE[recommendation]
    : RECOMMENDATION_PHRASE[recommendation];
}
