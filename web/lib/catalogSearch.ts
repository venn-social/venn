import { rankCandidates } from "@/lib/candidateRanking";
import type { MediaCandidate } from "@/lib/catalog/types";
import type { MediaKind } from "@/lib/media";

/**
 * The fan-out behind every search box: Explorer, the composer, and the
 * add-to-list sheet all ask `/api/catalog/search` once per media kind,
 * because "All" spans four separate catalogs with four separate providers.
 *
 * It exists as one function because the three call sites had each written
 * the fan-out themselves and had each got it wrong in a different way:
 *
 *  - **The composer threw away every result when any one provider failed.**
 *    It ran `Promise.all` over four fetches and threw on the first
 *    non-ok response, so a single 502 from Open Library rejected the whole
 *    thing and left the user with an error and zero rows — while TMDB and
 *    MusicBrainz had already returned sixty. Logging something is the
 *    central action of the app, and this broke it whenever one of four
 *    suppliers was having a bad minute.
 *  - **Explorer tolerated the failure but still paid for it.** Its
 *    `Promise.all` resolved only once the slowest provider had given up, so
 *    results that were in hand at 2.4 seconds appeared at 13.9.
 *  - **Neither guarded against a stale answer.** The debounce cancels a
 *    pending timer, not an in-flight request, so a slow fan-out for "the
 *    b" could land after a fast one for "the bear" and overwrite it.
 *
 * So: results are published as each catalog answers rather than when the
 * last one does, a provider that fails contributes nothing instead of
 * breaking the search, an error is reported only when *every* provider
 * failed, and an aborted search publishes nothing at all.
 */

/** What the caller renders. Published once per provider that settles. */
export interface CatalogSearchUpdate {
  /** Ranked across every kind that has answered so far. */
  candidates: MediaCandidate[];
  /** True until the last provider settles. */
  searching: boolean;
  /**
   * Set only when every kind failed. One provider failing is a quieter
   * thing than a broken search and must not read like one — the rows that
   * did arrive are the message.
   */
  error: string | null;
}

/** Last resort, when a provider failed without saying anything usable. */
const FALLBACK_ERROR = "Search is having trouble right now. Try again in a moment.";

interface CatalogSearchOptions {
  /** Abort to supersede this search; nothing further is published. */
  signal?: AbortSignal;
  /** Injected in tests. */
  fetchImpl?: typeof fetch;
}

/**
 * Search `kinds` for `term`, calling `onUpdate` each time a provider
 * settles. Never rejects: a provider's failure is reported through
 * `onUpdate`, so the caller has no error path of its own to get wrong.
 */
export async function searchCatalog(
  term: string,
  kinds: readonly MediaKind[],
  onUpdate: (update: CatalogSearchUpdate) => void,
  options: CatalogSearchOptions = {}
): Promise<void> {
  const { signal } = options;
  const doFetch = options.fetchImpl ?? fetch;

  if (kinds.length === 0) {
    if (!signal?.aborted) onUpdate({ candidates: [], searching: false, error: null });
    return;
  }

  // Indexed by kind, not appended to: `rankCandidates` reads a group's
  // position as that provider's own ranking, so the order the answers
  // happen to arrive in must not become part of the result order.
  const groups: MediaCandidate[][] = kinds.map(() => []);
  const errors: (string | null)[] = kinds.map(() => null);
  let settled = 0;

  function publish() {
    if (signal?.aborted) return;
    const done = settled === kinds.length;
    const allFailed = done && errors.every((message) => message !== null);
    onUpdate({
      candidates: rankCandidates(term, groups),
      searching: !done,
      error: allFailed ? (errors.find((message) => message !== null) ?? FALLBACK_ERROR) : null
    });
  }

  await Promise.all(
    kinds.map(async (kind, index) => {
      try {
        const response = await doFetch(
          `/api/catalog/search?kind=${kind}&q=${encodeURIComponent(term)}`,
          { signal }
        );
        const json = await response.json();
        if (!response.ok) {
          throw new Error(typeof json?.error === "string" ? json.error : FALLBACK_ERROR);
        }
        groups[index] = (json?.candidates ?? []) as MediaCandidate[];
      } catch (caught) {
        // An abort is this search being replaced, not a provider failing.
        // Recording it as an error would let a superseded search be the
        // thing that decides every kind failed.
        if (signal?.aborted) return;
        errors[index] = caught instanceof Error ? caught.message : FALLBACK_ERROR;
      } finally {
        settled += 1;
        publish();
      }
    })
  );
}
