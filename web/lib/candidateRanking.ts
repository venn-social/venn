import type { MediaCandidate } from "@/lib/catalog/types";

/**
 * How search results from four catalogs become one list.
 *
 * An "All" search asks TMDB, OpenLibrary and MusicBrainz separately and
 * used to show the answers concatenated — every movie, then every show,
 * then every book, then every album. So searching "dune" put ten
 * loosely-matching films above the novel, and a title typed in full could
 * sit below things that merely share a word with it. The order carried no
 * information except which request was written first.
 *
 * Two signals decide it instead, in this order:
 *
 * 1. **How well the title answers what you typed** — ``matchTier``.
 * 2. **Where its own catalog ranked it** — TMDB knows more about which Dune
 *    you meant than any rule here does, so its judgement is kept and only
 *    used *within* a tier.
 *
 * The second signal is what makes an "All" search interleave rather than
 * clump: the best movie, the best book and the best album land next to each
 * other, then the second of each. Ranking by tier alone would have put all
 * four exact matches in whatever order the requests happened to resolve.
 *
 * Mirrors `ios/Venn/Utils/CandidateRanking.swift` test for test.
 */

/**
 * How well a title answers a query. Lower is better; the gaps are
 * deliberate ordering, not scores to add up.
 */
export enum MatchTier {
  /** The title is what you typed. */
  Exact = 0,
  /** The title begins with what you typed. */
  Prefix = 1,
  /** What you typed starts a word inside the title. */
  WordStart = 2,
  /** What you typed appears somewhere in the title. */
  Contains = 3,
  /** The title does not match, but the creator does. */
  Creator = 4,
  /**
   * Neither matches. The catalog returned it for a reason it has not shown
   * us — an alternate title, an alias, a translation — so it keeps its
   * place relative to other unmatched results rather than being dropped.
   */
  None = 5
}

/**
 * Lowercase, unaccented, punctuation flattened to spaces.
 *
 * Punctuation becomes a space rather than nothing so "Dune: Part Two"
 * matches "dune part" — collapsing it to "duneparttwo" would make that a
 * substring hit by accident while breaking the word boundaries the tiers
 * depend on.
 *
 * What survives is any Unicode letter or number, not `[a-z0-9]`. An ASCII
 * allowlist turned every Japanese title into an empty string, which made
 * every result tier `None` for a reader venn ships a language setting for.
 * It degraded to the catalog's own order rather than breaking, which is
 * exactly why it would never have been noticed.
 */
export function normalizeForMatch(value: string): string {
  return value
    .normalize("NFD")
    .replace(/[̀-ͯ]/g, "")
    .toLowerCase()
    .replace(/[^\p{L}\p{N}]+/gu, " ")
    .trim();
}

/** Which tier `candidate` falls in for `query`. */
export function matchTier(query: string, candidate: MediaCandidate): MatchTier {
  const needle = normalizeForMatch(query);
  if (needle.length === 0) return MatchTier.None;

  const title = normalizeForMatch(candidate.title);
  if (title === needle) return MatchTier.Exact;
  if (title.startsWith(`${needle} `)) return MatchTier.Prefix;
  if (title.includes(` ${needle}`)) return MatchTier.WordStart;
  if (title.includes(needle)) return MatchTier.Contains;

  const creator = candidate.primaryCreator ? normalizeForMatch(candidate.primaryCreator) : "";
  if (creator.length > 0 && creator.includes(needle)) return MatchTier.Creator;

  return MatchTier.None;
}

/**
 * Merge per-catalog result lists into one ranked list.
 *
 * `groups` is one array per request, each still in its catalog's own order
 * — that order is the second signal, so it must not be flattened before it
 * gets here. Duplicates are removed by candidate id, keeping the first
 * occurrence, because the same title can come back from two requests when
 * a kind is searched more than once.
 */
export function rankCandidates(
  query: string,
  groups: readonly (readonly MediaCandidate[])[]
): MediaCandidate[] {
  const ranked = groups.flatMap((group, groupIndex) =>
    group.map((candidate, providerRank) => ({
      candidate,
      tier: matchTier(query, candidate),
      providerRank,
      groupIndex
    }))
  );

  ranked.sort(
    (a, b) =>
      a.tier - b.tier || a.providerRank - b.providerRank || a.groupIndex - b.groupIndex
  );

  const seen = new Set<string>();
  const out: MediaCandidate[] = [];
  for (const { candidate } of ranked) {
    if (seen.has(candidate.id)) continue;
    seen.add(candidate.id);
    out.push(candidate);
  }
  return out;
}
