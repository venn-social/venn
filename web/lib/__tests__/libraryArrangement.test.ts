import { describe, expect, it } from "vitest";
import {
  arrangeLibrary,
  availableArrangements,
  decadeLabel,
  titleBucket,
  titleSortKey
} from "@/lib/libraryArrangement";
import type { LibraryItem } from "@/lib/library";
import type { MediaKind } from "@/lib/media";

interface Options {
  title?: string;
  rating?: number | null;
  logged?: string;
  year?: number | null;
  kind?: MediaKind;
}

function item(id: string, options: Options = {}): LibraryItem {
  return {
    id,
    action: options.rating == null ? "logged" : "rated",
    rating: options.rating ?? null,
    caption: null,
    createdAt: new Date(options.logged ?? "2026-08-01T10:00:00Z"),
    hallPosition: null,
    media: {
      id: `m-${id}`,
      kind: options.kind ?? "movie",
      title: options.title ?? `Title ${id}`,
      year: options.year ?? null,
      primaryCreator: null,
      coverUrl: null,
      coverPath: null,
      externalSource: null,
      externalId: null
    }
  };
}

/** Shorthand for asserting the shape of a cut: [heading, ...item ids]. */
function shape(items: LibraryItem[], arrangement: Parameters<typeof arrangeLibrary>[1]) {
  return arrangeLibrary(items, arrangement).map((section) => [
    section.title,
    ...section.items.map((entry) => entry.id)
  ]);
}

describe("titleSortKey", () => {
  it("drops a leading article so The Bear files under B", () => {
    expect(titleSortKey("The Bear")).toBe("bear");
    expect(titleSortKey("A Little Life")).toBe("littlelife");
    expect(titleSortKey("An Education")).toBe("education");
  });

  it("drops only the leading one, not an article inside the title", () => {
    expect(titleSortKey("The Wind in the Willows")).toBe("windinthewillows");
  });

  it("does not eat a word that merely starts with an article", () => {
    expect(titleSortKey("Theatre of Blood")).toBe("theatreofblood");
    expect(titleSortKey("Annihilation")).toBe("annihilation");
  });

  it("ignores punctuation so it cannot jump the queue", () => {
    expect(titleSortKey("'Salem's Lot")).toBe("salemslot");
  });
});

describe("titleBucket", () => {
  it("buckets by the letter the title sorts under, not the one it starts with", () => {
    expect(titleBucket("The Bear")).toBe("B");
  });

  it("puts digits and other scripts together under #", () => {
    expect(titleBucket("1984")).toBe("#");
    expect(titleBucket("海辺のカフカ")).toBe("#");
  });
});

describe("decadeLabel", () => {
  it("names the decade a year sits in", () => {
    expect(decadeLabel(1994)).toBe("1990s");
    expect(decadeLabel(2000)).toBe("2000s");
    expect(decadeLabel(2026)).toBe("2020s");
  });
});

describe("arrangeLibrary", () => {
  it("returns no sections at all for an empty shelf", () => {
    expect(arrangeLibrary([], "logged")).toEqual([]);
  });

  it("leaves 'recent' as one unlabelled section in the order given", () => {
    const items = [item("a"), item("b"), item("c")];
    expect(shape(items, "recent")).toEqual([["", "a", "b", "c"]]);
  });

  it("never mutates the items it was given", () => {
    const items = [item("a", { title: "Zodiac" }), item("b", { title: "Amadeus" })];
    arrangeLibrary(items, "title");
    expect(items.map((entry) => entry.id)).toEqual(["a", "b"]);
  });

  it("cuts 'logged' into years, newest first", () => {
    const items = [
      item("old", { logged: "2024-03-02T00:00:00Z" }),
      item("new", { logged: "2026-01-05T00:00:00Z" }),
      item("mid", { logged: "2025-11-30T00:00:00Z" })
    ];
    expect(shape(items, "logged")).toEqual([
      ["2026", "new"],
      ["2025", "mid"],
      ["2024", "old"]
    ]);
  });

  it("orders 'rating' strongest to weakest, then unrated last", () => {
    const items = [
      item("none"),
      item("awful", { rating: 1 }),
      item("meh", { rating: 2 }),
      item("fine", { rating: 3 }),
      item("good", { rating: 4 }),
      item("great", { rating: 5 })
    ];
    expect(shape(items, "rating")).toEqual([
      ["Don't Miss It", "great"],
      ["Worth It", "good"],
      ["Maybe", "fine"],
      ["Not For Me", "meh"],
      ["Don't Bother", "awful"],
      ["Unrated", "none"]
    ]);
  });

  it("omits a rating section nothing falls in", () => {
    const items = [item("great", { rating: 5 }), item("also", { rating: 5 })];
    expect(shape(items, "rating")).toEqual([["Don't Miss It", "great", "also"]]);
  });

  it("cuts 'released' into decades, newest first, undated last", () => {
    const items = [
      item("unknown"),
      item("nineties", { year: 1994 }),
      item("recent", { year: 2024 }),
      item("alsoNineties", { year: 1999 })
    ];
    expect(shape(items, "released")).toEqual([
      ["2020s", "recent"],
      ["1990s", "alsoNineties", "nineties"],
      ["No release date", "unknown"]
    ]);
  });

  it("cuts 'title' alphabetically with # last", () => {
    const items = [
      item("nums", { title: "1984" }),
      item("bear", { title: "The Bear" }),
      item("ama", { title: "Amadeus" })
    ];
    expect(shape(items, "title")).toEqual([
      ["A", "ama"],
      ["B", "bear"],
      ["#", "nums"]
    ]);
  });

  it("keeps every item: a cut never loses or duplicates one", () => {
    const items = [
      item("a", { rating: 5, year: 1994, logged: "2024-01-01T00:00:00Z", title: "The Bear" }),
      item("b", { year: 2024, logged: "2026-01-01T00:00:00Z", title: "1984" }),
      item("c", { rating: 1, logged: "2025-01-01T00:00:00Z", title: "Amadeus" })
    ];
    for (const arrangement of ["recent", "logged", "rating", "released", "title"] as const) {
      const flat = arrangeLibrary(items, arrangement).flatMap((section) =>
        section.items.map((entry) => entry.id)
      );
      expect([...flat].sort()).toEqual(["a", "b", "c"]);
    }
  });
});

describe("availableArrangements", () => {
  it("offers nothing but 'recent' for a shelf of one", () => {
    expect(availableArrangements([item("a", { rating: 5, year: 1994 })])).toEqual(["recent"]);
  });

  it("always leads with 'recent'", () => {
    expect(availableArrangements([item("a"), item("b")])[0]).toBe("recent");
  });

  it("withholds 'logged' when everything was logged the same year", () => {
    const items = [
      item("a", { logged: "2026-01-01T00:00:00Z" }),
      item("b", { logged: "2026-09-09T00:00:00Z" })
    ];
    expect(availableArrangements(items)).not.toContain("logged");
  });

  it("offers 'logged' once two years are in play", () => {
    const items = [
      item("a", { logged: "2025-01-01T00:00:00Z" }),
      item("b", { logged: "2026-09-09T00:00:00Z" })
    ];
    expect(availableArrangements(items)).toContain("logged");
  });

  it("withholds 'rating' from a shelf with nothing rated", () => {
    expect(availableArrangements([item("a"), item("b")])).not.toContain("rating");
  });

  it("offers 'rating' as soon as one thing is rated", () => {
    expect(availableArrangements([item("a", { rating: 3 }), item("b")])).toContain("rating");
  });

  it("withholds 'released' when one decade covers everything", () => {
    const items = [item("a", { year: 2021 }), item("b", { year: 2024 })];
    expect(availableArrangements(items)).not.toContain("released");
  });

  it("withholds 'title' when every title buckets the same", () => {
    const items = [item("a", { title: "Arrival" }), item("b", { title: "Amadeus" })];
    expect(availableArrangements(items)).not.toContain("title");
  });
});
