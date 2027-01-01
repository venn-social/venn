/**
 * Shared HTTP plumbing for the external catalog providers (TMDB, Open
 * Library, MusicBrainz).
 *
 * Ports `ios/Venn/Services/Catalog/ExternalAPI.swift`: each provider builds
 * its own URLs and decodes its own wire format, while request execution and
 * HTTP-status → semantic-error mapping live here so the policy is defined
 * once (ADR 0006).
 *
 * Two things this adds that the per-provider `fetch` calls did not have:
 *
 *  - **A deadline.** Open Library can take ten seconds to answer. Without a
 *    timeout the route handler waits the full platform limit and the user
 *    sees a search that never returns, which reads as "nothing came up"
 *    rather than "this is slow".
 *  - **One retry on 5xx.** Open Library answers a slow query with a 500
 *    often enough to measure (roughly one request in four, before the
 *    field list was narrowed). A transient provider fault should not be a
 *    failed search when asking again costs one second.
 */

/** Why a catalog request failed, in terms the UI can act on. */
export type CatalogFailure = "unauthorized" | "rateLimited" | "unavailable" | "invalid";

export class CatalogError extends Error {
  readonly failure: CatalogFailure;
  /** Provider and status, for the log — never for the user. */
  readonly detail: string;

  constructor(failure: CatalogFailure, detail: string) {
    super(detail);
    this.name = "CatalogError";
    this.failure = failure;
    this.detail = detail;
  }
}

/** Long enough for a cold Open Library, short enough to still retry once. */
const TIMEOUT_MS = 6000;

function failureFor(status: number): CatalogFailure {
  if (status === 401 || status === 403) return "unauthorized";
  // 503 is "overloaded, come back later" — the same guidance as a 429.
  if (status === 429 || status === 503) return "rateLimited";
  if (status >= 500) return "unavailable";
  return "invalid";
}

/**
 * GET `url`, returning parsed JSON.
 *
 * Retries once on a 5xx or a transport failure (timeout included). A 4xx is
 * not retried: asking the same bad question again cannot give a better
 * answer.
 */
export async function catalogFetch<T>(
  url: string,
  options: { provider: string; userAgent?: string }
): Promise<T> {
  let last: CatalogError | null = null;

  for (let attempt = 0; attempt < 2; attempt += 1) {
    try {
      const response = await fetch(url, {
        headers: options.userAgent ? { "User-Agent": options.userAgent } : undefined,
        signal: AbortSignal.timeout(TIMEOUT_MS)
      });

      if (response.ok) return (await response.json()) as T;

      const error = new CatalogError(
        failureFor(response.status),
        `${options.provider} answered ${response.status}`
      );
      // A 4xx is the caller's fault and will not change on a second ask.
      if (response.status < 500) throw error;
      last = error;
    } catch (error) {
      if (error instanceof CatalogError) {
        if (error.failure !== "unavailable") throw error;
        last = error;
      } else {
        // The deadline firing, or DNS/socket trouble.
        last = new CatalogError(
          "unavailable",
          `${options.provider} did not answer: ${error instanceof Error ? error.message : "unknown"}`
        );
        // A deadline that has already expired is not a transient fault, and
        // retrying it does not cost "one second" the way retrying a 500
        // does — it costs another whole TIMEOUT_MS. The caller is a fan-out
        // over four providers whose slowest member sets the speed of the
        // entire search, so this one retry was the difference between a
        // 7-second search and a 14-second one: Open Library timing out
        // twice on "the bear" held back 60 results that three other
        // catalogs had already returned in 2.4 seconds.
        //
        // A socket or DNS blip still gets its second ask: those fail in
        // milliseconds, so asking again is genuinely cheap.
        if (error instanceof Error && error.name === "TimeoutError") throw last;
      }
    }
  }

  throw last ?? new CatalogError("unavailable", `${options.provider} did not answer`);
}
