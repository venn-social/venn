import type { LibraryItem } from "@/lib/library";
import {
  ratingToRecommendation,
  RECOMMENDATION_ORDER,
  RECOMMENDATION_PHRASE
} from "@/lib/recommendation";

/**
 * How the collection wall is arranged.
 *
 * The shelf used to offer exactly one axis — media kind — and the feedback
 * was that format is the least interesting thing about a collection: "would
 * be cool if there were other ways to organize everything aside from media
 * format (i.e. date, genre, etc) but also still have the massive wall".
 *
 * So this groups rather than replaces. Every arrangement returns the same
 * covers in the same grid, cut into labelled sections — the wall stays a
 * wall. Kind remains its own filter alongside, because narrowing to books
 * and *then* arranging them by year is a different question from either on
 * its own.
 *
 * Mirrored by ios/Venn/Models/LibraryArrangement.swift. The groupings, the
 * section titles, and the order sections come back in are defined here and
 * copied there by hand (rule 17) — if you change one, change both.
 */
export type LibraryArrangement = "recent" | "logged" | "rating" | "released" | "title";

/** One labelled run of the wall. */
export interface LibrarySection {
  /** Stable across re-renders; used as the React key. */
  key: string;
  /**
   * The heading. Empty for `recent`, which is one unlabelled section —
   * the shelf's own order needs no explaining.
   */
  title: string;
  items: LibraryItem[];
}

export const ARRANGEMENT_LABEL: Record<LibraryArrangement, string> = {
  recent: "Recent",
  logged: "Date logged",
  rating: "Rating",
  released: "Release date",
  title: "Title"
};

/**
 * Sections for the rating arrangement run strongest to weakest, and are
 * headed by the phrase the user picked — "Don't Miss It", not "Loved".
 *
 * The section titles used to be a fourth vocabulary of their own. There is
 * now exactly one word per tier, in `RECOMMENDATION_PHRASE`, so a heading
 * cannot drift from the tile that produced the things under it.
 */

/**
 * Leading articles dropped when sorting by title, so *The Bear* files
 * under B and *A Little Life* under L.
 *
 * Every catalog that sorts titles does this, and not doing it buckets a
 * third of a collection under T. It is also the same instinct behind the
 * search fix: a leading "the" is noise in a title, not part of it.
 *
 * Deliberately English-only. Guessing at articles across every language a
 * catalog returns would mis-file more than it fixed, and the fallback —
 * filing under the first letter as written — is correct, just less tidy.
 */
const ARTICLES = ["the ", "a ", "an "];

/**
 * What a title sorts as: articles dropped, case folded, and everything that
 * is not a letter or a digit removed — spaces included, so this sorts
 * letter by letter rather than word by word, and an apostrophe in
 * *'Salem's Lot* cannot jump the queue ahead of every letter.
 */
export function titleSortKey(title: string): string {
  let value = title.trim().toLocaleLowerCase();
  for (const article of ARTICLES) {
    if (value.startsWith(article)) {
      value = value.slice(article.length);
      break;
    }
  }
  return value.replace(/[^\p{L}\p{N}]/gu, "");
}

/**
 * The bucket a title falls in: its first letter, or `#` for a title that
 * starts with a digit or a script this does not case-fold to A–Z.
 *
 * Non-Latin titles land in `#` together rather than each in their own
 * section — one short section of "everything else" beats a scatter of
 * single-item headings in a wall meant to be scanned.
 */
export function titleBucket(title: string): string {
  const key = titleSortKey(title);
  const first = key.slice(0, 1).toLocaleUpperCase();
  return /^[A-Z]$/.test(first) ? first : "#";
}

/** The decade a year sits in, as it is shown: 1994 → "1990s". */
export function decadeLabel(year: number): string {
  return `${Math.floor(year / 10) * 10}s`;
}

function byNewestLogged(a: LibraryItem, b: LibraryItem): number {
  return b.createdAt.getTime() - a.createdAt.getTime();
}

/**
 * Group into sections keyed by `keyOf`, preserving the order keys are first
 * seen. Items that have no key (null) are collected separately so the
 * caller can place them last rather than wherever they happened to fall.
 */
function bucket<K extends string>(
  items: LibraryItem[],
  keyOf: (item: LibraryItem) => K | null
): { keys: K[]; groups: Map<K, LibraryItem[]>; unkeyed: LibraryItem[] } {
  const groups = new Map<K, LibraryItem[]>();
  const keys: K[] = [];
  const unkeyed: LibraryItem[] = [];

  for (const item of items) {
    const key = keyOf(item);
    if (key === null) {
      unkeyed.push(item);
      continue;
    }
    const existing = groups.get(key);
    if (existing) {
      existing.push(item);
    } else {
      groups.set(key, [item]);
      keys.push(key);
    }
  }

  return { keys, groups, unkeyed };
}

/**
 * Cut the shelf into sections.
 *
 * Pure, and the single definition of every grouping rule: the component
 * renders whatever comes back and holds no opinion about how it was cut.
 * Never mutates `items`.
 *
 * An empty shelf returns no sections at all rather than one empty one, so
 * the caller's own empty state is what shows.
 */
export function arrangeLibrary(
  items: LibraryItem[],
  arrangement: LibraryArrangement
): LibrarySection[] {
  if (items.length === 0) return [];

  switch (arrangement) {
    case "recent":
      // The shelf's own order: curated positions first, then newest. Left
      // exactly as the query returned it — this is the one arrangement in
      // which a manual reorder means anything.
      return [{ key: "recent", title: "", items }];

    case "logged": {
      // Year rather than month: a month-by-month wall of two covers each
      // stops being a wall. Newest first, matching the default.
      const sorted = [...items].sort(byNewestLogged);
      const { keys, groups } = bucket(sorted, (item) =>
        item.createdAt.getFullYear().toString()
      );
      return keys.map((key) => ({ key, title: key, items: groups.get(key) ?? [] }));
    }

    case "rating": {
      const sorted = [...items].sort(byNewestLogged);
      const { groups, unkeyed } = bucket(sorted, (item) => ratingToRecommendation(item.rating));
      const sections: LibrarySection[] = RECOMMENDATION_ORDER.filter((choice) => groups.has(choice)).map(
        (choice) => ({
          key: choice,
          title: RECOMMENDATION_PHRASE[choice],
          items: groups.get(choice) ?? []
        })
      );
      // Unrated last, and only when there is something in it. Putting it
      // first would bury the opinions under the things with none.
      if (unkeyed.length > 0) {
        sections.push({ key: "unrated", title: "Unrated", items: unkeyed });
      }
      return sections;
    }

    case "released": {
      // Newest decade first, within it newest year first, then the title
      // order so a decade of one year is not arbitrary.
      const sorted = [...items].sort((a, b) => {
        const left = a.media.year ?? -Infinity;
        const right = b.media.year ?? -Infinity;
        if (left !== right) return right - left;
        return titleSortKey(a.media.title).localeCompare(titleSortKey(b.media.title));
      });
      const { keys, groups, unkeyed } = bucket(sorted, (item) =>
        item.media.year === null ? null : decadeLabel(item.media.year)
      );
      const sections = keys.map((key) => ({ key, title: key, items: groups.get(key) ?? [] }));
      if (unkeyed.length > 0) {
        sections.push({ key: "undated", title: "No release date", items: unkeyed });
      }
      return sections;
    }

    case "title": {
      const sorted = [...items].sort((a, b) =>
        titleSortKey(a.media.title).localeCompare(titleSortKey(b.media.title))
      );
      const { keys, groups } = bucket(sorted, (item) => titleBucket(item.media.title));
      // `#` sorts before A by code point but reads as "everything else", so
      // it goes last.
      const letters = keys.filter((key) => key !== "#").sort();
      const ordered = keys.includes("#") ? [...letters, "#"] : letters;
      return ordered.map((key) => ({ key, title: key, items: groups.get(key) ?? [] }));
    }
  }
}

/**
 * The arrangements worth offering for this shelf.
 *
 * Same rule as `MediaKindFilter`: a control that cannot tell anything apart
 * is noise. Sorting an unrated saved shelf by rating, or a six-item shelf
 * logged on one afternoon by date, produces a single section with a
 * heading — which looks like the feature is broken rather than inapplicable.
 *
 * `recent` is always present and always first, so the result is never empty
 * and the default never has to be special-cased.
 */
export function availableArrangements(items: LibraryItem[]): LibraryArrangement[] {
  const available: LibraryArrangement[] = ["recent"];
  if (items.length < 2) return available;

  const loggedYears = new Set(items.map((item) => item.createdAt.getFullYear()));
  if (loggedYears.size > 1) available.push("logged");

  if (items.some((item) => ratingToRecommendation(item.rating) !== null)) available.push("rating");

  const decades = new Set(
    items
      .map((item) => item.media.year)
      .filter((year): year is number => year !== null)
      .map(decadeLabel)
  );
  if (decades.size > 1) available.push("released");

  const buckets = new Set(items.map((item) => titleBucket(item.media.title)));
  if (buckets.size > 1) available.push("title");

  return available;
}
