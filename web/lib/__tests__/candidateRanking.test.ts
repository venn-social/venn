import { describe, expect, it } from "vitest";
import {
  MatchTier,
  matchTier,
  normalizeForMatch,
  rankCandidates
} from "@/lib/candidateRanking";
import type { MediaCandidate } from "@/lib/catalog/types";
import type { MediaKind } from "@/lib/media";

function candidate(
  title: string,
  kind: MediaKind = "movie",
  primaryCreator: string | null = null
): MediaCandidate {
  return {
    id: `${kind}:${title}`,
    title,
    primaryCreator,
    year: 2021,
    coverUrl: null,
    overview: null,
    externalId: title,
    externalSource: kind === "book" ? "openlibrary" : kind === "album" ? "musicbrainz" : "tmdb",
    kind
  };
}

const titles = (list: MediaCandidate[]) => list.map((item) => item.title);

describe("normalizeForMatch", () => {
  it("ignores case and accents", () => {
    expect(normalizeForMatch("Amélie")).toBe("amelie");
    expect(normalizeForMatch("BLADE RUNNER")).toBe("blade runner");
  });

  it("turns punctuation into a boundary, not into nothing", () => {
    // "duneparttwo" would make "eparttw" a substring hit by accident, and
    // would destroy the word boundaries the tiers depend on.
    expect(normalizeForMatch("Dune: Part Two")).toBe("dune part two");
    expect(normalizeForMatch("Spider-Man")).toBe("spider man");
  });

  it("collapses runs of whitespace and trims", () => {
    expect(normalizeForMatch("  The   Matrix ")).toBe("the matrix");
  });

  it("keeps letters that are not Latin", () => {
    // An `[a-z0-9]` allowlist turned every Japanese title into an empty
    // string, so every result scored `None` and the ranking silently did
    // nothing — for a reader venn ships a language setting for.
    expect(normalizeForMatch("千と千尋の神隠し")).toBe("千と千尋の神隠し");
    expect(normalizeForMatch("Война и мир")).toBe("воина и мир");
  });
});

describe("matchTier", () => {
  it("puts an exact title first", () => {
    expect(matchTier("dune", candidate("Dune"))).toBe(MatchTier.Exact);
    expect(matchTier("  DUNE ", candidate("Dune"))).toBe(MatchTier.Exact);
  });

  it("then a title that begins with it", () => {
    expect(matchTier("dune", candidate("Dune: Part Two"))).toBe(MatchTier.Prefix);
  });

  it("then a title where it starts a word", () => {
    expect(matchTier("dune", candidate("Jodorowsky's Dune"))).toBe(MatchTier.WordStart);
  });

  it("then a title that merely contains it", () => {
    expect(matchTier("une", candidate("Dune"))).toBe(MatchTier.Contains);
  });

  it("then a creator, when the title says nothing", () => {
    // Searching a director's name is a real search, and nothing in the
    // title will ever match it.
    expect(matchTier("celine song", candidate("Past Lives", "movie", "Celine Song"))).toBe(
      MatchTier.Creator
    );
  });

  it("keeps a result the catalog matched on something it did not show us", () => {
    // An alternate title, an alias, a translation. Dropping it would be
    // worse than ranking it last.
    expect(matchTier("dune", candidate("Arrakis"))).toBe(MatchTier.None);
  });

  it("never claims a match for an empty query", () => {
    expect(matchTier("", candidate("Dune"))).toBe(MatchTier.None);
    expect(matchTier("   ", candidate("Dune"))).toBe(MatchTier.None);
  });

  it("does not let a creator outrank its own title", () => {
    // Title first, always: a film called "Dune" directed by someone else
    // beats a film by a director called Dune.
    const byTitle = matchTier("dune", candidate("Dune", "movie", "Denis Villeneuve"));
    const byCreator = matchTier("dune", candidate("Arrakis", "movie", "Dune Jones"));
    expect(byTitle).toBeLessThan(byCreator);
  });
});

describe("rankCandidates", () => {
  it("lifts an exact match above a catalog's own first result", () => {
    // The whole complaint: typing a title in full and finding it below
    // things that merely share a word with it.
    const movies = [candidate("Dune: Part Two"), candidate("Dune")];
    expect(titles(rankCandidates("dune", [movies]))).toEqual(["Dune", "Dune: Part Two"]);
  });

  it("interleaves the catalogs rather than clumping them", () => {
    // Four requests, each confident about its own best answer. Concatenating
    // put ten loosely-matching films above the novel.
    const movies = [candidate("Dune", "movie"), candidate("Dune: Part Two", "movie")];
    const books = [candidate("Dune", "book"), candidate("Dune Messiah", "book")];

    expect(titles(rankCandidates("dune", [movies, books]))).toEqual([
      "Dune",
      "Dune",
      "Dune: Part Two",
      "Dune Messiah"
    ]);
  });

  it("keeps each catalog's own order inside a tier", () => {
    // TMDB knows which Dune you meant better than any rule here does, so
    // its judgement decides ties.
    const movies = [
      candidate("Dune Drifter"),
      candidate("Dune Warriors"),
      candidate("Dune Country")
    ];
    expect(titles(rankCandidates("dune", [movies]))).toEqual([
      "Dune Drifter",
      "Dune Warriors",
      "Dune Country"
    ]);
  });

  it("ranks a creator match below every title match", () => {
    const movies = [
      candidate("Past Lives", "movie", "Celine Song"),
      candidate("Song of the Sea", "movie", "Tomm Moore")
    ];
    expect(titles(rankCandidates("song", [movies]))).toEqual([
      "Song of the Sea",
      "Past Lives"
    ]);
  });

  it("keeps unmatched results, last", () => {
    const movies = [candidate("Arrakis"), candidate("Dune")];
    expect(titles(rankCandidates("dune", [movies]))).toEqual(["Dune", "Arrakis"]);
  });

  it("drops a duplicate that came back from two requests", () => {
    const first = [candidate("Dune", "movie")];
    const second = [candidate("Dune", "movie"), candidate("Dune: Part Two", "movie")];
    expect(titles(rankCandidates("dune", [first, second]))).toEqual([
      "Dune",
      "Dune: Part Two"
    ]);
  });

  it("returns everything it was given, minus duplicates", () => {
    // A ranking that silently loses results is worse than a bad order.
    const movies = [candidate("Dune"), candidate("Arrakis"), candidate("Jodorowsky's Dune")];
    const books = [candidate("Dune", "book")];
    expect(rankCandidates("dune", [movies, books])).toHaveLength(4);
  });

  it("leaves an empty query's results in the order they arrived", () => {
    // Nothing to rank by. Reordering on no signal would be noise.
    const movies = [candidate("Beta"), candidate("Alpha")];
    expect(titles(rankCandidates("", [movies]))).toEqual(["Beta", "Alpha"]);
  });

  it("handles no results at all", () => {
    expect(rankCandidates("dune", [[], []])).toEqual([]);
  });

  it("ranks a non-Latin title the same way as any other", () => {
    const films = [candidate("もののけ姫"), candidate("千と千尋の神隠し")];
    expect(titles(rankCandidates("千と千尋の神隠し", [films]))).toEqual([
      "千と千尋の神隠し",
      "もののけ姫"
    ]);
  });
});
