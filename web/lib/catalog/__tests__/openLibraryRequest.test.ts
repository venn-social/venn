import { afterEach, describe, expect, it, vi } from "vitest";
import { searchOpenLibrary } from "@/lib/catalog/openLibrary";

afterEach(() => {
  vi.unstubAllGlobals();
});

async function capture(query: string): Promise<URL> {
  // Typed as fetch so `mock.calls` carries the URL argument; inferred from
  // a zero-arg closure it would be an empty tuple.
  const fetchMock = vi.fn<typeof fetch>(
    async () => ({ ok: true, status: 200, json: async () => ({ docs: [] }) }) as Response
  );
  vi.stubGlobal("fetch", fetchMock);
  await searchOpenLibrary(query);
  return new URL(String(fetchMock.mock.calls[0][0]));
}

describe("the Open Library search request", () => {
  it("asks for one screen of results, not Open Library's default hundred", async () => {
    // No limit at all was the old behaviour: 100 works per query.
    const url = await capture("the road");
    expect(url.searchParams.get("limit")).toBe("20");
  });

  it("never asks for every field", async () => {
    // `fields=*` plus `editions` with no limit measured 740 KB and 8.5s a
    // query and answered 500 about one request in four. This is the
    // regression guard for that.
    const url = await capture("the road");
    const fields = url.searchParams.get("fields") ?? "";
    expect(fields).not.toContain("*");
  });

  it("asks for editions bare, not as a nested field", async () => {
    // `editions.title` is accepted by Open Library and then silently drops
    // the whole editions block, which would regress the edition-title
    // behaviour that shows "Kafka on the Shore" rather than 海辺のカフカ.
    const fields = (await capture("kafka on the shore")).searchParams.get("fields") ?? "";
    const names = fields.split(",");
    expect(names).toContain("editions");
    expect(names.some((name) => name.startsWith("editions."))).toBe(false);
  });

  it("asks for exactly the fields the decoder reads", async () => {
    const fields = (await capture("piranesi")).searchParams.get("fields") ?? "";
    expect(fields.split(",").sort()).toEqual(
      [
        "author_key",
        "author_name",
        "cover_i",
        "editions",
        "first_publish_year",
        "first_sentence",
        "key",
        "title"
      ].sort()
    );
  });

  it("still sends the query the user typed, untouched", async () => {
    // Articles and misspellings rank correctly at the API already — the
    // reported "search can't find it" was the heavy request timing out, not
    // ranking. Nothing here should start rewriting queries.
    const url = await capture("the road");
    expect(url.searchParams.get("q")).toBe("the road");
  });
});
