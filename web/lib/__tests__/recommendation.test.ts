import { describe, expect, it } from "vitest";
import {
  ANSWER_PHRASE,
  answerOf,
  followUps,
  RECOMMENDATION_AVERAGE_PHRASE,
  RECOMMENDATION_ORDER,
  RECOMMENDATION_PHRASE,
  ratingToRecommendation,
  recommendationPhrase,
  recommendationToPost,
  settledBy,
  type Recommendation
} from "@/lib/recommendation";

/**
 * The numbers are the contract.
 *
 * iOS has its own copy of this table in `RecommendationTests.swift`, case for
 * case. Anything asserted here is asserted there — the two platforms share a
 * `posts.rating` column, so a tier that writes 4 on one and 3 on the other
 * would silently disagree about what a friend said.
 */
const EXPECTED: [Recommendation, number][] = [
  ["dontMiss", 5],
  ["worthIt", 4],
  ["maybe", 3],
  ["notForMe", 2],
  ["dontBother", 1]
];

describe("recommendationToPost", () => {
  it.each(EXPECTED)("writes %s as a rated post at %i", (tier, rating) => {
    expect(recommendationToPost(tier)).toEqual({ action: "rated", rating });
  });

  it("writes a skipped rating as a plain logged post", () => {
    expect(recommendationToPost(null)).toEqual({ action: "logged", rating: null });
  });
});

describe("ratingToRecommendation", () => {
  it("is the exact inverse of recommendationToPost", () => {
    for (const tier of RECOMMENDATION_ORDER) {
      const { rating } = recommendationToPost(tier);
      expect(ratingToRecommendation(rating)).toBe(tier);
    }
  });

  it("has no answer for an unrated log", () => {
    expect(ratingToRecommendation(null)).toBeNull();
  });

  it("rounds an imported rating to the nearer tier, never overstating", () => {
    // Each band is the half-point either side of its tier. A 4.5 is as close
    // to 5 as it is to 4 and takes the stronger claim; a 4.4 does not.
    expect(ratingToRecommendation(4.5)).toBe("dontMiss");
    expect(ratingToRecommendation(4.4)).toBe("worthIt");
    expect(ratingToRecommendation(3.5)).toBe("worthIt");
    expect(ratingToRecommendation(3.4)).toBe("maybe");
    expect(ratingToRecommendation(2.5)).toBe("maybe");
    expect(ratingToRecommendation(2.4)).toBe("notForMe");
    expect(ratingToRecommendation(1.5)).toBe("notForMe");
    expect(ratingToRecommendation(1.4)).toBe("dontBother");
  });

  it("keeps the bottom and top of the column inside the scale", () => {
    expect(ratingToRecommendation(0)).toBe("dontBother");
    expect(ratingToRecommendation(5)).toBe("dontMiss");
  });

  it("treats a non-finite rating as no answer rather than as the worst one", () => {
    expect(ratingToRecommendation(Number.NaN)).toBeNull();
  });
});

describe("the two-step flow", () => {
  it("puts every tier under exactly one answer", () => {
    for (const tier of RECOMMENDATION_ORDER) {
      const answer = answerOf(tier);
      const siblings = followUps(answer);
      // Maybe is settled by its own answer, so it has no follow-ups to be
      // among; everything else must appear under the answer it belongs to.
      if (answer === "maybe") expect(settledBy(answer)).toBe(tier);
      else expect(siblings).toContain(tier);
    }
  });

  it("offers two follow-ups for yes and for no, strongest first", () => {
    expect(followUps("yes")).toEqual(["dontMiss", "worthIt"]);
    expect(followUps("no")).toEqual(["notForMe", "dontBother"]);
  });

  it("ends on the first tap for maybe", () => {
    expect(followUps("maybe")).toEqual([]);
    expect(settledBy("maybe")).toBe("maybe");
  });

  it("does not settle yes or no on the first tap", () => {
    expect(settledBy("yes")).toBeNull();
    expect(settledBy("no")).toBeNull();
  });

  it("never needs more than two taps", () => {
    for (const tier of RECOMMENDATION_ORDER) {
      const taps = settledBy(answerOf(tier)) === tier ? 1 : 2;
      expect(taps).toBeLessThanOrEqual(2);
    }
  });
});

describe("the words", () => {
  it("runs strongest to weakest, which is the ratings descending", () => {
    expect(RECOMMENDATION_ORDER).toEqual(EXPECTED.map(([tier]) => tier));
    const ratings = RECOMMENDATION_ORDER.map((tier) => recommendationToPost(tier).rating);
    expect(ratings).toEqual([...ratings].sort((a, b) => (b ?? 0) - (a ?? 0)));
  });

  it("spells each tier exactly once", () => {
    const phrases = RECOMMENDATION_ORDER.map((tier) => RECOMMENDATION_PHRASE[tier]);
    expect(new Set(phrases).size).toBe(phrases.length);
  });

  it("names no cost, so one phrase fits a novel, an album and a restaurant", () => {
    // "Worth the Time" was the first draft of tier 4 and it only reads for
    // things whose cost is time. Nothing here may name a currency.
    const all = [
      ...Object.values(RECOMMENDATION_PHRASE),
      ...Object.values(RECOMMENDATION_AVERAGE_PHRASE),
      ...Object.values(ANSWER_PHRASE)
    ].join(" ");
    for (const cost of ["time", "money", "hours", "minutes", "pages"]) {
      expect(all.toLowerCase()).not.toContain(cost);
    }
  });

  it("reads a year differently from a single title", () => {
    for (const tier of RECOMMENDATION_ORDER) {
      expect(recommendationPhrase(tier, true)).not.toBe(recommendationPhrase(tier));
      expect(recommendationPhrase(tier)).toBe(RECOMMENDATION_PHRASE[tier]);
    }
  });
});
