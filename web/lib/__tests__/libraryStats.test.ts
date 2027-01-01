import { describe, expect, it } from "vitest";
import { libraryStats, STATS_MINIMUM, verdictSummary } from "@/lib/libraryStats";
import type { LibraryItem } from "@/lib/library";
import type { MediaKind } from "@/lib/media";

let seq = 0;

function item(kind: MediaKind, rating: number | null = null): LibraryItem {
  seq += 1;
  return {
    id: `p${seq}`,
    action: rating === null ? "logged" : "rated",
    rating,
    caption: null,
    createdAt: new Date("2026-06-01T00:00:00Z"),
    hallPosition: null,
    media: {
      id: `m${seq}`,
      kind,
      title: `Title ${seq}`,
      year: 2020,
      primaryCreator: null,
      coverUrl: null,
      coverPath: null,
      externalId: null,
      externalSource: null
    }
  };
}

describe("libraryStats", () => {
  it("counts the whole shelf and each kind in it", () => {
    const stats = libraryStats([item("movie"), item("movie"), item("book")]);

    expect(stats.total).toBe(3);
    expect(stats.byKind).toEqual([
      { kind: "movie", count: 2 },
      { kind: "book", count: 1 }
    ]);
  });

  it("leaves out kinds the shelf does not hold", () => {
    const stats = libraryStats([item("album")]);

    expect(stats.byKind.map((entry) => entry.kind)).toEqual(["album"]);
  });

  it("breaks a tie by the canonical kind order, not by what came first", () => {
    // Otherwise the same shelf reads differently depending on the sort the
    // reader happens to have chosen above it.
    const bookFirst = libraryStats([item("book"), item("movie")]);
    const movieFirst = libraryStats([item("movie"), item("book")]);

    expect(bookFirst.byKind).toEqual(movieFirst.byKind);
  });

  it("counts only the items carrying a verdict", () => {
    const stats = libraryStats([item("movie", 5), item("movie"), item("book", 4)]);

    expect(stats.rated).toBe(2);
    expect(stats.mix).toEqual([
      { choice: "dontMiss", count: 1 },
      { choice: "worthIt", count: 1 }
    ]);
  });

  it("has nothing to say about a watchlist", () => {
    const stats = libraryStats([item("movie"), item("book")]);

    expect(stats.rated).toBe(0);
    expect(stats.mix).toEqual([]);
  });
});

describe("verdictSummary", () => {
  const worthIt = (n: number) => Array.from({ length: n }, () => item("movie", 4));

  it("names a clear favourite", () => {
    expect(verdictSummary(libraryStats(worthIt(6)))).toBe("Mostly worth it");
  });

  it("uses the shelf-level wording, not the single-title wording", () => {
    // "Don't Miss It" is a sentence about one film. Said over ninety of
    // them it is a different claim.
    const stats = libraryStats(Array.from({ length: 6 }, () => item("movie", 5)));

    expect(verdictSummary(stats)).toBe("Mostly unmissable");
  });

  it("says nothing when two tiers are close", () => {
    const stats = libraryStats([...worthIt(4), ...Array.from({ length: 3 }, () => item("book", 5))]);

    expect(verdictSummary(stats)).toBeNull();
  });

  it("says nothing when the leader is a minority of what is rated", () => {
    const stats = libraryStats([
      ...worthIt(2),
      ...Array.from({ length: 2 }, () => item("book", 5)),
      ...Array.from({ length: 2 }, () => item("show", 3)),
      ...Array.from({ length: 2 }, () => item("album", 1))
    ]);

    expect(verdictSummary(stats)).toBeNull();
  });

  it("says nothing from too few verdicts to generalise from", () => {
    expect(verdictSummary(libraryStats(worthIt(STATS_MINIMUM - 1)))).toBeNull();
  });
});
