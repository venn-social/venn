import { describe, expect, it, vi } from "vitest";
import type { MediaCandidate } from "@/lib/catalog/types";
import { searchCatalog, type CatalogSearchUpdate } from "@/lib/catalogSearch";
import type { MediaKind } from "@/lib/media";

function candidate(kind: MediaKind, title: string): MediaCandidate {
  return {
    id: `tmdb:${kind}:${title}`,
    title,
    primaryCreator: null,
    year: null,
    coverUrl: null,
    overview: null,
    externalId: title,
    externalSource: "tmdb",
    kind
  };
}

/**
 * A fetch whose per-kind answers are resolved by hand, so a test can make
 * one provider answer before another and assert what was published in
 * between. The real failure being covered only happens in that gap.
 */
function controllableFetch(kinds: readonly MediaKind[]) {
  const settle: Record<string, (value: { status: number; body: unknown }) => void> = {};
  const pending = new Map<string, Promise<{ status: number; body: unknown }>>();
  for (const kind of kinds) {
    pending.set(
      kind,
      new Promise((resolve) => {
        settle[kind] = resolve;
      })
    );
  }

  const fetchImpl = (async (url: string | URL) => {
    const kind = new URL(String(url), "https://venn.test").searchParams.get("kind") ?? "";
    const { status, body } = await (pending.get(kind) ?? Promise.resolve({ status: 200, body: {} }));
    return {
      ok: status >= 200 && status < 300,
      status,
      json: async () => body
    } as Response;
  }) as unknown as typeof fetch;

  return {
    fetchImpl,
    answer: (kind: MediaKind, candidates: MediaCandidate[]) =>
      settle[kind]({ status: 200, body: { candidates } }),
    fail: (kind: MediaKind, error: string) => settle[kind]({ status: 502, body: { error } })
  };
}

/** Let the microtask queue drain so a settled fetch reaches `onUpdate`. */
const flush = () => new Promise((resolve) => setTimeout(resolve, 0));

describe("searchCatalog", () => {
  it("publishes each catalog's results as it answers, not when the last one does", async () => {
    // The defect this exists for: sixty rows from three providers sat
    // unshown for eleven seconds while a fourth ran out its deadline.
    const kinds: MediaKind[] = ["movie", "show", "book", "album"];
    const { fetchImpl, answer } = controllableFetch(kinds);
    const updates: CatalogSearchUpdate[] = [];

    const done = searchCatalog("the bear", kinds, (u) => updates.push(u), { fetchImpl });

    answer("movie", [candidate("movie", "The Bear")]);
    await flush();

    // One provider in, and its row is already renderable.
    expect(updates.length).toBe(1);
    expect(updates[0].candidates.map((c) => c.title)).toEqual(["The Bear"]);
    expect(updates[0].searching).toBe(true);
    expect(updates[0].error).toBe(null);

    answer("show", [candidate("show", "The Bear")]);
    answer("book", []);
    answer("album", []);
    await done;

    expect(updates[updates.length - 1].searching).toBe(false);
  });

  it("keeps the results of the catalogs that answered when one fails", async () => {
    // The composer used to reject the whole fan-out here and show nothing.
    const kinds: MediaKind[] = ["movie", "book"];
    const { fetchImpl, answer, fail } = controllableFetch(kinds);
    const updates: CatalogSearchUpdate[] = [];

    const done = searchCatalog("dune", kinds, (u) => updates.push(u), { fetchImpl });
    answer("movie", [candidate("movie", "Dune")]);
    fail("book", "Search is having trouble right now. Try again in a moment.");
    await done;

    const last = updates[updates.length - 1];
    expect(last.candidates.map((c) => c.title)).toEqual(["Dune"]);
    expect(last.searching).toBe(false);
    // One supplier having a bad minute is not a broken search, and must
    // not be reported as one on top of results that did arrive.
    expect(last.error).toBe(null);
  });

  it("reports an error only when every catalog failed", async () => {
    const kinds: MediaKind[] = ["movie", "book"];
    const { fetchImpl, fail } = controllableFetch(kinds);
    const updates: CatalogSearchUpdate[] = [];

    const done = searchCatalog("dune", kinds, (u) => updates.push(u), { fetchImpl });
    fail("movie", "Too many searches right now — give it a moment and try again.");
    fail("book", "Search is having trouble right now. Try again in a moment.");
    await done;

    const last = updates[updates.length - 1];
    expect(last.candidates).toEqual([]);
    expect(last.searching).toBe(false);
    // The provider's own wording, which the route already wrote for a
    // reader rather than for a log.
    expect(last.error).toBe("Too many searches right now — give it a moment and try again.");
  });

  it("publishes nothing once the search has been superseded", async () => {
    // Typing "the bear" fires a fan-out for "the b" first. The debounce
    // cancels a pending timer, not an in-flight request, so without this
    // the slower earlier answer lands on top of the newer one.
    const kinds: MediaKind[] = ["movie"];
    const { fetchImpl, answer } = controllableFetch(kinds);
    const controller = new AbortController();
    const onUpdate = vi.fn();

    const done = searchCatalog("the b", kinds, onUpdate, {
      fetchImpl,
      signal: controller.signal
    });
    controller.abort();
    answer("movie", [candidate("movie", "Stale")]);
    await done;

    expect(onUpdate).not.toHaveBeenCalled();
  });

  it("does not let an abort be the thing that decides every catalog failed", async () => {
    const kinds: MediaKind[] = ["movie", "book"];
    const { fetchImpl, fail } = controllableFetch(kinds);
    const controller = new AbortController();
    const onUpdate = vi.fn();

    const done = searchCatalog("dune", kinds, onUpdate, {
      fetchImpl,
      signal: controller.signal
    });
    fail("movie", "nope");
    controller.abort();
    fail("book", "nope");
    await done;

    expect(onUpdate).not.toHaveBeenCalled();
  });

  it("ranks by kind order, not by which provider happened to answer first", async () => {
    // `rankCandidates` reads a group's position as that provider's own
    // ranking, so arrival order must not leak into the result order.
    const kinds: MediaKind[] = ["movie", "book"];
    const { fetchImpl, answer } = controllableFetch(kinds);
    const updates: CatalogSearchUpdate[] = [];

    const done = searchCatalog("x", kinds, (u) => updates.push(u), { fetchImpl });
    // Book answers first; it is still the second group.
    answer("book", [candidate("book", "x")]);
    await flush();
    answer("movie", [candidate("movie", "x")]);
    await done;

    expect(updates[updates.length - 1].candidates.map((c) => c.kind)).toEqual(["movie", "book"]);
  });

  it("settles immediately when there are no kinds to search", async () => {
    // The people category searches profiles, not catalogs.
    const onUpdate = vi.fn();
    await searchCatalog("anyone", [], onUpdate);
    expect(onUpdate).toHaveBeenCalledWith({ candidates: [], searching: false, error: null });
  });
});
